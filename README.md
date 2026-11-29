# MarketSense

MarketSense is a standalone auction house addon for World of Warcraft Forever. Hover over an item in your bags to see its vendor sell price and the buyouts observed at your auction house. Saved auction prices stay available after you leave the auction house or log back in.

## Features

- Start a market scan from the auction house window.
- See the minimum, quantity-weighted median and maximum buyout per unit in native item tooltips, alongside the unit count, listing count and age of the observation.
- Look up equipment variants separately and keep observations for each auction market.
- See the vendor sell price per unit even before your first scan. MarketSense gets it directly from the client.
- See a green **Sell at the auction house** or a gold **Sell to a vendor** recommendation for the hovered item or stack.

## Compatibility

Version 0.1.0 targets **WoW Forever 1.60.1, build 71139, interface 16001**. The manifest and API usage were checked against the Forever interface sources. Version 0.1.0 was manually validated in WoW Forever before publication. The addon includes English and French text, defaults to English, and runs without other addons or external services. [Release notes for v0.1.0](docs/releases/v0.1.0.md)

## Installation

1. Close WoW Forever and extract `MarketSense-0.1.0.zip` into `World of Warcraft/_forever_/Interface/AddOns/`. If installing from source, copy the repository’s `MarketSense` folder into that directory.
2. Check that the manifest is at `AddOns/MarketSense/MarketSense.toc`.
3. Start the game and enable **MarketSense** in the AddOns list. For updates, replace the addon folder and keep your SavedVariables.

## Usage

Open the auction house and click **Scan the auction house**. If another addon has already requested the listings for this market, MarketSense can wait for that response or use a recent one from the same visit. Keep the window open until processing finishes, then hover over an item to see its prices.

Under **Options → AddOns → MarketSense**, you can turn recommendations on or off, set the minimum net gain in gold, silver and copper, change the minimum percentage gain, and choose how old an observation can be. The account defaults are **on, 1 silver, 20% and 24 hours**. Changes apply immediately. The Defaults button restores these four values.

For a tradeable item, MarketSense tries the minimum observed price first, then the median. After the house cut, selling the stack must earn more than vendoring it and meet both gain thresholds. Zero disables the corresponding gain threshold. With a known vendor value of zero, only the absolute threshold and a positive gain apply. A bound or otherwise ineligible copy goes directly to the vendor if the vendor buys it. Old prices are still visible after the age limit expires.

## Known limitations

Prices describe the buyout listings observed in the last usable scan of that market. A recommendation does not guarantee a sale. If the client fails to read an item, any earlier prices it retains keep their original observation date. A variant absent from a usable scan has no new price.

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
