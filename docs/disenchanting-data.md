# Disenchanting data

MarketSense imports four yield families from **DisenchantBuddy v2.9.0**, revision `4585da0dfceb14e539199a0f0ae4d19273a271d6`, in Forever mode. The structural data are from **Forever 1.60.1.71139**, interface 16001. The first import was verified on 2026-11-29. The generated header records the tag, full revision, build, verification date and SHA-256 of each input. [Upstream revision](https://github.com/BreakBB/DisenchantBuddy/tree/4585da0dfceb14e539199a0f0ae4d19273a271d6)

| Information | Origin and use |
|---|---|
| Materials, chances and quantities | Upstream `Materials.lua` and `DisenchantResults/{Uncommon,Rare,Epic}.lua` supply the four functions for uncommon weapons, uncommon armor, rares and epics. The development reader evaluates those files in a private Lua environment with only `select` and the Forever namespace. |
| Explicit exceptions | The importer reads the numeric IDs in `notDisenchantableItems` from the pinned upstream source. Its UI code is never executed. |
| Native eligibility, skill and restrictions | The three Wago Tools DB2 CSV exports for the specified build supply class from `Item`, quality and flags from `ItemSparse`, and inclusive native bands and skill from `ItemDisenchantLoot`. For applicable gear, flag `Flags_0 & 0x8000` excludes forbidden items and `Flags_1 & 0x40000000` excludes custom loot. Each excluded ID has its reason in the generated file. |
| Hovered equipment and materials | WoW supplies the ID, numeric class, quality, base item level, binding, quantity and vendor proceeds. The client localizes the names and supplies the icons. The spell book and profession supply character eligibility. A shield follows its armor class. An off-hand weapon follows its weapon class. |
| Prices | Each material uses its own minimum per unit on the active MarketSense market. The observed date is the row's retained date when present, otherwise the market's scan date. All materials need recent positive prices before a total can be shown. |

[Forever material definitions](https://github.com/BreakBB/DisenchantBuddy/blob/4585da0dfceb14e539199a0f0ae4d19273a271d6/Materials.lua) · [Upstream yield functions](https://github.com/BreakBB/DisenchantBuddy/tree/4585da0dfceb14e539199a0f0ae4d19273a271d6/DisenchantResults) · [Forever native bands](https://wago.tools/db2/ItemDisenchantLoot?build=1.60.1.71139)

## What the tables represent

One generated Lua file contains shared yield sets, class/quality bands and an indexed set of exceptions. A band selects a yield set and the required skill. A yield row holds material ID, chance in percent, minimum and maximum quantity on obtaining it, and **mean units per disenchantment**. The last field uses a common integer scale chosen from the source precision (1,000 in this revision). The runtime sums minimum prices times those weights and divides once by the scale. This preserves exact ties for ordinary whole-copper prices.

The generator uses the midpoint when the reference supplies a range without a distribution. That is a modeling assumption. For the two exclusive Nexus Crystal outcomes, 33% for one and 67% for two, it emits one row at 100% with a mean of 1.67. Different materials can have marginal probabilities that do not sum to 100%.

The estimated total is the sum of material contributions times the hovered quantity and the fraction retained after commission. It stays unrounded for comparison, then uses the ordinary copper display. The proportional commission estimates sales of materials whose eventual lots are unknown. The direct auction alternative retains its existing whole-copper sale rounding.

This import has 35 distinct yields and 1,646 distinct excluded IDs. Its 54 native bands yield complete results for uncommon equipment at base levels 5–65, rares at 5–86 and epics at 40–92. The resulting 392 class/quality/level combinations count rules, not individual items. An incomplete material list discards the entire result. Absence from the public item export alone does not exclude an otherwise ordinary item. All imported native bands currently specify zero required skill. Checking actual eligibility on a newly trained enchanter remains part of game validation.

These are historical, maintained estimates. Sample sizes and original observation conditions, including possible camping bonuses, are not consistently documented. The calculation adds no camping bonus. Unknown server-side exceptions and rule changes are possible. An ordinary new item in a supported band can use its live attributes immediately. Changes to bands, restrictions or yields require a reviewed addon update.

## Review and regenerate

From the repository root, use Python 3.9 or later, Git, and a standalone Lua 5.1 or later interpreter on PATH. Set `LUA` or pass `--lua PATH` to select an interpreter. The check needs HTTPS access to GitHub and Wago Tools. The write and unit tests run offline.

```sh
python scripts/update_disenchant.py --check --tag v2.9.0 --build 1.60.1.71139
python scripts/update_disenchant.py --write --tag v2.9.0 --build 1.60.1.71139
lua Tests/run.lua
python -B -m unittest discover -s Tests -p test_update_disenchant.py
```

1. Run `--check` on a new upstream tag, a new Forever build, before a release, or after a concrete report of changed behavior. Compare the reported tag revision to the upstream release. The first import pins v2.9.0 explicitly. Subsequent checks also compare the tag against the revision recorded in the installed tables.
2. Read the diff of material IDs, chances, quantities, means, inclusive levels, skills and exceptions. Inspect any newly missing range and the reason for each removed restriction. The proposed Lua file, original inputs and review receipt are under the ignored `dist/disenchant-review/` directory. Keep that review local. A failed check invalidates the receipt. Format changes and unknown repeated-material semantics require inspecting the source before changing the importer.
3. Run `--write` with the reviewed tag and build. It verifies the input hashes, regenerates without downloading, checks both the candidate bytes and digest, and verifies the installed baseline before an atomic replacement. A write with an identical result is a no-op. A reviewed loss of levels or restrictions additionally requires `--accept-loss` on the write command. A moved tag must be investigated using an identifiable source release.
4. Run both suites and the relevant checks in Forever. If a specific rule is contradicted in game, review and suspend that rule until it can be corrected. A build change alone does not disable existing rules. Ship reviewed tables with the next approved release after the rights review.

To reproduce the published tables, check out the MarketSense release tag and run `--check` with the upstream tag and Forever build recorded in `MarketSense/Data/DisenchantData.lua`. An empty diff confirms that the downloaded input hashes and generated tables match the release. The review directory is local to each developer. [Third-party notices](../MarketSense/THIRD_PARTY_NOTICES.md) · [Release packaging](deployment.md#package-the-addon)
