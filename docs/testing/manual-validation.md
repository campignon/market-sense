# Manual validation in WoW Forever

Use this checklist to verify in game what the offline tests simulate. Record the game build, client language, Auction House and other auction addons for each session.

In-game testing for v0.4.0 confirmed both equipment minimums and switching the price used for recommendations. The repair scenarios below include checking quotes away from a merchant and comparing prices at different vendors.

## Setup and first use

- [ ] Run `/dump GetBuildInfo()`, enable Lua errors with `/console scriptErrors 1`, then `/reload`. Enable diagnostics with `/marketsense debug` before opening the Auction House.
- [ ] Open the Auction House after login, after `/reload` and on several consecutive visits. Verify the usual opening tab, the original window dimensions and exactly one **MarketSense** tab. Select it, leave it and use `/marketsense` to return. Check the report for the absence of a manual dispatch until you click **Scan Auction House**.
- [ ] In both English and French check the first-scan invitation, market, last successful date and count, including large numbers at your usual UI scale. On an old database the count identifies buyout listings. After a successful new scan it counts every listing read, including bids without buyout.
- [ ] Before the first scan, hover over one item a vendor buys, several of the same item and an item with no vendor value. Compare the price per item with what a vendor pays for one. Check for duplicate vendor prices, including when the item details first appear.

## Requests and large markets

- [ ] Keep your usual addons enabled. With an addon that scans when you open the Auction House, click the MarketSense button before the results arrive. On another visit, click after they arrive. Check who requested the scan, when the results arrived and how many requests were sent in the report. Each listing should count once. An item update alone may be insufficient to confirm that the prices are up to date.
- [ ] Start a scan and click the button again while it is running. Check that only one scan starts. At an Auction House with roughly 300,000 listings, open your bags during the scan. Watch the listing count and the separate counts of items and listings awaiting details. Record the time spent reading listings, loading item details and calculating prices.
- [ ] While waiting for the server, check that the spinner is visible. If the wait reaches two minutes without a notification, verify that the status changes to **Still waiting** and the scan remains active. During reading, compare the progress bar with the displayed listing count. During item loading, check that the bar advances as deferred listings are processed. Calculation and saving show a spinner. After success, check the updated date, listing count and an item price.
- [ ] Choose a listing with several items. Compare its quantity and price per item with the Auction House listing. Check that a bid-only listing contributes no buyout price. Compare two pieces of equipment with the same item ID but different suffixes. Each should have its own prices. For a version with few offers, check all three prices and the listing count.

## Updated observations, interruption and persistence

- [ ] Scan a busy commodity twice. When the number of offers falls, verify the second scan's prices, counts and date. Search the Auction House during a scan and check that you can still use the search results.
- [ ] Close the Auction House while waiting for scan results. On another attempt, close it while MarketSense is reading listings. Check that saved prices and their dates are still available. After an unanswered request, check the button when the countdown ends. After results arrive, check the countdown across `/reload` and a character change. Let it expire and verify that a new scan starts only when requested.
- [ ] Repeat closure during item loading, calculation and saving where observable. Record the interrupted phase in the report. Reopen, select MarketSense, verify the previous date and prices, then make one manual retry when eligible. When local reuse is offered, the report should show the original receipt time and zero additional replication calls.
- [ ] After a successful scan, check an item variant whose listings have disappeared. If other variants are available, verify their combined minimum and listing count. If the entire item is absent, check for the usual no-buyout message. Verify that prices saved for other Auction Houses are still available.

## Auction House tab compatibility

- [ ] With another addon that adds an Auction House tab, switch between its tab, MarketSense and the native Buy, Sell and Auctions tabs. During a scan, search for an item, open and dismiss its buy dialog, then select a bag item for sale. Verify that each tab shows its own controls and prices, that focus returns after a dialog closes and that the scan continues when you leave MarketSense.
- [ ] Enable `/console taintLog 2` and reload. Use each tab, close the house, enter combat and use a bag item or bag action permitted in combat. Check for Lua errors, blocked-action messages and relevant entries in `Logs/taint.log`. Repeat with MarketSense alone and restore the original taintLog setting. Record any other tab addon because independent tab managers may position buttons differently.

## Tooltips and markets

- [ ] Check English and French tooltips in bags, equipment, loot, quest rewards, chat links and Auction House results. Include several of the same item, an item with no vendor value, a bind-on-pickup item and a tradeable item that became soulbound. Check pinned and comparison tooltips. Move quickly between items to catch duplicate lines or prices left over from the previous item.
- [ ] Visit Alliance, Horde and neutral auctioneers. At a neutral auctioneer, check for **Neutral** in English and **Neutre** in French. Compare characters on different rulesets or factions and check which Auction House the tooltip shows after reconnecting.
- [ ] In both languages, compare a lone variant, several variants and an unlisted suffix. Check that the two minimums appear together, the exact median and maximum follow, and counts retain the unit quantity when it differs from listings. Check the age beside each count when observation dates differ.

## Sell recommendations and options

