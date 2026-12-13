# Changelog

All notable changes to MarketSense will be documented in this file.

The format is based on Keep a Changelog, and this project adheres to Semantic Versioning.

## [Unreleased]

### Added

- **Opportunities** compares farmable resources using local buyouts and Everloot observations. Filter by level or zone and compare camps from the first observed drop. Enter corpses looted per hour for estimates when a camp has at least 15 observations, three drops and complete quantities.

## [0.5.0] - 2026-12-13

### Added

- The **MarketSense** tab replaces the separate scan window. It shows the current market, the last successful scan and listing count, scan progress and the countdown for a new request. Use `/marketsense` to select the tab while the Auction House is open.
- Diagnostic reports now distinguish the request, first notification, confirmation of updated listings, reading, item loading, calculation and saving.

### Changed

- After two minutes without a response, the scanner now shows **Still waiting** and keeps listening for up to 15 minutes from the original request. If WoW signals an update before the listings are readable, MarketSense checks again locally without sending another request.

### Fixed

- An unreadable sample row no longer hides a price change detected in another sampled listing.
- The account-wide wait after sending a request survives interruptions, character changes and UI reloads. A partial update preserves the date and count of the last successful scan for that market.

## [0.4.0] - 2026-12-04

### Added

- Equipment tooltips show **Minimum (all variants)** and the total number of buyout listings when the scan found other versions of the item. These figures are also available when your exact version had no listings.
- **Repair cost** shows WoW's current quote for a damaged, tradeable item when a positive amount is available. The price can vary between repair vendors.

### Changed

- Equipment tooltips show both minimum prices together, followed by the exact variant’s median and maximum. Listing counts and scan ages are grouped below the prices. Spacing separates auction prices, disenchanting materials, their net value and the final recommendation.
- Recommendations now use the lowest buyout across all versions of a piece of equipment by default. Enable **Base sell recommendations on the item's exact variant** to use your version's minimum. After upgrading from v0.3.0, scan each Auction House once to collect its all-variant prices. Existing prices and preferences carry over.
- **Minimum net gain** and **Minimum net gain (%)** describe the two existing thresholds. For direct auctions, the comparison deducts the Auction House cut and any repair cost before applying them. Vendor proceeds and disenchanting material values are unaffected.

### Fixed

- Tradeable weapons and armor remain eligible for an auction recommendation while damaged or broken. If the repair quote is missing, a recommendation appears only when the cost cannot change the choice. The recommendation updates after repair.

## [0.3.0] - 2026-12-01

### Added

- Tooltips for supported equipment show possible disenchanting materials, quantities, estimated chances and the lowest recent Auction House buyout per unit. When every material has a recent price, the tooltip shows the average value after the auction cut for the quantity of equipment shown.
- A purple **Disenchant** recommendation appears when the character can disenchant the item and selling the materials offers the highest return that meets the player's gain settings.
- Two account-wide settings independently control disenchanting information and its use in recommendations. Both default to on.

### Changed

- Starting with v0.3.0, MarketSense is licensed under the GNU General Public License, version 3 only.
- Recommendations use only minimum buyouts for items and materials. The median and maximum remain visible for reference. A direct Auction House sale takes priority when it ties with disenchanting.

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
