# MarketSense architecture

## Client API contracts

MarketSense targets the `wowf` client 1.60.1.71139. Its manifest and the Forever manifest of Auctionator 351 use interface 16001. The table summarizes the contracts checked in the Forever interface sources. A replication call can return before server acceptance is known. Item cache timing and UI responsiveness depend on conditions in the running client. [Auction House API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua) · [Item API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua)

| API | What the addon can observe |
|---|---|
| `C_AuctionHouse.ReplicateItems()`, `REPLICATE_ITEM_LIST_UPDATE` | The call has no documented return value. The global event carries no request ID or caller. Item cache updates can produce further events. |
| `GetNumReplicateItems()`, `GetReplicateItemInfo(i)`, `GetReplicateItemLink(i)` | Indices run from 0 to N−1. Tuple fields 3, 10 and 17 give quantity, lot buyout and item ID. Field 18 is the optional `hasAllInfo` flag. The instance link can be missing. |
| `GetItemKeyInfo({itemID=id})` | The remaining key fields default to zero. A result with a matching ID and `isCommodity` set to true permits grouping by ID. The lookup can return no result. |
| `C_Item`, `TooltipDataProcessor` | Instant item class and effective item level help identify equipment. Returns 11 and 14 from `GetItemInfo` give unit vendor sell price and binding type. Tooltip callbacks use item data independently of replication. |