- [ ] Scan a market with several versions of the same staff. Compare the exact minimum, median, maximum and counts with the listings for your suffix. Compare **Minimum (all variants)** and its listing count with all buyouts in the native selling window, at the same time and Auction House. Check a lone variant for duplicate lines and a different suffix with no listings for invented exact prices.
- [ ] With an enchanter, choose equipment whose materials are worth more than the cheapest version but less than the exact version. Toggle the exact variant setting with the tooltip open. Check the switch between purple and green, the material prices, and both sets of equipment statistics. With no recent price for the selected reference, a tradeable copy should have no recommendation.
- [ ] Put an unbound, worn item in a known bag slot. Hover it away from a merchant, at a repair vendor before entering repair mode, and in repair mode. In each context compare **Repair cost** with the native value (for backpack slot 1, `/dump (C_TooltipInfo.GetBagItem(0, 1) or {}).repairCost`, in copper). Check a broken copy if available. Compare the same unrepaired item at vendors offering different reputation discounts, then check one individual repair against the money actually spent.
- [ ] Try both equipment price settings before and after repair. With a 4,516 copper vendor price, a faction buyout of 4,997, materials worth 3,344 and both gain thresholds at zero, a repair quote below 232 copper should favor the Auction House. At 232 or more it should favor the vendor. Check that the open tooltip drops the repair line and updates the choice after repair. Repeat with materials valuable enough to win after the repair deduction.
- [ ] Compare the worn bag copy with a generic chat link and with a soulbound copy. Check that only the tradeable, worn copy shows a positive repair quote, even with recommendations disabled. Verify **Repair cost**, **Minimum net gain** and their French labels. The vendor price, buyouts and material values should be independent of the repair deduction.
- [ ] Start with v0.3.0 saved prices. Check the default is off, enable it to use recent exact prices, then scan and try both settings. Verify the choice across a character switch and verify that **Defaults** switches it off. Check the English and French labels at your usual UI scale.

- [ ] Check the Auction House cut in sale mail against 5% at a faction Auction House or 15% at a neutral Auction House, rounded down to whole copper. Check a tradeable item whose minimum meets both thresholds and another where only the median would qualify. Only the first qualifies for direct auction.
- [ ] Compare one item with several of the same item. Choose quantities that put the total net gain just below and just above the minimum amount. Before scanning, check a bound item a vendor buys and one the vendor refuses. Check the green Auction House and gold vendor recommendations in both languages.
- [ ] In **Options → AddOns → MarketSense**, edit gold, silver and copper, enter a percentage above 100 and try zero for each gain threshold. Lower **Maximum price age (hours)** until a tradeable item's recommendation disappears. Its prices and their age should stay visible.
- [ ] Turn recommendations off and on, including on pinned tooltips. Reopen the options, change characters and reload to check that your choices are saved across the account. Click **Defaults** and check that recommendations are enabled with 1 silver, 20% and 24 hours.

## Disenchanting in Forever

- [ ] Compare a non-enchanter and a newly trained enchanter. Check the same bound item on both. Materials should be visible on either character. Check whether the novice can actually disenchant an inexpensive item in a high-level band before relying on the purple recommendation.
- [ ] Try items 6266 and 9770, a shield, a held-in-offhand armor item, an uncommon weapon of item level 21–30, and a high-level rare. Check the displayed materials and the effective and base levels of a variant. Verify that wands 11287 and 11290, forbidden item 4614 and custom-loot item 276538 have no disenchanting section.
- [ ] Compare each material's displayed unit price with the minimum in its own tooltip for the same market. Check the average net value after the 5% faction or 15% neutral cut. Hover multiple items and verify that only the total scales with the quantity. Check a direct sale, a more valuable disenchantment, a tie and a vendor sale. For a tradeable item with no recent equipment price, check that the recommendation disappears even if materials have prices.
- [ ] With one missing or old material price, check that its price cell is blank, the other recent prices remain visible and the total disappears. On a cold cache, move quickly between items and use a comparison tooltip. Check long material names, icons, chances and unit-price alignment in French and English at your usual UI scale. Toggle the material section and recommendations separately and check the spacing around the remaining sections.
- [ ] Toggle each disenchanting setting alone and the global recommendation setting with a tooltip open. Check defaults, an upgrade with V0.2.0 preferences, a character switch and `/reload`. No additional scan should be needed.

## Collecting a diagnostic report

With diagnostics enabled, run `/marketsense report` after the scan. The report shows who initiated the request, when the first notification arrived, when the buffer was confirmed, how many rows were read and where the scan finished. It also lists local rechecks and the time spent in each phase. A global Auction House error can come from a concurrent search. A notification that arrives after the wait ends is logged separately if no scan is active. The log holds up to 32 lines. After `/reload` or a normal logout, the latest saved report is in the `diagnostic` field of `_forever_/WTF/Account/<account>/SavedVariables/MarketSense.lua`. Include that field, the build, market, other scan addons and the tab message when reporting a problem. Run `/marketsense debug` again to turn logging off. It defaults to off each time the addon loads.
