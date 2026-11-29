# MarketSense

MarketSense helps you decide where to sell an item in World of Warcraft Forever. Hover over it to see the vendor sell price, buyout prices from your last Auction House scan and, when there is enough information, a sell recommendation.

## Scan the Auction House

Open the Auction House, click **Scan the Auction House** and keep the window open until the scan finishes. If another addon has already requested a scan during this visit, MarketSense can wait for those results or use them if they have already arrived. When a countdown appears, it tells you when you can try a new scan. Blizzard may still limit requests from addons.

Item tooltips show the minimum, median and maximum buyout **per item**, how many units and listings the scan found, and how old the prices are. Each unit counts toward the median, so a listing of ten items has the same weight as ten listings of one item. Different versions of a piece of equipment can have different prices. MarketSense saves prices separately for the Alliance, Horde and neutral Auction Houses in each region and ruleset.

You can see vendor sell prices before your first scan. Saved Auction House prices are available after you leave the Auction House and when you log back in.

If MarketSense cannot read an item during a scan, it keeps any previously saved prices for that item with their original date. If the scan finds no buyout listing for a particular version of an item, there is no new price to show.

## Sell recommendations

For the quantity shown in the tooltip, MarketSense compares what a vendor would pay with what you could earn on the Auction House after its cut. The difference is your total net gain. If the quantity is unknown, MarketSense uses one item.

- **Sell on the Auction House** appears in green if the minimum buyout gives a positive gain that meets both your minimum amount and your minimum percentage. If the minimum price falls short, MarketSense tries the median.
- **Sell to a vendor** appears in gold if neither price qualifies and the vendor buys the item. An item you cannot auction, such as a soulbound item, can receive this recommendation even before your first scan.

For a tradeable item, a recommendation needs recent buyout prices and a known vendor value. If that value is zero, only a positive gain and the minimum amount are required. The prices come from listings seen during the scan. A recommendation does not guarantee a sale.

## Options

Open **Options → AddOns → MarketSense**. These settings apply to all characters on your account.

| Setting | Default |
|---|---|
| Show sell recommendations | On |
| Minimum gain | 1 silver |
| Minimum gain (%) | 20% |
| Maximum price age (hours) | 24 |

Set the minimum amount in gold, silver and copper. The minimum percentage is relative to the total vendor sell price and can exceed 100%. Both thresholds must be met. Set either to zero to disable it. The age limit applies only to recommendations that use Auction House prices. Older prices and their age stay visible.

Changes apply immediately. Click **Defaults** to restore all four settings.

## Compatibility

MarketSense targets **WoW Forever 1.60.1, build 71139, interface 16001**. Version 0.2.0 has been tested in game. The addon supports English and French, uses English for other client languages, and runs without other addons or external services. [Release notes for v0.2.0](docs/releases/v0.2.0.md)

## Installation

1. Close WoW Forever. Copy the `MarketSense` folder from the release ZIP or the repository into `World of Warcraft/_forever_/Interface/AddOns/`.
2. Check that the file `AddOns/MarketSense/MarketSense.toc` is in place.
3. Start the game and enable **MarketSense** in the AddOns list. When updating, replace the addon folder and keep your saved prices and settings in `SavedVariables`.

## Development and tests

Run the regression suite from the repository root with Lua and its standard library.

```sh
lua Tests/run.lua
```

The suite tests pricing directly and loads the addon manifest against simulated WoW APIs. To benchmark the reader separately, run `lua Tests/Benchmark.lua`.

## Technical documentation

- [Architecture, pricing rules and benchmark results](docs/architecture.md)
- [In-game validation checklist and diagnostic reports](docs/testing/manual-validation.md)
- [Deployment guide](docs/deployment.md)

## License

Copyright (c) 2026 KeludOdebu. MarketSense is distributed under the [MIT License](LICENSE).
