import json
import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from urllib.error import HTTPError

from scripts import update_farming as farm


class FarmingDataTests(unittest.TestCase):

    def test_release_source_rebuilds_every_byte_in_any_iteration_order(self):
        source = json.loads(farm.SOURCE.read_bytes())
        expected = farm.TARGET.read_bytes()
        self.assertEqual(farm.generate(source), expected)
        for key in ("zones", "creatures", "items"):
            source[key] = dict(reversed(list(source[key].items())))
        for relations in source["items"].values():
            relations.reverse()
        self.assertEqual(farm.generate(source), expected)

    def page(self, offset, records, total, stamp="2026-12-12T10:01:03.596Z"):
        end = offset + len(records)
        return dict(ok=True,
                    offset=offset,
                    records=records,
                    dataAsOf=stamp,
                    total=total,
                    kinds=["loot", "npc_sighting"],
                    attribution=dict(licence="CC BY-SA 4.0", credit=farm.CREDIT),
                    next=f"?offset={end}" if end < total else None)

    def test_pagination_requires_one_revision_correct_offsets_and_complete_pages(self):
        for bad in (dict(dataAsOf="2026-12-13T10:00:00Z"), dict(total=3), dict(offset=0),
                    dict(attribution={
                        **self.page(0, [], 0)["attribution"], "licence": "unknown"
                    })):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                replies = iter([self.page(0, [{}], 2), {**self.page(1, [{}], 2), **bad}])
                list(farm.pages(lambda url: next(replies), 1))
        for url in (None, "https://example.org/other"):
            with self.assertRaises(ValueError):
                list(farm.pages(lambda _: {**self.page(0, [{}], 2), "next": url}, 1))

    def test_http_retry_honours_quota_and_does_not_forward_credentials_on_redirect(self):
        limited = HTTPError(farm.ENDPOINT, 429, "Slow down", {"Retry-After": "4"}, None)
        with patch.object(farm,"urlopen",side_effect=[limited,io.BytesIO(b'{"ok":true}')]) as request, \
                patch.object(farm.time,"sleep") as pause:
            self.assertTrue(farm.fetch(farm.ENDPOINT, "test")["ok"])
            pause.assert_called_once_with(4)
            self.assertNotIn("Authorization", request.call_args.args[0].headers)
            self.assertEqual(request.call_args.args[0].get_header("Authorization"), "Bearer test")

    def test_changed_snapshot_restarts_once_and_saved_pages_replay_offline(self):
        sight = dict(kind="npc_sighting", npcId=1, mapId=10, level=3, capturedAt="2026-12-10")
        loot = dict(kind="loot",
                    sourceNpcId=1,
                    sourceEvidence="loot-api",
                    lootType="kill",
                    capturedAt="2026-12-10",
                    installId="test",
                    eventId="a",
                    items=[dict(itemId=1, count=2)])
        before = self.page(0, [sight], 2)
        changed = self.page(1, [loot], 2, "2026-12-13T10:01:03Z")
        with tempfile.TemporaryDirectory() as folder, patch.object(farm, "api_key", return_value="test"):
            path = Path(folder) / "corpus.gz"
            with patch.object(farm, "fetch", side_effect=[before, changed, before, self.page(1, [loot], 2)]):
                result = farm.corpus(None, path)
            self.assertEqual(farm.corpus(path), result)
            saved = path.read_bytes()
            with patch.object(farm, "fetch", side_effect=[before, changed, before,
                                                          changed]), self.assertRaises(farm.RevisionChanged):
                farm.corpus(None, path)
            self.assertEqual(path.read_bytes(), saved)

    def test_attribution_empty_corpses_multiple_stacks_and_unknown_quantities(self):
        sight = dict(kind="npc_sighting", npcId=1, mapId=10, level=3, capturedAt="2026-12-10")
        loot = dict(kind="loot",
                    sourceNpcId=1,
                    sourceEvidence="loot-api",
                    lootType="kill",
                    capturedAt="2026-12-10",
                    installId="test",
                    eventId="a",
                    items=[dict(itemId=1, count=2),
                           dict(itemId=1, count=3),
                           dict(itemId=2)])
        empty = dict(loot, items=[], sourceEvidence="empty-window", eventId="b")
        records = [sight, loot, loot, empty, dict(loot, eventId="c", items=[dict(itemId=2, count=2)])]
        for kind in ("skinning", "container", "gather", "disenchant", "pickpocket", "fishing", None):
            records.append(dict(loot, lootType=kind, eventId=str(kind)))
        for key in ("sourceItemId", "sourceObjectId", "instanceMapId", "encounterId"):
            records.append(dict(loot, **{key: 1}, eventId=key))
        records.append(dict(loot, sourceEvidence=None, eventId="unknown"))
        replies = iter([self.page(0, records[:2], len(records)), self.page(2, records[2:], len(records))])
        mobs, revision = farm.collect(farm.pages(lambda url: next(replies), 2))
        self.assertEqual(revision["total"], len(records))
        self.assertEqual(mobs["1"]["opened"], 3)
        self.assertEqual(mobs["1"]["items"], {"1": (1, 5, 1), "2": (2, None, 1)})
        for bad in (dict(loot, sourceEvidence="empty-window"), dict(loot, items=[dict(itemId=1, count=-1)])):
            with self.assertRaises(ValueError):
                farm.collect([self.page(0, [sight, bad], 2)])

    def test_only_ordinary_outdoor_creatures_and_tradeable_materials(self):
        db = {
            "meta": {
                "hash": farm.FATED
            },
            "item": {},
            "iinfo": {},
            "spell": {},
            "npc": {},
            "spz": {},
            "ind": {
                "c4": 1
            },
            "nevent": {
                "5": 1
            },
            "umap": {
                "10": ["Area", 1415, 3]
            },
            "loc": {
                "frFR": {
                    "uimap": {
                        "10": "Zone"
                    },
                    "npc": {
                        "1": "Créature"
                    }
                }
            }
        }
        for i, quality, cls, sub, bind, stack in [(1, 1, 7, 5, 0, 20), (2, 3, 7, 5, 0, 20), (3, 1, 12, 0, 4, 5),
                                                  (4, 2, 2, 0, 2, 1), (5, 1, 7, 5, 1, 20), (6, 1, 7, 5, 0, 20)]:
            db["item"][str(i)] = ["Item", quality, None, None, cls, sub]
            db["iinfo"][str(i)] = [bind, stack]
        mobs = {}
        for i in range(1, 6):
            n = str(i)
            db["npc"][n] = ["Creature", None, 2, 4, int(i == 3)]
            db["spz"]["c" + n] = {"10": [2, 4]}
            mobs[n] = dict(opened=1,
                           installs=1,
                           maps={} if i == 2 else {"10": 1},
                           levels={1, 3},
                           items={key: (1, None if key == "1" else 3, 1)
                                  for key in db["item"]})
        revision = dict(dataAsOf="2026-12-12T10:00:00Z", total=100, sha256="0" * 64)
        result = farm.project(db, mobs, revision)
        self.assertEqual(result["items"], {"1": [[1, 1, None, 1]], "6": [[1, 1, 3, 1]]})
        self.assertEqual(result["creatures"]["1"], ["Creature", "Créature", 1, 4, 10, 1, 1])
        self.assertIn(b"1, 1, false, 1", farm.generate(result))
        for row in ([1, 2, 3, 1], [1, 1, 0, 1], [1, 1, 2, 2], [9, 1, 1, 1]):
            result["items"]["1"] = [row]
            with self.assertRaises(ValueError):
                farm.generate(result)

    def test_failed_checks_leave_installed_data_intact(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "catalog.lua"
            target.write_bytes(b"old")
            with self.assertRaises(ValueError):
                farm.acquire(target, "", "wrong", Path(folder) / "unused")
            with patch.object(farm.os, "replace",
                              side_effect=OSError("interrupted")), self.assertRaises(OSError):
                farm.install(target, b"new")
            self.assertEqual(target.read_bytes(), b"old")
            self.assertEqual(list(target.parent.iterdir()), [target])
