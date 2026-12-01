"""Review a pinned DisenchantBuddy tag and Forever DB2 exports, then install offline."""
import argparse
import csv
import datetime
import difflib
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections import defaultdict
from decimal import Decimal
from pathlib import Path
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "dist/disenchant-review"
TARGET = ROOT / "MarketSense/Data/DisenchantData.lua"
READER = Path(__file__).with_name("read_disenchant.lua")
REPO = "https://github.com/BreakBB/DisenchantBuddy.git"
PIN = {"v2.9.0": "4585da0dfceb14e539199a0f0ae4d19273a271d6"}
SOURCES = ("Materials.lua", "DisenchantResults/Uncommon.lua", "DisenchantResults/Rare.lua",
           "DisenchantResults/Epic.lua", "DisenchantBuddy.lua", "LICENSE.md")
DB2 = ("Item", "ItemSparse", "ItemDisenchantLoot")
INPUTS = [Path(p).name for p in SOURCES] + [p + ".csv" for p in DB2]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def hashes(folder):
    return {name: digest((folder / name).read_bytes()) for name in INPUTS}


def lua_executable(command):
    executable = shutil.which(command)
    require(executable, f"Lua executable '{command}' not found. Put Lua 5.1 or later on PATH, "
            "pass --lua with the path to the executable, or set LUA to that path.")
    return executable


def acquire(folder, tag, build):
    git = folder / "upstream.git"
    require(shutil.which("git"), "Git executable not found. Install Git and add it to PATH.")
    subprocess.run(["git", "init", "--quiet", "--bare", str(git)], check=True)

    def run(*args):
        return subprocess.check_output(["git", "-C", str(git), *args])

    run("fetch", "--quiet", "--depth=1", "--no-tags", REPO, "refs/tags/" + tag)
    sha = run("rev-parse", "FETCH_HEAD^{commit}").decode().strip()
    require(re.fullmatch("[0-9a-f]{40}", sha) and sha == PIN.get(tag, sha), "Tag revision changed")
    for path in SOURCES:
        (folder / Path(path).name).write_bytes(run("show", f"{sha}:{path}"))
    for table in DB2:
        url = f"https://wago.tools/db2/{table}/csv?build={build}"
        with urlopen(Request(url, headers={"User-Agent": "MarketSense-data-review/1"}), timeout=60) as response:
            (folder / (table + ".csv")).write_bytes(response.read())
    return sha


def records(folder, table, fields):
    with (folder / (table + ".csv")).open(encoding="utf-8-sig", newline="") as file:
        reader = csv.DictReader(file, strict=True)
        require(set(fields) <= set(reader.fieldnames or ()), f"{table}: missing required fields")
        seen = set()
        for row in reader:
            require(None not in row and None not in row.values(), f"{table}: malformed record")
            values = tuple(int(row[key]) for key in fields)
            require(values[0] > 0 and values[0] not in seen, f"{table}: invalid or duplicate ID")
            seen.add(values[0])
            yield values
        require(seen, f"{table}: empty export")


def restrictions(folder):
    result = defaultdict(list)
    classes = dict(records(folder, "Item", ["ID", "ClassID"]))
    fields = ["ID", "OverallQualityID", "Flags_0", "Flags_1"]
    for item, quality, flags, extra in records(folder, "ItemSparse", fields):
        if quality in (2, 3, 4):
            require(item in classes, f"Missing Item class for {item}")
            if classes[item] in (2, 4):
                if flags & 0x8000:
                    result[item].append("forbidden")
                if extra & 0x40000000:
                    result[item].append("custom")
    core = (folder / "DisenchantBuddy.lua").read_text(encoding="utf-8")
    block = re.search(r"local notDisenchantableItems\s*=\s*\{([^{}]*)\}", core)
    require(block, "Cannot read DisenchantBuddy exceptions")
    for line in re.sub(r"--[^\n]*", "", block[1]).strip().splitlines():
        entry = re.fullmatch(r"\s*\[(\d+)\]\s*=\s*true,?\s*", line)
        require(entry, "Unexpected exception syntax")
        result[int(entry[1])].append("buddy")
    return result


def normalize(encoded):
    if encoded == "-":
        return None
    rows = defaultdict(list)
    complete = True
    for value in encoded.split(";"):
        item, chance, low, high = value.split(",")
        chance, low, high = Decimal(chance), int(low), int(high)
        require(0 < chance <= 100 and 0 < low <= high, "Invalid probability or quantity")
        if item == "?":
            complete = False
        else:
            require(int(item) > 0, "Invalid material ID")
            rows[int(item)].append((chance, low, high))
    if not complete:
        return None
    result = []
    for item, outcomes in rows.items():
        p = sum(x[0] for x in outcomes)
        if len(outcomes) > 1:
            # Only this specific, documented distribution consists of exclusive outcomes.
            require(item == 20725 and len(rows) == 1 and p == 100
                    and sorted((lo, hi) for _, lo, hi in outcomes) == [(1, 1), (2, 2)],
                    "Unknown repeated-material distribution")
        mean = sum(prob * (lo + hi) / 200 for prob, lo, hi in outcomes)
        result.append((item, p, min(x[1] for x in outcomes), max(x[2] for x in outcomes), mean))
    return tuple(result)


