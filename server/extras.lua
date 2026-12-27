-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Savings interest and repeating transfers (bills are in server/bills.lua).
local money = Bank.money
local WEEK = 7 * 86400

---------------------------------------------------------------------------
-- Savings
---------------------------------------------------------------------------
local S = Config.savings

local function interestFor(balance)
    local base = math.min(math.max(0, balance), S.maxBalance)
    return math.min(math.floor(base * S.weeklyRate / 100), S.maxWeeklyInterest)
end

local function payInterest()
    if not S.enabled then return end
    local now = os.time()
    for id, m in pairs(Bank.meta) do
        local acc = Bank.accounts[id]
        if m.kind == 'savings' and acc and not acc.frozen and (m.lastInterest or 0) + WEEK <= now then
            local amount = interestFor(acc.amount)
            m.lastInterest = now
            MySQL.update('UPDATE blaze_bank_meta SET last_interest = ? WHERE id = ?', { now, id })
            if amount > 0 then
                AddAccountMoney(id, amount)
                Bank.transaction(id, 'Interest', amount, ('Weekly interest · %s%%'):format(S.weeklyRate), Config.bankName, acc.name, 'deposit', nil, 'interest')
                Econ.log(nil, amount, 'in', 'savings interest')
            end
        end
    end
end

CreateThread(function()
    while not Bank.ready do Wait(500) end
    while true do
        pcall(payInterest)
        Wait(15 * 60000)
    end
end)

Actions.setGoal = function(src, data)
    local account = data.account
    if not Bank.ownerOf(src, account) or (Bank.meta[account] or {}).kind ~= 'savings' then return false, 'Only the owner can set a goal.' end
    local goal = math.floor(tonumber(data.goal) or 0)
    local m = Bank.meta[account]
    m.goal = goal > 0 and goal or nil
    m.goalLabel = goal > 0 and Bank.note(data.label, 'Savings goal'):sub(1, 60) or nil
    MySQL.update('UPDATE blaze_bank_meta SET goal = ?, goal_label = ? WHERE id = ?', { m.goal, m.goalLabel, account })
    return true, goal > 0 and 'Goal saved.' or 'Goal removed.'
end

table.insert(DataHooks, function(_, d)
    d.savings = S.enabled and { rate = S.weeklyRate, maxBalance = S.maxBalance, maxInterest = S.maxWeeklyInterest } or nil
    for _, a in ipairs(d.accounts) do
        if a.kind == 'savings' then
            a.nextInterest = (a.lastInterest or os.time()) + WEEK
            a.interestEstimate = interestFor(a.balance or 0)
        end
    end
end)

---------------------------------------------------------------------------
-- Repeating transfers (run while the payer is offline too)
---------------------------------------------------------------------------
local R = Config.recurring
local EVERY = { day = 86400, week = WEEK }

--- May this citizen send money out of this account without being online?
local function canSendOffline(cid, from)
    if from == cid then return true end
    local acc = Bank.accounts[from]
    if not acc or not acc.auth[cid] then return false end
    if acc.creator == cid then return true end
    local p = (Bank.perms[from] or {})[cid]
    return p == nil or p.withdraw
end

local function runOne(r)
    local name = GetNameByCid(r.citizenid)
    local fromName = r.from_account == r.citizenid and name or (Bank.accounts[r.from_account] or {}).name
    if not fromName or not canSendOffline(r.citizenid, r.from_account) then return false, 'You can no longer send from that account.' end
    local toAccount = Bank.accounts[r.target] ~= nil
    local own = r.target == r.citizenid or (toAccount and Bank.accounts[r.target].creator == r.citizenid)
    local fee = own and 0 or Econ.transferFee(r.amount)
    if Bank.isFrozen(r.from_account) then return false, 'That account is frozen.' end
    if Bank.balanceOf(nil, r.from_account) < r.amount + fee then return false, 'Not enough money.' end
    if not Bank.takeFrom(nil, r.from_account, r.amount + fee, 'repeating transfer') then return false, 'Not enough money.' end
    if not Bank.putInto(nil, r.target, r.amount, 'repeating transfer') then
        Bank.putInto(nil, r.from_account, r.amount + fee, 'transfer refund')
        return false, 'The other account is gone.'
    end
    local label = r.target_label or r.target
    local text = r.note or ('Repeating transfer (%s)'):format(r.every == 'day' and 'daily' or 'weekly')
    local t = Bank.transaction(r.from_account, ('Repeating · %s → %s'):format(fromName, label), r.amount, text, fromName, label, 'withdraw', nil, 'transfer')
    Bank.transaction(r.target, ('Repeating · %s → %s'):format(fromName, label), r.amount, text, fromName, label, 'deposit', t and t.trans_id, 'transfer')
    if fee > 0 then
        Bank.transaction(r.from_account, 'Transfer fee', fee, 'City transfer fee', fromName, 'City', 'withdraw', nil, 'fee')
        Econ.collect('transfer', r.amount, fee, 'repeating transfer')
    end
    return true
