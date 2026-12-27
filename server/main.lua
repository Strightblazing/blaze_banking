-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking by uShifty / Renewed Scripts (see NOTICE.md)
-- Accounts, transactions and the Renewed-Banking compatible exports. Same tables as Renewed-Banking
-- (bank_accounts_new, player_transactions), so a server can swap without losing anything.
local RES = GetCurrentResourceName()
local cachedAccounts = {}
local cachedPlayers = {}
local accountMeta = {}   -- [id] = { kind = 'shared'|'savings', label, goal, goalLabel, lastInterest }
local memberPerms = {}   -- [account][cid] = { deposit = bool, withdraw = bool }
local MAX_TRANS = 400    -- transactions kept per account (Renewed kept every one forever)
Bank = { accounts = cachedAccounts, players = cachedPlayers, meta = accountMeta, perms = memberPerms }

---------------------------------------------------------------------------
-- Who is doing it: while a player's request runs, every transaction it writes records that player ("Done by").
-- Every lib.callback of this resource runs as the player who sent it; exports that take a player do the same.
---------------------------------------------------------------------------
local actors = setmetatable({}, { __mode = 'k' }) -- [coroutine] = player source
function Bank.as(src, fn, ...)
    local co = coroutine.running()
    if not co or type(src) ~= 'number' or src <= 0 then return fn(...) end
    local prev = actors[co]
    actors[co] = src
    local res = table.pack(pcall(fn, ...))
    actors[co] = prev
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end
function Bank.actor()
    local co = coroutine.running()
    return co and actors[co] or nil
end

do
    local register = lib.callback.register
    lib.callback.register = function(name, fn)
        return register(name, function(src, ...) return Bank.as(src, fn, src, ...) end)
    end
end

