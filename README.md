# MarketSense

MarketSense is a standalone auction house addon for World of Warcraft Forever. Hover over an item in your bags to see its vendor sell price and the buyouts observed at your auction house. Saved auction prices stay available after you leave the auction house or log back in.

## Features

- Start a market scan from the auction house window.
- See the minimum, quantity-weighted median and maximum buyout per unit in native item tooltips, alongside the unit count, listing count and age of the observation.
- Look up equipment variants separately and keep observations for each auction market.
- See the vendor sell price per unit even before your first scan. MarketSense gets it directly from the client.

## Compatibility

Version 0.1.0 targets **WoW Forever 1.60.1, build 71139, interface 16001**. The manifest and API usage were checked against the Forever interface sources. Version 0.1.0 was manually validated in WoW Forever before publication. The addon includes English and French text, defaults to English, and runs without other addons or external services. [Release notes for v0.1.0](docs/releases/v0.1.0.md)

## Installation

1. Close WoW Forever and extract `MarketSense-0.1.0.zip` into `World of Warcraft/_forever_/Interface/AddOns/`. If installing from source, copy the repository’s `MarketSense` folder into that directory.
2. Check that the manifest is at `AddOns/MarketSense/MarketSense.toc`.
3. Start the game and enable **MarketSense** in the AddOns list. For updates, replace the addon folder and keep your SavedVariables.

## Usage

Open the auction house and click **Scan the auction house**. If another addon has already requested the listings for this market, MarketSense can wait for that response or use a recent one from the same visit. Keep the window open until processing finishes, then hover over an item to see its prices.

## Known limitations

Prices describe listed buyouts. Completed sales may differ. Forever can omit listings, particularly for stackable goods. **Partial coverage** flags observations that may be missing offers. **Earlier observation retained** means the displayed prices still have the date of an earlier scan.

Blizzard can limit full scans across addons. The countdown in the panel measures MarketSense’s local waiting period. The client does not expose the remaining server quota time.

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
