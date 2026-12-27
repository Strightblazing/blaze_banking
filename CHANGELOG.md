# Changelog

## 1.5.1 (not released yet)

### Notifications for everything
- **Bank open:** messages show in the bank itself, with a new look. **Bank closed:** they're ox_lib notifications. Never both.
- **New ones:** money received, card payments (with what's left on a department card), taxes and fees, savings interest, what others do in a
  shared account, cards frozen, changed or cancelled, frozen accounts, and money moved by other scripts.
- **Move and resize:** drag the bank's notifications anywhere and scroll to change their size, with `/banknotify` or **Move notifications** in the bank.
  Every player keeps their own place. The command shows your bank behind them, only to look at.
- **On or off:** each kind has a switch in `/bankadmin` > Settings > Notifications, with a smallest amount and where ox_lib shows them (`Config.notify`).

- **Insert cash at the ATM:** a slot of its own for deposits. Pick or type an amount and your cash lies under the slot as one stack,
  thicker for more money, with a paper band from $1,000 and more bundles from $10,000. Click it or press Insert cash and the machine takes it in and counts it.

- **Too much cash for an ATM:** more than $10,000 at a time is refused: the screen flashes red with a warning to go to a bank. On the third try the police get a call
  (cd_dispatch, sd-alerts, ps-dispatch, or a message to officers on duty). `Config.atm.bigDeposit`, or `/bankadmin` > Settings.

### Changed
- **Simpler `/bill` menu:** plainer words, empty rows are gone, and a business is one row with its prices and bills inside. Billing someone
  is one form: who, what it's for (a dropdown with your price list, with search) and a note. **Other** in the dropdown lets you type your own item and price.
- **Department and personal bills are separate:** **Bill for (your job)** uses its price list and pays the department, **Bill from myself** pays you.
- **Bill for your job off duty too.** Before, off duty people could only bill as themselves and didn't see the price list. `requireDuty` (also in
  `/bankadmin`) brings the old rule back.

### Fixed
- The server now refuses bank actions when no bank or ATM is open, and at an ATM until the card and PIN are in.

## 1.5.0 · Major update (2026-12-26)

A new look, a real ATM, paper paychecks, a Governor's Office with taxes, and the whole bank set up in game.

### Set up in game
- **/bankadmin:** every setting (with search, quick setup and a setup check), the Banking creator (ATMs and branches), price lists, players, department accounts,
  an overview and an admin history. Changes work at once and are saved in the database. Settings can be copied to another server.
- **Turn features on or off:** almost everything can be switched in `/bankadmin` > Settings. Cards, PINs, bills, paychecks and signing, savings, taxes, each
  part of the Governor's Office, sounds, police alerts and logs.
- **Add a job:** give any job a society account, or make a brand new job with ranks and pay, all in game. No job file to edit and no restart.
- **Branches from `config.lua`** can be moved, changed or turned off in game.
- **/bankreset [player id]** (admins) puts a character back to never having had a card. It asks first and keeps a copy.
- **Startup banner:** the server console shows the Blaze Scriptworks logo with your version, bank and account count, and says when an update is
  out (`Config.versionCheck`).

### Governor's Office
- **/governor** for the mayor and governor: dashboard, city money, announcements, records, and what each rank in the office may do.
- **Taxes:** income, sales, business, transfer, vehicle and property. The governor signs a Tax Order to change them. They all start at 0%.
- **Department budgets:** each department gets a daily share of the taxes, and the governor can send money any time.
- **Fund requests:** department bosses ask for money on a pad you place with the Banking creator. The governor approves, gives less, or denies it with a
  note. The boss gets a signed approval form as an item (`blaze_approval`, optional, see the README).
- Works without Blaze Economy. With it, its own rates are used.

### Look
- **Pick your bank:** `Config.bank` = `fleeca`, `maze`, `lombank`, `pacific`, `blaine` or `liberty`. It sets the name, colours and mark in
  the app, on the ATM and on the cards. Edit them or add your own in `Config.banks`; `Config.bankName` still overrides the name.
- **New Overview:** your card next to the balance, one row of actions (Send, Pay a bill, Save, Deposit, Withdraw), a slim line for waiting
  paychecks and icons on your other accounts.
- Pages keep their scroll position when something on them changes, and Blaze HUD hides while the bank or ATM is open.