def native_bands(folder):
    bands = {}
    fields = "ID Class Quality MinLevel MaxLevel SkillRequired Subclass ExpansionID".split()
    for _, cls, quality, lo, hi, skill, subclass, expansion in records(folder, "ItemDisenchantLoot", fields):
        require(cls in (2, 4) and quality in (2, 3, 4) and subclass == -1 and expansion == -2
                and 0 < lo <= hi <= 1000 and skill >= 0, "Unexpected native band")
        for level in range(lo, hi + 1):
            key = (cls, quality, level)
            require(key not in bands, f"Overlapping native bands: {key}")
            bands[key] = skill
    return bands


def generate(folder, meta, lua):
    license_text = TARGET.with_name("DisenchantBuddy-LICENSE.txt").read_bytes()
    require((folder / "LICENSE.md").read_bytes() == license_text, "Upstream license changed: review notices")
    bands = native_bands(folder)
    last = max(level for _, _, level in bands)
    output = subprocess.check_output([lua, str(READER), str(folder), str(last)], timeout=20, text=True,
                                     stderr=subprocess.PIPE)
    results = {}
    for line in output.splitlines():
        family, level, encoded = line.split()
        results[family, int(level)] = normalize(encoded)
    families = {(2, 2): "UncommonWeapons", (4, 2): "UncommonArmor",
                (2, 3): "RareItem", (4, 3): "RareItem", (2, 4): "EpicItem", (4, 4): "EpicItem"}
    lines = ["-- Generated by scripts/update_disenchant.py (format 1). See docs/disenchanting-data.md.",
             f"-- DisenchantBuddy {meta['tag']} {meta['sha']} | Forever {meta['build']} | verified {meta['date']}"]
    lines += [f"-- SHA256 {name} {value}" for name, value in sorted(meta["inputs"].items())]
    # Store exact decimal weights as integers. Multiplying 0.225 by a price in
    # binary floating point can otherwise tilt an exact auction tie by a fraction of a copper.
    places = max((-row[4].normalize().as_tuple().exponent for rows in results.values()
                  if rows for row in rows), default=0)
    scale = 10 ** max(0, places)
    lines += ["local _, ns = ...", f"ns.DisenchantUnitScale = {scale}", "",
              "-- Material ID, chance (%), min, max, mean units per disenchant multiplied by the scale above.",
              "ns.DisenchantYields = {"]
    yields, rules, coverage = {}, [], set()
    for (cls, quality), family in sorted(families.items()):
        ranges = []
        for level in range(1, last + 1):
            skill = bands.get((cls, quality, level))
            rows = results[family, level]
            if skill is None or not rows:
                continue
            coverage.add((cls, quality, level))
            if rows not in yields:
                label = f"{family}{level}"
                yields[rows] = label
                lines.append(f"    {label} = {{")
                for item, chance, lo, hi, mean in rows:
                    lines.append(f"        {{{item}, {chance:f}, {lo}, {hi}, {int(mean * scale)}}},")
                lines.append("    },")
            label = yields[rows]
            if ranges and ranges[-1][1:] == [level - 1, skill, label]:
                ranges[-1][1] = level
            else:
                ranges.append([level, level, skill, label])
        rules.append(f"    [{cls * 10 + quality}] = {{")
        for lo, hi, skill, label in ranges:
            rules.append(f'        {{{lo}, {hi}, {skill}, "{label}"}},')
        rules.append("    },")
    require(yields, "No complete yields")
    lines += ["}", "", "-- Key = class * 10 + quality. Inclusive levels, skill, yield key.",
              "ns.DisenchantRules = {", *rules, "}", "", "ns.DisenchantExcluded = {"]
    for item, reasons in sorted(restrictions(folder).items()):
        lines.append(f"    [{item}] = true, -- {', '.join(reasons)}")
    lines.append("}")
    missing = defaultdict(list)
    for cls, quality, level in sorted(bands.keys() - coverage):
        intervals = missing[cls, quality]
        if intervals and intervals[-1][1] == level - 1:
            intervals[-1][1] = level
        else:
            intervals.append([level, level])
    return ("\n".join(lines) + "\n").encode(), coverage, missing


def installed_coverage(data):
    coverage = set()
    for line in data.decode().splitlines():
        group = re.fullmatch(r"    \[(\d+)\] = \{", line)
        if group:
            cls, quality = divmod(int(group[1]), 10)
        band = re.match(r'        \{(\d+), (\d+), \d+, "', line)
        if band:
            coverage.update((cls, quality, lv) for lv in range(int(band[1]), int(band[2]) + 1))
    return coverage


