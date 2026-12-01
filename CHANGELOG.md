# Changelog

All notable changes to MarketSense will be documented in this file.

The format is based on Keep a Changelog, and this project adheres to Semantic Versioning.

## [Unreleased]

### Added

- Equipment tooltips show possible disenchanting materials, their quantities, chances and recent minimum Auction House prices per unit, even on characters without Enchanting. When every material has a price, **Average net Auction House value** shows the expected proceeds after the auction cut for the quantity shown.
- A purple **Disenchant** recommendation appears when the character can disenchant the item and the materials offer the best qualifying return. Two account settings control the material list and the recommendation independently.

### Changed

- Starting with v0.3.0, MarketSense is licensed under the GNU General Public License, version 3 only.
- Recommendations use the minimum buyout for both equipment and materials. The median and maximum remain visible. Selling the item directly takes priority when both options have the same net value.

## [0.2.0] - 2026-11-29

### Added

- Item tooltips recommend the Auction House or a vendor for the quantity shown. MarketSense checks the minimum buyout first, then the median if needed, and accounts for the Auction House cut.
- Account-wide sell recommendation settings under **Options → AddOns → MarketSense**. Recommendations default to on, with a minimum extra gain of 1 silver, a minimum gain of 20% over the vendor price and a maximum price age of 24 hours. Changes and resets take effect immediately.

### Changed

- Each usable scan updates buyout prices, quantities, listing counts and the time the listings were seen, even when fewer items are for sale. If an item cannot be read or identified, its last known prices keep their original date.
- Clearer English and French wording in tooltips, scan messages and options.

### Removed

- The extra check that compared listing quantities and the tooltip warning about missing listings.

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
