# MarketSense

MarketSense helps you decide whether to sell or disenchant an item in World of Warcraft Forever. Hover over it to compare the vendor price, buyout prices from your last Auction House scan and the materials you could get from disenchanting equipment.

## Find resources to farm

After a successful scan in **MarketSense**, select the **Opportunities** tab in the Auction House. The list shows stackable resources observed on ordinary outdoor creatures up to your level. Use the maximum level and zone filters to compare camps. The minimum buyout after commission must exceed the vendor price by at least 10%. An explicit zero vendor price needs only a positive net price.

One sighting of the resource in a creature's loot is enough to show a location. Estimates need at least 15 looted corpses, 3 with the resource, and complete quantities for that creature. Hover over a creature to see the counts or over a dash to learn why an estimate is unavailable. Select another creature to update that resource's figures.

Resources sort by estimated value per looted corpse, followed by those without estimates in descending net price order. You can also sort the whole list by net price or gain. Enter **Corpses looted per hour** to estimate units and proceeds for the selected resource at your pace. Samples can include group loot. The estimate assumes a sale at the observed minimum and excludes other loot, combat costs and deposits. A fresh scan updates the list. MarketSense includes the catalogue. [Data and calculations](docs/farming-data.md)

Data from Everloot (https://everloot.app), CC BY-SA 4.0.

## Scan the Auction House

Open the Auction House, select **MarketSense** and click **Scan Auction House**. You can switch tabs or search while the scan runs. Keep the Auction House open until MarketSense finishes saving prices. Opening the house or selecting the tab leaves the scanner idle. With the house open, `/marketsense` selects the tab.

The tab shows the current market, the date of its last successful scan and the number of listings that scan read. Older saved scans show their recorded buyout listing count. A spinner indicates a wait, calculation or save. The progress bar tracks listings as MarketSense reads them, loads missing item details or checks the results.

If another addon requested listings during this visit, a click can join its request or use results already received. After two minutes without a response, **Still waiting** means the scan is still active. MarketSense waits up to 15 minutes from the original request. If WoW signals an update early, MarketSense checks again locally.

The countdown for a new request lasts 15 minutes from dispatch and restarts when MarketSense confirms fresh results. It applies across characters and UI reloads. Blizzard can still delay or reject a request. If a scan fails or is interrupted, your previous prices keep their original dates. Check the tab for the reason and click **Scan Auction House** when available to try again.

## Reading prices

Item tooltips show the minimum, median and maximum buyout **per item**, how many units and listings the scan found, and how old the prices are. Each unit counts toward the median, so a listing of ten items has the same weight as ten listings of one item. MarketSense saves prices separately for the Alliance, Horde and neutral Auction Houses in each region and ruleset.

For equipment, these figures describe the exact version you are hovering over. When the scan also found other versions of the same item, **Minimum (all variants)** shows the lowest buyout across them and the total number of listings. For example, a staff with your suffix may start at 80 silver 45 copper while another version of that staff is listed at 50 silver 50 copper. If the scan found only other versions, the tooltip shows their combined minimum and listing count.

You can see vendor sell prices before your first scan. Saved Auction House prices are available after you leave the Auction House and when you log back in.

If MarketSense cannot read an item during a scan, it keeps any previously saved prices for that item with their original date.

## Sell recommendations

For the quantity shown in the tooltip, MarketSense compares what a vendor pays with what you could earn by auctioning the item or its materials after the Auction House cut. The difference is your total net gain. If the quantity is unknown, MarketSense uses one item.

- **Sell on the Auction House** appears in green when selling the item at the selected minimum buyout is the most profitable qualifying action. Selling directly takes priority in a tie.
- **Disenchant** appears in purple when your character can disenchant the item and the expected proceeds from selling its materials offer the highest qualifying gain. This can include soulbound equipment.
- **Sell to a vendor** appears in gold when the vendor buys the item and no eligible alternative meets your thresholds.

For a tradeable item, a recommendation needs recent buyout prices and a known vendor value. If that value is zero, only a positive gain and the minimum amount are required. The prices come from listings seen during the scan. A recommendation does not guarantee a sale.

Damaged equipment can still be worth auctioning, even at zero durability. For a tradeable item in your bags or on your character, **Repair cost** shows WoW's current quote when the amount is positive. Reputation discounts can change the price at the vendor you visit. MarketSense deducts the quote once from direct auction proceeds after the auction cut and before checking your gain thresholds. Selling to a vendor or disenchanting the item requires no repair. If WoW has no quote, a recommendation appears only when the repair bill cannot change the choice. Generic item links show the comparison without wear.

## Disenchanting

For supported equipment, the tooltip shows the materials you can receive from one item, their quantities and their chances. Beside each material is its lowest recent buyout per unit at the same Auction House, before the auction cut. A missing or old price leaves that material's price blank. Any character can see this information.

When every material has a recent price, **Average net Auction House value** shows what you could earn on average by disenchanting the hovered quantity and selling the materials after the auction cut. Prices and the total are displayed to the nearest copper. The calculation and recommendation use the full precision of the observed prices. Individual results can vary. Camping bonuses are excluded.

## Options

Open **Options → AddOns → MarketSense**. These settings apply to all characters on your account.

| Setting | Default |
|---|---|
| Show sell recommendations | On |
| Minimum net gain | 1 silver |
| Minimum net gain (%) | 20% |
| Maximum price age (hours) | 24 |
| Base sell recommendations on the item's exact variant | Off |
| Show disenchanting information | On |
| Include disenchanting in recommendations | On |

Set the minimum amount in gold, silver and copper. The minimum percentage is relative to the total vendor sell price and can exceed 100%. Both thresholds must be met. Set either to zero to disable it. The age limit applies to recommendations and to the estimated value of materials. Older Auction House prices and their age stay visible.

By default, recommendations use the lowest buyout across all variants of the equipment. Enable the exact variant setting to use only the price of your version. Tradeable equipment needs a recent price for the selected reference to receive a recommendation. Changing this setting only affects the comparison. The tooltip shows the same prices, and disenchanting materials keep their own unit prices.

You can hide the material list while keeping disenchant recommendations, or keep the list and turn those recommendations off. The main recommendation setting controls all three suggestions. Changes apply immediately. Click **Defaults** to restore the account settings.

## Compatibility

MarketSense targets **WoW Forever 1.60.1, interface 16001**. The addon supports English and French, uses English for other client languages, and runs without other addons or external services. [Release notes for v0.5.0](docs/releases/v0.5.0.md)

## Installation

1. Close WoW Forever. Copy the `MarketSense` folder from the release ZIP or the repository into `World of Warcraft/_forever_/Interface/AddOns/`.
2. Check that the file `AddOns/MarketSense/MarketSense.toc` is in place.
3. Start the game and enable **MarketSense** in the AddOns list. When updating, replace the addon folder and keep your saved prices and settings in `SavedVariables`.

Prices and preferences from v0.4.0 are available immediately. If you are updating directly from v0.3.0, scan each Auction House you use once to collect all-variant prices.

## Development and tests

Run the regression suite from the repository root with Lua and its standard library.

```sh
lua Tests/run.lua
python -B -m unittest discover -s Tests -p "test_*.py"
```

The suite tests pricing directly and loads the addon manifest against simulated WoW APIs. To benchmark the reader separately, run `lua Tests/Benchmark.lua`.

## Technical documentation

- [Architecture, pricing rules and benchmark results](docs/architecture.md)
- [Disenchanting data and developer update procedure](docs/disenchanting-data.md)
- [Farming catalogue and release refresh](docs/farming-data.md)
- [In-game validation checklist and diagnostic reports](docs/testing/manual-validation.md)
- [Deployment guide](docs/deployment.md)

## License

Copyright (c) 2026 KeludOdebu. Starting with **v0.3.0**, MarketSense is licensed under the **GNU General Public License, version 3 only** (`GPL-3.0-only`). Versions 0.1.0 and 0.2.0 were released under MIT. [GPLv3](LICENSE) · [v0.1.0 license](https://github.com/campignon/market-sense/blob/v0.1.0/LICENSE) · [v0.2.0 license](https://github.com/campignon/market-sense/blob/v0.2.0/LICENSE)

MarketSense bundles LibAHTab and LibStub for the Auction House tabs. The farming catalogue combines Everloot observations with creature and item metadata from ForeverDB by Fatedfr. The disenchanting tables include contributions from DisenchantBuddy and numeric game data. The addon documents their origins, applicable terms and outstanding redistribution questions. [Third-party notices](MarketSense/THIRD_PARTY_NOTICES.md)