def check(folder, target, tag, build, lua):
    folder.mkdir(parents=True, exist_ok=True)
    receipt = folder / "review.json"
    preceding = json.loads(receipt.read_bytes()) if receipt.exists() else {}
    receipt.unlink(missing_ok=True)
    lua = lua_executable(lua)
    old = target.read_bytes() if target.exists() else b""
    sha = acquire(folder, tag, build)
    if preceding.get("tag") == tag:
        require(preceding["sha"] == sha, "Previously reviewed tag moved")
    previous = re.search(rb"-- DisenchantBuddy (\S+) (\w+) \| Forever (\S+) \| verified ([0-9-]+)", old)
    if previous and previous[1].decode() == tag:
        require(previous[2].decode() == sha, "Installed tag moved")
    inputs = hashes(folder)
    unchanged = previous and previous[2].decode() == sha and previous[3].decode() == build and all(
        f"-- SHA256 {k} {v}\n".encode() in old for k, v in inputs.items())
    date = previous[4].decode() if unchanged else datetime.date.today().isoformat()
    meta = dict(tag=tag, sha=sha, build=build, inputs=inputs, date=date, base=digest(old))
    new, coverage, missing = generate(folder, meta, lua)
    require(hashes(folder) == inputs, "Inputs changed during review")
    print("".join(difflib.unified_diff(old.decode().splitlines(True), new.decode().splitlines(True),
                                      "installed", "proposed")), end="")
    old_coverage = installed_coverage(old)
    lost = sorted(old_coverage - coverage)

    def exclusions(data):
        return set(re.findall(rb"\[(\d+)\] = true, -- ([^\n]+)", data))

    def materials(data):
        return set(map(int, re.findall(rb"^        \{(\d+), [\d., ]+\},$", data, re.M)))

    old_materials, new_materials = materials(old), materials(new)
    print(f"Material IDs added: {sorted(new_materials - old_materials)}; removed: {sorted(old_materials - new_materials)}.")
    removed = sorted((int(item), reason.decode()) for item, reason in exclusions(old) - exclusions(new))
    meta.update(candidate=digest(new), lost=lost, removed=removed)
    print(f"{len(coverage)} class/quality/level combinations ({len(coverage - old_coverage)} added). "
          f"Lost: {lost}. Removed restrictions: {removed}.")
    print(f"{len(exclusions(new))} excluded IDs. See candidate.lua for all normalized rows. SHA256 {digest(new)}")
    for (cls, quality), intervals in missing.items():
        levels = ", ".join(f"{lo}-{hi}" for lo, hi in intervals)
        print(f"Native levels without complete yields for class {cls}, quality {quality}: {levels}")
    (folder / "candidate.lua").write_bytes(new)
    receipt.write_text(json.dumps(meta, indent=2), encoding="utf-8")


def write(folder, target, tag, build, lua, accept_loss=False):
    meta = json.loads((folder / "review.json").read_text(encoding="utf-8"))
    require((meta["tag"], meta["build"]) == (tag, build) and hashes(folder) == meta["inputs"],
            "Inputs differ from the review")
    require(not (meta["lost"] or meta["removed"]) or accept_loss,
            "Lost supported levels or restrictions: review and explicitly --accept-loss")
    new, _, _ = generate(folder, meta, lua_executable(lua))
    require(digest(new) == meta["candidate"] and (folder / "candidate.lua").read_bytes() == new,
            "Generated tables differ from review")
    old = target.read_bytes() if target.exists() else b""
    if old == new:
        print("Installed tables match the review.")
        return
    require(digest(old) == meta["base"], "Installed tables changed since review")
    target.parent.mkdir(parents=True, exist_ok=True)
    tmp = tempfile.NamedTemporaryFile(dir=target.parent, delete=False)
    path = Path(tmp.name)
    try:
        with tmp:
            tmp.write(new)
        os.replace(path, target)
    finally:
        path.unlink(missing_ok=True)
    print(f"Installed {meta['candidate']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--write", action="store_true")
    parser.add_argument("--tag", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--lua", default=os.environ.get("LUA", "lua"),
                        help="Lua executable name or path (defaults to LUA, then lua on PATH)")
    parser.add_argument("--accept-loss", action="store_true", help="accept reviewed loss of levels or restrictions")
    args = parser.parse_args()
    require(re.fullmatch(r"v[0-9]+(?:\.[0-9]+){2}", args.tag) and re.fullmatch(r"\d+(?:\.\d+){3}", args.build),
            "Expected a release tag and four-part build number")
    if args.check:
        check(CACHE, TARGET, args.tag, args.build, args.lua)
    else:
        write(CACHE, TARGET, args.tag, args.build, args.lua, args.accept_loss)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.stderr or str(error))
    except (OSError, ValueError, KeyError, ArithmeticError, csv.Error, subprocess.SubprocessError) as error:
        sys.exit(str(error))
