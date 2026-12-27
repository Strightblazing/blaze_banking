-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Every setting admins can change in game (/bankadmin). config.lua is the starting point; a changed setting is saved in the
-- database (server/settings.lua) and wins over the file until it's put back. Changes are written into Config in place,
-- so every script reads the new value at once. restart = true: works after the resource restarts.
Settings = { ready = false, changed = {} }

local LOOKS = { { value = 'ems', label = 'EMS' }, { value = 'police', label = 'Police' }, { value = 'fire', label = 'Fire' }, { value = 'mechanic', label = 'Mechanic' }, { value = 'city', label = 'City' } }
local PAY = { { value = 'deposit', label = 'Direct deposit' }, { value = 'collect', label = 'Collect at the bank' } }
Settings.looks = LOOKS
--- Props for the governor's request pad (/bankadmin > Banking creator)
Settings.deskProps = { { value = 'prop_cs_tablet', label = 'Tablet' }, { value = 'prop_notepad_01', label = 'Notepad' }, { value = 'prop_laptop_01a', label = 'Laptop' }, { value = 'prop_cd_folder_pile1', label = 'Pile of folders' } }

local function banks()
    local out = {}
    for id, b in pairs(Config.banks or {}) do out[#out + 1] = { value = id, label = b.name } end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

local function on(path, label, help, x) x = x or {} x.path, x.type, x.label, x.help = path, 'bool', label, help return x end
local function num(path, label, min, max, unit, help, x) x = x or {} x.path, x.type, x.label, x.min, x.max, x.unit, x.help = path, 'int', label, min, max, unit, help return x end
local function field(type, path, label, help, x) x = x or {} x.type, x.path, x.label, x.help = type, path, label, help return x end

Settings.sections = {
    { id = 'look', label = 'Bank and looks', icon = 'palette', fields = {
        field('select', 'bank', 'Which bank', 'Name, colours and mark in the app, on the ATM and on cards', { options = banks }),
        field('text', 'bankName', 'Own name', 'Empty = the bank\'s own name', { max = 32, optional = true }),
        field('color', 'colors.accent', 'Button colour', 'Buttons and highlights. Empty = the bank\'s own', { optional = true }),
        field('color', 'colors.color', 'Sign colour', 'The ATM sign. Empty = the bank\'s own', { optional = true }),
        field('color', 'colors.stripe', 'Stripe colour', 'The line under the sign. Empty = the bank\'s own', { optional = true }),
        field('select', 'currency', 'Currency', nil, { options = { { value = 'USD', label = 'Dollar ($)' }, { value = 'EUR', label = 'Euro (€)' }, { value = 'GBP', label = 'Pound (£)' }, { value = 'CAD', label = 'Canadian dollar' }, { value = 'AUD', label = 'Australian dollar' }, { value = 'BRL', label = 'Real (R$)' } } }),
        field('select', 'progressbar', 'Loading style', 'When someone walks up to a bank or ATM', { options = { { value = 'circle', label = 'Circle' }, { value = 'bar', label = 'Bar' } } }),
        on('autoHistory', 'Log every balance change', 'Also the ones other scripts make without writing a transaction'),
    } },
    { id = 'cards', label = 'Bank cards', icon = 'credit-card', fields = {
        on('cards.enabled', 'Bank cards', 'Cards as items, for ATMs and shops'),
        on('cards.requireCardAtAtm', 'ATMs need a card and PIN', 'Off: an ATM opens your own account'),
        on('cards.firstCardFree', 'First card is free'),
        num('cards.orderFee', 'Price of a new card', 0, 1000000, '$', 'Every card after the first one', { econ = true }),
        num('cards.atmDailyLimit', 'ATM limit per day', 0, 10000000, '$', 'Per card. The holder can set theirs lower'),
        num('cards.maxWrongPin', 'Wrong PINs before it locks', 1, 20, 'x'),
        num('cards.expiresDays', 'Card expires after', 0, 3650, 'days', '0 = never. For new cards'),
        on('cards.openingDeposit', 'Put cash in with the first card'),
        field('designs', 'cards.designs', 'Card designs', 'Which ones people can pick, their names and prices'),
    } },
    { id = 'dept', label = 'Department cards', icon = 'id-card', fields = {
        num('cards.deptDefaultLimit', 'Usual weekly limit', 1, 10000000, '$', 'What a new card starts with', { atMost = 'cards.deptMaxLimit' }),
        num('cards.deptMaxLimit', 'Highest weekly limit', 1, 10000000, '$', 'A boss can\'t go above this', { atLeast = 'cards.deptDefaultLimit' }),
        field('map', 'cards.deptLooks', 'Look per job', 'Artwork or colour of each job\'s card', { key = 'job', value = { type = 'look', label = 'Look' } }),
        field('color', 'cards.deptDefaultLook', 'Colour for other jobs', 'Jobs without a look of their own'),
        field('map', 'cards.categories', 'What cards can pay for', 'Other scripts charge with the short name', { key = 'text', keyLabel = 'Short name (fuel, food, ...)', value = { type = 'text', label = 'Name people see', max = 32 }, min = 1 }),
    } },
    { id = 'atm', label = 'ATMs', icon = 'money-bill-wave', fields = {
        num('atm.fee', 'Fee per withdrawal', 0, 100000, '$', '0 = free', { econ = true }),
        on('atm.sounds', 'ATM sounds', 'Only the player at the ATM hears them'),
        field('notes', 'atm.portraits', 'Faces on the banknotes', 'Any ped model in the game'),
        field('models', 'atm.extraModels', 'More ATM props', 'Other props that work as an ATM'),
    } },
    { id = 'pay', label = 'Paychecks and pay stubs', icon = 'money-check-dollar', fields = {
        on('paychecks.collect', 'Collecting at the bank', 'Off: every paycheck goes straight into the account'),
        field('select', 'paychecks.default', 'How jobs pay', 'Until the job\'s boss or the player picks', { options = PAY }),
        field('map', 'paychecks.jobs', 'Different for a job', nil, { key = 'job', value = { type = 'select', label = 'How it pays', options = PAY } }),
        on('paychecks.playerChoice', 'Players choose for themselves', 'On the Pay stubs page. Their pick wins over the job\'s'),
        on('paychecks.sign', 'Sign the check first', 'Players draw their signature once'),
        field('text', 'paychecks.memo', 'What a paycheck is for', 'On the check and in the history', { max = 48 }),
        field('map', 'paychecks.memos', 'Different text for a job', nil, { key = 'job', value = { type = 'text', label = 'What it\'s for', max = 48 } }),
        on('paystubs.enabled', 'Pay stubs', 'A stub for every paycheck, payroll run and bonus'),
        num('paystubs.keepDays', 'Keep pay stubs', 1, 3650, 'days'),
    } },
    { id = 'society', label = 'Payroll and department accounts', icon = 'users', fields = {
        on('payroll.enabled', 'Payroll and bonuses', 'Bosses pay staff from the department account'),
        num('payroll.maxPerPerson', 'Most one payroll line can pay', 1, 10000000, '$'),
        num('payroll.maxBonus', 'Biggest bonus', 1, 10000000, '$'),
        num('payroll.paychecksPerHour', 'Paychecks per hour', 1, 60, 'x', 'Sets the hourly rate in payroll (every 10 minutes = 6)'),
        on('payroll.tax', 'Income tax on payroll', 'At the governor\'s rate'),
        num('society.lowBalanceWarn', 'Warn the boss below', 0, 100000000, '$'),
        on('society.defaultAccess.view', 'Staff see the balance', 'Until the boss changes it for a rank'),
        on('society.defaultAccess.deposit', 'Staff can deposit', 'Until the boss changes it for a rank'),
        num('society.defaultAccess.withdrawDaily', 'Staff can withdraw per day', -1, 10000000, '$', '0 = nothing, -1 = no limit'),
    } },
    { id = 'savings', label = 'Savings and repeating transfers', icon = 'piggy-bank', fields = {
        on('savings.enabled', 'Savings accounts'),
        field('number', 'savings.weeklyRate', 'Interest per week', nil, { min = 0, max = 100, unit = '%' }),
        num('savings.maxBalance', 'Interest is paid on up to', 0, 1000000000, '$'),
        num('savings.maxWeeklyInterest', 'Most interest per week', 0, 100000000, '$'),
        num('savings.maxAccounts', 'Savings accounts per player', 1, 10, 'x'),
        on('recurring.enabled', 'Repeating transfers'),
        num('recurring.maxPerPlayer', 'Repeating transfers per player', 1, 50, 'x'),
        num('recurring.minAmount', 'Smallest repeating transfer', 1, 1000000, '$'),
    } },
    { id = 'bills', label = 'Bills', icon = 'file-invoice-dollar', fields = {
        on('bills.enabled', 'Bills'),
        on('bills.own', 'Our own bills', 'Off: only bs_billing invoices'),
        on('bills.bsBilling', 'Show bs_billing invoices too', 'While it runs'),
        on('bills.importBsBilling', 'Bring bs_billing invoices over', 'With bs_billing stopped, once each', { restart = true }),
        on('bills.personal', 'People can bill as themselves', 'The money goes to their own bank'),
        on('bills.requireDuty', 'Only on duty for a job'),
        field('jobs', 'bills.jobs', 'Jobs that can send bills', 'Empty = every job with an account', { nilable = true }),
        num('bills.maxAmount', 'Biggest bill', 1, 100000000, '$'),
        num('bills.maxLines', 'Lines on one bill', 1, 30, 'x'),
        field('number', 'bills.distance', 'How close the other person must be', nil, { min = 1, max = 50, unit = 'm' }),
        num('bills.dueDays', 'Days to pay', 0, 365, 'days', '0 = no due date', { atMost = 'bills.maxDueDays' }),
        num('bills.maxDueDays', 'Most days to pay', 0, 365, 'days', nil, { atLeast = 'bills.dueDays' }),
        num('bills.remindCooldown', 'Minutes between reminders', 0, 1440, 'min'),
        field('select', 'bills.businessView', 'Who sees a business\'s bills', nil, { options = { { value = 'boss', label = 'Only the boss' }, { value = 'all', label = 'Everyone who works there' } } }),
        on('bills.priceEditor', 'Bosses change their price list', 'In /bill. Admins always can'),
    } },
    { id = 'wallet', label = 'Wallet', icon = 'wallet', fields = {
        on('wallet.enabled', 'Wallets'),
        num('wallet.slots', 'Slots', 1, 50, 'x', 'For wallets opened after this'),
        num('wallet.maxWeight', 'Most weight', 1, 100000, 'g'),
        on('wallet.starter', 'A free wallet for every new character'),
        on('wallet.cardsGoToWallet', 'New cards go into the wallet', 'When it has room'),
        field('items', 'wallet.items', 'What fits in it', nil),
    } },
    { id = 'bigdeposit', label = 'Big deposits at ATMs', icon = 'money-bill-wave', fields = {
        on('atm.bigDeposit.enabled', 'Limit cash deposits at ATMs', 'More than this: a warning to go to a bank'),
        num('atm.bigDeposit.max', 'Most cash at a time', 1, 100000000, '$'),
        on('atm.bigDeposit.alert', 'Tell the police', 'When someone keeps trying. Who gets it: Stolen card alerts'),
        num('atm.bigDeposit.tries', 'On which try', 1, 20),
        num('atm.bigDeposit.forget', 'Start counting again after', 1, 1440, 'min'),
        num('atm.bigDeposit.cooldown', 'Minutes between alerts for one person', 0, 1440, 'min'),
        field('text', 'atm.bigDeposit.code', 'Code', nil, { max = 12 }),
        field('text', 'atm.bigDeposit.title', 'Title', nil, { max = 48 }),
    } },
    { id = 'stolen', label = 'Stolen card alerts', icon = 'bell', fields = {
        on('cards.stolenAlert.enabled', 'Tell the police', 'When someone tries a card reported stolen'),
        num('cards.stolenAlert.chance', 'Chance', 1, 100, '%'),
        num('cards.stolenAlert.cooldown', 'Minutes between alerts for one card', 0, 1440, 'min'),
        field('select', 'cards.stolenAlert.provider', 'Send it with', nil, { options = { { value = 'auto', label = 'Pick by itself' }, { value = 'cd_dispatch', label = 'cd_dispatch' }, { value = 'sd-alerts', label = 'sd-alerts' }, { value = 'ps-dispatch', label = 'ps-dispatch' }, { value = 'none', label = 'Nothing' } } }),
        field('joblist', 'cards.stolenAlert.jobs', 'Who gets it', nil, { min = 1 }),
        field('text', 'cards.stolenAlert.code', 'Code', nil, { max = 12 }),
        field('text', 'cards.stolenAlert.title', 'Title', nil, { max = 48 }),
    } },
    { id = 'city', label = 'Government and taxes', icon = 'landmark', fields = {
        on('government.enabled', 'Government', 'Off: no office, no taxes, no city books'),
        field('map', 'government.jobs', 'Government jobs', 'With the lowest grade that gets in', { key = 'job', value = { type = 'int', label = 'Lowest grade', min = 0, max = 100 } }),
        field('joblist', 'government.departments', 'Departments', 'Can get a daily share of the taxes'),
        field('text', 'government.cityAccount', 'Treasury account', 'The account the taxes go to', { max = 50, ident = true, restart = true }),
        field('text', 'government.cityLabel', 'Treasury name', nil, { max = 40, restart = true }),
        field('text', 'government.stateLabel', 'State name', 'On the office\'s papers', { max = 40 }),
        on('government.salesTax', 'Sales tax', 'On things bought in shops'),
        on('government.billTax', 'Business tax on bills', 'Departments don\'t pay it'),
        on('government.weeklyTax', 'Vehicle and property tax', 'Once a week, Qbox only'),
        field('select', 'government.weeklyDay', 'Day of the weekly taxes', nil, { options = { { value = 0, label = 'Sunday' }, { value = 1, label = 'Monday' }, { value = 2, label = 'Tuesday' }, { value = 3, label = 'Wednesday' }, { value = 4, label = 'Thursday' }, { value = 5, label = 'Friday' }, { value = 6, label = 'Saturday' } } }),
        num('government.weeklyHour', 'Hour of the weekly taxes', 0, 23, 'o\'clock'),
        num('government.weeklySkipInactive', 'Skip people away for', 1, 365, 'days', 'They don\'t pay the weekly taxes'),
        field('jobs', 'government.taxExempt', 'Jobs without income tax', nil, { nilable = true, none = 'None' }),
        num('government.rateMax.income', 'Highest income tax', 0, 100, '%', 'The governor can\'t go above this'),
        num('government.rateMax.sales', 'Highest sales tax', 0, 100, '%'),
        num('government.rateMax.business', 'Highest business tax', 0, 100, '%'),
        num('government.rateMax.transfer', 'Highest transfer fee', 0, 100, '%'),
        num('government.rateMax.vehicle', 'Highest vehicle tax', 0, 100, '%', 'Per week, on the value'),
        num('government.rateMax.property', 'Highest property tax', 0, 100, '%', 'Per week, on the value'),
        on('economy.enabled', 'Use Blaze Economy', 'While it runs: tax rates, card and ATM fees'),
        on('economy.transferFee', 'Transfer fee', 'On money sent to other people'),
        num('economy.transferCap', 'Most one transfer fee can be', 0, 1000000, '$'),
    } },
    { id = 'office', label = 'Governor\'s Office', icon = 'building-flag', fields = {
        on('government.office.enabled', 'Governor\'s Office', 'Off: only the read-only City books'),
        on('government.office.taxes', 'Change tax rates', 'Off: no taxes from the bank at all'),
        num('government.office.rateHours', 'Hours between tax changes', 0, 720, 'hours', '0 = any time'),
        on('government.office.budgets', 'Daily department budgets', 'A share of the taxes for each department'),
        num('government.office.budgetHour', 'Budgets are paid at', 0, 23, 'o\'clock'),
        on('government.office.send', 'Send money to departments'),
        on('government.office.requests', 'Fund requests', 'Bosses ask on the pad in the office'),
        num('government.office.maxRequest', 'Biggest request', 1, 100000000, '$'),
        on('government.office.autoApprove', 'Approve small requests by themselves', 'The governor picks up to how much'),
        on('government.office.approvalForm', 'Approval form item', 'The signed paper, for whoever asked'),
        on('government.office.announcements', 'Announcements', 'Everyone online sees them'),
        num('government.office.announceMinutes', 'Minutes between announcements', 0, 1440, 'min'),
        on('government.office.money', 'City money page', 'Departments, businesses and jobs'),
        on('government.office.publicRates', 'Tax rates in the bank app', 'The governor can still hide them'),
    } },
    { id = 'notify', label = 'Notifications', icon = 'bell', fields = {
        on('notify.enabled', 'Notifications', 'Off: only answers to what someone just did'),
        on('notify.events.transfers', 'Money received', 'Transfers and repeating transfers'), on('notify.events.paychecks', 'Paychecks', 'Also payroll and bonuses'),
        on('notify.events.cards', 'Cards', 'Payments, and cards given, frozen or locked'), on('notify.events.bills', 'Bills', 'New, paid and cancelled bills, reminders'),
        on('notify.events.taxes', 'Taxes and fees'), on('notify.events.interest', 'Savings interest'), on('notify.events.shared', 'Shared accounts', 'What other people do in them'),
        on('notify.events.society', 'Department account', 'Bosses get a message for every move'), on('notify.events.other', 'Everything else', 'Also money moved by other scripts'),
        num('notify.minAmount', 'Smallest amount', 0, 100000000, '$', '0 = all of them'),
        field('select', 'notify.position', 'Where ox_lib shows them', 'With the bank closed. In the bank, players choose with /banknotify', { options = { { value = 'default', label = 'ox_lib\'s own place' }, { value = 'top', label = 'Top' }, { value = 'top-right', label = 'Top right' }, { value = 'top-left', label = 'Top left' },
            { value = 'bottom', label = 'Bottom' }, { value = 'bottom-right', label = 'Bottom right' }, { value = 'bottom-left', label = 'Bottom left' }, { value = 'center-right', label = 'Middle right' }, { value = 'center-left', label = 'Middle left' } } }),
    } },
    { id = 'logs', label = 'Logs', icon = 'clipboard-list', fields = {
        on('logs.enabled', 'Logs', 'Discord needs blaze_banking_webhook in server.cfg'),
        on('logs.console', 'Also in the server console'),
        num('logs.minAmount', 'Smallest cash or transfer to log', 0, 100000000, '$', '0 = all of them'),
        num('logs.bigAmount', 'Large amount', 0, 1000000000, '$', 'Gets its own line, also from other scripts. 0 = off'),
        on('logs.events.cash', 'Deposits and withdrawals'), on('logs.events.transfer', 'Transfers'), on('logs.events.paycheck', 'Collected paychecks'),
        on('logs.events.card', 'Cards'), on('logs.events.security', 'Stolen and locked cards, big ATM deposits'), on('logs.events.bill', 'Bills'),
        on('logs.events.society', 'Department: payroll, cards, ranks'), on('logs.events.account', 'Shared and savings accounts'), on('logs.events.prices', 'Price lists'), on('logs.events.government', 'Governor\'s Office'),
        on('logs.events.big', 'Large amounts'), on('logs.events.admin', 'What admins change'),
    } },
    { id = 'names', label = 'Commands and item names', icon = 'terminal', fields = {
        field('command', 'bills.command', 'Send a bill', nil, { restart = true }),
        field('command', 'bills.payCommand', 'Your open bills', nil, { restart = true }),
        field('command', 'society.command', 'Department account', 'Empty = no command', { restart = true, optional = true }),
        field('command', 'government.office.command', 'Governor\'s Office', 'Empty = no command', { restart = true, optional = true }),
        field('command', 'notify.command', 'Move and resize notifications', 'Empty = no command', { restart = true, optional = true }),
        field('item', 'government.office.formItem', 'Approval form item', nil),
        field('item', 'cards.personalItem', 'Bank card item', nil, { restart = true }),
        field('item', 'cards.deptItem', 'Department card item', nil, { restart = true }),
        field('item', 'paystubs.printItem', 'Pay stub item', 'Empty = no print button', { restart = true, optional = true }),
        field('item', 'wallet.item', 'Wallet item', nil, { restart = true }),
        on('renewedMultiJob', 'Renewed multijob', 'QBCore with Renewed\'s qb-phone only', { restart = true }),
    } },
    { id = 'hidden', hidden = true, fields = {
        field('flags', 'hiddenBranches', 'Branches turned off', nil),
    } },
}

---------------------------------------------------------------------------
-- Reading and writing Config
---------------------------------------------------------------------------
Config.colors = Config.colors or { color = false, accent = false, stripe = false }
Config.atm.extraModels = Config.atm.extraModels or {}
Config.hiddenBranches = Config.hiddenBranches or {}

local function copy(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
Settings.copy = copy

local fields, file = {}, {}
for _, s in ipairs(Settings.sections) do for _, f in ipairs(s.fields) do fields[f.path] = f f.section = s.id end end
function Settings.field(path) return type(path) == 'string' and fields[path] or nil end

local function parentOf(path)
    local at, key = Config, nil
    for part in path:gmatch('[^%.]+') do
        if key then
            if type(at[key]) ~= 'table' then at[key] = {} end
            at = at[key]
        end
        key = part
    end
    return at, key
end

local ownName -- Config.bankName is replaced by the name in use (Settings.brand)

local VALUES = { 100, 50, 20, 10, 5, 1 }
Settings.notes = VALUES

--- The value as the menu sees it. Banknotes become a list, "nothing" becomes false
function Settings.get(path)
    if path == 'bankName' then return ownName or false end
    local at, key = parentOf(path)
    local v, f = at[key], fields[path]
    if f.type == 'notes' then
        if not v then return false end
        local out = {}
        for _, n in ipairs(VALUES) do if v[n] then out[#out + 1] = { note = n, model = v[n].model, name = v[n].name } end end
        return out
    elseif f.type == 'jobs' then
        local out = {}
        for job, yes in pairs(v or {}) do if yes then out[#out + 1] = job end end
        table.sort(out)
        return out
    elseif f.type == 'bool' then
        if v == nil then return true end -- every switch counts as on unless it says false
        return v ~= false
    end
    if v == nil then return false end
    return copy(v)
end

--- Write a checked value into Config. Tables keep their identity: other files hold on to them.
local function write(path, v)
    local f = fields[path]
    if path == 'bankName' then ownName = v or nil return end
    if f.type == 'notes' and v then
        local t = {}
        for _, n in ipairs(v) do t[n.note] = { model = n.model, name = n.name } end
        v = t
    elseif f.type == 'jobs' then
        local t = {}
        for _, j in ipairs(v or {}) do t[j] = true end
        v = next(t) and t or nil
    end
    local at, key = parentOf(path)
    if type(at[key]) == 'table' and type(v) == 'table' then
        local t = at[key]
        for k in pairs(t) do t[k] = nil end
        for k, x in pairs(v) do t[k] = copy(x) end
    else
        at[key] = copy(v)
    end
end

--- What config.lua says
function Settings.fileValue(path) return copy(file[path]) end

--- Use a value (nil = back to config.lua)
function Settings.apply(path, value)
    if value == nil then
        write(path, copy(file[path]))
        Settings.changed[path] = nil
    else
        write(path, value)
        Settings.changed[path] = true
    end
    if path == 'bank' or path == 'bankName' or path:find('^colors%.') then Settings.brand() end
end

---------------------------------------------------------------------------
-- Checking a value (the server decides; the menu uses the same rules)
---------------------------------------------------------------------------
local function ident(v, max) return type(v) == 'string' and #v >= 1 and #v <= (max or 64) and v:match('^[%w_%-%.]+$') ~= nil end

local function text(v, max)
    if type(v) ~= 'string' then return nil end
    v = v:gsub('[<>%c]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if #v > (max or 64) then return nil, ('At most %d letters.'):format(max or 64) end
    return v
end

local function number(f, v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return nil, 'Enter a number.' end
    if f.type ~= 'number' then v = math.floor(v) else v = math.floor(v * 100 + 0.5) / 100 end
    if v < (f.min or 0) or v > (f.max or 1000000000) then return nil, ('Pick %s to %s.'):format(f.min or 0, f.max or 1000000000) end
    return v
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

local function nameList(v, min)
    if type(v) ~= 'table' or count(v) > 100 or #v ~= count(v) then return nil, 'That list is not right.' end
    local out, seen = {}, {}
    for _, x in ipairs(v) do
        if not ident(x) then return nil, ('"%s" is not a name the game uses.'):format(tostring(x):sub(1, 40)) end
        if not seen[x] then seen[x] = true out[#out + 1] = x end
    end
    if #out < (min or 0) then return nil, 'Pick at least one.' end
    return out
end

local function options(f) return type(f.options) == 'function' and f.options() or f.options or {} end
Settings.options = options

--- Returns the clean value, or nil and why not
function Settings.check(f, v)
    local t = f.type
    if f.optional and (v == nil or v == false or v == '') then return false end
    if t == 'bool' then
        if type(v) ~= 'boolean' then return nil, 'On or off.' end
        return v
    elseif t == 'int' or t == 'number' then
        return number(f, v)
    elseif t == 'text' then
        local out, err = text(v, f.max)
        if not out then return nil, err or 'Enter some text.' end
        if out == '' then return nil, 'Enter some text.' end
        if f.ident and not ident(out, f.max) then return nil, 'Only letters, numbers, - and _.' end
        return out
    elseif t == 'command' then
        v = type(v) == 'string' and v:gsub('^/', ''):lower() or ''
        if not v:match('^[%w_%-]+$') or #v < 2 or #v > 24 then return nil, 'A command is 2 to 24 letters or numbers, no spaces.' end
        return v
    elseif t == 'item' or t == 'model' then
        if not ident(v) then return nil, 'Only letters, numbers, - and _.' end
        return v
    elseif t == 'select' then
        for _, o in ipairs(options(f)) do if o.value == v then return v end end
        return nil, 'Pick one from the list.'
    elseif t == 'color' then
        if type(v) ~= 'string' or not v:match('^#%x%x%x%x%x%x$') then return nil, 'A colour looks like #1E8A3C.' end
        return v
    elseif t == 'look' then
        for _, l in ipairs(LOOKS) do if l.value == v then return v end end
        if type(v) ~= 'string' or not v:match('^#%x%x%x%x%x%x$') then return nil, 'Pick a look or a colour.' end
        return v
    elseif t == 'joblist' or t == 'jobs' or t == 'items' or t == 'models' then
        return nameList(v, f.min)
    elseif t == 'map' then
        if type(v) ~= 'table' or count(v) > 100 then return nil, 'That list is not right.' end
        local out = {}
        for k, x in pairs(v) do
            if not ident(k, 50) then return nil, ('"%s": only letters, numbers, - and _.'):format(tostring(k):sub(1, 40)) end
            local clean, err = Settings.check(f.value, x)
            if clean == nil then return nil, ('%s: %s'):format(k, err) end
            out[k] = clean
        end
        if count(out) < (f.min or 0) then return nil, 'Keep at least one.' end
        return out
    elseif t == 'flags' then
        if type(v) ~= 'table' or count(v) > 100 then return nil, 'That list is not right.' end
        local out = {}
        for k in pairs(v) do
            if type(k) ~= 'string' or #k > 40 or not k:match('^[%-%d:]+$') then return nil, 'That list is not right.' end
            out[k] = true
        end
        return out
    elseif t == 'notes' then
        if v == false then return false end
        if type(v) ~= 'table' or #v > #VALUES then return nil, 'That list is not right.' end
        local out, seen = {}, {}
        for _, n in ipairs(v) do
            local real = false
            for _, x in ipairs(VALUES) do if type(n) == 'table' and x == n.note then real = true end end
            if not real or seen[n.note] then return nil, 'That list is not right.' end
            local name = text(n.name, 24)
            if not ident(n.model) then return nil, ('$%d: that ped model is not right.'):format(n.note) end
            if not name or name == '' then return nil, ('$%d: the name is 1 to 24 letters.'):format(n.note) end
            seen[n.note] = true
            out[#out + 1] = { note = n.note, model = n.model, name = name:upper() }
        end
        return out
    elseif t == 'designs' then
        if type(v) ~= 'table' or #v < 1 or #v > 4 then return nil, 'Keep at least one design.' end
        local out, seen, known = {}, {}, { ember = true, night = true, coast = true, steel = true }
        for _, d in ipairs(v) do
            if type(d) ~= 'table' or not known[d.id] or seen[d.id] then return nil, 'That list is not right.' end
            local label = text(d.label, 24)
            local price = number({ type = 'int', min = 0, max = 1000000 }, d.price)
            if not label or label == '' then return nil, 'Every design needs a name.' end
            if not price then return nil, ('%s: the price is $0 to $1,000,000.'):format(label) end
            seen[d.id] = true
            out[#out + 1] = { id = d.id, label = label, price = price }
        end
        return out
    end
    return nil, 'Unknown setting.'
end

---------------------------------------------------------------------------
-- The bank's name and colours, ready for the scripts and the app
---------------------------------------------------------------------------
local labels = {} -- branch names as config.lua has them
for i, p in ipairs(Config.peds or {}) do labels[i] = p.label end

function Settings.brand()
    local id = Config.banks[Config.bank] and Config.bank or 'fleeca'
    local b = Config.banks[id] or { name = 'Fleeca' }
    local c = Config.colors
    Config.bankName = ownName or b.name
    for i, p in ipairs(Config.peds or {}) do -- "Fleeca · Legion Square" follows the chosen bank
        if labels[i] then p.label = labels[i]:gsub('^Fleeca · ', function() return Config.bankName .. ' · ' end) end
    end
    Config.brand = { id = id, name = Config.bankName, color = c.color or b.color, accent = c.accent or b.accent, stripe = c.stripe or b.stripe }
end

--- A branch from config.lua, by where it stands (its place in the list can change)
function Settings.branchKey(p) return ('%d:%d:%d'):format(math.floor(p.coords.x), math.floor(p.coords.y), math.floor(p.coords.z)) end

--- Every ATM prop: hashes for ox_target, names for the creator
function Settings.atmModels()
    local out = {}
    for _, m in ipairs(Config.atm.models) do out[#out + 1] = m end
    for _, m in ipairs(Config.atm.extraModels) do out[#out + 1] = joaat(m) end
    return out
end
function Settings.atmProps()
    local out, seen = {}, {}
    for _, list in ipairs({ (Config.creator or {}).atmProps or {}, Config.atm.extraModels }) do
        for _, m in ipairs(list) do if not seen[m] then seen[m] = true out[#out + 1] = m end end
    end
    return out
end

--- Wait until the saved settings are in (both sides)
function Settings.wait()
    local n = 0
    while not Settings.ready and n < 600 do Wait(50) n = n + 1 end
end

ownName = Config.bankName or nil
for path in pairs(fields) do file[path] = Settings.get(path) end
Settings.brand()
