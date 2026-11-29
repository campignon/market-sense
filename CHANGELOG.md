# Changelog

All notable changes to MarketSense will be documented in this file.

The format is based on Keep a Changelog, and this project adheres to Semantic Versioning.

## [Unreleased]

### Added

- Item tooltips can recommend selling on the Auction House or to a vendor, in English and French. For the quantity shown, MarketSense checks the minimum buyout first and then the median. The extra gain after the Auction House cut must meet both of your thresholds.
- A MarketSense page in the game's options. Turn recommendations on or off, set the minimum gain as an amount and a percentage, or choose how old Auction House prices can be for recommendations. Settings apply to all your characters and can be reset to their defaults.

### Changed

- Each successful scan updates buyout prices, item quantities, listing counts and the time the listings were seen. If an item could not be read or identified, its last known prices keep their original date.

### Removed

- The extra wait to compare listing quantities and the tooltip warning about missing listings.

## [0.1.0] - 2026-11-28

### Added

- Manual Auction House market scanning.
- Minimum, maximum and quantity-weighted median buyout prices.
- Vendor sell prices in item tooltips.
- Auction House price information in native item tooltips.
- Persistent market data across game sessions.
- Support for distinct equipment variants.
- Scan progress and cooldown indicators.
- Compatibility mechanisms for concurrent Auction House replication requests.
- Optimized processing of large Auction House datasets.
- Partial market coverage detection and preservation of previously valid statistics.
- English and French localization.
- Scan diagnostics and reporting.

### Known limitations

- Auction House prices are based on previously collected market data.
- Full market replication is subject to Blizzard's restrictions.
- Some items may have partial market coverage due to incomplete replication or unavailable item data.
- Observed prices do not represent confirmed transaction prices.
