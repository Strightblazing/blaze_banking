-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking (see NOTICE.md)
-- The app: one data call, one action call. Every action re-checks access on the server.
Actions = {}
DataHooks = {}      -- function(src, data, ctx): modules add their part of the app data
Sessions = {}       -- [src] = { atm = bool, card = cardId?, account = id?, branch = index? }
local money = Bank.money

local function cidOf(src)
    local P = GetPlayerObject(src)
    return P and GetIdentifier(P), P
end
Bank.cidOf = cidOf

--- Full app data for a player
function Bank.getData(src)
    local cid, Player = cidOf(src)
    if not Player then return end
    local s = Sessions[src] or {}
    local accounts, cash = Bank.getAccounts(src)
    if s.atm and s.account then
        -- ATM with a card: only the card's account (it may belong to someone else: the card + PIN is the key)
        accounts = { Cards.sessionAccountView(src, s) }
    end
    local job = GetJobInfo(Player) or {}
    local d = {
        bankName = Config.bankName, currency = Config.currency, atm = s.atm == true, branch = s.branchLabel,
        player = { cid = cid, name = GetCharacterName(Player), job = job.label, grade = job.gradeLabel, cash = cash },
        accounts = accounts, economy = Econ.summary(),
        features = {
            cards = Cards.on(), stubs = Config.paystubs.enabled, savings = Config.savings.enabled,
            recurring = Config.recurring.enabled, bills = Config.bills.enabled ~= false and (Config.bills.own ~= false or GetResourceState('bs_billing') == 'started'),
            printStub = ItemExists(Config.paystubs.printItem), canCreate = s.canCreate == true, atmSounds = Config.atm.sounds ~= false,
        },
        categories = Config.cards.categories,
    }
    for _, hook in ipairs(DataHooks) do
        local ok, err = pcall(hook, src, d, { cid = cid, Player = Player, session = s })
        if not ok then print(('^1[blaze_banking]^7 data hook: %s'):format(err)) end
    end
    return d
end

lib.callback.register('blaze_banking:server:getData', function(src) return Bank.getData(src) end)

local busy = {}
lib.callback.register('blaze_banking:server:action', function(src, name, data)
    local fn = Actions[name]
    if type(fn) ~= 'function' then return { ok = false, msg = 'Unknown action.' } end
    local s = Sessions[src]
    if not s then return { ok = false, msg = 'Go to a bank or an ATM first.' } end
    if s.atm and not s.card and Cards.on() and Config.cards.requireCardAtAtm then return { ok = false, msg = 'Insert your card first.' } end
    if busy[src] then return { ok = false, msg = 'One moment…' } end
    busy[src] = true
    local ok, res, msg, extra = pcall(fn, src, type(data) == 'table' and data or {})
    busy[src] = nil
    if not ok then
        print(('^1[blaze_banking]^7 action %s failed: %s'):format(name, res))
        return { ok = false, msg = 'Something went wrong.' }
    end
    if res == true then Logs.app(src, name, type(data) == 'table' and data or {}, msg, extra) end
    return { ok = res == true, msg = msg, extra = extra, data = res == true and Bank.getData(src) or nil }
end)

AddEventHandler('playerDropped', function() Sessions[source] = nil busy[source] = nil end)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function amountOf(v)
    local n = tonumber(v)
    if not n or n ~= n or n < 1 or n > 1e9 then return end
    return math.floor(n)
end
Bank.amountOf = amountOf

local function note(v, fallback)
    if type(v) ~= 'string' or v:gsub('%s', '') == '' then return fallback end
    return Bank.clean(v):sub(1, 96)
end
Bank.note = note

local function atmCheck(src, account)
    local s = Sessions[src]
    if s and s.atm and s.account and s.account ~= account then return false end
    return true
end

--- Balance of an account: society/shared by id, personal by citizen ID (online or offline)
local function balanceOf(_, account)
    if Bank.accounts[account] then return Bank.accounts[account].amount or 0 end
    return GetBankByCid(account) or 0
end
Bank.balanceOf = balanceOf