### Cards
- **Ordering a card:** four designs to pick from, a card you can tilt and flip, a daily ATM limit, and you hold a button to
  burn the card in. Designs are looks only and their prices are in `Config.cards.designs`.
- **First card:** put cash in while you set it up (`openingDeposit`), then an animated welcome with your bank name.
- **My cards** and **Department cards** show the real cards. Bosses edit a card (limit, places, freeze, cancel) next to it.
- **Department cards read the job label:** a renamed job shows on the app and on cards staff already carry. Artwork per job
  is in `Config.cards.deptLooks`.
- **Stolen cards:** when someone else tries a card that was reported lost or stolen, there is a chance the police get a call
  (`Config.cards.stolenAlert`: cd_dispatch, sd-alerts, ps-dispatch or a notification).

### ATM
- **A real machine** with a screen and side buttons, a metal keypad (or your keyboard), a slot your card slides into, cash from the
  shutter and a printed receipt. Sounds: `Config.atm.sounds`.
- **San Andreas banknotes** ($1 to $100), counted out one by one and fed in on deposits. Each has a landmark, the state outline and a
  GTA character the game photographs itself (`Config.atm.portraits`).
- A waiting screen plays until a card goes in.

### Paychecks
- **Paper checks:** an envelope with a check for each paycheck. Sign the back with your own drawn signature (saved per character), then
  deposit or cash it, one by one or all at once. `Config.paychecks.sign = false` turns signing off.
- **Your choice:** players pick direct deposit or collect at the bank for themselves (`Config.paychecks.playerChoice`), and get told
  when a paycheck is waiting.
- Paychecks say what they're for ("Operational payroll", `Config.paychecks.memo` and `memos` per job).

### Bills
- **/bill is a full ox_lib menu:** send a bill, pay yours, see what you sent (remind or cancel) and, for bosses, the business's bills and who
  billed what.
- **Presets:** picking someone opens your job's price list, sorted into groups. Tap an item to add it, tap again for one more. Long lists have a
  search, and there's a line for something not on the list.
- **Build the bill:** change quantity and price, add a note, set a due date, and bill as your job or as yourself. You see the total before it goes.
- **Add your own presets in game:** bosses open `/bill` > price list to add, change, group, rename and remove items. No file editing and no
  restart. They can go back to the starting list (`Config.bills.presets`) any time. Admins can edit every job's list in `/bankadmin`.

### Logs
- **Discord, ox_lib logger or console:** cash, transfers, paychecks, cards, stolen and locked cards, bills, price lists, department money, large
  amounts and everything admins change, with who did it. Put `set blaze_banking_webhook "..."` in server.cfg, then try `/banklog`.
  Choose what gets logged in `/bankadmin` > Settings > Logs (`Config.logs`). PINs and signatures are never logged.

### Department money
- **Who can touch the money:** switches per rank, and withdrawing is Not allowed, Daily limit or No limit instead of 0 and -1. Change
  several ranks, then save them together.

### Fixed
- **Frozen accounts** now really stop withdrawals, transfers, payroll and department cards.
- A card fee is given back when the card could not be made, and the old card is only cancelled once the new one exists.

### Changed
- **/bankcreator is gone:** `/bankadmin` > Banking creator does the same. Everything you placed stays.
- The default bank is now Fleeca instead of Blaze Banking.
- `Config.creator` no longer has `enabled`, `command` and `group`. New in `config.lua`: `government` (rates, limits and the office), `logs`, `versionCheck`, `admin`, `bank`, `banks`, `colors`, `reset`, `cards.designs`,
  `cards.openingDeposit`, `cards.deptLooks`, `cards.stolenAlert`, `atm.sounds`, `atm.portraits`, `atm.extraModels`, `bills.priceEditor` and four `paychecks` options.

## 1.4.0 (2026-12-21)

- **Only the basics are required:** a framework, ox_lib, oxmysql and ox_target. ox_inventory and the items are optional.
  Without the bank card item, ATMs open your own account instead of refusing everyone, and the console says why. The
  wallet, department cards and printed stubs each turn off when their item is missing.
