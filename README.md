# MarketSense

MarketSense helps you decide whether to sell or disenchant an item in World of Warcraft Forever. Hover over it to compare the vendor price, buyout prices from your last Auction House scan and the materials you could get from disenchanting equipment.

## Scan the Auction House

Open the Auction House, click **Scan the Auction House** and keep the window open until the scan finishes. If another addon has already requested a scan during this visit, MarketSense can wait for those results or use them if they have already arrived. When a countdown appears, it tells you when you can try a new scan. Blizzard may still limit requests from addons.

Item tooltips show the minimum, median and maximum buyout **per item**, how many units and listings the scan found, and how old the prices are. Each unit counts toward the median, so a listing of ten items has the same weight as ten listings of one item. Different versions of a piece of equipment can have different prices. MarketSense saves prices separately for the Alliance, Horde and neutral Auction Houses in each region and ruleset.

You can see vendor sell prices before your first scan. Saved Auction House prices are available after you leave the Auction House and when you log back in.

If MarketSense cannot read an item during a scan, it keeps any previously saved prices for that item with their original date. If the scan finds no buyout listing for a particular version of an item, there is no new price to show.

## Sell recommendations

For the quantity shown in the tooltip, MarketSense compares what a vendor pays with what you could earn by auctioning the item or its materials after the Auction House cut. The difference is your total net gain. If the quantity is unknown, MarketSense uses one item.

- **Sell on the Auction House** appears in green when selling the item at its minimum buyout is the most profitable qualifying action. Selling directly takes priority in a tie.
- **Disenchant** appears in purple when your character can disenchant the item and the expected proceeds from selling its materials offer the highest qualifying gain. This can include soulbound equipment.
- **Sell to a vendor** appears in gold when the vendor buys the item and no eligible alternative meets your thresholds.

For a tradeable item, a recommendation needs recent buyout prices and a known vendor value. If that value is zero, only a positive gain and the minimum amount are required. The prices come from listings seen during the scan. A recommendation does not guarantee a sale.

## Disenchanting

For supported equipment, the tooltip shows the materials you can receive from one item, their quantities and their chances. Beside each material is its lowest recent buyout per unit at the same Auction House, before the auction cut. A missing or old price leaves that material's price blank. Any character can see this information.

When every material has a recent price, **Average net Auction House value** shows what you could earn on average by disenchanting the hovered quantity and selling the materials after the auction cut. Prices and the total are displayed to the nearest copper. The calculation and recommendation use the full precision of the observed prices. Individual results can vary. Camping bonuses are excluded.

## Options

Open **Options → AddOns → MarketSense**. These settings apply to all characters on your account.

| Setting | Default |
|---|---|
| Show sell recommendations | On |
| Minimum gain | 1 silver |
| Minimum gain (%) | 20% |
| Maximum price age (hours) | 24 |
| Show disenchanting information | On |
| Include disenchanting in recommendations | On |

Set the minimum amount in gold, silver and copper. The minimum percentage is relative to the total vendor sell price and can exceed 100%. Both thresholds must be met. Set either to zero to disable it. The age limit applies to recommendations and to the estimated value of materials. Older Auction House prices and their age stay visible.

You can hide the material list while keeping disenchant recommendations, or keep the list and turn those recommendations off. The main recommendation setting controls all three suggestions. Changes apply immediately. Click **Defaults** to restore the account settings.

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
python -B -m unittest discover -s Tests -p test_update_disenchant.py
```

The suite tests pricing directly and loads the addon manifest against simulated WoW APIs. To benchmark the reader separately, run `lua Tests/Benchmark.lua`.

## Technical documentation

- [Architecture, pricing rules and benchmark results](docs/architecture.md)
- [Disenchanting data and developer update procedure](docs/disenchanting-data.md)
- [In-game validation checklist and diagnostic reports](docs/testing/manual-validation.md)
- [Deployment guide](docs/deployment.md)

## License

Copyright (c) 2026 KeludOdebu. Starting with **v0.3.0**, MarketSense is licensed under the **GNU General Public License, version 3 only** (`GPL-3.0-only`). Versions 0.1.0 and 0.2.0 were released under MIT. [GPLv3](LICENSE) · [v0.1.0 license](https://github.com/campignon/market-sense/blob/v0.1.0/LICENSE) · [v0.2.0 license](https://github.com/campignon/market-sense/blob/v0.2.0/LICENSE)

The disenchanting tables include contributions from DisenchantBuddy and numeric game data. Their origins, applicable terms and outstanding redistribution questions are documented in the addon. [Third-party notices](MarketSense/THIRD_PARTY_NOTICES.md)
