"""Prepare the reviewed farming inputs or regenerate the shipped Lua catalogue offline."""
import argparse
import gzip
import hashlib
import importlib.util
import io
import json
import os
import re
import shlex
import sys
import time
from collections import Counter, defaultdict
from datetime import datetime
from urllib.error import HTTPError
from urllib.parse import urljoin, urlsplit
import tempfile
import zipfile
from pathlib import Path
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "scripts/data/farming.json"
TARGET = ROOT / "MarketSense/Data/Farming.lua"
ENDPOINT = "https://everloot.app/api/corpus/public"
CREDIT = "Data from Everloot (https://everloot.app), CC BY-SA 4.0."
FATED = "6eaae7dde8f675db"
FATED_SHA = "d43a1cee417bd1c90cdfa911224d21fe8ee03f04baed8ae61b697efea87e7ec3"
FATED_COMMIT = "0b0c0eabe6729a71299ede64925b16b485a419c2"
FATED_ZIP_SHA = "86be7b8a52d0e1c22d038f8e4f206edd6be04003d3d78e930ab962d917d0d4d8"
FATED_URL = f"https://codeload.github.com/foreverfraddons/forever-db/zip/{FATED_COMMIT}"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def integer(n):
    return type(n) is int and 0 <= n <= 2**53 - 1


def api_key():
    key = os.environ.get("EVERLOOT_API_KEY")
    path = ROOT / ".env"
    if key is None and path.is_file():
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            name, sep, value = line.partition("=")
            if sep and name.strip() == "EVERLOOT_API_KEY":
                words = shlex.split(value, comments=True)
                require(len(words) <= 1, "Expected one Everloot key")
                key = words[0] if words else ""
    key = (key or "").strip()
    require(not key or re.fullmatch(r"[!-~]+", key), "Invalid Everloot key")
    return key


def fetch(url, key):
    request = Request(url,
                      headers={
                          "Accept": "application/json",
                          "User-Agent": "MarketSense",
                          "Cache-Control": "no-cache"
                      })
    if key:
        request.add_unredirected_header("Authorization", "Bearer " + key)
    for attempt in range(4):
        try:
            with urlopen(request, timeout=60) as response:
                return json.load(response)
        except HTTPError as error:
            if error.code not in (429, 502, 503, 504) or attempt == 3:
                raise
            delay = error.headers.get("Retry-After", "")
            if error.code == 429 and (not delay.isdecimal() or int(delay) > 60):
                raise OSError("Everloot rate limit. Retry after " + (delay or "the quota resets")) from error
            time.sleep(int(delay) if delay.isdecimal() else 2**(attempt + 1))


class RevisionChanged(ValueError):
    pass


def pages(read, size):
    url = f"{ENDPOINT}?kinds=loot,npc_sighting&limit={size}"
    offset = 0
    revision = None
    while url:
        require(
            urlsplit(url)._replace(query="", fragment="").geturl() == ENDPOINT,
            "Unexpected Everloot pagination endpoint")
        page = read(url)
        require(
            page["ok"] is True and integer(page["offset"]) and page["offset"] == offset
            and integer(page["total"]) and page["attribution"]["licence"] == "CC BY-SA 4.0"
            and page["attribution"]["credit"] == CREDIT and sorted(page["kinds"]) == ["loot", "npc_sighting"],
            "Invalid Everloot page")
        stamp = (page["dataAsOf"], page["total"])
        require(datetime.fromisoformat(stamp[0].replace("Z", "+00:00")).tzinfo, "Undated corpus")
        if revision and stamp != revision:
            raise RevisionChanged("Everloot revision changed during pagination")
        revision = stamp
        records = page["records"]
        require(isinstance(records, list) and records, "Missing Everloot records")
        offset += len(records)
        url = urljoin(ENDPOINT, page["next"]) if page["next"] else None
        require(offset <= stamp[1] and bool(url) == (offset < stamp[1]), "Incomplete Everloot corpus")
        yield page


def positive(value):
    return integer(value) and value > 0