--- Take money out of an account (society/shared or personal by citizen ID). Returns true when taken.
local function takeFrom(_, account, amount, reason)
    if Bank.isFrozen(account) then return false end
    if Bank.accounts[account] then return RemoveAccountMoney(account, amount) end
    return RemoveBankByCid(account, amount, reason)
end
Bank.takeFrom = takeFrom

local function putInto(_, account, amount, reason)
    if Bank.accounts[account] then return AddAccountMoney(account, amount) end
    return AddBankByCid(account, amount, reason)
end
Bank.putInto = putInto

local function logSociety(src, account, action, amount, text)
    local a = Bank.access(src, account)
    if a and (a.kind == 'society' or a.kind == 'gang') then
        local cid, P = cidOf(src)
        Bank.societyLog(account, cid, GetCharacterName(P), action, amount, text)
    end
end

--- Resolve a transfer target: own account id, society/shared account id, server ID or citizen ID
local function resolveTarget(src, to)
    to = type(to) == 'string' and to:gsub('^%s+', ''):gsub('%s+$', '') or tostring(to or '')
    if to == '' then return end
    if Bank.accounts[to] then return { kind = 'account', id = to, label = Bank.accounts[to].name } end
    local sid = tonumber(to)
    if sid and GetPlayerName(sid) then
        local P2 = GetPlayerObject(sid)
        if P2 then return { kind = 'player', id = GetIdentifier(P2), label = GetCharacterName(P2), src = sid } end
    end
    local P2 = GetPlayerObjectFromID(to)
    if P2 then return { kind = 'player', id = GetIdentifier(P2), label = GetCharacterName(P2), src = GetSource(P2) } end
    local name = GetNameByCid(to:upper())
    if name and name ~= to:upper() then return { kind = 'player', id = to:upper(), label = name, offline = true } end
end
Bank.resolveTarget = resolveTarget

---------------------------------------------------------------------------
-- Deposit / withdraw / transfer
---------------------------------------------------------------------------
Actions.deposit = function(src, data)
    local amount, account = amountOf(data.amount), data.account
    if not amount then return false, locale('invalid_amount', 'deposit') end
    local a = Bank.access(src, account)
    if not a or not a.deposit then return false, 'You can\'t deposit into this account.' end
    if not atmCheck(src, account) then return false, 'This card is for another account.' end
    local cid, P = cidOf(src)
    if (Sessions[src] or {}).atm and (GetFunds(P).cash or 0) >= amount then
        local why, extra = Stolen.bigDeposit(src, amount)
        if why then return false, why, extra end
    end
    local name = GetCharacterName(P)
    local text = note(data.note, ('%s deposited %s'):format(name, money(amount)))
    if not RemoveMoney(P, amount, 'cash', 'bank deposit') then return false, locale('not_enough_money') end
    putInto(src, account, amount, 'bank deposit')
    Bank.transaction(account, 'Cash deposit', amount, text, name, Bank.accounts[account] and Bank.accounts[account].name or name, 'deposit', nil, 'cash')
    logSociety(src, account, 'deposit', amount, text)
    return true, ('Deposited %s'):format(money(amount))
end

