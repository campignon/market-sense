# Manual validation in WoW Forever

Use this checklist to verify in game what the offline tests simulate. Record the game build, client language, Auction House and other auction addons for each session.

## Setup and first use

- [ ] Run `/dump GetBuildInfo()`, enable Lua errors with `/console scriptErrors 1`, then `/reload`. Enable diagnostics with `/marketsense debug` before opening the Auction House.
- [ ] Open the Auction House without clicking **Scan the Auction House**. Check the report to confirm that MarketSense did not request a scan. Check the panel placement at your usual UI scale.
- [ ] Before the first scan, hover over one item a vendor buys, several of the same item and an item with no vendor value. Compare the price per item with what a vendor pays for one. Check for duplicate vendor prices, including when the item details first appear.

## Requests and large markets

- [ ] Keep your usual addons enabled. With an addon that scans when you open the Auction House, click the MarketSense button before the results arrive. On another visit, click after they arrive. Check who requested the scan, when the results arrived and how many requests were sent in the report. Each listing should count once. An item update alone may be insufficient to confirm that the prices are up to date.
- [ ] Start a scan and click the button again while it is running. Check that only one scan starts. At an Auction House with roughly 300,000 listings, open your bags during the scan. Watch the listing count and the separate counts of items and listings awaiting details. Record the time spent reading listings, loading item details and calculating prices.
- [ ] Choose a listing with several items. Compare its quantity and price per item with the Auction House listing. Check that a bid-only listing contributes no buyout price. Compare two pieces of equipment with the same item ID but different suffixes. Each should have its own prices. For a version with few offers, check all three prices and the listing count.

## Updated observations, interruption and persistence

- [ ] Scan a busy commodity twice. When the number of offers falls, verify the second scan's prices, counts and date. Search the Auction House during a scan and check that you can still use the search results.
- [ ] Close the Auction House while waiting for scan results. On another attempt, close it while MarketSense is reading listings. Check that saved prices and their dates are still available. After an unanswered request, check the button when the countdown ends. After results arrive, check the countdown across `/reload` and a character change. Let it expire and verify that a new scan starts only when requested.
- [ ] After a successful scan, check an item variant whose listings have disappeared. Its tooltip should report that the scan found no buyout listings. Verify that prices saved for other Auction Houses are still available.

## Tooltips and markets

- [ ] Check English and French tooltips in bags, equipment, loot, quest rewards, chat links and Auction House results. Include several of the same item, an item with no vendor value, a bind-on-pickup item and a tradeable item that became soulbound. Check pinned and comparison tooltips. Move quickly between items to catch duplicate lines or prices left over from the previous item.
- [ ] Visit Alliance, Horde and neutral auctioneers. At a neutral auctioneer, check for **Neutral** in English and **Neutre** in French. Compare characters on different rulesets or factions and check which Auction House the tooltip shows after reconnecting.

## Sell recommendations and options

- [ ] Check the Auction House cut in the mail from a successful sale. Compare it with 5% of the total price at a faction Auction House and 15% at a neutral Auction House, rounded down to whole copper. Check three tradeable items. For the first, the minimum buyout should meet both gain thresholds. For the second, only the median should qualify. For the third, neither price should qualify.
- [ ] Compare one item with several of the same item. Choose quantities that put the total net gain just below and just above the minimum amount. Before scanning, check a bound item a vendor buys and one the vendor refuses. Check the green Auction House and gold vendor recommendations in both languages.
- [ ] In **Options → AddOns → MarketSense**, edit gold, silver and copper, enter a percentage above 100 and try zero for each gain threshold. Lower **Maximum price age (hours)** until a tradeable item's recommendation disappears. Its prices and their age should stay visible.
- [ ] Turn recommendations off and on, including on pinned tooltips. Reopen the options, change characters and reload to check that your choices are saved across the account. Click **Defaults** and check that recommendations are enabled with 1 silver, 20% and 24 hours.

## Collecting a diagnostic report

After the attempt, run `/marketsense report` to display the timestamped events, phase transitions and summary. The log holds up to 32 lines. After `/reload` or a normal logout, the most recent saved report is in the `diagnostic` field of `_forever_/WTF/Account/<account>/SavedVariables/MarketSense.lua`. Include that field, the build, market, other scan addons and the panel message when reporting a problem. Run `/marketsense debug` again to turn logging off. It defaults to off each time the addon loads.