def collect(page_stream, cache=None):
    digest = hashlib.sha256()
    seen = set()
    maps = defaultdict(Counter)
    levels = defaultdict(set)
    opened = Counter()
    hits = Counter()
    units = Counter()
    unknown = set()
    reporters = defaultdict(set)
    captures = defaultdict(set)
    for page in page_stream:
        line = json.dumps(page, separators=(",", ":"), sort_keys=True).encode() + b"\n"
        digest.update(line)
        if cache is not None:
            cache.write(line)
        for record in page["records"]:
            captured = datetime.fromisoformat(record["capturedAt"].replace("Z", "+00:00"))
            if captured.date().isoformat() < "2026-11-04":
                continue
            install_id = record.get("installId")
            key = (install_id, record.get("eventId"))
            if all(key):
                if key in seen:
                    continue
                seen.add(key)
            area = record.get("mapId")
            if record["kind"] == "npc_sighting":
                require(positive(record["npcId"]), "Invalid creature sighting")
                npc = str(record["npcId"])
                if positive(record.get("level")):
                    levels[npc].add(record["level"])
                if positive(area):
                    maps[npc][str(area)] += 1
                continue
            require(record["kind"] == "loot", "Unexpected record type")
            if (record.get("lootType") != "kill" or not positive(record.get("sourceNpcId"))
                    or record.get("sourceObjectId") or record.get("sourceItemId") or record.get("instanceMapId")
                    or record.get("encounterId")
                    or record.get("sourceEvidence") not in ("loot-api", "empty-window")):
                continue
            npc = str(record["sourceNpcId"])
            slots = record["items"]
            require(isinstance(slots, list), "Missing loot slots")
            if record["sourceEvidence"] == "empty-window":
                require(not slots and not record.get("copper"), "Conflicting empty corpse record")
            if positive(area):
                maps[npc][str(area)] += 1
            opened[npc] += 1
            if install_id:
                reporters[npc].add(install_id)
            # One presence per corpse, even when the item occupies several slots.
            present = set()
            for slot in slots:
                require(positive(slot["itemId"]), "Invalid item ID")
                pair = npc, str(slot["itemId"])
                present.add(pair)
                count = slot.get("count")
                if count is None:
                    unknown.add(pair)
                else:
                    require(positive(count) and count <= 1000, "Invalid stack size")
                    units[pair] += count
            for pair in present:
                hits[pair] += 1
                if install_id:
                    captures[pair].add(install_id)
    require(hits and levels and maps, "No usable corpus")
    mobs = {}
    for pair, drops in hits.items():
        npc, item = pair
        if npc not in mobs:
            mobs[npc] = dict(opened=opened[npc],
                             installs=len(reporters[npc]),
                             maps=maps[npc],
                             levels=levels[npc],
                             items={})
        mobs[npc]["items"][item] = (drops, None if pair in unknown else units[pair], len(captures[pair]))
    return mobs, dict(dataAsOf=page["dataAsOf"], total=page["total"], sha256=digest.hexdigest())


def corpus(path, save=None):
    if path:
        with gzip.open(path, "rb") as stream:

            def read(_):
                return json.loads(stream.readline())

            data = collect(pages(read, 5000))
            require(not stream.read(1), "Extra data after final page")
            return data
    key = api_key()

    def download():
        stream = pages(lambda url: fetch(url, key), 5000 if key else 500)
        if not save:
            return collect(stream)
        data = io.BytesIO()
        with gzip.GzipFile(fileobj=data, mode="wb", mtime=0) as cache:
            result = collect(stream, cache)
        install(save, data.getvalue())
        return result

    try:
        return download()
    except RevisionChanged:
        return download()


def acquire(path, url, sha, tmp):
    if path is None:
        with urlopen(url, timeout=90) as response:
            tmp.write_bytes(response.read())
        path = tmp
    require(
        hashlib.sha256(path.read_bytes()).hexdigest() == sha,
        f"Wrong SHA-256 for {path.name}. Use the pinned cache or review the new upstream revision.")
    return path


