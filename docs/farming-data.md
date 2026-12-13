# Farming opportunities data

The catalogue covers **130 resources, 1,779 item/creature pairs, 1,003 creatures and 41 outdoor zones** across all levels. The generated Lua file occupies **116,291 bytes**. It ships with the addon and contains no prices or character data. [Reviewed input](../scripts/data/farming.json) · [Generated Lua](../MarketSense/Data/Farming.lua)

## What the counts mean

Everloot is the sole source of loot observations. Its public corpus contains item quantities, unlike the drop rollup. MarketSense reads all pages of `loot,npc_sighting` together. The collector groups slots by corpse and suppresses repeated openings by local corpse identity and operation. The importer deduplicates available installation/event pairs. Public events omit corpse GUIDs, so observations of the same corpse by different group members can remain. A visible stack can belong to another player. Hidden or unreadable slots can be absent from the source. [Collector](https://github.com/Everloot/everloot/blob/main/addon/modules/openworld.lua) · [Loot fields](https://everloot.app/docs/api/records/loot)

Count post-launch `kill` records attributed to an NPC by `loot-api` or `empty-window`. This includes identifiable empty and coin-only corpses. Exclude object and container sources, skinning, other actions, ambiguous records and reported instance encounters. A creature that the player never looted contributes no observation.

- **O** counts eligible looted corpses of one creature type. **D** counts those containing the resource at least once. **Q** sums units across all its stacks. Missing quantities invalidate Q for the pair. The JSON uses null and the dense Lua array uses false.
- One positive observation makes a camp discoverable. Display the observed frequency `D/O` and the underlying counts even for small samples. The tooltip also gives distinct installation counts where available. Pseudonyms stay out of the catalogue.
- Require **O ≥ 15, D ≥ 3 and known Q ≥ D** per camp for estimates. The opening minimum limits the impact of short runs and three occurrences keep isolated drops from dominating the ranking. These are pragmatic safeguards. They cannot guarantee statistical precision. Rare drops have no frequency floor because `Q/O` already accounts for their frequency.
- Units per looted corpse equal `Q/O`. Multiply by the net unit price for the selected resource's expected value. Multiply each figure by the manually entered corpses looted per hour for hourly units and proceeds. Blank or invalid input leaves hourly estimates unavailable. Zero gives zero only on eligible camps. Each new session starts with an empty field.
- Round the minimum unit buyout to copper and subtract the house commission rounded down. Use recent prices from the current market's last successful scan. Require a positive gain and at least 10% above a positive vendor price, independently of sale preferences. An explicit zero skips the percentage test. Unknown vendor prices omit the item. Estimates assume sale at the observed minimum and exclude deposits, other loot and costs. Listing counts indicate supply.
- Rank camps with estimates by descending units per corpse, then all ties and remaining camps by sample size O and NPC ID. Rank resources by the selected camp's value, followed by unestimated items by descending net price. Item ID resolves ties. Net price and gain sorts cover both groups.

ForeverDB by Fatedfr provides tradeable material classifications, English and French names, level ranges, normal ranks, event and instance exclusions and outdoor map positions. Sightings alone have incomplete localization and level ranges. Keep ordinary common or uncommon stackable materials and eligible reagents, including tradeable quest ingredients. Use the most observed compatible outdoor map and the upper bound of the combined valid level range. A creature's counts may span locations. The client supplies localized maps when available and item names, icons, quality, binding, stackability and vendor prices.

## Rebuild or update

Python 3.9+ and the standard library suffice. The reviewed JSON records the corpus timestamp, record count, SHA-256 of canonical JSON pages, Fatedfr build hash and the counts used to generate the Lua catalogue. Rebuild and verify from a clean checkout offline with the following commands. The check compares exact bytes without installing anything.

```sh
python -B scripts/update_farming.py --write
python -B scripts/update_farming.py --check
```

For each release prepare a new candidate. Configure `EVERLOOT_API_KEY` in the environment or an ignored root `.env` file for a full download. Pages hold up to 5,000 records with a key or 500 anonymously. Anonymous access shares an hourly quota and can be insufficient for a full revision. Credentials travel only to the validated endpoint. Follow the service's retry delay on rate limits. Keep the optional raw cache local because it contains contributor pseudonyms. [API access](https://everloot.app/docs/api/corpus-public) · [Author guidance](https://everloot.app/docs/addon-authors)

```powershell
python -B scripts/update_farming.py --prepare dist/farming-review.json --save-everloot dist/everloot-pages.jsonl.gz
git diff --no-index -- scripts/data/farming.json dist/farming-review.json
```

The comparison returns 1 for differences. Inspect coverage, counts, maps, translations and source terms. After accepting the changes, install the reviewed input and regenerate. Use the same frozen pages for the source check because the live endpoint advances.

```powershell
Copy-Item dist/farming-review.json scripts/data/farming.json
python -B scripts/update_farming.py --write
python -B scripts/update_farming.py --check --everloot dist/everloot-pages.jsonl.gz
```

The importer follows same-endpoint continuations, checks page offsets, licence, timestamp and total, and restarts once on revision drift. Aborted imports leave the installed Lua intact. Candidate and Lua writes use atomic replacement. Supply `--everloot PATH` during preparation to reuse a local gzip of canonical pages, one JSON object per line. `--check --upstream` compares the current live corpus and pinned metadata with the reviewed input, so it will report differences after an upstream change.

The metadata download is pinned to [ForeverDB build 2026.12.08.130](https://github.com/foreverfraddons/forever-db/tree/0b0c0eabe6729a71299ede64925b16b485a419c2), hash `6eaae7dde8f675db`. Supply `--fated-zip PATH` for the matching Git archive or `--fated PATH` for the verified master `forever.json.gz`. When adopting a newer build, review schemas and licences, update revision and SHA-256 pins, and compare the two projections. Run both test suites before packaging. The [generator](../scripts/update_farming.py) and reviewed JSON belong in the matching source distribution.

## Credits and measurement

Data from Everloot (https://everloot.app), CC BY-SA 4.0. Preserve this line, the observation licence, source links and change notices. The selected Fatedfr compilation is GPLv3. Keep the bundled upstream notices and matching source available with each release. [Redistribution and credits](../MarketSense/THIRD_PARTY_NOTICES.md) · [Release guide](deployment.md)

Run `lua Tests/FarmingBenchmark.lua` for a synthetic level-42 Horde market. The benchmark reports retained Lua memory, list calculation time and hourly arithmetic over 500 passes. Pass `--prices` for numeric rows on stdin with item ID, unit buyout, vendor price (or ?), listings and units separated by spaces. Native rendering and cache delays require the [manual checks](testing/manual-validation.md).
