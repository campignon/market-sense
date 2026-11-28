# MarketSense architecture

## Client API contracts

MarketSense targets the `wowf` client 1.60.1.71139. Its manifest and the Forever manifest of Auctionator 351 use interface 16001. The table summarizes the contracts checked in the Forever interface sources. A replication call can return before server acceptance is known. Item cache timing and UI responsiveness depend on conditions in the running client. [Auction house API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua) · [Item API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua)

| API | What the addon can observe |
|---|---|
| `C_AuctionHouse.ReplicateItems()`, `REPLICATE_ITEM_LIST_UPDATE` | The call has no documented return value. The global event carries no request ID or caller. Item cache updates can produce further events. |
| `GetNumReplicateItems()`, `GetReplicateItemInfo(i)`, `GetReplicateItemLink(i)` | Indices run from 0 to N−1. Tuple fields 3, 10 and 17 give quantity, lot buyout and item ID. Field 18 is the optional `hasAllInfo` flag. The instance link can be missing. |
| `GetItemKeyInfo({itemID=id})` | The remaining key fields default to zero. A result with a matching ID and `isCommodity` set to true permits grouping by ID. The lookup can return no result. |
| `SendBrowseQuery`, `RequestMoreBrowseResults`, `HasFullBrowseResults`, `GetBrowseResults` | An all-categories query returns a paginated catalog with total quantity per item key. One such query supplies the cross-check during a manual scan, without a detailed search for each item. |
| `C_Item`, `TooltipDataProcessor` | Instant item class and effective item level help identify equipment. Returns 11 and 14 from `GetItemInfo` give unit vendor sell price and binding type. Tooltip callbacks use item data independently of replication. |