end

local function tick()
    if not R.enabled then return end
    local now = os.time()
    for _, r in ipairs(MySQL.query.await('SELECT * FROM blaze_bank_recurring WHERE paused = 0 AND next_run <= ? LIMIT 50', { now }) or {}) do
        local ok, why = runOne(r)
        local step = EVERY[r.every] or WEEK
        local nextRun = r.next_run
        repeat nextRun = nextRun + step until nextRun > now
        if ok then
            MySQL.update('UPDATE blaze_bank_recurring SET next_run = ?, fails = 0 WHERE id = ?', { nextRun, r.id })
        else
            local fails = r.fails + 1
            MySQL.update('UPDATE blaze_bank_recurring SET next_run = ?, fails = ?, paused = ? WHERE id = ?', { nextRun, fails, fails >= 3 and 1 or 0, r.id })
            local P = GetPlayerObjectFromID(r.citizenid)
            if P then
                Notify(GetSource(P), { kind = 'transfers', description = ('Repeating transfer to %s failed: %s%s'):format(r.target_label or r.target, why, fails >= 3 and ' It is paused.' or ''), type = 'error' })
            end
        end
    end
end

CreateThread(function()
    while not Bank.ready do Wait(500) end
    while true do
        pcall(tick)
        Wait(60000)
    end
end)

Actions.addRecurring = function(src, data)
    if not R.enabled then return false, 'Repeating transfers are turned off.' end
    local cid = Bank.cidOf(src)
    local amount = Bank.amountOf(data.amount)
    if not amount or amount < R.minAmount then return false, 'Enter an amount.' end
    if not EVERY[data.every] then return false, 'Pick how often.' end
    local a = Bank.access(src, data.from)
    if not a or not a.withdraw or a.kind == 'society' or a.kind == 'gang' then return false, 'Repeat from your own or a shared account.' end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM blaze_bank_recurring WHERE citizenid = ?', { cid }) or 0
    if count >= R.maxPerPlayer then return false, ('You can have %d repeating transfers.'):format(R.maxPerPlayer) end
    local t = Bank.resolveTarget(src, data.to)
    if not t then return false, 'Nobody found with that ID or account number.' end
    if t.id == data.from then return false, 'Pick a different account.' end
    local first = os.time() + (EVERY[data.every])
    if data.startNow then
        local ok, msg = Bank.transfer(src, data.from, t, amount, Bank.note(data.note))
        if not ok then return false, msg end
    end
    MySQL.insert.await('INSERT INTO blaze_bank_recurring (citizenid, from_account, target, target_label, amount, every, note, next_run) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { cid, data.from, t.id, t.label, amount, data.every, Bank.note(data.note), first })
    return true, ('%s to %s every %s.'):format(money(amount), t.label, data.every)
end

local function ownRecurring(src, id)
    return MySQL.single.await('SELECT * FROM blaze_bank_recurring WHERE id = ? AND citizenid = ?', { tonumber(id), Bank.cidOf(src) })
end

Actions.pauseRecurring = function(src, data)
    local r = ownRecurring(src, data.id)
    if not r then return false, 'Not found.' end
    local paused = data.paused == true
    local nextRun = r.next_run
    if not paused and nextRun < os.time() then nextRun = os.time() + (EVERY[r.every] or WEEK) end
    MySQL.update.await('UPDATE blaze_bank_recurring SET paused = ?, fails = 0, next_run = ? WHERE id = ?', { paused and 1 or 0, nextRun, r.id })
    return true, paused and 'Paused.' or 'Resumed.'
end

Actions.editRecurring = function(src, data)
    local r = ownRecurring(src, data.id)
    if not r then return false, 'Not found.' end
    local amount = Bank.amountOf(data.amount) or r.amount
    local every = EVERY[data.every] and data.every or r.every
    MySQL.update.await('UPDATE blaze_bank_recurring SET amount = ?, every = ? WHERE id = ?', { amount, every, r.id })
    return true, 'Saved.'
end

Actions.deleteRecurring = function(src, data)
    if not ownRecurring(src, data.id) then return false, 'Not found.' end
    MySQL.update.await('DELETE FROM blaze_bank_recurring WHERE id = ?', { tonumber(data.id) })
    return true, 'Cancelled.'
end

table.insert(DataHooks, function(_, d, ctx)
    if not R.enabled or ctx.session.atm then return end
    local list = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM blaze_bank_recurring WHERE citizenid = ? ORDER BY next_run', { ctx.cid }) or {}) do
        list[#list + 1] = { id = r.id, from = r.from_account, to = r.target, toLabel = r.target_label, amount = r.amount, every = r.every, note = r.note,
            nextRun = r.next_run, paused = r.paused == 1, fails = r.fails }
    end
    d.recurring = list
end)
