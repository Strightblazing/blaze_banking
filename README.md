# Blaze Banking

A fork of [Renewed-Banking](https://github.com/Renewed-Scripts/Renewed-Banking) for Qbox with a new app, physical bank cards,
department-issue cards, pay stubs, payroll from the boss menu, savings, bills, repeating transfers and a Governor's Office that runs the taxes.

It replaces Renewed-Banking. It uses the same tables and answers the same exports, so the scripts that use Renewed-Banking
keep working unchanged.

**License:** CC BY-NC-SA 4.0, the same as Renewed-Banking. Free to use and change. You may not sell it, and changed
versions must use the same license. See [NOTICE.md](NOTICE.md) for credit.

## What it does

| Part | What players get |
|---|---|
| **Bank app** | Overview with a 14-day in / out chart, Activity with filters and search, Transfers, Accounts and members. Opens at a bank branch. |
| **Your bank** | `Config.bank`: Fleeca, Maze Bank, Lombank, Pacific Standard, Blaine County Savings or Bank of Liberty, each with its own name, colours and mark. Add your own in `Config.banks`. |
| **Debit cards** | A card is an item (`blaze_bankcard`). ATMs need a card and its 4-digit PIN. Players pick a design, put cash in on their first card and hold to make it. Freeze, report lost, change the PIN and set a daily ATM limit in the app. 3 wrong PINs lock it. The first card for an account is free. |
| **ATM** | A machine with side buttons, a keypad, a card slot, cash and a receipt. Fast cash, any amount up to the card's daily limit, and a slot of its own to put cash in. `Config.atm`: fee, sounds, ATM props. |
| **Stolen card alert** | Someone else tries a card reported lost or stolen: a chance the police get a call (`Config.cards.stolenAlert`). |
| **Big deposits at ATMs** | More than $10,000 at a time is refused with a warning to go to a bank. On the third try the police get a call (`Config.atm.bigDeposit`). |
| **Department cards** | Bosses issue cards (`blaze_deptcard`) that charge the society account. Each one has a weekly limit and a list of places it works (fuel, pharmacy, ...). No cash, no transfers. The card shows the job's own label and artwork. It stops working when its holder leaves the job. |
| **Pay stubs** | Every paycheck, payroll run and bonus gets a stub with gross, income tax and net. A stub can be printed as an item (`blaze_paystub`). |
| **Society screen** (bosses) | Balance, runway, who can view, deposit and withdraw per rank with daily limits, and a history of who did what. **Payroll:** hours on duty × the rank's hourly rate, every amount can be changed, offline staff are paid too. Pay one person and bonuses. |
| **Savings** | Weekly interest (capped), a goal with a progress bar. |
| **Shared accounts** | The owner sets deposit and withdraw rights per member. |
| **Repeating transfers** | Daily or weekly; they run while the player is offline and pause after 3 failures. |
| **Bills** | `/bill` opens the billing menu: send a bill with several lines from your job's price list or your own, a note and a due date; pay yours (one or all); see the bills you sent; and, for bosses, the business's bills (open, overdue, paid this week, who billed what) with Remind and Cancel. `/bills` goes straight to yours. The app's Bills tab and the society screen show the same, with a detail sheet for each bill. |
| **Wallet** | A `blaze_wallet` item that holds only the items in `Config.wallet.items` (cards, cash, ID by default). Cards inside it still work. New characters get one. |
| **Bank setup** | `/bankadmin` (admins): change every setting in game, place, move and delete ATMs and branches with a live preview, add jobs with their own account, set price lists, and look after players and department accounts. **Almost every feature can be turned on or off here.** |
| **Governor's Office** | `/governor`: set tax rates, share taxes with the departments, approve funding requests, send money, make announcements and see how the city is doing. See [Governor's Office](#governors-office). |
| **City books** | Read only, when the office is turned off. For the jobs in `Config.government.jobs` (mayor, governor): city balance, tax collected by kind, each department's balance, payroll and card spend. `/citybooks`. |

## Requirements

| Needed | |
|---|---|
| A framework | Qbox (qbx_core). QBCore and ESX are detected too, but Qbox is what this is built for. |
| [ox_lib](https://github.com/overextended/ox_lib) | menus, notifications |
| [oxmysql](https://github.com/overextended/oxmysql) | database (tables are created on start) |
| [ox_target](https://github.com/overextended/ox_target) | ATMs and tellers |

That's all. Everything else is optional and found on its own:

| Optional | Adds | Without it |
|---|---|---|
| [ox_inventory](https://github.com/overextended/ox_inventory) + the items below | Bank and department cards, the wallet, printed pay stubs and approval forms | ATMs open your own account with no card or PIN. Each item you leave out only turns off its own feature. |
| Blaze Economy | Its own taxes, fees that follow the economy | The governor sets the taxes, prices from `config.lua` |
| Blaze Boss Menu | Banking pages in the boss menu | `/society` |
| Blaze Medical, Blaze Fuel | Billing and department cards there | Nothing missing in the bank |

## Install

1. Stop Renewed-Banking: move its folder out of the resources that start (for example into `[disabled]`). Blaze Banking
   tells you in the console if both run.
2. Put `blaze_banking` in your resources and `ensure blaze_banking` after your framework, `ox_lib`, `oxmysql`, `ox_target` and (if you use it)
   `ox_inventory`.
3. Optional, for cards, the wallet, printed stubs and approval forms: add the items to `ox_inventory/data/items.lua`:

```lua
	['blaze_bankcard'] = {
		label = 'Debit card', weight = 10, stack = false, close = true,
		description = 'A Blaze Banking debit card. Works at ATMs with its PIN.',
		client = { image = 'card_bank.png' },
	},
	['blaze_deptcard'] = {
		label = 'Department card', weight = 10, stack = false, close = true,
		description = 'A department-issue card that charges the department account.',
		client = { image = 'blaze_deptcard.png' },
	},
	['blaze_wallet'] = {
		label = 'Wallet', weight = 100, stack = false, close = false, consume = 0,
		description = 'Holds cards, cash and ID. Use it to open it.',
		client = { image = 'blaze_wallet.png' },
	},
	['blaze_paystub'] = {
		label = 'Pay stub', weight = 2, stack = false, close = true,
		description = 'A printed pay stub.',
		client = { image = 'blaze_paystub.png' },
	},
	['blaze_approval'] = {
		label = 'Funding approval', weight = 2, stack = false, close = true, consume = 0,
		description = 'A signed approval from the governor. Use it to read it.',
		client = { image = 'blaze_approval.png', export = 'blaze_banking.useApproval' },
	},
```

Copy the images in `install/` into `ox_inventory/web/images/`. They are from Samuel's Development's free item image library, https://fivem.samueldev.shop/images (CC BY 4.0, https://creativecommons.org/licenses/by/4.0/). Keep this credit if you share it.

The tables are created on start. Renewed-Banking's accounts, balances and transactions carry over.

4. For the Governor's Office, add `mayor` and / or `governor` jobs in qbx_core (or change `Config.government.jobs`).

## Paychecks

qbx_core's `sendPaycheck` (in `qbx_core/config/server.lua`) decides who pays:

- **With Blaze Economy:** keep `exports.blaze_economy:PayPaycheck(player, payment)`. It takes income tax and, when
  Blaze Banking runs, writes the pay stub.
- **Without it:** use `exports.blaze_banking:PayPaycheck(player, payment)`. It takes the governor's income tax, pays the bank and writes the stub.

**Collect at the bank:** each job's boss picks how automatic paychecks arrive: **Direct deposit** (straight into the
bank) or **Collect at the bank** (they wait at any bank branch). Players see "Paychecks waiting" at the top of the bank
app at a branch (not at an ATM) and pick **Deposit to checking** or **Take as cash**. Waiting paychecks never expire.
Bosses set it in Blaze Boss Menu > Funds > Paychecks or on the society screen. Payroll runs and bonuses always go to the
bank. `Config.paychecks` sets the default for jobs whose boss hasn't picked, and `collect = false` turns the option off.
Players can pick for themselves on the Pay stubs page (`playerChoice`). Collecting opens an envelope with a paper check per
paycheck; `sign` turns signing the back on or off, and `memo` / `memos` set what the check says it's for.

## Governor's Office

For the jobs in `Config.government.jobs` (`mayor` and `governor` by default). Open it with `/governor` or from the bank app.
The highest rank can do everything and picks what each lower rank may do (Office access).

- **Tax rates:** income, sales, business, transfer, vehicle and property. Every rate starts at **0%**, so nobody pays until the governor signs
  the first Tax Order. `rateMax` is the highest they can go, and rates can change once per `rateHours`. Taxes go to the treasury account.
- **Departments:** each one in `departments` gets a share of the taxes every day at `budgetHour`. The governor can also send money directly.
- **Fund requests:** department bosses ask for money on a pad, with an amount, what it's for and why. Place the pad with `/bankadmin` >
  **Banking creator**. The governor approves all or part of it, or denies it with a note. An approval pays the department and gives the boss a
  signed form (`blaze_approval`) to keep and read. Small requests can be approved by themselves.
- **Dashboard, City money, Announcements and Records:** money in and out, how long each department's money lasts, what businesses earn, jobs people
  do, messages to the whole city, and every decision with who made it.

**Turn any part off** in `/bankadmin` > Settings > Governor's Office and Government and taxes. With the office off, the read-only City books are back.

How each tax is taken: income on paychecks, payroll and bonuses (jobs in `taxExempt` don't pay); business when a bill to a business is paid
(departments don't pay it); transfer when money goes to someone else; sales at ox_inventory shops, and in shops that call `AddTax`; vehicle and
property once a week from the bank (Qbox only), never more than someone has.

## Blaze Economy

Optional. It has its own taxes, so while it runs the governor's rates and daily budgets are read only. When [Blaze Economy](https://github.com/Strightblazing/blaze_economy) runs:

- transfers to other people pay its `transfer` tax rate (up to `transferCap`) to the city account; your own accounts are free
- payroll runs and bonuses take its `income` tax; automatic paychecks are taxed by Blaze Economy itself
- the card fee and ATM fee follow its prices `bank_card` and `bank_atm_fee`
- the payroll hourly rate uses its paycheck interval
- the City books show its tax rates and tax log

## Boss menu

With [blaze_bossmenu](https://github.com/Strightblazing/blaze_bossmenu), bonuses get income tax and a pay stub, and
Funds has **Payroll**, **Department cards**, **Account access by rank** and **Paychecks** (direct deposit or collect
at the bank). Bosses can also use `/society`.

## For other scripts

All of Renewed-Banking's exports work through `exports['Renewed-Banking']` and `exports.blaze_banking`:
`handleTransaction`, `getAccountMoney`, `addAccountMoney`, `removeAccountMoney`, `GetJobAccount`, `CreateJobAccount`,
`getAccountTransactions`, `addAccountMember`, `removeAccountMember`, `changeAccountName`. qb-management and esx_society
society exports are answered too.

New (server):

```lua
-- Charge a department card the player carries. category: a key of Config.cards.categories ('fuel', 'pharmacy', ...)
local ok, cardIdOrReason = exports.blaze_banking:ChargeDeptCard(source, amount, 'fuel', 'Ron fuel · Route 68')

-- Department card first (if one allows the category), else the player's bank. Returns ok, 'dept' | 'bank', cardId
local ok, how, cardId = exports.blaze_banking:PayWithCard(source, amount, 'pharmacy', 'Pillbox Pharmacy')

-- How much a carried department card can still pay for a category: left, cardId, accountLabel, account
local left = exports.blaze_banking:DeptCardLeft(source, 'fuel')

-- Would a carried department card pay this? Returns true, cardId or false
local has = exports.blaze_banking:HasDeptCard(source, 'fuel', amount)

-- Pay from a society with income tax and a pay stub (works for offline employees)
exports.blaze_banking:PayBonus(bossSource, 'ambulance', citizenid, 500, 'Great work')
exports.blaze_banking:PayEmployee('ambulance', citizenid, 1200, { note = 'Overtime' })

-- Write a stub yourself (held = true: the money waits at the bank, so no history line yet)
exports.blaze_banking:AddPayStub({ citizenid = cid, gross = 1200, tax = 144, net = 1056, kind = 'paycheck', job = 'ambulance' })

-- Paychecks the job's way: deposits, or holds it at the bank. Returns true when held. (Blaze Economy uses this.)
local held = exports.blaze_banking:DepositPaycheck(player, net)
local mode = exports.blaze_banking:GetPaycheckMode('ambulance')          -- 'deposit' | 'collect'
local ok, msg = exports.blaze_banking:SetPaycheckMode(bossSource, 'ambulance', 'collect') -- checks they're a boss
local w = exports.blaze_banking:GetWaitingPay(citizenid)                 -- { count, total, oldest }
```

Taxes (server):

```lua
local rate = exports.blaze_banking:GetTaxRate('sales')                   -- income, sales, business, transfer, vehicle, property
-- Charge a player tax on top of a price they paid. Returns what was taken.
local tax = exports.blaze_banking:AddTax(source, price, 'sales', nil, 'Clothing store')
-- You already took the tax yourself: put it in the treasury
exports.blaze_banking:CollectTax('sales', price, tax, 'Clothing store')
```

Bills (server):

```lua
-- Bill a player (citizen ID). The money goes to account (a job / shared account or a citizen ID) when they pay.
local id = exports.blaze_banking:CreateBill(issuerSource, payerCitizenId, 250, 'Tow from Route 68', 'mechanic', "Benny's")
-- With lines, a note and a due date (amount is then the lines' total):
exports.blaze_banking:CreateBill(src, cid, nil, nil, 'mechanic', "Benny's", nil, {
    items = { { label = 'Repair', qty = 1, price = 600 }, { label = 'Parts', qty = 2, price = 80 } },
    note = 'Thanks for coming in', dueDays = 3 })
local open = exports.blaze_banking:GetOpenBills(citizenId)
```

Server event `blaze_banking:server:billPaid` fires with `{ id, payer, account, amount, ref }` when a bill is paid.

Client: `exports.blaze_banking:OpenBilling()`, `SendBill()`, `OpenBills()`, `exports.blaze_banking:OpenSociety(job, tab)` (tab: `funds`, `transactions`, `payroll`, `cards`, `bills`), `OpenCity()`, `IsOpen()`.
The event `Renewed-Banking:client:openBankUI` still opens the bank.

## Bills

`/bill` opens the billing menu (ox_lib):

The menu only shows what you have: no bills to pay means no row for it.

- **Bill for (your job)** and **Bill from myself:** the first uses your job's price list and pays the department, the second pays you. Both are one form. Pick a person within `distance`, choose what it's for in the dropdown (one or more), check it and **Send bill**. A department bills from its price list
  (`Config.bills.presets`, sorted into groups); **Other** at the end of the dropdown lets you type your own item and price. Change quantity and price, add a note, set the due date and send. `requireDuty = true` lets people bill for
  their job on duty only. They get a popup to pay now or later.
- **Pay my bills:** yours, with due dates and overdue ones marked. Pay one, or all at once.
- **Bills I sent:** with Remind (the payer gets a notice, once every `remindCooldown` minutes) and Cancel.
- **Your business** (one row with everything in it):
  **Change prices** (bosses): add your own presets, and change, group, rename and remove them in game. No restart. Saved in `blaze_bank_prices`;
  "Go back to the starting list" returns to `Config.bills.presets`. Admins can edit every job's list in `/bankadmin`.
  **Unpaid bills**, **All bills** and **Staff** (bosses, or everyone on the job with `businessView = 'all'`): what is open and late, paid
  this week, who billed what in the last 30 days, and every bill with Remind and Cancel.

The banking app's Bills tab has the same (To pay, Paid, Sent and one tab per business) with search and a detail sheet,
and the society screen has a Bills tab. Blaze Medical's Bill patient sends Blaze Banking bills when both run.

Moving from bs_billing: stop it (move it out of your started folders). On the next start its unpaid invoices are copied
into Blaze Banking bills once each (`importBsBilling`), paying into the same business or person.

## Wallet

Using the wallet opens it. Only the items in `Config.wallet.items` go in; add any ox_inventory item name to that list.
Bank and department cards inside it work like cards in your pockets, and new cards go into it when it has room
(`cardsGoToWallet`). qbx_core only counts cash in your pockets, so cash kept in the wallet has to be taken out before
you can spend it (remove `'money'` from the list if you don't want that).

## Bank setup in game

**Almost everything can be turned on or off in `/bankadmin`**, with no files to edit: cards, PINs, bills, paychecks and signing, savings, taxes and each part
of the Governor's Office, ATM sounds, police alerts, logs and more.

`/bankadmin` (ace group in `Config.admin.group`, `group.admin` by default) sets up the whole bank with ox_lib menus:

- **Setup check:** missing items, scripts that aren't running, jobs that don't exist.
- **Quick setup:** the main choices on one form.
- **Settings:** everything from `config.lua`, with a search. Changes work at once for everyone and are saved in the database;
  command and item names need a restart. A changed setting wins over `config.lua` until you put it back (one page or all of them).
- **Banking creator:** place ATMs, branches and the governor's request pads, also the branches from `config.lua` (move, change or turn off), and **price lists** for every job.
- **Add a job** (Jobs and department accounts): pick a job you have, or make a brand new one with its ranks and pay. It gets a society account, and you
  choose if it's a state department, can send bills, how it's paid, its card artwork and starting money. New jobs come back after every restart.
  They're kept in the database, so your framework's job file isn't touched. A job made here can be removed here.
- **Players** (online and offline) and **department accounts:** balance, history, cards, put money in or take it out with a reason, freeze.
  A frozen account can receive money, but nothing can be withdrawn, transferred, paid as payroll or charged to a department card.
- **Overview** of the money on the server, an **admin history** of who changed what, and copying your settings to another server.

Who counts as an admin (`Config.admin`), the admin command names, the list of banks and the ATM props of the base game stay in `config.lua`.

## Banking creator

`/bankadmin` > **Banking creator** opens a menu with **ATMs**,
**Bank branches** and the **governor's request pads**. Pick **Place**, aim where it goes and press **E**. Scroll rotates (Shift for 1° steps), PgUp / PgDn
change the height, Backspace cancels. Each placed one can be teleported to, moved, edited or deleted. Placed ATMs use
the models in `Config.creator.atmProps` (they must also be in `Config.atm.models`). Branches have a name, teller model,
whether they open accounts, and a map blip. Branches in `config.lua` are listed too: moving or editing one saves a changed copy, and you can turn them off.

## Transaction history

Every change to a balance ends up in that account's history (the app's Activity and the society screen's Transactions).
If a script moves money without writing its own transaction, Blaze Banking waits a moment and then writes one itself:
"Withdrawal · <reason>" with the script's name (for example *By Boss menu*). Pass a reason as the third argument of
`addAccountMoney` / `removeAccountMoney` to have it shown, and the player's server id as the fourth to show who did it.
Clicking a transaction opens its details: who did it (with their rank), the reason, from / to, the script and the time. `Config.autoHistory = false` turns this off.

## Notifications

Players hear about everything that happens to their money, also when another script moved it. While the bank or ATM is open the messages show
there; with it closed they are ox_lib notifications.

Players can **move and resize** the ones in the bank: `/banknotify`, or **Move notifications** at the bottom left of the bank. Drag them, scroll to
change the size, save. The command shows your bank behind them, only to look at. Each player's place is kept on their own PC. ox_lib's own are placed with `Config.notify.position`.

Each kind can be turned on or off in `/bankadmin` > Settings > Notifications (`Config.notify`). Messages for bosses about every move on the
department account are off to start with.

## Logs

Who did what with the bank: cash, transfers, collected paychecks, cards, stolen and locked cards, bills, price lists, department money (payroll,
bonuses, cards, ranks), what the governor does, accounts, large amounts and everything admins change. They go to the ox_lib logger, Discord and / or the console
(`Config.logs`). For Discord put the webhook in **server.cfg**, never in config.lua:

```cfg
set blaze_banking_webhook "https://discord.com/api/webhooks/..."
```

It turns on by itself once that's set. `/banklog` (admins) sends a test. Choose what gets logged, the smallest amount (`minAmount`) and what counts
as large (`bigAmount`) in `/bankadmin` > Settings > Logs. PINs and signatures are never logged.

## Config

Everything is in `config.lua` and can be changed in game with `/bankadmin`: bills, card fees and limits, department card categories, ATM fee, pay stub retention, payroll caps,
savings rate and caps, repeating transfer limits, government jobs, and the bank branches.

### Cards

| Setting (`Config.cards`) | What it does |
|---|---|
| `designs` | Designs offered and their price on top of the card fee. Looks only, every card has the same limits. |
| `openingDeposit` | Let players put cash in while making their first card. |
| `deptLooks`, `deptDefaultLook` | Artwork per job: `ems`, `police`, `fire`, `mechanic`, `city`, or a colour like `#5B3B73`. |
| `stolenAlert` | `chance`, `cooldown`, `jobs`, `code` and which dispatch gets it. |

To see the first-card screens again, admins use `/bankreset` (or `/bankreset 12` for a player). It clears that character's cards, bank
history, pay stubs and repeating transfers. Money, bills, savings and shared accounts stay, and a copy goes to the table
`blaze_bank_reset_backup`.

## Credits

Built on Renewed-Banking by uShifty and Renewed Scripts. See [NOTICE.md](NOTICE.md).