Auctionator 351 reads the replica in batches, divides the lot buyout by its quantity and requests missing item data. RecipeLedger can request replication when the auction house opens. AuctionDB reports repeated notifications and a quota shared across character changes. Its observations and those of Arbitrage informed MarketSense’s local 15-minute guard. The precise scope, consumption and expiry of the server quota are unavailable to the addon. [AuctionDB scanner](https://github.com/mooreatv/AuctionDB/blob/master/AuctionDB/Scan.lua) · [Arbitrage](https://github.com/derek-etherton/Arbitrage)

## Modules and scan lifecycle

Modules share the addon’s private namespace. The scan button calls `Scanner`, while `Events` routes native events and frame updates. `Client` interprets API results and identifies the market. `Reader` groups listings, `Catalog` checks quantities and `Storage` validates and publishes observations. The pure Lua modules in `Pricing` handle identity and statistics. `UI`, `Locales` and `Diagnostics` present results and report scan activity. [Module load order](../MarketSense/MarketSense.toc)

1. **Request.** Processing starts on a manual click. A passive hook records the market, time and current buffer when another addon calls `ReplicateItems`, including calls before MarketSense handles the open event. The click can join an outstanding request within 120 seconds. It issues at most one native replication call. An exception indicates a dispatch failure. A normal return leaves acceptance unknown. `AUCTION_HOUSE_DISABLED` reports a disabled auction house. Message-channel readiness applies only to the channel.
2. **Receipt.** During the same visit and market, a notification after an observed request must coincide with a changed row count or changed financial sample. Up to five triples of item ID, quantity and buyout are sampled before dispatch. Presentation fields and links can change as items load, so they are excluded. Events within a frame are coalesced. A click can reuse an eligible, still-matching response for up to 15 minutes within that visit. The observation keeps the notification timestamp.
3. **Reading.** One sequential pass counts rows and units. Bid-only lots contribute to volume checks. Positive buyouts enter the price distribution. Confirmed commodities need only the ID. Other lots need an indexed instance link. The reader caches class by ID and decoding and effective level by link, up to 8,192 links. A missing class or level is remembered until the next attempt for that ID, when an unknown commodity classification can also be checked again. Names, icons, quality, vendor price and `hasAllInfo` are optional for pricing.
4. **Deferred identities.** If an essential link, class or level is missing, a queue for that ID holds the index, quantity and lot price while the first pass continues. On resumption, the reader checks the native cache. It allows 16 outstanding item IDs and at most two load calls per ID. `ITEM_DATA_LOAD_RESULT` wakes its own group. Each attempt allows eight seconds for the auction link to appear, even after an early success notification. The reader checks unresolved indices again before retrying. After two batches of 16 IDs exhaust their attempts without recovering a row, it probes the remaining buffer. Any recovery reopens the load queue. Otherwise affected IDs receive the reason `cacheStalled`. Unresolved IDs and all their variants are isolated for this observation.
5. **Integrity and frame budget.** The scanner checks the financial sample periodically and immediately before publication. A competing dispatch followed by another notification during reading can trigger one additional comparison of volumes, listing counts and unit weights by price and variant. Processing continues when the distributions agree. The worker targets three milliseconds per slice, checking the clock every 32 ordinary operations, with an 8,192-operation ceiling for coarse clocks. A large item’s median calculation can yield as well. Periodic panel refreshes run at most four times a second. Reading has no total-duration timeout while work progresses.
6. **Publication.** One assignment replaces the market after validation. A detected buffer or market change, closing the auction house, or a financial read error discards the staged work. A failed or partial local calculation can be retried manually against an intact, eligible response without another replication request.

`GetTime()` measures elapsed session time, `debugprofilestop()` measures frame work and `GetServerTime()` supplies persistent timestamps. An observed dispatch starts a 120-second local wait that survives a UI reload. Outstanding calls from different auction houses make a global notification ambiguous until this window expires. Only a response with evidence of freshness starts the 900-second local guard, even if local processing later fails. Both local countdowns are measurable. A timeout with no event means no response was seen. An event with an unchanged sample leaves freshness unknown. Identical samples, including two empty markets, cannot distinguish all buffer generations or explain a silent server refusal.

## Coverage and persistence

AuctionDB has documented missing commodity lots on Forever, including cloth, ore, herbs and arrows. It supplements quantities with browse totals, adjusts some minima and can use the catalog minimum for an entirely missing commodity. The catalog provides neither the missing price distribution nor its median. It can also reflect trades that happened after replication. MarketSense uses agreement as a per-ID consistency check. [AuctionDB observations](https://github.com/mooreatv/AuctionDB/pull/82) · [AuctionDB calculation](https://github.com/mooreatv/AuctionDB/blob/master/AuctionDB/Scan.lua)

The catalog request runs alongside the reader, with one page in flight while the channel is ready. An interfering search, a failure, invalid rows or 30 seconds without page progress makes coverage uncertain. The comparison sums all variants for each ID and checks IDs found in either source.

| Evidence for an item ID | Publication decision |
|---|---|
| Known identities and matching volumes | Publish the observed lot distribution at the receipt time. |
| Volume mismatch or unavailable catalog | Retain previous prices for the ID at their original time. If none exist, publish only observed buyouts, units and listing counts with a partial-coverage label. |
| Known ID with an invalid row or unresolved identity | Withhold new prices for every variant of that ID and retain earlier observations if available. |
| ID absent from both sources | Remove older entries after a consistent check. Under partial coverage, preserve earlier observations of that ID. |
| Unknown row ID or compromised buffer integrity | Discard the staged snapshot and keep the previous market. |

WoW persists `MarketSenseDB` in account-wide SavedVariables and `MarketSenseLastHouse` per character on UI reload or normal logout. Schema 2 preserves valid schema 1 markets, discards ambiguous legacy dispatch timestamps and leaves unknown schema versions intact.

| Stored data | Meaning |
|---|---|
| `markets[marketKey]`, `pendingAt`, `pendingMarket`, `lastResponseAt` | Snapshots by market, outstanding dispatch time and house, and time of the last fresh response. Diagnostics can also save a bounded report. |
| Market snapshot | `scannedAt`, `duration`, fresh `itemCount` and `listings`, variant aggregates in `items`, reasons by ID in `issues`, confirmed commodities, catalog status and number of retained IDs. Panel totals count retained IDs separately. |
| Variant aggregate | Minimum, median, maximum, unit quantity and listing count. `at` preserves an earlier observation’s timestamp. `observed` flags partial coverage. Storage keeps one observation per variant and discards raw listings. |

## Markets, prices and tooltips

The market key combines region from `GetCurrentRegionName()`, ruleset (Normal, PvP, RP, RP-PvP or Hardcore), and auctioneer faction. A present NPC with no faction group is treated as a neutral auctioneer. Away from the auction house, a character uses its faction market unless its last visit in the same region and ruleset was to the neutral house. The manual checklist includes visits to Alliance, Horde and neutral auctioneers to check this mapping. [Market checks](testing/manual-validation.md#tooltips-and-markets) · [Blizzard’s description of Forever](https://worldofwarcraft.blizzard.com/fr-fr/news/24302070/) · [AuctionDB house identification](https://github.com/mooreatv/AuctionDB/blob/master/AuctionDB/Scan.lua)

Auction and tooltip links share a decoder. The key preserves the item ID, effective level of weapons and armor, enchantment, gems, legacy suffix and sorted bonus IDs. Tooltips look up this key and the observation’s age without querying the auction house. They respect protected frames and instance binding, use the client’s vendor data and can rebuild a visible tooltip when item data arrives. [Example Forever suffix](https://github.com/mooreatv/AuctionDB/issues/77) · [Native tooltip handling](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua)

Unit price is the lot buyout in copper divided by quantity. For each variant, the reader accumulates units at each distinct unit price, retaining extreme prices and fractional copper. A min-heap visits prices in ascending order until cumulative quantity reaches ranks `floor((N+1)/2)` and `floor(N/2)+1` for N units. Their arithmetic mean is the quantity-weighted median. For A lots and P distinct prices, the worst-case pricing cost is O(A + P log P). Only display values are rounded, using `floor(copper + 0.5)`.

## Offline benchmark

The recorded comparison used one run per size on the same Windows host with Wireshark’s Lua 5.4 and `os.clock()` for timing. The deterministic fixture provides an immediate response and catalog for 2,048 item IDs, including 256 equipment IDs with four variants each, and 37 lot prices. Heap values are the largest sampled increases above the prepared fixture between frames, including uncollected garbage. Host load and garbage collection affect these figures. Game rendering and server latency require in-client measurement.

| Listings | Previous → current reader (s) | Current listings/s | Sampled heap (MiB), previous → current | Frames, previous → current |
|---:|---:|---:|---:|---:|
| 50,000 | 0.726 → 0.202 | 247,525 | 6.95 → 3.60 | 328 → 68 |
| 100,000 | 1.034 → 0.366 | 273,224 | 7.94 → 4.50 | 585 → 123 |
| 300,000 | 3.001 → 1.004 | 298,805 | 13.91 → 4.56 | 1,654 → 333 |
| 500,000 | 5.262 → 1.592 | 314,070 | 13.94 → 4.50 | 2,721 → 528 |

At 300,000 warm-cache listings, link reads fell from 300,000 to 37,500, class lookups from 300,000 to 256, and level lookups from 37,500 to 1,024. The current reader made 2,048 item-key lookups and 300,040 financial reads including sample checks. Setting `MARKETSENSE_BENCH_COLD=1` before running the benchmark simulates 32 equipment IDs needing data. At the four sizes, 781, 1,563, 4,688 and 7,813 rows were deferred, with 32 load requests each time. The benchmark reports phase times, throughput, sampled heap and call counts. [Test and benchmark commands](../README.md#development-and-tests)

On Windows with Wireshark’s `tshark` on the executable path, the regression suite can also run through its bundled Lua interpreter from the repository root.

```powershell
tshark -G folders -X lua_script:Tests/run.lua
```