--- Name and rank (in this account's job, if they have it) of a player
local function whoIs(src, account)
    local P = src and GetPlayerObject(src)
    if not P then return nil end
    local name = GetCharacterName(P)
    local job = GetJobInfo(P)
    local rank = job and job.name == account and job.gradeLabel or nil
    return name, rank
end
Bank.whoIs = whoIs

local function money(n) return ('$%s'):format(lib.math.groupdigits(math.floor(tonumber(n) or 0))) end
Bank.money = money

local function log(msg) print(('^5[%s]^7 %s'):format(RES, msg)) end

---------------------------------------------------------------------------
-- Tables
---------------------------------------------------------------------------
local createTables = {
    { query = "CREATE TABLE IF NOT EXISTS `bank_accounts_new` (`id` varchar(50) NOT NULL, `amount` int(11) DEFAULT 0, `transactions` longtext DEFAULT '[]', `auth` longtext DEFAULT '[]', `isFrozen` int(11) DEFAULT 0, `creator` varchar(50) DEFAULT NULL, PRIMARY KEY (`id`));" },
    { query = "CREATE TABLE IF NOT EXISTS `player_transactions` (`id` varchar(50) NOT NULL, `isFrozen` int(11) DEFAULT 0, `transactions` longtext DEFAULT '[]', PRIMARY KEY (`id`));" },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_meta` (
        `id` varchar(50) NOT NULL, `kind` varchar(16) NOT NULL DEFAULT 'shared', `label` varchar(64) NULL,
        `goal` int NULL, `goal_label` varchar(64) NULL, `last_interest` int NULL, PRIMARY KEY (`id`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_members` (
        `account` varchar(50) NOT NULL, `citizenid` varchar(50) NOT NULL, `can_deposit` tinyint NOT NULL DEFAULT 1,
        `can_withdraw` tinyint NOT NULL DEFAULT 1, PRIMARY KEY (`account`, `citizenid`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_cards` (
        `id` varchar(20) NOT NULL, `kind` varchar(10) NOT NULL DEFAULT 'personal', `account` varchar(50) NOT NULL,
        `holder` varchar(50) NOT NULL, `holder_name` varchar(64) NULL, `pin` varchar(64) NULL, `wrong_pins` tinyint NOT NULL DEFAULT 0,
        `frozen` tinyint NOT NULL DEFAULT 0, `status` varchar(16) NOT NULL DEFAULT 'active', `atm_limit` int NULL,
        `week_limit` int NULL, `allowed` text NULL, `purpose` varchar(64) NULL, `issued_by` varchar(50) NULL, `issued_by_name` varchar(64) NULL,
        `expires_at` int NULL, `created_at` int NOT NULL, `note` varchar(128) NULL, `design` varchar(16) NULL,
        PRIMARY KEY (`id`), INDEX `holder` (`holder`), INDEX `account` (`account`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_card_spend` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `card` varchar(20) NOT NULL, `amount` int NOT NULL, `what` varchar(96) NULL,
        `kind` varchar(16) NOT NULL DEFAULT 'charge', `created_at` int NOT NULL,
        PRIMARY KEY (`id`), INDEX `card` (`card`, `created_at`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_paystubs` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `citizenid` varchar(50) NOT NULL, `name` varchar(64) NULL, `job` varchar(50) NULL,
        `job_label` varchar(64) NULL, `grade_label` varchar(64) NULL, `kind` varchar(16) NOT NULL DEFAULT 'paycheck',
        `gross` int NOT NULL DEFAULT 0, `tax` int NOT NULL DEFAULT 0, `net` int NOT NULL DEFAULT 0, `paid_from` varchar(50) NULL,
        `issued_by` varchar(64) NULL, `note` varchar(160) NULL, `hours` decimal(8,2) NULL, `period` varchar(64) NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`), INDEX `cid` (`citizenid`, `created_at`), INDEX `job` (`job`, `created_at`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_recurring` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `citizenid` varchar(50) NOT NULL, `from_account` varchar(50) NOT NULL,
        `target` varchar(50) NOT NULL, `target_label` varchar(64) NULL, `amount` int NOT NULL, `every` varchar(8) NOT NULL DEFAULT 'week',
        `note` varchar(96) NULL, `next_run` int NOT NULL, `paused` tinyint NOT NULL DEFAULT 0, `fails` tinyint NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), INDEX `cid` (`citizenid`), INDEX `next` (`next_run`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_society` (
        `job` varchar(50) NOT NULL, `access` longtext NULL, `last_payroll` int NULL, `low_warn` int NULL, PRIMARY KEY (`job`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
    { query = [[CREATE TABLE IF NOT EXISTS `blaze_bank_society_log` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `job` varchar(50) NOT NULL, `citizenid` varchar(50) NULL, `name` varchar(64) NULL,
        `action` varchar(16) NOT NULL, `amount` int NOT NULL DEFAULT 0, `note` varchar(160) NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`), INDEX `job` (`job`, `created_at`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]] },
}
assert(MySQL.transaction.await(createTables), 'Failed to create tables')

---------------------------------------------------------------------------
-- Load
---------------------------------------------------------------------------
local function accountName(id)
    local m = accountMeta[id]
    if m and m.label and m.label ~= '' then return m.label end
    return GetSocietyLabel(id)
end
Bank.accountName = accountName

local function newAccount(id, amount, transactions, frozen, creator)
    return { id = id, type = locale('org'), name = accountName(id), frozen = frozen == true or frozen == 1, amount = amount or 0,
        transactions = transactions or {}, auth = {}, creator = creator }
end

CreateThread(function()
    Wait(500)
    -- the real Renewed-Banking folder must not run next to us (we answer its exports)
    local rbPath = GetResourcePath('Renewed-Banking')
    if rbPath and rbPath ~= '' and rbPath ~= GetResourcePath(RES) and GetResourceState('Renewed-Banking') == 'started' then
        print(('^1[%s]^7 Renewed-Banking is running too. Stop it (move it to [disabled]): blaze_banking replaces it.'):format(RES))
    end
    -- column added in 1.5.0
    local hasDesign = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'blaze_bank_cards' AND COLUMN_NAME = 'design']])
    if (tonumber(hasDesign) or 0) == 0 then MySQL.query.await('ALTER TABLE `blaze_bank_cards` ADD COLUMN `design` varchar(16) NULL') end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM blaze_bank_meta') or {}) do
        accountMeta[r.id] = { kind = r.kind, label = r.label, goal = r.goal, goalLabel = r.goal_label, lastInterest = r.last_interest }
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM blaze_bank_members') or {}) do
        memberPerms[r.account] = memberPerms[r.account] or {}
        memberPerms[r.account][r.citizenid] = { deposit = r.can_deposit == 1, withdraw = r.can_withdraw == 1 }
    end
    for _, v in pairs(MySQL.query.await('SELECT * FROM bank_accounts_new', {}) or {}) do
        local auth = json.decode(v.auth) or {}
        cachedAccounts[v.id] = newAccount(v.id, v.amount, json.decode(v.transactions) or {}, v.isFrozen, v.creator)
        for k = 1, #auth do cachedAccounts[v.id].auth[auth[k]] = true end
    end
    local jobs, gangs = GetFrameworkGroups()
    local query = {}
    local function addCachedAccount(group)
        cachedAccounts[group] = newAccount(group, 0, {}, false, nil)
        query[#query + 1] = { 'INSERT INTO bank_accounts_new (id, amount, transactions, auth, isFrozen, creator) VALUES (?, 0, ?, ?, 0, NULL)', { group, '[]', '[]' } }
    end
    for job in pairs(jobs) do if not cachedAccounts[job] then addCachedAccount(job) end end
    for gang in pairs(gangs or {}) do if not cachedAccounts[gang] then addCachedAccount(gang) end end
    if #query >= 1 then MySQL.transaction.await(query) end
    Bank.ready = true
    TriggerEvent('blaze_banking:server:ready')
end)

function UpdatePlayerAccount(cid)
    if not cid then return end
    local account = MySQL.query.await('SELECT * FROM player_transactions WHERE id = ?', { cid }) or {}
    local shared = MySQL.query.await('SELECT id FROM bank_accounts_new WHERE auth LIKE ?', { '%' .. cid .. '%' }) or {}
    cachedPlayers[cid] = {
        isFrozen = account[1] and account[1].isFrozen == 1 or false,
        transactions = #account > 0 and (json.decode(account[1].transactions) or {}) or {},
        accounts = {},
    }
    for k = 1, #shared do
        local acc = cachedAccounts[shared[k].id]
        if acc and acc.auth[cid] then cachedPlayers[cid].accounts[#cachedPlayers[cid].accounts + 1] = shared[k].id end
    end
    return true
end

local function ensurePlayer(cid)
    if cid and not cachedPlayers[cid] then UpdatePlayerAccount(cid) end
    return cachedPlayers[cid]
end
Bank.ensurePlayer = ensurePlayer

---------------------------------------------------------------------------
-- Transactions
---------------------------------------------------------------------------
local function genTransactionID()
    return (string.gsub('xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx', '[xy]', function(c)
        return string.format('%x', c == 'x' and math.random(0, 0xf) or math.random(8, 0xb))
    end))
end

local function sanitizeMessage(message)
    if type(message) ~= 'string' then message = tostring(message) end
    message = message:gsub('[<>]', ''):sub(1, 160)
    return message
end
Bank.clean = sanitizeMessage

local function trim(list)
    while #list > MAX_TRANS do list[#list] = nil end
end

--- Renewed-Banking's handleTransaction, plus an optional category (paycheck, bonus, card, bill, fee, interest, transfer, cash, payroll)
---------------------------------------------------------------------------
-- Every balance change is written to the history. A change waits a moment (AUTO_WAIT); if whoever made it writes its own
-- transaction for it in that time (our code always does, and so do scripts written for Renewed-Banking), that one is
-- kept. Whatever is left unexplained is written as a plain deposit / withdrawal naming the script that did it.
---------------------------------------------------------------------------
local AUTO_WAIT = 3000
local pending = {} -- see flushAuto
local flushing = false -- true while writing an automatic line (it explains nothing)
local forcedBy -- { name, rank } for the automatic line being written
local handleTransaction -- forward

local SCRIPT_NAMES = {
    blaze_bossmenu = 'Boss menu', qbx_management = 'Boss menu', qbx_core = 'City', blaze_economy = 'Blaze Economy',
    blaze_medical = 'Blaze Medical', blaze_fuel = 'Blaze Fuel', blaze_mechanic = 'Blaze Mechanic', lation_shops = 'Shops',
}
local function scriptName(res)
    if not res or res == '' or res == RES then return Config.bankName end
    return SCRIPT_NAMES[res] or res
end

local function guessCategory(text)
    text = (text or ''):lower()
    if text:find('paycheck') or text:find('salary') then return 'paycheck' end
    if text:find('bill') or text:find('invoice') then return 'bill' end
    if text:find('fuel') or text:find('shop') or text:find('store') or text:find('purchase') or text:find('bought') then return 'spending' end
    if text:find('fee') or text:find('tax') then return 'fee' end
end

local function accountLabel(account)
    if cachedAccounts[account] then return cachedAccounts[account].name or account end
    return GetNameByCid and GetNameByCid(account) or account
end

-- [account] = { moved = signed sum of balance changes, logged = signed sum of transactions written, reasons, who }
local function flushAuto(account)
    local p = pending[account]
    pending[account] = nil
    if not p or p.moved == 0 then return end
    local left = p.moved - p.logged
    -- only the part of the move nobody explained, and never more than was moved
    if left == 0 or (left > 0) ~= (p.moved > 0) then return end
    if math.abs(left) > math.abs(p.moved) then left = p.moved end
    local amount = math.abs(left)
    local isIn = left > 0
    local reason = #p.reasons > 0 and table.concat(p.reasons, ', ') or nil
    local title = (isIn and 'Deposit' or 'Withdrawal') .. (reason and (' · ' .. reason) or '')
    local message = reason and ('%s (%s)'):format(reason, p.who) or ('By %s'):format(p.who)
    local label = accountLabel(account)
    flushing = true
    forcedBy = p.by and { p.by, p.byRank } or nil
    handleTransaction(account, title:sub(1, 64), amount, message, isIn and p.who or label, isIn and label or p.who, isIn and 'deposit' or 'withdraw', nil,
        guessCategory(reason))
    flushing = false
    forcedBy = nil
end

local function entry(account)
    local p = pending[account]
    if not p then
        p = { moved = 0, logged = 0, reasons = {} }
        pending[account] = p
        SetTimeout(AUTO_WAIT, function() flushAuto(account) end)
    end
    return p
end

--- Note a balance change that may not have a transaction yet. signed: + in, - out.
function Bank.autoLog(account, signed, reason, who, bySrc)
    signed = math.floor(tonumber(signed) or 0)
    if not account or signed == 0 or Config.autoHistory == false then return end
    local p = entry(account)
    p.moved = p.moved + signed
    p.who = p.who or who or Config.bankName
    if not p.by then
        local s = tonumber(bySrc) or Bank.actor()
        if s then p.by, p.byRank = whoIs(s, account)
        elseif type(bySrc) == 'string' and bySrc ~= '' then p.by = sanitizeMessage(bySrc):sub(1, 48) end
    end
    if type(reason) == 'string' and reason ~= '' and #p.reasons < 3 then p.reasons[#p.reasons + 1] = sanitizeMessage(reason):sub(1, 40) end
end

--- A transaction explains a balance change made just before or just after it
local function explain(account, amount, transType)
    if flushing or Config.autoHistory == false then return end
    local p = entry(account)
    p.logged = p.logged + (transType == 'deposit' and amount or -amount)
end

handleTransaction = function(account, title, amount, message, issuer, receiver, transType, transID, category)
    if type(account) ~= 'string' then return print(locale('err_trans_account', account)) end
    if type(title) ~= 'string' then return print(locale('err_trans_title', title)) end
    if type(amount) ~= 'number' then return print(locale('err_trans_amount', amount)) end
    if type(message) ~= 'string' then return print(locale('err_trans_message', message)) end
    if type(issuer) ~= 'string' then return print(locale('err_trans_issuer', issuer)) end
    if type(receiver) ~= 'string' then return print(locale('err_trans_receiver', receiver)) end
    if type(transType) ~= 'string' then return print(locale('err_trans_type', transType)) end
    if transID and type(transID) ~= 'string' then return print(locale('err_trans_transID', transID)) end

    local transaction = {
        trans_id = transID or genTransactionID(),
        title = title,
        amount = amount,
        trans_type = transType,
        receiver = receiver,
        message = sanitizeMessage(message),
        issuer = issuer,
        time = os.time(),
        category = type(category) == 'string' and category or nil,
    }
    if forcedBy then
        transaction.by, transaction.byRank = forcedBy[1], forcedBy[2]
    else
        transaction.by, transaction.byRank = whoIs(Bank.actor(), account)
    end
    transaction.source = GetInvokingResource() and GetInvokingResource() ~= RES and scriptName(GetInvokingResource()) or nil
    if cachedAccounts[account] then
        local list = cachedAccounts[account].transactions
        table.insert(list, 1, transaction) trim(list)
        local transactions = json.encode(list)
        MySQL.prepare('INSERT INTO bank_accounts_new (id, transactions) VALUES (?, ?) ON DUPLICATE KEY UPDATE transactions = ?', { account, transactions, transactions })
    else
        local p = ensurePlayer(account)
        if not p then print(locale('invalid_account', account)) return transaction end
        table.insert(p.transactions, 1, transaction) trim(p.transactions)
        local transactions = json.encode(p.transactions)
        MySQL.prepare('INSERT INTO player_transactions (id, transactions) VALUES (?, ?) ON DUPLICATE KEY UPDATE transactions = ?', { account, transactions, transactions })
    end
    explain(account, amount, transType)
    local told, err = pcall(Alerts.transaction, account, transaction, Bank.actor()) -- a message must never break a payment
    if not told then print(('^3[blaze_banking]^7 notification failed: %s'):format(err)) end
    TriggerEvent('blaze_banking:server:transaction', account, transaction)
    return transaction
end
Bank.transaction = handleTransaction
exports('handleTransaction', handleTransaction)

---------------------------------------------------------------------------
-- Society / shared account money (Renewed-Banking exports)
---------------------------------------------------------------------------
function GetAccountMoney(account)
    if not cachedAccounts[account] then return false end
    return cachedAccounts[account].amount
end
exports('getAccountMoney', GetAccountMoney)

local function updateBalance(account)
    MySQL.prepare('UPDATE bank_accounts_new SET amount = ? WHERE id = ?', { cachedAccounts[account].amount, account })
end

--- reason (optional): shown in the history when the caller doesn't write its own transaction
--- by (optional): the player's server id (or a name) who did it, shown as "Done by"
function AddAccountMoney(account, amount, reason, by)
    amount = tonumber(amount)
    if not cachedAccounts[account] or not amount then return false end
    cachedAccounts[account].amount = cachedAccounts[account].amount + math.floor(amount)
    updateBalance(account)
    Bank.autoLog(account, math.floor(amount), type(reason) == 'string' and reason or nil, scriptName(GetInvokingResource()), by)
    return true
end
exports('addAccountMoney', AddAccountMoney)

function RemoveAccountMoney(account, amount, reason, by)
    amount = tonumber(amount)
    if not cachedAccounts[account] or not amount then return false end
    if cachedAccounts[account].amount < amount then return false end
    cachedAccounts[account].amount = cachedAccounts[account].amount - math.floor(amount)
    updateBalance(account)
    Bank.autoLog(account, -math.floor(amount), type(reason) == 'string' and reason or nil, scriptName(GetInvokingResource()), by)
    return true
end
exports('removeAccountMoney', RemoveAccountMoney)

function GetJobAccount(jobName)
    if type(jobName) ~= 'string' or jobName == '' then error('Invalid job name: expected a non-empty string') end
    return cachedAccounts[jobName]
end
exports('GetJobAccount', GetJobAccount)

local function CreateJobAccount(job, initialBalance)
    if type(job) ~= 'table' or type(job.name) ~= 'string' or job.name == '' then error('Invalid job: expected { name, label }') end
    if cachedAccounts[job.name] then return cachedAccounts[job.name] end
    cachedAccounts[job.name] = newAccount(job.name, tonumber(initialBalance) or 0, {}, false, nil)
    cachedAccounts[job.name].name = job.label or job.name
    MySQL.insert.await('INSERT INTO bank_accounts_new (id, amount, transactions, auth, isFrozen, creator) VALUES (?, ?, ?, ?, 0, NULL)',
        { job.name, cachedAccounts[job.name].amount, '[]', '[]' })
    return cachedAccounts[job.name]
end
exports('CreateJobAccount', CreateJobAccount)
Bank.createJobAccount = CreateJobAccount

local function getAccountTransactions(account)
    if cachedAccounts[account] then return cachedAccounts[account].transactions end
    local p = ensurePlayer(account)
    return p and p.transactions or false
end
exports('getAccountTransactions', getAccountTransactions)

---------------------------------------------------------------------------
-- Members of shared accounts
---------------------------------------------------------------------------
local function saveAuth(account)
    local auth = {}
    for k in pairs(cachedAccounts[account].auth) do auth[#auth + 1] = k end
    MySQL.update('UPDATE bank_accounts_new SET auth = ? WHERE id = ?', { json.encode(auth), account })
end

local function addAccountMember(account, member, perms)
    if not account or not member or not cachedAccounts[account] then return false end
    local Player2 = GetPlayerObjectFromID(member)
    local targetCID = Player2 and GetIdentifier(Player2) or member
    if cachedAccounts[account].auth[targetCID] then return true end
    cachedAccounts[account].auth[targetCID] = true
    local p = cachedPlayers[targetCID]
    if p then p.accounts[#p.accounts + 1] = account end
    saveAuth(account)
    perms = perms or { deposit = true, withdraw = true }
    memberPerms[account] = memberPerms[account] or {}
    memberPerms[account][targetCID] = perms
    MySQL.insert('INSERT INTO blaze_bank_members (account, citizenid, can_deposit, can_withdraw) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE can_deposit = VALUES(can_deposit), can_withdraw = VALUES(can_withdraw)',
        { account, targetCID, perms.deposit and 1 or 0, perms.withdraw and 1 or 0 })
    return true
end
exports('addAccountMember', addAccountMember)

local function removeAccountMember(account, member)
    if not cachedAccounts[account] then return false end
    local Player2 = GetPlayerObjectFromID(member)
    local targetCID = Player2 and GetIdentifier(Player2) or member
    cachedAccounts[account].auth[targetCID] = nil
    local p = cachedPlayers[targetCID]
    if p then
        for k = #p.accounts, 1, -1 do if p.accounts[k] == account then table.remove(p.accounts, k) end end
    end
    if memberPerms[account] then memberPerms[account][targetCID] = nil end
    MySQL.update('DELETE FROM blaze_bank_members WHERE account = ? AND citizenid = ?', { account, targetCID })
    saveAuth(account)
    return true
end
exports('removeAccountMember', removeAccountMember)

--- Renewed-Banking's changeAccountName renamed the account id. Here it only changes the display name.
local function updateAccountName(account, newName)
    if not account or not newName or not cachedAccounts[account] then return false end
    newName = sanitizeMessage(newName):sub(1, 40)
    accountMeta[account] = accountMeta[account] or { kind = 'shared' }
    accountMeta[account].label = newName
    cachedAccounts[account].name = newName
    MySQL.insert('INSERT INTO blaze_bank_meta (id, kind, label) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE label = VALUES(label)',
        { account, accountMeta[account].kind or 'shared', newName })
    return true
end
exports('changeAccountName', updateAccountName)

---------------------------------------------------------------------------
-- Society access per grade (Society funds screen). Bosses always have full access.
---------------------------------------------------------------------------
local societyAccess = {} -- [job] = { [grade] = { view, deposit, withdrawDaily } }
Bank.societyAccess = societyAccess
CreateThread(function()
    for _, r in ipairs(MySQL.query.await('SELECT job, access FROM blaze_bank_society') or {}) do
        societyAccess[r.job] = json.decode(r.access or '{}') or {}
    end
end)

function Bank.gradeAccess(job, grade)
    local a = societyAccess[job] and societyAccess[job][tostring(grade)]
    local d = Config.society.defaultAccess
    if not a then return { view = d.view, deposit = d.deposit, withdrawDaily = d.withdrawDaily } end
    return a
end

--- Withdrawn today from a society by this citizen (society log)
function Bank.withdrawnToday(job, cid)
    local since = os.time() - (os.time() % 86400)
    return MySQL.scalar.await("SELECT COALESCE(SUM(amount), 0) FROM blaze_bank_society_log WHERE job = ? AND citizenid = ? AND action IN ('withdraw','transfer') AND created_at >= ?",
        { job, cid, since }) or 0
end

function Bank.societyLog(job, cid, name, action, amount, note)
    MySQL.insert('INSERT INTO blaze_bank_society_log (job, citizenid, name, action, amount, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { job, cid, name, action, math.floor(amount or 0), note and tostring(note):sub(1, 160) or nil, os.time() })
end

---------------------------------------------------------------------------
-- What a player can see and do: the account list for the app
---------------------------------------------------------------------------
--- Access to one account: { view, deposit, withdraw, withdrawLeft (nil = no limit), role, kind }
function Bank.access(src, account)
    local Player = GetPlayerObject(src)
    if not Player then return end
    local cid = GetIdentifier(Player)
    -- at an ATM, the inserted card + PIN opens the card's account (even someone else's)
    local s = Sessions and Sessions[src]
    if s and s.atm and s.account then
        if s.account ~= account then return end
        local m = Bank.meta[account]
        return { view = true, deposit = true, withdraw = true, role = 'card', kind = cachedAccounts[account] and (m and m.kind or 'shared') or 'personal' }
    end
    if account == cid then return { view = true, deposit = true, withdraw = true, role = 'owner', kind = 'personal' } end
    local acc = cachedAccounts[account]
    if not acc then return end
    local meta = accountMeta[account]
    if acc.auth[cid] then
        local owner = acc.creator == cid
        local perm = (memberPerms[account] or {})[cid] or { deposit = true, withdraw = true }
        return { view = true, deposit = owner or perm.deposit, withdraw = owner or perm.withdraw, role = owner and 'owner' or 'member',
            kind = meta and meta.kind or 'shared' }
    end
    -- job / gang society
    for _, j in ipairs(GetJobs(Player)) do
        if j.name == account then
            if IsBoss(src, account) then return { view = true, deposit = true, withdraw = true, role = 'boss', kind = 'society' } end
            local a = Bank.gradeAccess(account, j.grade)
            if not a.view then return end
            local daily = tonumber(a.withdrawDaily) or 0
            local left = daily < 0 and nil or math.max(0, daily - Bank.withdrawnToday(account, cid))
            return { view = true, deposit = a.deposit, withdraw = daily ~= 0 and (left == nil or left > 0), withdrawLeft = left, role = 'staff', kind = 'society' }
        end
    end
    local gang = GetGang(Player)
    if gang and gang == account and IsGangAuth(Player, gang) then
        return { view = true, deposit = true, withdraw = true, role = 'boss', kind = 'gang' }
    end
end

local function accountView(id, acc, access)
    local meta = accountMeta[id] or {}
    local members = 0
    for _ in pairs(acc.auth) do members = members + 1 end
    return {
        id = id, number = id, name = acc.name, kind = access.kind, role = access.role, balance = acc.amount, frozen = acc.frozen,
        canDeposit = access.deposit, canWithdraw = access.withdraw, withdrawLeft = access.withdrawLeft, members = members,
        goal = meta.goal, goalLabel = meta.goalLabel, lastInterest = meta.lastInterest,
        -- society and gang history is only shown on the society screen (Transactions tab), never in personal Activity
        transactions = (access.kind == 'society' or access.kind == 'gang') and {} or acc.transactions,
    }
end

--- Frozen by an admin (/bankadmin): money can come in, nobody takes any out at the bank
function Bank.isFrozen(account)
    local acc = cachedAccounts[account]
    if acc then return acc.frozen == true end
    local p = ensurePlayer(account)
    return p ~= nil and p.isFrozen == true
end

function Bank.getAccounts(src)
    local Player = GetPlayerObject(src)
    local cid = GetIdentifier(Player)
    local p = ensurePlayer(cid)
    local funds = GetFunds(Player)
    local list = { {
        id = cid, number = cid, name = GetCharacterName(Player), kind = 'personal', role = 'owner', balance = funds.bank,
        frozen = p.isFrozen, canDeposit = true, canWithdraw = true, transactions = p.transactions,
    } }
    local seen = { [cid] = true }
    local function add(id)
        if seen[id] or not cachedAccounts[id] then return end
        local a = Bank.access(src, id)
        if a and a.view then seen[id] = true list[#list + 1] = accountView(id, cachedAccounts[id], a) end
    end
    for _, id in ipairs(p.accounts) do add(id) end
    for _, j in ipairs(GetJobs(Player)) do add(j.name) end
    local gang = GetGang(Player)
    if gang and gang ~= 'none' then add(gang) end
    return list, funds.cash
end

---------------------------------------------------------------------------
-- Renewed-Banking compatibility: answer exports['Renewed-Banking'] and its events
---------------------------------------------------------------------------
function ExportHandler(resource, name, cb)
    AddEventHandler(('__cfx_export_%s_%s'):format(resource, name), function(setCB) setCB(cb) end)
end

for name, fn in pairs({
    handleTransaction = handleTransaction, getAccountMoney = GetAccountMoney, addAccountMoney = AddAccountMoney,
    removeAccountMoney = RemoveAccountMoney, GetJobAccount = GetJobAccount, CreateJobAccount = CreateJobAccount,
    addAccountMember = addAccountMember, removeAccountMember = removeAccountMember, getAccountTransactions = getAccountTransactions,
    changeAccountName = updateAccountName,
}) do ExportHandler('Renewed-Banking', name, fn) end

---------------------------------------------------------------------------
-- /givecash (from Renewed-Banking)
---------------------------------------------------------------------------
lib.addCommand('givecash', {
    help = 'Give cash to a player next to you',
    params = { { name = 'target', type = 'playerId', help = locale('cmd_plyr_id') }, { name = 'amount', type = 'number', help = locale('cmd_amount') } },
}, function(source, args)
    local Player = GetPlayerObject(source)
    local iPlayer = GetPlayerObject(args.target)
    if not Player then return end
    if not iPlayer or args.target == source then return Notify(source, { description = locale('unknown_player', args.target), type = 'error' }) end
    if IsDead(Player) then return Notify(source, { description = locale('dead'), type = 'error' }) end
    if #(GetEntityCoords(GetPlayerPed(source)) - GetEntityCoords(GetPlayerPed(args.target))) > 10.0 then return Notify(source, { description = locale('too_far_away'), type = 'error' }) end
    local amount = math.floor(args.amount or 0)
    if amount < 1 then return Notify(source, { description = locale('invalid_amount', 'give'), type = 'error' }) end
    if RemoveMoney(Player, amount, 'cash', 'givecash') then
        AddMoney(iPlayer, amount, 'cash', 'givecash')
        Notify(source, { description = ('You gave %s %s'):format(GetCharacterName(iPlayer), money(amount)), type = 'success' })
        Notify(args.target, { description = ('%s gave you %s'):format(GetCharacterName(Player), money(amount)), type = 'success' })
    else
        Notify(source, { description = locale('not_enough_money'), type = 'error' })
    end
end)

Bank.addMember, Bank.removeMember, Bank.rename = addAccountMember, removeAccountMember, updateAccountName
