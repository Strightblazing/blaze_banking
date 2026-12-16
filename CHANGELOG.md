# Changelog

## 1.0.0 (2026-12-16)

First version, forked from Renewed-Banking.

- **Drop-in replacement:** provides `Renewed-Banking`, `qb-management` and `esx_society`, keeps Renewed's tables and exports.
- **New app:** Overview, Activity, Pay stubs, Transfers, Bills, Savings, Cards, Accounts & members.
- **Debit cards** as items with metadata, an ATM with PIN, lockout after wrong PINs, freeze, report lost, daily ATM limit.
- **Department cards:** issued by bosses, charge the society, weekly limit, allowed places, cancelled when the holder leaves.
  `ChargeDeptCard`, `PayWithCard` and `HasDeptCard` exports.
- **Pay stubs** for paychecks, payroll and bonuses, printable as an item.
- **Society screen** for bosses: per-rank access with daily withdraw limits, a Transactions tab (last 200, filters and search), payroll from hours on duty, pay one person, bonuses, history.
- **Savings** with weekly interest and a goal, **shared accounts** with member rights, **repeating transfers**, **bs_billing bills**.
- **City books** (read only) for the mayor and governor jobs.
- **Blaze Economy:** transfer fee, income tax on payroll and bonuses, card and ATM fees from its prices.
- **blaze_bossmenu:** bonuses with tax and stubs, and Payroll / Department cards / access in Funds.