- The department card and pay stub images now come with the script (`install/`).
- **Collect paychecks at the bank:** each job's boss picks how automatic paychecks arrive, **Direct deposit** (as
  before) or **Collect at the bank**. Collected paychecks wait at any bank branch: the bank app shows "Paychecks
  waiting" with **Deposit to checking** or **Take as cash**. They never expire. Bosses set it on the society screen
  (Funds) or in Blaze Boss Menu > Funds > Paychecks. Payroll runs and bonuses always go to the bank.
- `Config.paychecks`: `collect` (false turns the option off), `default` and per-job `jobs` defaults.
- New server exports `DepositPaycheck`, `GetPaycheckMode`, `SetPaycheckMode`, `GetWaitingPay`.
- With pay stubs off, players are still told when a paycheck arrives.
- The database changes (a `paycheck_mode` column and the `blaze_bank_held_pay` table) are made on start.

## 1.3.3 (2026-12-16)

- Society and gang transactions show only on the society screen's Transactions tab, no longer in your personal Overview
  and Activity.

## 1.3.2 (2026-12-16)

- **Click a transaction** (Overview, Activity, or the society's Transactions) to open its details: who did it and their
  rank, e.g. "Alex Rivera (Captain) took $1 out of Los Santos EMS on December 16 at 5:17 PM", the reason, from / to,
  the script it came through, category, exact time and reference.
- Every transaction now records who did it ("Done by"): anything done in the app, `/bill`, card payments and bonuses.
  `addAccountMoney` / `removeAccountMoney` take an optional fourth argument, the player's server id; Blaze Boss Menu
  passes it, so its deposits and withdrawals name the boss.

## 1.3.1 (2026-12-16)

- **Every balance change is in the history now.** Money another script moves without writing a transaction (the boss
  menu, `addAccountMoney` / `removeAccountMoney`, qb-management's AddMoney / RemoveMoney, shops and fines taking from a
  player's bank) shows as a Deposit or Withdrawal naming the script and its reason. Scripts that write their own
  transaction (all of ours, and Renewed-Banking-style ones) still show only theirs. `Config.autoHistory = false` turns it off.
- `addAccountMoney` / `removeAccountMoney` take an optional third argument, a reason shown in the history.

## 1.3.0 (2026-12-16)

- **Billing menu** (`/bill`, ox_lib): send bills with several lines from a per-job price list (`Config.bills.presets`)
  or your own, a note and a due date; pay yours one by one or all at once; see the bills you sent; bosses see their
  business's bills (open, overdue, paid this week, who billed what) with Remind and Cancel.
- Bills have due dates (overdue ones are marked) and reminders (`remindCooldown`).
- App: the Bills tab has To pay / Paid / Sent / per-business tabs, search, Pay all and a detail sheet with every line.
  The society screen has a Bills tab.
- bs_billing is no longer needed: with it stopped, its unpaid invoices are moved into Blaze Banking bills on start.
- `CreateBill` takes lines, a note and a due date; new `OpenBilling` export and `blaze_banking:server:billPaid` event.

## 1.2.1 (2026-12-16)

- The screen no longer flashes on every key while typing a PIN or a search (the fade-in only plays when the screen changes).
- Using an ATM without a bank card now says so straight away (ox_lib notify) instead of playing the animation first.

## 1.2.0 (2026-12-16)

- **Wallet:** a `blaze_wallet` item (ox_inventory container) that holds only what's listed in `Config.wallet.items`
  (bank and department cards, cash, ID and licenses, receipts by default). Cards inside it still work at ATMs, pumps and
  the pharmacy, and new cards go into it when there's room. New wallets carry their owner's name. Every character gets one
  free wallet the first time they load (`starter`). `GetWalletItems` export.

## 1.1.0 (2026-12-16)

- **Bank creator** (`/bankcreator`, admins): place, move, edit and delete ATMs and bank branches in game with ox_lib menus.
  A see-through preview follows where you aim; scroll rotates (Shift for fine steps), PgUp / PgDn change the height,
  E places, Backspace cancels. Saved in the database and shown to everyone at once. Branches from config.lua still work.
- **Our own bills:** `/bill` sends a bill to someone near you, as yourself or for your job (on duty), and `/bills` lists
  yours to pay. A new bill pops up with Pay / Later. The app's Bills tab pays them and lists the bills you sent, with Cancel
  (sender or a boss). bs_billing invoices still show when it runs. `CreateBill` and `GetOpenBills` exports.
- Society screen: Transactions tab; tables and forms fit smaller screens.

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
