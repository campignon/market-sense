# Changelog

All notable changes to MarketSense will be documented in this file.

The format is based on Keep a Changelog, and this project adheres to Semantic Versioning.

## [Unreleased]

### Added

- English and French tooltip recommendations for selling the hovered stack at the auction house or to a vendor. The calculation tries the minimum and then the weighted median, applying the house commission and both player thresholds.
- A native MarketSense options page with account-wide settings for recommendations, minimum net and relative gains, maximum observation age and a reset to defaults.

### Changed

- Each usable scan publishes the buyouts, counts and observation time of the listings it read. A read or identification failure preserves the affected prices at their original time.

### Removed

- Auction catalog requests, volume cross-checks and partial-coverage labels.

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
