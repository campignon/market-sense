# Manual validation in WoW Forever

Use this checklist to verify client behavior that the offline tests simulate. Record the build, locale, auction house and other auction addons for each session.

## Setup and first use

- [ ] Run `/dump GetBuildInfo()`, enable Lua errors with `/console scriptErrors 1`, then `/reload`. Enable diagnostics with `/marketsense debug` before opening the auction house.
- [ ] Open the auction house without clicking **Scan the auction house**. Check that MarketSense sends no replication request. Check the panel placement at your usual UI scale.
- [ ] Before the first scan, hover over a sellable item, a stack and an item with no vendor value. Compare the unit price with the amount a merchant pays for one. Check the native lines, including when item data first loads, for duplicate prices.

## Requests and large markets

- [ ] Keep your usual addons enabled. With an addon that scans on opening the auction house, click the MarketSense button while its response is pending. On another visit, click after the response arrives. Check the request origin, receipt time and call count in the report. Each listing should be processed once for pricing. A cache notification alone may leave freshness indeterminate.
- [ ] Start a manual scan and try a second click while it is running. Check that only one MarketSense job starts. On a market of roughly 300,000 listings, open your bags during the scan, watch the rows read and the separate counts of pending item IDs and listings, and record the reading, loading and calculation times.
- [ ] Compare a stackable lot’s unit price and quantity with the native auction house. Check that a bid-only listing contributes no buyout price. For two pieces of equipment with the same item ID and different suffixes, compare their buyouts separately. On a variant with few offers, check all three prices and the listing count.

## Updated observations, interruption and persistence

- [ ] Scan a busy commodity twice. When the number of offers falls, verify the second scan's prices, counts and timestamp. Run a native search during a scan and check that MarketSense leaves the search results available.
- [ ] In separate attempts, close the auction house while waiting for a response and while reading listings. Verify that previously published observations remain available. After an unanswered request, check the button when the wait expires. After a fresh response, check the local countdown across `/reload` and a character change. Expiry alone should send no request.
- [ ] After a subsequent usable scan, check a variant that has disappeared. Its tooltip should report that no buyout was observed. Verify that prices saved for other markets are still available.

## Tooltips and markets

- [ ] Check English and French tooltips in bags, equipment, loot, quest rewards, chat links and auction results. Include a stack, an item with no vendor value, a bind-on-pickup item and a tradeable item that became soulbound. Check pinned and comparison tooltips and move rapidly between items to catch duplicate or stale lines.
- [ ] Visit Alliance, Horde and neutral auctioneers. Compare characters on different rulesets or factions and check which market the tooltip shows after reconnecting.

## Sell recommendations and options

- [ ] At a faction house and at Blackwater, compare a successful sale mail's cut with 5% and 15% of the lot price respectively, rounded down to copper. Check a tradeable item whose minimum clears both thresholds, one where only the median clears them, and one where neither qualifies.
- [ ] Compare a single item and a stack around the absolute gain threshold. Inspect a bound vendor-sellable copy before scanning and a copy the vendor refuses. Check the green auction line and gold vendor line in both languages.
- [ ] In Options → AddOns → MarketSense, edit gold, silver and copper, enter a percentage above 100, and try zero for each gain threshold. Shorten the maximum age until a tradeable item's recommendation disappears. Its prices and age should remain visible.
- [ ] Toggle recommendations, including on pinned tooltips. Reopen the panel, change characters and reload to verify account persistence. Use Defaults and check that recommendations are enabled with 1 silver, 20% and 24 hours.

## Collecting a diagnostic report

After the attempt, run `/marketsense report` to display the timestamped events, phase transitions and summary. The log holds up to 32 lines. After `/reload` or a normal logout, the most recent saved report is in the `diagnostic` field of `_forever_/WTF/Account/<account>/SavedVariables/MarketSense.lua`. Include that field, the build, market, other scan addons and the panel message when reporting a problem. Run `/marketsense debug` again to turn logging off. It defaults to off each time the addon loads.