Auctionator 351 reads the replica in batches, divides the lot buyout by its quantity and requests missing item data. RecipeLedger can request replication when the Auction House opens. AuctionDB reports repeated notifications and a quota shared across character changes. Its observations and those of Arbitrage informed MarketSense’s local 15-minute guard. The precise scope, consumption and expiry of the server quota are unavailable to the addon. [AuctionDB scanner](https://github.com/mooreatv/AuctionDB/blob/master/AuctionDB/Scan.lua) · [Arbitrage](https://github.com/derek-etherton/Arbitrage)

## Modules and scan lifecycle

Modules share the addon’s private namespace. The scan button calls `Scanner`, while `Events` routes native events and frame updates. `Client` interprets API results and identifies the market. `Reader` groups listings and `Storage` validates and publishes observations. The pure Lua modules in `Pricing` handle identity, statistics and sell recommendations. `UI`, `Locales` and `Diagnostics` present results and report scan activity. [Module load order](../MarketSense/MarketSense.toc)

1. **Request.** Processing starts on a manual click. A passive hook records the market, time and current buffer when another addon calls `ReplicateItems`, including calls before MarketSense handles the open event. The click can join an outstanding request within 120 seconds. It issues at most one native replication call. An exception indicates a dispatch failure. A normal return leaves acceptance unknown. `AUCTION_HOUSE_DISABLED` reports a disabled Auction House. Message-channel readiness applies only to the channel.
2. **Receipt.** During the same visit and market, a notification after an observed request must coincide with a changed row count or changed financial sample. Up to five triples of item ID, quantity and buyout are sampled before dispatch. Presentation fields and links can change as items load, so they are excluded. Events within a frame are coalesced. A click can reuse an eligible, still-matching response for up to 15 minutes within that visit. The observation keeps the notification timestamp.
3. **Reading.** One sequential pass counts rows and units. Only positive buyouts enter the price distribution. The reader keeps per-ID volumes for checking overlapping responses. Confirmed commodities need only the ID. Other lots need an indexed instance link. The reader caches class by ID and decoding and effective level by link, up to 8,192 links. A missing class or level is remembered until the next attempt for that ID, when an unknown commodity classification can also be checked again. Names, icons, quality, vendor price and `hasAllInfo` are optional for pricing.
4. **Deferred identities.** If an essential link, class or level is missing, a queue for that ID holds the index, quantity and lot price while the first pass continues. On resumption, the reader checks the native cache. It allows 16 outstanding item IDs and at most two load calls per ID. `ITEM_DATA_LOAD_RESULT` wakes its own group. Each attempt allows eight seconds for the auction link to appear, even after an early success notification. The reader checks unresolved indices again before retrying. After two batches of 16 IDs exhaust their attempts without recovering a row, it probes the remaining buffer. Any recovery reopens the load queue. Otherwise affected IDs receive the reason `cacheStalled`. Unresolved IDs and all their variants are isolated for this observation.
5. **Integrity and frame budget.** The scanner checks the financial sample periodically and immediately before publication. A competing dispatch followed by another notification during reading can trigger one additional comparison of volumes, listing counts and unit weights by price and variant. Processing continues when the distributions agree. The worker targets three milliseconds per slice, checking the clock every 32 ordinary operations, with an 8,192-operation ceiling for coarse clocks. A large item’s median calculation can yield as well. Periodic panel refreshes run at most four times a second. Reading has no total-duration timeout while work progresses.
6. **Publication.** One assignment replaces the market after validation. A detected buffer or market change, closing the Auction House, or a financial read error discards the staged work. A failed local calculation or an unresolved item identity can be retried manually against an intact, eligible response without another replication request.

`GetTime()` measures elapsed session time, `debugprofilestop()` measures frame work and `GetServerTime()` supplies persistent timestamps. An observed dispatch starts a 120-second local wait that survives a UI reload. Outstanding calls from different Auction Houses make a global notification ambiguous until this window expires. Only a response with evidence of freshness starts the 900-second local guard, even if local processing later fails. Both local countdowns are measurable. A timeout with no event means no response was seen. An event with an unchanged sample leaves freshness unknown. Identical samples, including two empty markets, cannot distinguish all buffer generations or explain a silent server refusal.

## Observations and persistence

Each usable replication response replaces the market with the buyouts actually observed. The receipt time applies to every newly calculated variant, even if the new observation contains fewer units or listings. An absent variant or one with only bids contributes no price. A fresh empty market clears the previous prices for that market.

A row with a known ID and invalid financial data or an unresolved variant prevents updating that ID. If other items have usable buyouts, the reader publishes them and carries forward any earlier prices for the failed ID at their original time. If reading fails before it obtains any usable prices, the previous snapshot stays in place. An unknown row ID or a changed buffer also discards the staged snapshot.

WoW persists `MarketSenseDB` across the account and `MarketSenseLastHouse` per character on UI reload or normal logout. Schema 2 accepts valid schema 1 markets, discards ambiguous legacy dispatch timestamps and preserves unrecognized schemas. Existing prices, per-variant timestamps and market keys from 0.1.0 remain readable.

| Stored data | Meaning |
|---|---|
| `markets[marketKey]`, `pendingAt`, `pendingMarket`, `lastResponseAt` | Market snapshots, outstanding dispatch time and house, and last fresh response time. Diagnostics can also save a bounded report. |
| Market snapshot | Receipt time, duration, fresh item and listing counts, variant aggregates, confirmed commodities and per-ID read errors. |
| Variant aggregate | Minimum, median, maximum, priced units and listing count. An optional `at` preserves an earlier observation's time. |
| `allVariants[itemID]` in a market | Optional equipment index keyed by numeric base ID. Each row stores the unit `min` and `listings` across variants. An optional `at` records a retained observation. |
| `preferences` | Account-wide recommendation toggle, gain thresholds, maximum price age, `exactVariant` (default false) and independent booleans for disenchanting information and recommendations. Missing or invalid preferences receive the corresponding defaults. |

## Markets, prices and tooltips

The market key combines region from `GetCurrentRegionName()`, ruleset (Normal, PvP, RP, RP-PvP or Hardcore), and auctioneer faction. A present NPC with no faction group is treated as a neutral auctioneer. Tooltips label this market “Neutral” in English and “Neutre” in French. Away from the Auction House, a character uses its faction market unless its last visit in the same region and ruleset was to the neutral Auction House. The manual checklist includes visits to Alliance, Horde and neutral auctioneers to check this mapping. [Market checks](testing/manual-validation.md#tooltips-and-markets) · [Blizzard’s description of Forever](https://worldofwarcraft.blizzard.com/fr-fr/news/24302070/) · [AuctionDB house identification](https://github.com/mooreatv/AuctionDB/blob/master/AuctionDB/Scan.lua)

Auction and tooltip links share a decoder. The key preserves the item ID, effective level of weapons and armor, enchantment, gems, legacy suffix and sorted bonus IDs. Tooltips look up this key and the observation’s age without querying the Auction House. They respect protected frames and instance binding, use the client’s vendor data and can rebuild a visible tooltip when item data arrives. [Example Forever suffix](https://github.com/mooreatv/AuctionDB/issues/77) · [Native tooltip handling](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua)

Unit price is the lot buyout in copper divided by quantity. For each variant, the reader accumulates units at each distinct unit price, retaining extreme prices and fractional copper. A min-heap visits prices in ascending order until cumulative quantity reaches ranks `floor((N+1)/2)` and `floor(N/2)+1` for N units. Their arithmetic mean is the quantity-weighted median. For A lots and P distinct prices, the worst-case pricing cost is O(A + P log P). Displayed unit prices use `floor(copper + 0.5)`. The saved distribution retains fractional copper.

The reader builds the equipment index while publishing the exact variants of weapons and armor. Each accepted group from that scan contributes its minimum unit price and listing count once. Confirmed commodities use their ordinary item row. If an ID fails the existing checks, the reader can carry forward its previous aggregate with its original timestamp. Cleanly absent IDs have no entry in the new market. V0.3.0 snapshots remain readable under schema 2. Their first equipment index comes from the next usable scan in that market.

## Sell recommendations

`Pricing/Recommendation.lua` takes the hovered copy's auction eligibility, effective unit vendor price, quantity, observed prices, age, Auction House and account preferences. The module runs in plain Lua. Bag and equipment slots supply native auction eligibility, binding and stack count. Loot, quest and mail tooltips use the quantity of the matching slot. A known vendor refusal has zero proceeds. An unavailable vendor price leaves the decision open.

`C_AuctionHouse.IsSellItemValid(location, false)` reports whether the copy can be posted immediately. MarketSense reads durability from the hovered bag or player equipment slot. A posting refusal on worn gear also requires checking binding, account restrictions, slot locks, bag quest and loot flags, and native tooltip indicators for conjured or time-limited items. Charge lines must match the full-charge lines in the native tooltip for the item ID. Unreadable sale details on a confirmed worn copy leave the recommendation empty. The posting API returns only a boolean, so the addon can check only restrictions the client exposes. These checks use local item information. [Forever Auction House API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua) · [Container API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua)

The primary `GetBagItem` or player `GetInventoryItem` tooltip supplies an optional `repairCost` in copper for that slot. Blizzard passes it straight to its money display in repair mode. A Forever-compatible durability addon also reads the field away from merchants and accounts for merchant-specific reputation discounts. MarketSense uses the client quote unchanged. Away from a merchant it cannot predict the discount at the player's eventual repair vendor. Durability changes and opening or closing a merchant window refresh visible tooltips using their native getters. Generic links use a wear-independent comparison. [Blizzard tooltip rules](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataRules.lua) · [Bag tooltip fields](https://warcraft.wiki.gg/wiki/API_C_TooltipInfo.GetBagItem) · [Broker Durability Info v1.33 for Forever](https://www.curseforge.com/wow/addons/brokerdurabilityinfo/files/9014966)

For tradeable equipment, the tooltip looks up the exact row and the base-ID row directly. It supplies the engine with the selected minimum and that observation's age. A missing or expired selected price leaves the recommendation empty. Other items use their ordinary price in both modes. Material valuation continues to read each material's own row. The configured age limit is inclusive and applies to each price individually. Each calculation uses the hovered quantity, or one item if unknown. Direct sale uses the following calculation.

1. Multiply the observed unit price by quantity and round the estimated total price to the nearest copper, with half a copper rounded up.
2. Deduct the auction cut, rounded down to whole copper on the sale total. Recorded Forever sales show a 5% cut at Alliance and Horde Auction Houses and 15% at the neutral Auction House. The deposit is returned on sale. [Forever sale measurements](https://wowfah.com/guides/wow-forever-auction-house-cut-and-deposit)
3. Deduct the repair quote once from direct auction proceeds. An intact item or an item without durability needs no repair. For a worn copy with a missing, protected or invalid quote, the proceeds before repair give an upper bound. Disenchanting can still win if it qualifies and exceeds that bound. The vendor can still win if even that bound fails the thresholds and disenchanting does not qualify. Otherwise the choice stays open.
4. Subtract the vendor proceeds for the same quantity. The gain must be positive and reach both configured thresholds. Relative gain is 100 times the gain divided by the vendor proceeds. Zero disables the corresponding threshold. When vendor proceeds are zero, only the absolute threshold and positive gain apply.

Disenchanting uses the same thresholds and market. The pure resolver reads native class, quality and base item level against embedded bands and exclusions. For each material, the valuation multiplies its mean units per disenchantment by its recent minimum. A proportional cut on the expected proceeds approximates future material sales. Eligible alternatives compete on net value before display rounding, with the direct auction winning a tie. A vendor who buys the copy is the remaining option. Bound items can qualify for disenchanting. Material prices or spell eligibility can be missing while the ordinary vendor and auction comparison still works. [Data and calculation details](disenchanting-data.md)

The tooltip reads the current item's base level from the third result of `C_Item.GetDetailedItemLevelInfo`. The equipment price key continues to use the effective level. Native names and icons load independently of the price lookup. Pending item IDs are associated with the tooltip and its primary data, so a late event can refresh the visible item. Knowing spell 13262 allows the recommendation for bands with zero skill requirement. A positive requirement also needs a known Enchanting rank from skill line 333. [Forever item API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua) · [Forever spell book API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua)

The native Settings canvas uses Blizzard's gold, silver and copper input. Updating a preference or restoring defaults rebuilds visible item tooltips. [Forever money input](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_MoneyFrame/Shared/MoneyInputFrame.lua)

## Offline benchmark

The deterministic fixture supplies a replication response for 2,048 item IDs, including 256 equipment IDs with four variants each, and 37 lot prices. The table shows one warm and one cold run per size on Windows with Lua 5.1.5 and `os.clock()`. Cold runs delay data for 32 equipment IDs. Elapsed time and sampled heap usage depend on the host and garbage collection. The benchmark excludes network latency and game rendering.

| Listings | Warm (s) | Cold (s) | Deferred rows, cold | Load requests, cold |
|---:|---:|---:|---:|---:|
| 50,000 | 0.212 | 0.209 | 781 | 32 |
| 100,000 | 0.452 | 0.445 | 1,563 | 32 |
| 300,000 | 1.148 | 1.128 | 4,688 | 32 |
| 500,000 | 1.861 | 1.884 | 7,813 | 32 |

On the same 500,000-listing fixture, v0.3.0 took 1.956 s warm and 2.220 s cold. With the equipment index, the sampled Lua heap increase was 5.34 MiB warm and 5.85 MiB cold, compared with 5.29 and 5.81 MiB in v0.3.0. Both versions made 62,500 warm and 70,313 cold link reads. These single runs include timing variation.

Run `lua Tests/Benchmark.lua` with `MARKETSENSE_BENCH_COLD=1` for the cold-cache workload. The output includes phase times, throughput, sampled heap and native call counts.

On Windows with Wireshark’s `tshark` on the executable path, the regression suite can also run through its bundled Lua interpreter from the repository root.

```powershell
tshark -G folders -X lua_script:Tests/run.lua
```
