-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking by uShifty / Renewed Scripts (see NOTICE.md)
lib.locale()
-- Almost everything here can also be changed in game with /bankadmin. A setting changed there is saved in the database and
-- wins over this file until it's put back.
Config = {
    ---------------------------------------------------------------------------
    -- /bankadmin: set up the whole bank in game. Who counts as an admin can only be changed here.
    ---------------------------------------------------------------------------
    admin = { enabled = true, command = 'bankadmin', group = 'group.admin' },

    ---------------------------------------------------------------------------
    -- Which bank is it? Sets the name, colours and mark in the app, on the ATM and on the cards.
    -- 'fleeca', 'maze', 'lombank', 'pacific', 'blaine', 'liberty', or one you add to banks below.
    ---------------------------------------------------------------------------
    bank = 'fleeca',
    bankName = false,          -- false = the bank's own name. Or type a name to use with that bank's colours.
    -- color = the ATM sign, accent = buttons and highlights in the app (keep it light enough to read on dark), stripe = line under the sign
    banks = {
        fleeca  = { name = 'Fleeca',              color = '#1E8A3C', accent = '#4CC96A', stripe = '#0C0F0D' },
        maze    = { name = 'Maze Bank',           color = '#D8121C', accent = '#FF6B70', stripe = '#0C0C0E' },
        lombank = { name = 'Lombank',             color = '#232A5C', accent = '#98A6F2', stripe = '#D3222F' },
        pacific = { name = 'Pacific Standard',    color = '#151F33', accent = '#C9D6EA', stripe = '#FFFFFF' },
        blaine  = { name = 'Blaine County Savings', color = '#46607A', accent = '#9DBAD6', stripe = '#A11D2B' },
        liberty = { name = 'Bank of Liberty',     color = '#1D4F8C', accent = '#7DB4EE', stripe = '#B5123B' },
    },
    colors = { color = false, accent = false, stripe = false }, -- your own colours ('#1E8A3C') over the bank's. false = the bank's
    currency = 'USD',          -- USD, EUR, GBP ...
    progressbar = 'circle',    -- 'circle' or anything else for a bar
    renewedMultiJob = false,   -- QBCore + Renewed qb-phone multijob only

    ---------------------------------------------------------------------------
    -- Cards: physical items that carry their own metadata (card ID, holder, account, ...).
    -- The database is the source of truth: freezing, PIN locks and limits apply to the item at once.
    -- Add the items to ox_inventory/data/items.lua (README > Items).
    ---------------------------------------------------------------------------
    cards = {
        enabled = true,
        personalItem = 'blaze_bankcard',
        deptItem = 'blaze_deptcard',
        requireCardAtAtm = true, -- ATMs need a card + PIN. false = ATMs open your own account like Renewed did
        firstCardFree = true,    -- first personal card for an account is free
        orderFee = 150,          -- every card after that (replacements too)
        atmDailyLimit = 5000,    -- per personal card, per day (the holder can lower it)
        maxWrongPin = 3,         -- wrong PINs before the card locks (the account owner unlocks it in the app)
        expiresDays = 1095,      -- personal cards (3 years). 0 = never
        -- department cards (issued by a boss, charge the society account)
        -- Designs a player picks from when ordering a debit card. Looks only: every card has the same limits.
        -- id: 'ember', 'night', 'coast' or 'steel' (the artwork is in web/cards.js). price is added to the card fee.
        -- The first one is what cards made before 1.5.0 look like. Remove a line to stop offering it.
        designs = {
            { id = 'ember', label = 'Contour',     price = 0 },
            { id = 'night', label = 'Night Shift', price = 250 },
            { id = 'coast', label = 'Sundown',     price = 250 },
            { id = 'steel', label = 'Cold Steel',  price = 1500 },
        },
        openingDeposit = true,   -- first card ever: the player can put cash in while setting it up
        -- Look of each job's department card: 'ems', 'police', 'fire', 'mechanic', 'city' or a colour like '#5B3B73'.
        -- The name on the card is always the job's own label. Jobs not listed: leo, ems and mechanic job types get
        -- their look, everything else gets deptDefaultLook.
        deptLooks = {
            ambulance = 'ems', police = 'police', firefighter = 'fire', mechanic = 'mechanic', mayor = 'city', governor = 'city',
        },
        deptDefaultLook = '#5B3B73',
        -- Someone other than the cardholder tries a card that was reported lost or stolen (ATM, pump, pharmacy, ...)
        stolenAlert = {
            enabled = true,
            chance = 75,         -- % chance the police get a call. 100 = always
            cooldown = 5,        -- minutes before the same card can set off another try
            provider = 'auto',   -- 'auto' (cd_dispatch, sd-alerts or ps-dispatch, the first one running), one of those names, or 'none'
            jobs = { 'police', 'bcso', 'sasp' }, -- without a dispatch script, on-duty players in these jobs get a notification and a blip
            code = '10-90',
            title = 'Stolen bank card used',
        },
        deptDefaultLimit = 1000, -- per week
        deptMaxLimit = 25000,
        categories = {           -- what a department card can be allowed for. Scripts charge with one of these keys.
            fuel = 'Fuel',
            pharmacy = 'Pharmacy',
            hardware = 'Hardware',
            food = 'Food',
            mechanic = 'Mechanic',
            any = 'Anything legal',
        },
    },

    atm = {
        fee = 0, -- flat fee per ATM withdrawal (0 = free)
        -- Too much cash for an ATM: it's refused with a warning to go to a bank. Whoever keeps trying gets reported to the police.
        -- What sends the call and who gets it: cards.stolenAlert.provider and jobs above.
        bigDeposit = {
            enabled = true,
            max = 10000,         -- the most cash an ATM takes at a time. Banks have no limit
            alert = true,        -- tell the police (false = only refuse it)
            tries = 3,           -- on which try
            forget = 10,         -- minutes without trying before the count starts again
            cooldown = 10,       -- minutes before the same person can set off another call
            code = '10-66',
            title = 'Large cash deposit at an ATM',
        },
        sounds = true, -- key beeps and the cash motor (only the player at the ATM hears them)
        -- Who is on the banknotes. The game photographs the character itself, so any ped model works. false = drawn stand-ins.
        portraits = {
            [100] = { model = 'ig_devin',        name = 'DEVIN WESTON' },
            [50]  = { model = 'ig_solomon',      name = 'SOLOMON RICHARDS' },
            [20]  = { model = 'player_zero',     name = 'MICHAEL DE SANTA' },
            [10]  = { model = 'ig_chrisformage', name = 'CRIS FORMAGE' },
            [5]   = { model = 'player_two',      name = 'TREVOR PHILIPS' },
            [1]   = { model = 'ig_lestercrest',  name = 'LESTER CREST' },
        },
        models = {
            `prop_atm_01`,
            `prop_atm_02`,
            `prop_atm_03`,
            `prop_fleeca_atm`,
        },
        extraModels = {}, -- other props that work as an ATM, by name: { 'my_custom_atm' }
    },

    ---------------------------------------------------------------------------
    -- Pay stubs: every paycheck, payroll run and bonus gets a stub in the app.
    -- Automatic paychecks: Blaze Economy's PayPaycheck sends the stub (with income tax).
    -- Without Blaze Economy, point qbx_core's sendPaycheck at exports.blaze_banking:PayPaycheck (README).
    ---------------------------------------------------------------------------
    paystubs = {
        enabled = true,
        keepDays = 90,
        printItem = 'blaze_paystub', -- "Print as item" (false hides the button)
    },

    ---------------------------------------------------------------------------
    -- Collect paychecks at the bank. Per job, the boss picks (Blaze Boss Menu > Funds, or the society screen):
    --   'deposit' : automatic paychecks go straight into the bank
    --   'collect' : they wait at any bank branch until the player collects them, as cash or into checking
    -- Only automatic paychecks: payroll runs and bonuses always go to the bank. Waiting paychecks never expire.
    -- With playerChoice, a player can pick for themselves in the app (Pay stubs page); their pick wins over the job's.
    ---------------------------------------------------------------------------
    paychecks = {
        collect = true,       -- false: the option is hidden and every paycheck is deposited
        default = 'deposit',  -- for jobs whose boss hasn't picked yet
        jobs = {},            -- per-job default until a boss picks, e.g. { police = 'collect' }
        playerChoice = true,  -- players can choose direct deposit or collecting for themselves
        sign = true,          -- players sign the back of a check before they collect it (false: no signing)
        memo = 'Operational payroll', -- what a paycheck is for, on the check and in the history
        memos = {},           -- another text for a job, e.g. { police = 'Patrol and public safety' }
    },

    ---------------------------------------------------------------------------
    -- Society: bosses manage funds, payroll and department cards from the boss menu (blaze_bossmenu)
    -- or /society. Boss = blaze_bossmenu manager when it runs, else a grade with isboss or bankAuth.
    ---------------------------------------------------------------------------
    society = {
        lowBalanceWarn = 50000, -- the boss sees a warning below this
        command = 'society',    -- false = no command (boss menu only)
        -- what a grade can do with the society account until the boss changes it in Society funds
        defaultAccess = { view = true, deposit = true, withdrawDaily = 0 }, -- 0 = can't withdraw; -1 = no limit
    },

    payroll = {
        enabled = true,
        paychecksPerHour = 6,  -- hourly rate = grade pay x this (qbx_core pays every 10 min = 6 per hour)
        maxPerPerson = 25000,  -- one payroll line can't pay more than this
        maxBonus = 5000,
        tax = true,            -- take Blaze Economy income tax from payroll runs and bonuses (when it runs)
    },

    savings = {
        enabled = true,
        weeklyRate = 1.5,          -- % paid every week
        maxBalance = 250000,       -- interest is only paid on this much
        maxWeeklyInterest = 5000,
        maxAccounts = 1,           -- savings accounts per player
    },

    recurring = {
        enabled = true,
        maxPerPlayer = 5,
        minAmount = 1,
    },

    ---------------------------------------------------------------------------
    -- Bills: our own (/bill to send, /bills or the app to pay), plus bs_billing invoices if it runs.
    ---------------------------------------------------------------------------
    -- Every balance change goes into the history, even ones another script makes without writing a transaction
    -- (boss menu, shops, other scripts). false = only what scripts write themselves, like Renewed-Banking.
    autoHistory = true,

    -- On start, look on GitHub for a newer version and say so in the server console.
    versionCheck = true,

    ---------------------------------------------------------------------------
    -- Logs: ox_lib logger, Discord and / or the console. For Discord put the webhook in server.cfg, never in this file:
    --   set blaze_banking_webhook "https://discord.com/api/webhooks/..."
    -- PINs and signatures are never logged. /banklog sends a test (admins).
    ---------------------------------------------------------------------------
    ---------------------------------------------------------------------------
    -- Notifications. With the bank open they show in the bank (players move and resize those with /banknotify), else as ox_lib.
    ---------------------------------------------------------------------------
    notify = {
        enabled = true,
        command = 'banknotify',  -- false = no command (there's a button in the bank too)
        position = 'default',    -- ox_lib ones: 'default' = where ox_lib puts them, or 'top', 'top-right', 'bottom-right', 'center-left' ...
        minAmount = 0,           -- money moving under this says nothing
        events = {
            transfers = true, -- someone sent you money, repeating transfers
            paychecks = true, -- paychecks, payroll and bonuses
            cards = true,     -- card payments, cards given, frozen or locked
            bills = true,     -- new, paid and cancelled bills, reminders
            taxes = true,     -- taxes and fees
            interest = true,  -- savings interest
            shared = true,    -- what other people do in a shared account
            society = false,  -- bosses: every move on the department account
            other = true,     -- anything else, also money moved by other scripts
        },
    },

    logs = {
        enabled = true,
        oxLogger = true,
        console = false,
        discord = { enabled = 'auto', convar = 'blaze_banking_webhook', name = 'Blaze Banking', intervalSeconds = 3 }, -- 'auto' = on once the webhook is set
        minAmount = 1000,   -- deposits, withdrawals and transfers under this aren't logged. 0 = log all of them
        bigAmount = 50000,  -- anything this big gets its own line, also when another script moved it. 0 = off
        events = { cash = true, transfer = true, paycheck = true, card = true, security = true, bill = true, society = true, account = true, prices = true, government = true, big = true, admin = true },
    },

    bills = {
        enabled = true,
        own = true,              -- our own bills (false = only bs_billing)
        bsBilling = true,        -- also show and pay bs_billing invoices while it runs
        importBsBilling = true,  -- with bs_billing stopped, move its unpaid invoices into these bills (once each)
        command = 'bill',        -- send a bill to someone near you
        payCommand = 'bills',    -- your open bills, pay from the bank
        distance = 5.0,          -- how close the person you bill must be
        maxAmount = 100000,
        personal = true,         -- bill as yourself (money goes to your bank)
        requireDuty = false,     -- true = billing for your job needs you on duty (off duty people can only bill as themselves)
        jobs = nil,              -- nil = any job with a society account; or { mechanic = true, ambulance = true }
        maxLines = 8,            -- lines on one bill
        dueDays = 3,             -- default days to pay (0 = no due date); the sender can change it
        maxDueDays = 14,
        remindCooldown = 10,     -- minutes between reminders for the same bill
        businessView = 'boss',   -- who sees and manages a business's bills: 'boss' or 'all' (anyone on the job)
        priceEditor = true,      -- bosses change their job's price list in game (/bill > Price list)
        -- Starting price lists in the /bill menu, per job (and 'personal' for bills as yourself). Prices can be changed on the bill.
        -- group is optional: with two or more groups the menu shows them first. A list a boss changed in game replaces the one here.
        presets = {
            ambulance = {
                { label = 'Check-up', price = 150, group = 'Treatment' }, { label = 'Treatment', price = 350, group = 'Treatment' },
                { label = 'Surgery', price = 1500, group = 'Treatment' }, { label = 'Ambulance transport', price = 500, group = 'Transport' },
                { label = 'Medical report', price = 120, group = 'Paperwork' },
            },
            police = {
                { label = 'Speeding', price = 250, group = 'Traffic' }, { label = 'Reckless driving', price = 500, group = 'Traffic' },
                { label = 'Illegal parking', price = 100, group = 'Traffic' }, { label = 'Impound fee', price = 750, group = 'Traffic' },
                { label = 'Disturbing the peace', price = 300, group = 'Public order' },
            },
            mechanic = {
                { label = 'Repair', price = 600 }, { label = 'Bodywork', price = 400 }, { label = 'Tow', price = 250 },
                { label = 'Tyre', price = 120 }, { label = 'Parts', price = 80 },
            },
            taxi = { { label = 'Fare', price = 50 }, { label = 'Waiting time', price = 20 } },
            personal = {},
        },
    },

    ---------------------------------------------------------------------------
    -- Wallet: an item that holds the things listed in items (add or remove any ox_inventory item names).
    -- Cards inside it still work at ATMs, pumps and the pharmacy. Using it opens it.
    -- Note: qbx_core only counts cash in your pockets, so cash kept in the wallet can't be spent until you take it out.
    ---------------------------------------------------------------------------
    wallet = {
        enabled = true,
        item = 'blaze_wallet',
        slots = 8,
        maxWeight = 1000,
        starter = true,          -- every character gets one free wallet the first time they load
        cardsGoToWallet = true,  -- new bank and department cards go into the wallet when it has room
        items = {
            'blaze_bankcard', 'blaze_deptcard', 'blaze_paystub',        -- Blaze Banking cards and stubs
            'money',                                                     -- cash
            'id_card', 'driver_license', 'weaponlicense', 'identification', -- ID and licenses
            'mastercard', 'bankcard',                                    -- other bank cards on the server
            'blaze_receipt',                                             -- receipts
        },
    },

    ---------------------------------------------------------------------------
    -- /bankreset [player id] (admins): puts a character back to "never had a card" to see the first-card screens again.
    -- Clears their cards, card items, bank history, pay stubs and repeating transfers. Money, bills, savings and shared
    -- accounts stay. Asks first, and keeps a copy in the table blaze_bank_reset_backup.
    ---------------------------------------------------------------------------
    reset = { enabled = true, command = 'bankreset', group = 'group.admin' },

    ---------------------------------------------------------------------------
    -- Placing ATMs and bank branches in game: /bankadmin > Banking creator. Saved in the database.
    ---------------------------------------------------------------------------
    creator = {
        tellerModel = 'u_m_m_bankman',
        atmProps = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, -- must also be in atm.models
    },

    ---------------------------------------------------------------------------
    -- Blaze Economy (auto-detected). Transfer fee = its 'transfer' tax rate, paid to the city account.
    -- Card and ATM fees follow its anchor pay; payroll and bonuses pay income tax. See server/economy.lua.
    ---------------------------------------------------------------------------
    economy = {
        enabled = true,
        transferFee = true,  -- fee on transfers to other people (not between your own accounts)
        transferCap = 5000,  -- most one transfer fee can be
    },

    ---------------------------------------------------------------------------
    -- Governor's Office (/governor): these jobs set the taxes, pay the departments, answer fund requests and speak to the city.
    -- jobs = lowest grade that gets in. The boss grade can do everything and picks what the other ranks may do.
    -- Everything here can be switched on or off in game: /bankadmin > Settings > Governor's Office / Government and taxes.
    ---------------------------------------------------------------------------
    government = {
        enabled = true,
        jobs = { mayor = 0, governor = 0 },
        cityAccount = 'city', -- the treasury: every tax goes into this account
        cityLabel = 'State treasury',
        stateLabel = 'State of San Andreas',
        departments = { 'police', 'ambulance', 'firefighter' }, -- can get a daily share of the taxes
        -- Starting tax rates in %. 0 = nobody pays anything until the governor signs the first Tax Order.
        -- Not used while Blaze Economy runs (it has its own).
        rates = { income = 0, sales = 0, business = 0, transfer = 0, vehicle = 0, property = 0 },
        rateMax = { income = 20, sales = 15, business = 25, transfer = 5, vehicle = 2, property = 3 }, -- the governor can't go above these
        salesTax = true,      -- on ox_inventory shops (cash), and shops that call the AddTax export
        billTax = true,       -- business tax on paid bills (departments don't pay it)
        weeklyTax = true,     -- vehicle and property tax, taken from the bank once a week (Qbox only)
        weeklyDay = 0,        -- 0 = Sunday ... 6 = Saturday
        weeklyHour = 4,
        weeklySkipInactive = 7, -- days: people who haven't played for this long don't pay
        taxExempt = { unemployed = true }, -- jobs that pay no income tax
        office = {
            enabled = true,        -- off: only the old read-only City books
            command = 'governor',
            taxes = true,          -- change tax rates
            rateHours = 24,        -- hours between two changes (0 = any time)
            budgets = true,        -- daily share of the taxes for each department
            budgetHour = 6,
            send = true,           -- send money from the treasury
            requests = true,       -- department bosses ask for money on the pad (/bankadmin > Banking creator)
            maxRequest = 1000000,
            autoApprove = true,    -- let the governor have small requests approved by themselves
            approvalForm = true,   -- the signed form as an item
            formItem = 'blaze_approval',
            announcements = true,
            announceMinutes = 15,
            money = true,          -- the City money page
            publicRates = true,    -- the governor may show the rates in everyone's bank app
        },
    },

    ---------------------------------------------------------------------------
    -- Branches. createAccounts = shared and savings accounts can be opened here.
    ---------------------------------------------------------------------------
    peds = {
        { model = 'u_m_m_bankman', coords = vector4(241.44, 227.19, 106.29, 170.43), createAccounts = true, label = 'Pacific Standard' },
        { model = 'ig_barry', coords = vector4(313.84, -280.58, 54.16, 338.31), label = 'Fleeca · Hawick' },
        { model = 'ig_barry', coords = vector4(149.46, -1042.09, 29.37, 335.43), label = 'Fleeca · Legion Square' },
        { model = 'ig_barry', coords = vector4(-351.23, -51.28, 49.04, 341.73), label = 'Fleeca · Burton' },
        { model = 'ig_barry', coords = vector4(-1211.9, -331.9, 37.78, 20.07), label = 'Fleeca · Rockford Hills' },
        { model = 'ig_barry', coords = vector4(-2961.14, 483.09, 15.7, 83.84), label = 'Fleeca · Great Ocean' },
        { model = 'ig_barry', coords = vector4(1174.8, 2708.2, 38.09, 178.52), label = 'Fleeca · Route 68' },
        { model = 'u_m_m_bankman', coords = vector4(-112.22, 6471.01, 31.63, 134.18), createAccounts = true, label = 'Blaine County Savings' },
    },
}