Actions.withdraw = function(src, data)
    local amount, account = amountOf(data.amount), data.account
    if not amount then return false, locale('invalid_amount', 'withdraw') end
    local a = Bank.access(src, account)
    if not a or not a.withdraw then return false, 'You can\'t withdraw from this account.' end
    if Bank.isFrozen(account) then return false, 'This account is frozen. Ask the bank about it.' end
    if a.withdrawLeft and amount > a.withdrawLeft then return false, ('Your rank can withdraw %s more today.'):format(money(a.withdrawLeft)) end
    if not atmCheck(src, account) then return false, 'This card is for another account.' end
    local s = Sessions[src] or {}
    local fee = 0
    if s.atm then
        local ok, why = Cards.atmAllowance(s.card, amount)
        if not ok then return false, why end
        fee = Econ.atmFee() or 0
    end
    local cid, P = cidOf(src)
    local name = GetCharacterName(P)
    if balanceOf(src, account) < amount + fee then return false, locale('not_enough_money') end
    if not takeFrom(src, account, amount + fee, 'bank withdrawal') then return false, locale('not_enough_money') end
    AddMoney(P, amount, 'cash', 'bank withdrawal')
    local text = note(data.note, s.atm and ('ATM · %s'):format(s.branchLabel or 'cash machine') or ('%s withdrew %s'):format(name, money(amount)))
    Bank.transaction(account, s.atm and 'ATM withdrawal' or 'Cash withdrawal', amount, text, Bank.accounts[account] and Bank.accounts[account].name or name, name, 'withdraw', nil, 'cash')
    if fee > 0 then
        Bank.transaction(account, 'ATM fee', fee, 'ATM fee', Bank.accounts[account] and Bank.accounts[account].name or name, Config.bankName, 'withdraw', nil, 'fee')
    end
    if s.atm and s.card then Cards.recordSpend(s.card, amount, 'ATM withdrawal', 'atm') end
    logSociety(src, account, 'withdraw', amount, text)
    return true, ('Withdrew %s'):format(money(amount))
end

--- Core transfer used by the app and repeating transfers. from must already be allowed.
--- Returns ok, message, { fee, label }
function Bank.transfer(src, from, to, amount, text, opts)
    opts = opts or {}
    local cid, P = cidOf(src)
    local name = GetCharacterName(P)
    local target = type(to) == 'table' and to or resolveTarget(src, to)
    if not target then return false, locale('fail_transfer') end
    if target.id == from then return false, 'Pick a different account.' end
    -- your own accounts (personal, accounts you own) pay no fee
    local own = target.id == cid
    if target.kind == 'account' then
        local ta = Bank.access(src, target.id)
        own = ta and (ta.role == 'owner') or false
    end
    local fee = own and 0 or Econ.transferFee(amount)
    if balanceOf(src, from) < amount + fee then return false, locale('not_enough_money') end
    if not takeFrom(src, from, amount + fee, 'bank transfer') then return false, locale('not_enough_money') end
    local delivered
    if target.kind == 'account' then
        delivered = AddAccountMoney(target.id, amount)
    else
        delivered = AddBankByCid(target.id, amount, 'bank transfer')
    end
    if not delivered then
        putInto(src, from, amount + fee, 'transfer refund')
        return false, locale('fail_transfer')
    end
    local fromName = from == cid and name or Bank.accounts[from].name
    text = text or ('%s sent %s'):format(fromName, money(amount))
    local title = ('Transfer · %s → %s'):format(fromName, target.label)
    local t = Bank.transaction(from, title, amount, text, fromName, target.label, 'withdraw', nil, opts.category or 'transfer')
    Bank.transaction(target.id, title, amount, text, fromName, target.label, 'deposit', t and t.trans_id, opts.category or 'transfer')
    if fee > 0 then
        Bank.transaction(from, 'Transfer fee', fee, ('%s%% city transfer fee'):format(Econ.rate('transfer')), fromName, 'City', 'withdraw', nil, 'fee')
        Econ.collect('transfer', amount, fee, ('%s → %s'):format(fromName, target.label))
    end
    logSociety(src, from, 'transfer', amount, ('To %s · %s'):format(target.label, text))
    return true, ('Sent %s to %s'):format(money(amount), target.label), { fee = fee, label = target.label }
end

Actions.transfer = function(src, data)
    local amount, from = amountOf(data.amount), data.from
    if not amount then return false, locale('invalid_amount', 'transfer') end
    local a = Bank.access(src, from)
    if not a or not a.withdraw then return false, 'You can\'t send money from this account.' end
    if Bank.isFrozen(from) then return false, 'This account is frozen. Ask the bank about it.' end
    if a.withdrawLeft and amount > a.withdrawLeft then return false, ('Your rank can send %s more today.'):format(money(a.withdrawLeft)) end
    if (Sessions[src] or {}).atm then return false, 'Transfers are done in the bank app, not at an ATM.' end
    return Bank.transfer(src, from, data.to, amount, note(data.note))
end

