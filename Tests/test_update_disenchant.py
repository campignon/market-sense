"""Offline maintenance tests using miniature synthetic upstream and DB2 inputs."""
import contextlib
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from scripts import update_disenchant as update


class ReviewTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.folder = self.root / "review"
        self.target = self.root / "installed.lua"
        self.args = (self.folder, self.target, "v2.9.0", "1.60.1.71139", os.environ.get("LUA", "lua"))
        self.band = "3,2,2,5,15,0,-1,-2\n"
        self.sha = update.PIN["v2.9.0"]
        self.download = patch.object(update, "acquire", side_effect=self.acquire).start()
        self.addCleanup(patch.stopall)
        quiet = contextlib.redirect_stdout(io.StringIO())
        quiet.__enter__()
        self.addCleanup(quiet.__exit__, None, None, None)

    def acquire(self, folder, tag, build):
        files = {"Materials.lua": "local _, ns = ...; ns.Materials = {DUST=10940}",
                 "DisenchantBuddy.lua": "local notDisenchantableItems = {\n[11290] = true,\n}",
                 "Item.csv": "ID,ClassID\n4614,4\n",
                 "ItemSparse.csv": "ID,OverallQualityID,Flags_0,Flags_1\n4614,2,32768,0\n",
                 "ItemDisenchantLoot.csv": "ID,Class,Quality,MinLevel,MaxLevel,SkillRequired,Subclass,ExpansionID\n"
                 + self.band}
        for file, families in (("Uncommon", ("UncommonWeapons", "UncommonArmor")), ("Rare", ("RareItem",)),
                               ("Epic", ("EpicItem",))):
            files[file + ".lua"] = "local _, ns = ...\n" + "\n".join(
                f"function ns.GetMaterialsFor{family}(level) if ns.IsForever then return "
                "{{itemId=ns.Materials.DUST, probability=75, minQuantity=1, maxQuantity=2}} end end"
                for family in families)
        for name, value in files.items():
            (folder / name).write_bytes(value.encode())
        (folder / "LICENSE.md").write_bytes(update.TARGET.with_name("DisenchantBuddy-LICENSE.txt").read_bytes())
        return self.sha

    def install(self):
        update.check(*self.args)
        update.write(*self.args)
        return self.target.read_bytes()

    def test_missing_lua_identifies_the_executable_before_downloading(self):
        original = self.install()
        missing = (*self.args[:-1], str(self.root / "missing Lua" / "lua.exe"))
        with self.assertRaisesRegex(ValueError, "Lua executable .* not found.*--lua"):
            update.write(*missing)
        self.download.reset_mock()
        with self.assertRaisesRegex(ValueError, "Lua executable .* not found.*--lua"):
            update.check(*missing)
        self.download.assert_not_called()
        self.assertFalse((self.folder / "review.json").exists())
        self.assertEqual(self.target.read_bytes(), original)

    def test_reproducible_offline_write_and_no_change_check(self):
        expected = self.install()
        update.check(*self.args)
        calls = self.download.call_count
        update.write(*self.args)
        self.assertEqual(self.download.call_count, calls)
        self.assertEqual(self.target.read_bytes(), expected)
        self.assertEqual((self.folder / "candidate.lua").read_bytes(), expected)

    def test_source_output_and_installed_file_tampering(self):
        original = self.install()
        for name in ["Materials.lua", "candidate.lua"]:
            update.check(*self.args)
            (self.folder / name).write_bytes(b"changed")
            with self.assertRaises(ValueError):
                update.write(*self.args)
            self.assertEqual(self.target.read_bytes(), original)
        update.check(*self.args)
        self.target.write_bytes(b"local changes")
        with self.assertRaises(ValueError):
            update.write(*self.args)
        self.assertEqual(self.target.read_bytes(), b"local changes")

    def test_failure_invalidates_review_and_keeps_tables(self):
        original = self.install()
        self.download.side_effect = OSError("offline")
        with self.assertRaises(OSError):
            update.check(*self.args)
        with self.assertRaises(FileNotFoundError):
            update.write(*self.args)
        self.assertEqual(self.target.read_bytes(), original)

    def test_moved_tag_invalid_bands_and_reviewed_loss(self):
        original = self.install()
        self.sha = "a" * 40
        with self.assertRaises(ValueError):
            update.check(*self.args)
        self.sha = update.PIN["v2.9.0"]
        self.band += self.band
        with self.assertRaises(ValueError):
            update.check(*self.args)
        self.band = "3,2,2,5,10,0,-1,-2\n"
        update.check(*self.args)
        with self.assertRaises(ValueError):
            update.write(*self.args)
        self.assertEqual(self.target.read_bytes(), original)
        update.write(*self.args, accept_loss=True)
        self.assertNotEqual(self.target.read_bytes(), original)

    def test_yield_semantics(self):
        normalize = update.normalize
        self.assertEqual(str(normalize("20725,33,1,1;20725,67,2,2")[0][4]), "1.67")
        self.assertEqual(str(normalize("1,75,2,3;2,50,1,1")[0][4]), "1.875")
        self.assertIsNone(normalize("1,50,1,1;?,50,1,1"))
        for bad in ["1,101,1,1", "1,30,2,1", "1,50,1,1;1,50,1,1"]:
            with self.assertRaises(ValueError):
                normalize(bad)

    def test_reader_rejects_unexpected_fields_and_system_access(self):
        original = self.install()
        for expression, error in [("os.getenv('PATH')", subprocess.CalledProcessError),
                                  ("{{itemId=1, probability=100, minQuantity=1, maxQuantity=1, newField=1}}",
                                   subprocess.CalledProcessError)]:
            def change_source(folder, tag, build):
                sha = self.acquire(folder, tag, build)
                (folder / "Rare.lua").write_text(
                    f"local _, ns = ...; function ns.GetMaterialsForRareItem() return {expression} end",
                    encoding="utf-8")
                return sha
            self.download.side_effect = change_source
            with self.assertRaises(error):
                update.check(*self.args)
            self.assertEqual(self.target.read_bytes(), original)
            self.assertFalse((self.folder / "review.json").exists())

    def test_failed_install_preserves_original_and_allows_retry(self):
        original = self.install()
        self.band = "3,2,2,5,16,0,-1,-2\n"
        update.check(*self.args)
        with patch.object(update.os, "replace", side_effect=PermissionError("busy")):
            with self.assertRaises(PermissionError):
                update.write(*self.args)
        self.assertEqual(self.target.read_bytes(), original)
        update.write(*self.args)
        self.assertNotEqual(self.target.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