def load_tool(path):
    spec = importlib.util.spec_from_file_location(path.stem, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def versioned_metadata(archive, mobs, temp):
    """Read the same build from its immutable Git slices when the rolling master asset has moved."""
    prefix = f"forever-db-{FATED_COMMIT}/"
    fields = ("npc", "spz", "ind", "nevent", "item", "iinfo", "spell", "umap")
    db = {key: {} for key in fields}
    db["loc"] = {"frFR": {"npc": {}, "uimap": {}}}
    item_ids = {i for m in mobs.values() for i in m["items"]}
    tables = {key: db[key] for key in fields}
    for key in ("npc", "uimap"):
        tables[f'loc["frFR"]["{key}"]'] = db["loc"]["frFR"][key]
    with zipfile.ZipFile(archive) as z:
        db["meta"] = json.loads(z.read(prefix + "manifest.json"))
        reader = temp / "luatable.py"
        reader.write_bytes(z.read(prefix + "tools/luatable.py"))
        parse = load_tool(reader).load_var
        seen = set()
        for name in z.namelist():
            if not re.fullmatch(r"ForeverDB(?:_Full|_Locales)?/ForeverDB[\w]*\.lua", name[len(prefix):]):
                continue
            # The pinned slicer emits one assignment per line in each named table.
            field = None
            for line in z.read(name).decode().splitlines():
                if "local t = D." in line and line.startswith(";(function()"):
                    field = line.split("local t = D.", 1)[1]
                    if field in tables:
                        seen.add(field)
                    continue
                if field not in tables or not line.startswith("t["):
                    continue
                raw, value = line[2:].split("]=", 1)
                key = raw.strip('"')
                if field in ("item", "iinfo") and key not in item_ids:
                    continue
                if field in ("npc", "nevent", 'loc["frFR"]["npc"]') and key not in mobs:
                    continue
                if field in ("spz", "ind") and (not key.startswith("c") or key[1:] not in mobs):
                    continue
                if field == "spell" and "reag=" not in value:
                    continue
                data = parse("v = " + value, "v")
                # The Lua slicer drops trailing nil fields from the master's arrays.
                width = {"npc": 5, "item": 6, "iinfo": 2, "umap": 3}.get(field)
                if width:
                    require(isinstance(data, list), f"Invalid {field} record")
                    data.extend([None] * (width - len(data)))
                if field == "spz":
                    data = {str(k): True for k in data}
                if field == "spell":
                    reagents = data.get("reag", {})
                    keys = reagents if isinstance(reagents, dict) else range(1, len(reagents) + 1)
                    data = {"reag": {str(k): True for k in keys}}
                tables[field][key] = data
    require(seen == tables.keys(), "Missing required tables in versioned ForeverDB slices")
    return db


def resource_ids(db):
    reagents = {i for spell in db["spell"].values() for i in spell.get("reag", {})}
    out = set()
    for i, meta in db["item"].items():
        info = db["iinfo"].get(i)
        if not info or not info[1] or info[1] < 2 or info[0] not in (0, 2, 3) or meta[1] not in (1, 2):
            continue
        cls, sub = meta[4:6]
        if (cls == 7 and sub in (0, 1, 4, 5, 6, 7, 8, 9, 10, 11, 12)
                or i in reagents and (cls == 5 or cls == 15 and sub in (0, 1))):
            out.add(i)
    return out


def project(db, mobs, revision):
    require(db["meta"]["hash"] == FATED, "Unexpected ForeverDB build")
    resources = resource_ids(db)
    creatures, zones, items = {}, {}, {}
    fr = db["loc"]["frFR"]
    for n, mob in sorted(mobs.items(), key=lambda x: int(x[0])):
        npc = db["npc"].get(n)
        if not npc or npc[4] != 0 or n in db["nevent"] or "c" + n in db["ind"]:
            continue
        maps = mob["maps"]
        places = [
            m for m in db["spz"].get("c" + n, {}).keys() & maps.keys()
            if maps[m] > 0 and db["umap"].get(m, [None] * 3)[2] == 3 and db["umap"][m][1] in (1414, 1415)
        ]
        levels = [v for v in [*npc[2:4], *mob["levels"]] if positive(v)]
        if not levels or not places:
            continue
        zone = min(places, key=lambda m: (-maps[m], int(m)))
        for i, (drops, quantity, installs) in mob["items"].items():
            if i not in resources:
                continue
            zones[zone] = [db["umap"][zone][0], fr["uimap"].get(zone) or db["umap"][zone][0]]
            creatures[n] = [
                npc[0], fr["npc"].get(n) or npc[0],
                min(levels),
                max(levels),
                int(zone), mob["opened"], mob["installs"]
            ]
            items.setdefault(i, []).append([int(n), drops, quantity, installs])
    return dict(schema=2,
                everloot=revision,
                credit=CREDIT,
                foreverDB=FATED,
                zones=zones,
                creatures=creatures,
                items=items)


def generate(data):
    require(data["schema"] == 2 and data["foreverDB"] == FATED and data["credit"] == CREDIT,
            "Unexpected catalogue format or source")
    rev = data["everloot"]
    require(
        positive(rev["total"]) and re.fullmatch("[a-f0-9]{64}", rev["sha256"])
        and datetime.fromisoformat(rev["dataAsOf"].replace("Z", "+00:00")).tzinfo, "Invalid revision")

    def word(s):
        require(isinstance(s, str) and s.strip() and not re.search(r"[\x00-\x1f]", s), "Invalid localized name")
        return json.dumps(s, ensure_ascii=False)

    def entries(group):
        table = data[group]
        require(
            isinstance(table, dict) and table and all(re.fullmatch("[1-9][0-9]*", k) for k in table),
            f"Invalid {group}")
        return sorted(table.items(), key=lambda pair: int(pair[0]))

    lines = [
        "-- Generated by scripts/update_farming.py. See THIRD_PARTY_NOTICES.md.", "-- " + CREDIT,
        f"-- Everloot {rev['dataAsOf']} / ForeverDB {FATED}", "local _, ns = ...", "ns.FarmingData = {",
        "    zones = {"
    ]
    for key, (en, fr) in entries("zones"):
        lines.append(f"        [{key}] = {{{word(en)}, {word(fr)}}},")
    lines.extend(["    },", "    creatures = {"])
    for key, (en, fr, lo, hi, zone, opened, installs) in entries("creatures"):
        require(
            all(integer(x) for x in (lo, hi, zone, opened, installs)) and 0 < lo <= hi
            and str(zone) in data["zones"] and opened > 0 and installs <= opened, "Invalid creature")
        lines.append(f"        [{key}] = {{{word(en)}, {word(fr)}, {lo}, {hi}, {zone}, {opened}, {installs}}},")
    lines.extend(["    },", "    items = {"])
    for key, sources in entries("items"):
        require(sources and len({s[0] for s in sources}) == len(sources), "Duplicate or missing source")
        fields = []
        for n, d, q, reports in sorted(sources):
            require(integer(n) and str(n) in data["creatures"], "Unknown creature")
            opened, installs = data["creatures"][str(n)][5:]
            require(
                positive(d) and d <= opened and (q is None or positive(q) and q >= d) and integer(reports)
                and reports <= min(installs, d), "Inconsistent corpse counts")
            # A false slot keeps the Lua array dense when the total is unknown.
            fields.append(f"{n}, {d}, {q if q is not None else 'false'}, {reports}")
        lines.append(f"        [{key}] = {{{', '.join(fields)}}},")
    return ("\n".join(lines + ["    },", "}", ""])).encode("utf-8")


def install(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as file:
        temp = Path(file.name)
    try:
        temp.write_bytes(content)
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--prepare", metavar="CANDIDATE", type=Path)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--write", action="store_true")
    corpus_options = p.add_mutually_exclusive_group()
    corpus_options.add_argument("--everloot",
                                type=Path,
                                help="Local gzip of canonical pages, one JSON page per line")
    corpus_options.add_argument("--save-everloot",
                                type=Path,
                                help="Cache a complete HTTP revision locally during preparation")
    group = p.add_mutually_exclusive_group()
    group.add_argument("--fated", type=Path, help="Cached pinned forever.json.gz from RespawnSense")
    group.add_argument("--fated-zip", type=Path, help="Cached pinned ForeverDB Git archive")
    p.add_argument("--upstream", action="store_true", help="Also rebuild the reviewed input during --check")
    args = p.parse_args()
    rebuild = args.upstream or args.everloot or args.fated_zip or args.fated
    if args.write and rebuild:
        p.error("--write installs from the reviewed local source; use --prepare to refresh it")
    if args.prepare and args.prepare.resolve() in (TARGET.resolve(), SOURCE.resolve()):
        p.error("Prepare a separate candidate before replacing the reviewed source")
    if args.save_everloot and (not args.prepare or args.save_everloot.resolve()
                               in (TARGET.resolve(), SOURCE.resolve(), args.prepare.resolve())):
        p.error("--save-everloot requires --prepare and a separate local cache path")
    if args.prepare or rebuild:
        with tempfile.TemporaryDirectory() as folder:
            temp = Path(folder)
            mobs, revision = corpus(args.everloot, args.save_everloot)
            if args.fated:
                fated = acquire(args.fated, None, FATED_SHA, None)
                with gzip.open(fated, "rt", encoding="utf-8") as file:
                    db = json.load(file)
            else:
                fated = acquire(args.fated_zip, FATED_URL, FATED_ZIP_SHA, temp / "fated.zip")
                db = versioned_metadata(fated, mobs, temp)
            data = project(db, mobs, revision)
    if args.prepare:
        generate(data)
        # One record per line keeps the corresponding source reviewable.
        content = json.dumps(data, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
        install(args.prepare, (content.replace('],"', '],\n"') + "\n").encode())
    else:
        reviewed = json.loads(SOURCE.read_bytes())
        if rebuild:
            require(data == reviewed, "Reviewed input differs from upstream reconstruction")
        data = reviewed
        output = generate(data)
        if args.check:
            require(TARGET.read_bytes() == output, "Generated Lua differs from the reviewed catalogue")
        else:
            install(TARGET, output)
    print(f"{len(data['items'])} items, {sum(map(len, data['items'].values()))} sources, "
          f"{len(data['creatures'])} creatures, {len(data['zones'])} zones")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError, EOFError,
            zipfile.BadZipFile) as error:
        sys.exit(str(error))
