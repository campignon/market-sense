# MarketSense third-party notices

## MarketSense

Copyright (c) 2026 KeludOdebu. Starting with v0.3.0, MarketSense as a whole is licensed under the GNU General Public License, version 3 only (`GPL-3.0-only`), without warranty as provided in that license. [Full GPLv3 text in the addon](Data/DisenchantBuddy-LICENSE.txt)

## LibAHTab and LibStub

The addon ships LibAHTab-1-0 minor 5, copyright (c) 2022 plusmouse, under the MIT license. The pinned revision explicitly supports the Camelot client and matches the library in Auctionator 354. Its only dependency is the bundled LibStub minor 2, placed in the public domain by its contributors. Both Lua files retain their upstream contents. [Pinned LibAHTab distribution](https://github.com/TheMouseNest/LibAHTab/tree/2ddbec58c8be37b2cd911bee7512d597e7dfdfe1) · [Bundled MIT license](Libs/LibAHTab/LICENSE) · [LibStub credits and public-domain notice](Libs/LibStub/LibStub.lua)

## DisenchantBuddy v2.9.0

BreakBB and the DisenchantBuddy contributors provided the material definitions, four yield families and seven explicit exclusions used in `Data/DisenchantData.lua`. Derek contributed the Forever support. The reference revision is `4585da0dfceb14e539199a0f0ae4d19273a271d6`. The project declares GPLv3 and supplies the full license text. [Pinned source](https://github.com/BreakBB/DisenchantBuddy/tree/4585da0dfceb14e539199a0f0ae4d19273a271d6) · [Forever contribution](https://github.com/BreakBB/DisenchantBuddy/commit/2573bd675e76d37871f2dea435b51b9413a8aa1e) · [Upstream license declaration](https://www.curseforge.com/wow/addons/disenchantbuddy) · [Bundled upstream license](Data/DisenchantBuddy-LICENSE.txt)

MarketSense adapted these definitions on 2026-11-29. It selected complete Forever results, shared identical yields across level bands, calculated expected quantities and combined the two exclusive Nexus Crystal outcomes. The generated file records the revision, build and SHA-256 of every input.

## Original data and scope of the grants

| Origin | Use in MarketSense and redistribution status |
|---|---|
| Wowpedia contributors | DisenchantBuddy issue #1 cites the *Disenchanting tables* for quantity ranges. Wowpedia identifies CC BY-SA 3.0 as its default, subject to exceptions. If protected table content was adapted, establish the applicable revision and terms, credit its authors, link the license, identify the changes and satisfy share-alike. Creative Commons lists GPLv3 compatibility for adaptations under BY-SA 4.0. Its list for 3.0 contains no GPL designation. A valid licensing route for any protected portion still needs to be established. [Source page](https://wowpedia.fandom.com/wiki/Disenchanting_tables) · [Authors and revision history](https://wowpedia.fandom.com/wiki/Disenchanting_tables?action=history) · [Upstream issue](https://github.com/BreakBB/DisenchantBuddy/issues/1) · [Wiki policy](https://wowpedia.fandom.com/wiki/Wowpedia:Copyright_policy) · [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) · [CC compatibility](https://creativecommons.org/compatible-licenses/) |
| Wowhead / ZAM Network and contributors | Issue #7 cites three Classic item pages and a player comment as evidence for Greater Magic Essence from uncommon weapons at levels 21–30. MarketSense imports the resulting DisenchantBuddy rule. The ZAM terms reserve rights in site materials and compilations. The citation establishes a factual cross-check. It gives no general license for republishing a protected compilation. Determine whether anything requiring such a license was incorporated. [Upstream issue and item links](https://github.com/BreakBB/DisenchantBuddy/issues/7) · [ZAM terms](https://corp.fanbyte.com/legal/terms) |
| Blizzard Entertainment / Wago Tools | For Forever build `1.60.1.71139`, `ItemDisenchantLoot` supplies bands and skill requirements. `Item` and `ItemSparse` identify gear with a prohibition or custom loot. The addon embeds numeric results and requests item names and icons from the installed client. Wago Tools serves the CSVs. The Blizzard addon policy requires free distribution and visible code. Neither that policy nor access to the exports establishes a GPL-compatible redistribution grant for the DB2 contents. [Build-specific exports](https://wago.tools/db2/ItemDisenchantLoot?build=1.60.1.71139) · [Blizzard addon policy](https://eu.forums.blizzard.com/en/wow/t/wow-user-interface-add-on-development-policy/1642/1) · [Blizzard EULA](https://www.blizzard.com/fr-fr/legal/08b946df-660a-40e4-a072-1fbde65173b1/contrat-de-licence-d-utilisateur-final-de-blizzard) |

Wago.io's terms reserve rights in its own content. Their scope for the separate wago.tools export service and the rights to redistribute Blizzard's data remain unconfirmed. [Wago.io terms, section 4](https://wago.io/terms-of-service)

Individual gameplay facts can be reported independently. An original selection or arrangement and the extraction or reuse of a substantial part of a qualifying database have distinct legal tests. The references above establish where particular quantities and material identities were discussed. They provide no evidence by themselves of an unauthorized copy. The three full CSVs contain additional material, including item descriptions. Any redistribution of those files warrants a separate rights assessment. [Creative Commons on data and databases](https://creativecommons.org/faq/#data) · [EU Database Directive, Articles 3, 7 and 8](https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:31996L0009)

## Farming catalogue

Data from Everloot (https://everloot.app), CC BY-SA 4.0.

MarketSense filters ordinary creature loot, combines stacks within a corpse observation, counts distinct reporting installations and selects outdoor maps. The generated header and reviewed source identify the corpus revision. The derived observation counts are shared under CC BY-SA 4.0. Preserve the credit in the pack, documentation and display. [Everloot terms](https://everloot.app/terms#licences) · [Data licence and credits](Data/Farming-NOTICES.txt)

**ForeverDB by Fatedfr** supplies the selected metadata and tradeskill classifications. The upstream compilation is distributed under GPLv3. MarketSense selected identifiers, English/French names, ranges and maps from build 2026.12.08.130. Game names and texts belong to Blizzard Entertainment. Upstream credits the Forever client, QuestieDB, pfQuest and other contributors in its data notice. The selection omits the permission-specific reputation data. The bundled file preserves upstream attribution and applicable MIT notices. MarketSense's contribution to the combined catalogue is under GPLv3. Creative Commons designates GPLv3 as compatible for adaptations of CC BY-SA 4.0 material. [Original data notice](https://github.com/foreverfraddons/forever-db/blob/0b0c0eabe6729a71299ede64925b16b485a419c2/LICENSE-DATA.txt) · [Bundled notices](Data/Farming-NOTICES.txt) · [Licence compatibility](https://creativecommons.org/compatible-licenses/)

The matching source distribution includes the editable projection `scripts/data/farming.json` and the complete generator `scripts/update_farming.py`. These reproduce the installed catalogue offline after the public corpus advances. Preserve these files, credits, licences and changes when distributing the addon. [Corresponding data and build instructions](../docs/farming-data.md)

## Corresponding source

The GitHub release links to the matching public MarketSense tag. It contains the addon source, the Python generators, the Lua reader and instructions for retrieving the versioned inputs and reproducing the data tables. Redistributors must preserve copyright, license and warranty notices, identify and date modifications, and comply with the applicable GPLv3 source-delivery terms. For downloads using section 6(d), keep equivalent access to the matching source at no additional charge. [MarketSense releases](https://github.com/campignon/market-sense/releases) · [GPLv3, sections 1, 4–6 and 10](https://www.gnu.org/licenses/gpl-3.0.html)