--- Preview who a transfer goes to and the fee (before sending)
Actions.previewTransfer = function(src, data)
    local amount = amountOf(data.amount) or 0
    local t = resolveTarget(src, data.to)
    if not t then return false, 'Nobody found with that ID or account number.' end
    local cid = cidOf(src)
    local own = t.id == cid or (t.kind == 'account' and (Bank.access(src, t.id) or {}).role == 'owner')
    return true, nil, { label = t.label, fee = own and 0 or Econ.transferFee(amount), own = own }
end

---------------------------------------------------------------------------
-- Shared and savings accounts (opened at a branch with createAccounts)
---------------------------------------------------------------------------
local function ownerOf(src, account)
    local cid = cidOf(src)
    local acc = Bank.accounts[account]
    return acc and acc.creator == cid
end
Bank.ownerOf = ownerOf

local function newId()
    for _ = 1, 20 do
        local id = ('BLZ-%05d'):format(math.random(10000, 99999))
        if not Bank.accounts[id] then return id end
    end
end

Actions.createAccount = function(src, data)
    if not (Sessions[src] or {}).canCreate then return false, 'Open accounts at a bank branch.' end
    local kind = data.kind == 'savings' and 'savings' or 'shared'
    if kind == 'savings' and not Config.savings.enabled then return false, 'Savings accounts are turned off.' end
    local cid, P = cidOf(src)
    if kind == 'savings' then
        local have = 0
        for id, m in pairs(Bank.meta) do
            if m.kind == 'savings' and Bank.accounts[id] and Bank.accounts[id].creator == cid then have = have + 1 end
        end
        if have >= (Config.savings.maxAccounts or 1) then return false, 'You already have a savings account.' end
    end
    local label = note(data.name, kind == 'savings' and 'Savings' or ('%s shared'):format(GetCharacterName(P))):sub(1, 40)
    local id = newId()
    if not id then return false, 'Try again.' end
    Bank.meta[id] = { kind = kind, label = label, lastInterest = os.time() }
    MySQL.insert.await('INSERT INTO blaze_bank_meta (id, kind, label, last_interest) VALUES (?, ?, ?, ?)', { id, kind, label, os.time() })
    Bank.accounts[id] = { id = id, type = locale('org'), name = label, frozen = false, amount = 0, transactions = {}, auth = { [cid] = true }, creator = cid }
    MySQL.insert.await('INSERT INTO bank_accounts_new (id, amount, transactions, auth, isFrozen, creator) VALUES (?, 0, ?, ?, 0, ?)', { id, '[]', json.encode({ cid }), cid })
    local p = Bank.ensurePlayer(cid)
    p.accounts[#p.accounts + 1] = id
    return true, ('Opened %s (%s)'):format(label, id)
end

Actions.renameAccount = function(src, data)
    if not ownerOf(src, data.account) then return false, 'Only the owner can rename this account.' end
    Bank.rename(data.account, note(data.name, 'Account'))
    return true, 'Renamed.'
end

Actions.closeAccount = function(src, data)
    local account = data.account
    if not ownerOf(src, account) then return false, 'Only the owner can close this account.' end
    local cid, P = cidOf(src)
    local left = Bank.accounts[account].amount or 0
    if left > 0 then
        AddMoney(P, left, 'bank', 'account closed')
        Bank.transaction(cid, 'Account closed', left, ('Balance of %s moved to checking'):format(Bank.accounts[account].name), Bank.accounts[account].name, GetCharacterName(P), 'deposit')
    end
    for member in pairs(Bank.accounts[account].auth) do
        local p = Bank.players[member]
        if p then for k = #p.accounts, 1, -1 do if p.accounts[k] == account then table.remove(p.accounts, k) end end end
    end
    Bank.accounts[account] = nil
    Bank.meta[account] = nil
    MySQL.update('DELETE FROM bank_accounts_new WHERE id = ?', { account })
    MySQL.update('DELETE FROM blaze_bank_meta WHERE id = ?', { account })
    MySQL.update('DELETE FROM blaze_bank_members WHERE account = ?', { account })
    if Cards then Cards.cancelForAccount(account) end
    return true, left > 0 and ('Closed. %s moved to your checking.'):format(money(left)) or 'Closed.'
end

Actions.getMembers = function(src, data)
    local account = data.account
    local a = Bank.access(src, account)
    if not a or not Bank.accounts[account] then return false, 'No access.' end
    local list = {}
    if a.kind == 'society' then
        return true, nil, { society = true, members = {} }
    end
    for member in pairs(Bank.accounts[account].auth) do
        local perm = (Bank.perms[account] or {})[member] or { deposit = true, withdraw = true }
        local owner = Bank.accounts[account].creator == member
        list[#list + 1] = { cid = member, name = GetNameByCid(member), owner = owner, deposit = owner or perm.deposit, withdraw = owner or perm.withdraw }
    end
    table.sort(list, function(x, y) return x.owner and not y.owner end)
    return true, nil, { members = list, canManage = ownerOf(src, account) }
end

Actions.addMember = function(src, data)
    if not ownerOf(src, data.account) then return false, 'Only the owner can add people.' end
    local t = resolveTarget(src, data.target)
    if not t or t.kind ~= 'player' then return false, 'Nobody found with that server ID or citizen ID.' end
    Bank.addMember(data.account, t.id, { deposit = data.deposit ~= false, withdraw = data.withdraw == true })
    if t.src then Notify(t.src, { kind = 'shared', description = ('You were added to the account %s'):format(Bank.accounts[data.account].name), type = 'inform' }) end
    return true, ('Added %s'):format(t.label)
end

Actions.removeMember = function(src, data)
    if not ownerOf(src, data.account) then return false, 'Only the owner can remove people.' end
    if data.cid == Bank.accounts[data.account].creator then return false, 'The owner can\'t be removed.' end
    Bank.removeMember(data.account, data.cid)
    Alerts.cid(data.cid, src, { kind = 'shared', type = 'inform', description = ('You were removed from the account %s.'):format(Bank.accounts[data.account].name) })
    return true, 'Removed.'
end

Actions.setMemberPerms = function(src, data)
    local account = data.account
    if not ownerOf(src, account) or not Bank.accounts[account].auth[data.cid] then return false, 'Only the owner can change this.' end
    local perms = { deposit = data.deposit == true, withdraw = data.withdraw == true }
    Bank.perms[account] = Bank.perms[account] or {}
    Bank.perms[account][data.cid] = perms
    MySQL.insert('INSERT INTO blaze_bank_members (account, citizenid, can_deposit, can_withdraw) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE can_deposit = VALUES(can_deposit), can_withdraw = VALUES(can_withdraw)',
        { account, data.cid, perms.deposit and 1 or 0, perms.withdraw and 1 or 0 })
    return true, 'Saved.'
end

---------------------------------------------------------------------------
-- Open / close. kind: 'bank' (a branch, index into Config.peds) or 'atm'
---------------------------------------------------------------------------
lib.callback.register('blaze_banking:server:open', function(src, kind, index)
    local P = GetPlayerObject(src)
    if not P or not Bank.ready then return end
    local s = { atm = kind == 'atm' }
    if kind == 'bank' then
        local ped = Locations.branch(index) -- 'cfg:2', 'db:7' or a config index
        local coords = GetEntityCoords(GetPlayerPed(src))
        if ped and #(coords - ped.coords.xyz) < 8.0 then
            s.branchLabel = ped.label
            s.canCreate = ped.createAccounts == true
        end
    else
        s.branchLabel = 'ATM'
    end
    Sessions[src] = s
    local needCard = s.atm and Cards.on() and Config.cards.requireCardAtAtm
    return { needCard = needCard, data = not needCard and Bank.getData(src) or nil }
end)

--- The bank screen behind /banknotify. No session is made, so the server refuses every action from it
lib.callback.register('blaze_banking:server:look', function(src)
    if Sessions[src] or not Bank.ready or not GetPlayerObject(src) then return end
    return Bank.getData(src)
end)

RegisterNetEvent('blaze_banking:server:close', function() Sessions[source] = nil end)
