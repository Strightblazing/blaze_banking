-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Governor's Office (government jobs): tax rates, daily department budgets, fund requests from department bosses,
-- announcements, who in the office may do what, and a record of every decision.
-- Every part has its own switch in Config.government.office (/bankadmin > Settings > Governor's Office).
-- While Blaze Economy runs, its tax rates and budgets are used and only shown here, so nothing is taxed or paid twice.
Gov = {}
local G = Config.government
G.office = G.office or {}
G.rates = G.rates or {}
G.rateMax = G.rateMax or {}
G.taxExempt = G.taxExempt or {}
local O = G.office
local WEEK, DAY = 7 * 86400, 86400
local money = Bank.money

local KINDS = {
    { id = 'income', name = 'Income tax', text = 'Taken from paychecks and bonuses' },
    { id = 'sales', name = 'Sales tax', text = 'Added when people buy from shops' },
    { id = 'business', name = 'Business tax', text = 'Share of what businesses earn from bills' },
    { id = 'transfer', name = 'Transfer fee', text = 'When people send money to someone else' },
    { id = 'vehicle', name = 'Vehicle tax', text = 'Each week, on the value of owned vehicles', weekly = true },
    { id = 'property', name = 'Property tax', text = 'Each week, on the value of owned homes', weekly = true },
}
local KIND = {}
for _, k in ipairs(KINDS) do KIND[k.id] = k end
local CAN = { 'see', 'tax', 'send', 'say', 'fund' }
Gov.what = { 'Operational payroll', 'Department funds', 'Starting a department', 'Emergency funds', 'Equipment', 'Vehicles', 'Building', 'Training', 'Other' }
local SOON = { wait = true, week = true, now = true }
local AUTO = { [0] = true, [2500] = true, [5000] = true, [10000] = true }

local function on(key) return G.enabled ~= false and O.enabled ~= false and O[key] ~= false end
Gov.on = on
local function economyRuns() return GetResourceState('blaze_economy') == 'started' end
local function weeklyWorks() return FrameworkName == 'qbx' and G.weeklyTax ~= false end

---------------------------------------------------------------------------
-- What the office decided (one JSON value per key)
---------------------------------------------------------------------------
local state = { rates = {}, shares = {}, access = {}, auto = 0, public = true, changedAt = 0, orders = 0 }
Gov.state = state
local ready = false
local function keep(key) MySQL.insert.await('INSERT INTO blaze_bank_gov (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { key, json.encode({ v = state[key] }) }) end

--- The treasury's account id. Made the first time it's needed
local function city()
    local id = G.cityAccount or 'city'
    local label = G.cityLabel or 'State treasury'
    if not Bank.accounts[id] then Bank.createJobAccount({ name = id, label = label }) end
    if Bank.accounts[id] and Bank.accounts[id].name == id then
        Bank.meta[id] = Bank.meta[id] or { kind = 'state', label = label }
        Bank.accounts[id].name = label
    end
    return id
end
Gov.city = city

local function record(who, text, src)
    MySQL.insert('INSERT INTO blaze_bank_gov_log (who, what, created_at) VALUES (?, ?, ?)', { who, text:sub(1, 255), os.time() })
    Logs.log('government', src, text, not src and { { 'By', who } } or nil)
end

---------------------------------------------------------------------------
-- Taxes. Used by server/economy.lua while Blaze Economy is off
---------------------------------------------------------------------------
--- Tax rate in % that is in force right now
function Gov.rate(kind)
    if G.enabled == false or O.taxes == false or economyRuns() or not KIND[kind] then return 0 end
    if kind == 'sales' and G.salesTax == false or KIND[kind].weekly and not weeklyWorks() then return 0 end
    local r = tonumber(state.rates[kind])
    if not r then r = tonumber(G.rates[kind]) or 0 end
    r = math.max(0, math.min(r, tonumber(G.rateMax[kind]) or 100))
    return r % 1 == 0 and math.floor(r) or r
end

--- Put collected tax into the treasury and write it down
function Gov.collect(kind, base, tax, note)
    tax = math.floor(tonumber(tax) or 0)
    if tax <= 0 or economyRuns() then return end
    local id = city()
    if not AddAccountMoney(id, tax, (KIND[kind] or { name = 'Tax' }).name) then return end
    SetResourceKvpInt('gov_pending', GetResourceKvpInt('gov_pending') + tax)
    MySQL.insert('INSERT INTO blaze_bank_tax (kind, base, amount, note, created_at) VALUES (?, ?, ?, ?, ?)',
        { tostring(kind):sub(1, 16), math.floor(tonumber(base) or 0), tax, note and tostring(note):sub(1, 96) or nil, os.time() })
end

--- Is this job left out of income tax?
function Gov.exempt(job) return job ~= nil and (G.taxExempt or {})[job] == true end

--- Business tax on a bill paid to a job's account. Departments and the office itself don't pay it
function Gov.billTax(account, amount)
    if G.billTax == false or not Bank.accounts[account] or not (GetFrameworkGroups())[account] then return 0 end
    if G.jobs[account] or account == G.cityAccount or Gov.exempt(account) then return 0 end
    for _, j in ipairs(G.departments or {}) do if j == account then return 0 end end
    return math.min(amount, Econ.tax(amount, 'business'))
end

--- For shops: take the tax on something that was already paid. account: 'bank', 'cash' or nil (bank first).
--- Returns the tax that was taken (0 when they can't pay it)
function Gov.addTax(src, base, kind, account, note)
    kind = kind or 'sales'
    local P = GetPlayerObject(src)
    local tax = P and Econ.tax(math.floor(tonumber(base) or 0), kind) or 0
    if tax <= 0 then return 0 end
    local from
    for _, a in ipairs(account and { account } or { 'bank', 'cash' }) do if not from and RemoveMoney(P, tax, a, kind .. ' tax') then from = a end end
    if not from then return 0 end
    if from == 'bank' then
        Bank.transaction(GetIdentifier(P), (KIND[kind] or { name = 'Tax' }).name, tax, note and Bank.clean(note) or 'Tax', GetCharacterName(P), G.cityLabel or 'State treasury', 'withdraw', nil, 'fee')
    else
        Notify(src, { kind = 'taxes', type = 'inform', description = ('%s · %s, in cash'):format(money(tax), (KIND[kind] or { name = 'Tax' }).name) })
    end
    Econ.collect(kind, base, tax, note)
    return tax
end
exports('GetTaxRate', function(kind) return Econ.rate(kind) end)
exports('AddTax', function(src, base, kind, account, note) return Gov.addTax(src, base, kind, account, note) end)
exports('CollectTax', function(kind, base, tax, note) Econ.collect(kind, base, tax, note) end)
--- Returns what the business keeps, and the tax
exports('TaxBusinessSale', function(account, amount, note)
    amount = math.floor(tonumber(amount) or 0)
    local tax = Econ.tax(amount, 'business')
    Econ.collect('business', amount, tax, account or note)
    return amount - tax, tax
end)

-- ox_inventory shops: checked before the purchase, taken right after it. (Blaze Economy does this itself while it runs)
CreateThread(function()
    Wait(2000)
    if GetResourceState('ox_inventory') ~= 'started' then return end
    exports.ox_inventory:registerHook('buyItem', function(p)
        if p.currency ~= 'money' or economyRuns() then return true end
        local total, src, item = p.totalPrice, p.source, p.itemName
        local tax = Econ.tax(total, 'sales')
        if tax <= 0 then return true end
        if (exports.ox_inventory:GetItemCount(src, 'money') or 0) < total + tax then
            Notify(src, { description = ('You need %s (%s + %s sales tax).'):format(money(total + tax), money(total), money(tax)), type = 'error' })
            return false
        end
        SetTimeout(0, function()
            if exports.ox_inventory:RemoveItem(src, 'money', tax) then
                Econ.collect('sales', total, tax, item)
                Notify(src, { kind = 'taxes', description = ('%s + %s sales tax'):format(money(total), money(tax)), type = 'inform' })
            end
        end)
        return true
    end, {})
end)

---------------------------------------------------------------------------
-- Each week: vehicle and property tax (Qbox). Taken from the bank; whoever is short pays what they have, no debt
---------------------------------------------------------------------------
local function chargeWeekly(kind, owed)
    local rate, people, sum = Gov.rate(kind), 0, 0
    for cid, value in pairs(owed) do
        local take = math.min(math.floor(value * rate / 100 + 0.5), math.max(0, math.floor(GetBankByCid(cid) or 0)))
        if take > 0 and RemoveBankByCid(cid, take, kind .. ' tax') then
            Bank.transaction(cid, KIND[kind].name, take, ('Weekly · %s%% of %s'):format(rate, money(value)), GetNameByCid(cid) or cid, G.cityLabel or 'State treasury', 'withdraw', nil, 'fee')
            Gov.collect(kind, value, take, cid)
            people, sum = people + 1, sum + take
        end
        Wait(0)
    end
    if people > 0 then record('Automatic', ('%s collected · %s from %d %s'):format(KIND[kind].name, money(sum), people, people == 1 and 'person' or 'people')) end
end

function Gov.runWeekly()
    local days = tonumber(G.weeklySkipInactive) or 7
    if Gov.rate('vehicle') > 0 then
        local list, owed = exports.qbx_core:GetVehiclesByName() or {}, {}
        for _, r in ipairs(MySQL.query.await([[SELECT pv.citizenid, pv.vehicle FROM player_vehicles pv JOIN players p ON p.citizenid = pv.citizenid
            WHERE p.last_updated >= NOW() - INTERVAL ? DAY]], { days }) or {}) do
            local price = list[r.vehicle] and tonumber(list[r.vehicle].price) or 0
            if price > 0 then owed[r.citizenid] = (owed[r.citizenid] or 0) + price end
        end
        chargeWeekly('vehicle', owed)
    end
    if Gov.rate('property') > 0 and GetResourceState('qbx_properties') == 'started' then
        local owed = {}
        for _, r in ipairs(MySQL.query.await([[SELECT pr.owner, SUM(pr.price) AS value FROM properties pr JOIN players p ON p.citizenid = pr.owner
            WHERE pr.owner IS NOT NULL AND pr.rent_interval IS NULL AND p.last_updated >= NOW() - INTERVAL ? DAY GROUP BY pr.owner]], { days }) or {}) do
            owed[r.owner] = tonumber(r.value) or 0
        end
        chargeWeekly('property', owed)
    end
end

---------------------------------------------------------------------------
-- Moving money between the treasury and a department
---------------------------------------------------------------------------
local function pay(job, amount, title, note)
    local id = city()
    if Bank.isFrozen(id) then return false, 'The treasury is frozen.' end
    if not Bank.accounts[job] then return false, 'That department has no account.' end
    if not RemoveAccountMoney(id, amount) then return false, ('The treasury has %s.'):format(money(GetAccountMoney(id) or 0)) end
    if not AddAccountMoney(job, amount) then AddAccountMoney(id, amount) return false, 'That department\'s account can\'t take money.' end
    local label, from = Bank.accountName(job) or job, Bank.accounts[id].name
    Bank.transaction(id, ('%s · %s'):format(title, label), amount, note or title, from, label, 'withdraw', nil, 'transfer')
    Bank.transaction(job, title, amount, note or title, from, label, 'deposit', nil, 'transfer')
    return true
end

--- Each day: departments get their share of the taxes collected since the last time
function Gov.runBudgets()
    local pending = GetResourceKvpInt('gov_pending')
    SetResourceKvpInt('gov_pending', 0)
    if pending <= 0 or not on('budgets') then return 0 end
    local names, paid, n = {}, 0, 0
    for job in pairs(state.shares) do names[#names + 1] = job end
    table.sort(names)
    for _, job in ipairs(names) do
        local a = math.floor(pending * (tonumber(state.shares[job]) or 0) / 100)
        if a > 0 and pay(job, a, 'State budget', ('%s%% of the taxes collected'):format(state.shares[job])) then paid, n = paid + a, n + 1 end
    end
    if n > 0 then record('Automatic', ('Department budgets paid · %s to %d %s'):format(money(paid), n, n == 1 and 'department' or 'departments')) end
    return paid
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_gov` (`k` varchar(32) NOT NULL, `v` MEDIUMTEXT NOT NULL, PRIMARY KEY (`k`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_gov_log` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `who` varchar(96) NULL, `what` varchar(255) NOT NULL, `created_at` int NOT NULL, PRIMARY KEY (`id`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_tax` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `kind` varchar(16) NOT NULL, `base` int NOT NULL DEFAULT 0, `amount` int NOT NULL, `note` varchar(96) NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`), INDEX `at` (`created_at`, `kind`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_fund_requests` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `job` varchar(50) NOT NULL, `job_label` varchar(64) NULL, `citizenid` varchar(50) NOT NULL, `name` varchar(64) NULL,
        `amount` int NOT NULL, `what` varchar(32) NOT NULL, `soon` varchar(8) NOT NULL, `why` varchar(255) NOT NULL, `status` varchar(8) NOT NULL DEFAULT 'open',
        `got` int NOT NULL DEFAULT 0, `note` varchar(160) NULL, `by_name` varchar(96) NULL, `by_title` varchar(64) NULL, `sig` MEDIUMTEXT NULL, `copied` tinyint NOT NULL DEFAULT 0,
        `decided_at` int NULL, `created_at` int NOT NULL, PRIMARY KEY (`id`), INDEX `job` (`job`, `status`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    for _, r in ipairs(MySQL.query.await('SELECT k, v FROM blaze_bank_gov') or {}) do
        local ok, box = pcall(json.decode, r.v)
        if ok and type(box) == 'table' and state[r.k] ~= nil and type(box.v) == type(state[r.k]) then state[r.k] = box.v end
    end
    Settings.wait()
    while not Bank.ready do Wait(100) end
    MySQL.query.await("UPDATE blaze_bank_fund_requests SET status = 'open' WHERE status = 'paying'") -- stopped halfway
    if G.enabled ~= false then city() end
    ready = true
    MySQL.query('DELETE FROM blaze_bank_tax WHERE created_at < ?', { os.time() - 60 * DAY })
    while true do
        local d, today = os.date('*t'), os.date('%Y-%m-%d')
        if G.enabled ~= false and not economyRuns() then
            if d.hour >= (O.budgetHour or 6) and GetResourceKvpString('gov_budget_day') ~= today then
                SetResourceKvp('gov_budget_day', today)
                local ok, err = pcall(Gov.runBudgets)
                if not ok then print(('^1[blaze_banking]^7 Department budgets failed: %s'):format(err)) end
            end
            if weeklyWorks() and d.wday - 1 == (G.weeklyDay or 0) and d.hour >= (G.weeklyHour or 4) and GetResourceKvpString('gov_week_day') ~= today then
                SetResourceKvp('gov_week_day', today)
                local ok, err = pcall(Gov.runWeekly)
                if not ok then print(('^1[blaze_banking]^7 Weekly taxes failed: %s'):format(err)) end
            end
        end
        Wait(60000)
    end
end)

---------------------------------------------------------------------------
-- Who works here, and what they may do
---------------------------------------------------------------------------
local function office(src)
    if not ready or not on('enabled') then return end
    local P = GetPlayerObject(src)
    if not Society.isGov(P) then return end
    local j = GetJobInfo(P)
    local top, boss = 0, false
    for _, g in ipairs(GetGrades(j.name)) do
        top = math.max(top, g.level)
        if g.level == tonumber(j.grade) then boss = g.isboss == true end
    end
    local me = { src = src, P = P, cid = GetIdentifier(P), name = GetCharacterName(P), job = j.name, title = j.gradeLabel or 'Office', full = boss or tonumber(j.grade) == top }
    local a = state.access[('%s:%s'):format(j.name, j.grade)] or { see = true }
    me.can = {}
    for _, k in ipairs(CAN) do me.can[k] = me.full or a[k] == true end
    if not me.can.see then return end
    me.by = ('%s %s'):format(me.title, me.name)
    return me
end
Gov.member = office

local function departments()
    local out, seen = {}, {}
    local function add(j) if not seen[j] and Bank.accounts[j] and not G.jobs[j] then seen[j] = true out[#out + 1] = j end end
    for _, j in ipairs(G.departments or {}) do add(j) end
    local more = {}
    for j, s in pairs(state.shares) do if (tonumber(s) or 0) > 0 then more[#more + 1] = j end end
    table.sort(more)
    for _, j in ipairs(more) do add(j) end
    return out, seen
end

---------------------------------------------------------------------------
-- What the office sees
---------------------------------------------------------------------------
local function taxTotals(since)
    local got, days = {}, {}
    for i = 1, 7 do days[i] = 0 end
    local function add(kind, day, sum)
        sum = tonumber(sum) or 0
        got[kind] = (got[kind] or 0) + sum
        day = tonumber(day)
        if day and day >= 0 and day <= 6 then days[day + 1] = days[day + 1] + sum end
    end
    for _, r in ipairs(MySQL.query.await('SELECT kind, FLOOR((created_at - ?) / 86400) AS d, SUM(amount) AS s FROM blaze_bank_tax WHERE created_at >= ? GROUP BY kind, d', { since, since }) or {}) do add(r.kind, r.d, r.s) end
    if economyRuns() then
        local ok, rows = pcall(function() return MySQL.query.await([[SELECT kind, FLOOR((UNIX_TIMESTAMP(ts) - ?) / 86400) AS d, SUM(amount) AS s FROM blaze_economy_tax
            WHERE ts >= FROM_UNIXTIME(?) GROUP BY kind, d]], { since, since }) end)
        for _, r in ipairs(ok and rows or {}) do add(r.kind, r.d, r.s) end
    end
    return got, days
end

-- Everyone's bank money is a heavy question for a big database, so the answer is kept for five minutes
local stats, statsAt = nil, 0
local function cityStats()
    if not stats or os.time() - statsAt > 300 then
        local esx = FrameworkName == 'esx'
        local bank = esx and "CAST(JSON_UNQUOTE(JSON_EXTRACT(accounts, '$.bank')) AS DECIMAL(20,0))" or "CAST(JSON_UNQUOTE(JSON_EXTRACT(money, '$.bank')) AS DECIMAL(20,0))"
        local from = esx and 'users' or 'players'
        local ok, s = pcall(function()
            local r = MySQL.single.await(('SELECT COUNT(*) AS n, AVG(%s) AS a, SUM(%s) AS t FROM %s'):format(bank, bank, from)) or {}
            local n = tonumber(r.n) or 0
            local mid = n > 0 and MySQL.scalar.await(('SELECT %s AS b FROM %s ORDER BY b LIMIT 1 OFFSET %d'):format(bank, from, n // 2)) or 0
            local week = not esx and MySQL.scalar.await('SELECT COUNT(*) FROM players WHERE last_updated >= NOW() - INTERVAL 7 DAY') or nil
            return { average = math.floor(tonumber(r.a) or 0), middle = math.floor(tonumber(mid) or 0), people = math.floor(tonumber(r.t) or 0), week = tonumber(week) }
        end)
        stats, statsAt = ok and s or { average = 0, middle = 0, people = 0 }, os.time()
    end
    local accounts, online, jobless, jobs = 0, 0, 0, {}
    for _, a in pairs(Bank.accounts) do accounts = accounts + (a.amount or 0) end
    for _, id in ipairs(GetPlayers()) do
        local P = GetPlayerObject(tonumber(id))
        local j = P and GetJobInfo(P)
        if j then
            online = online + 1
            if j.name == 'unemployed' then jobless = jobless + 1 end
            jobs[j.label or j.name] = (jobs[j.label or j.name] or 0) + 1
        end
    end
    local list = {}
    for name, n in pairs(jobs) do list[#list + 1] = { name = name, n = n } end
    table.sort(list, function(a, b) return a.n > b.n or a.n == b.n and a.name < b.name end)
    while #list > 6 do list[#list] = nil end
    return { average = stats.average, middle = stats.middle, week = stats.week, total = stats.people + accounts, online = online, jobless = jobless, jobs = list }
end

local function requestView(r, sig)
    local s
    if sig and r.sig then local ok, v = pcall(json.decode, r.sig) s = ok and v or nil end
    return { no = r.id, d = r.job, dept = r.job_label or r.job, who = r.name, amount = r.amount, what = r.what, soon = r.soon, why = r.why, st = r.status, got = r.got, note = r.note,
        by = r.by_name, title = r.by_title, at = r.created_at, on = r.decided_at, sig = s }
end

function Gov.data(me)
    local now, id = os.time(), city()
    local since = now - WEEK
    local acc = Bank.accounts[id]
    local got, days = taxTotals(since)
    local inn, out = Society.weekTotals(acc.transactions, since)
    local taxes = {}
    for _, k in ipairs(KINDS) do
        if not k.weekly or economyRuns() or weeklyWorks() then
            taxes[#taxes + 1] = { id = k.id, name = k.name, text = k.text, rate = Econ.rate(k.id), max = tonumber(G.rateMax[k.id]) or 100, got = got[k.id] or 0 }
        end
    end
    local wages, approved = {}, {}
    for _, r in ipairs(MySQL.query.await("SELECT job, SUM(gross) AS g FROM blaze_bank_paystubs WHERE created_at >= ? AND kind <> 'paycheck' GROUP BY job", { since }) or {}) do wages[r.job] = tonumber(r.g) or 0 end
    local month = os.time({ year = tonumber(os.date('%Y')), month = tonumber(os.date('%m')), day = 1, hour = 0 })
    for _, r in ipairs(MySQL.query.await("SELECT job, SUM(got) AS g FROM blaze_bank_fund_requests WHERE status = 'yes' AND decided_at >= ? GROUP BY job", { month }) or {}) do approved[r.job] = tonumber(r.g) or 0 end
    local order, isDept = departments()
    local req = {}
    if on('requests') then
        for _, r in ipairs(MySQL.query.await("SELECT * FROM blaze_bank_fund_requests WHERE status <> 'back' ORDER BY (status = 'open') DESC, id DESC LIMIT 30") or {}) do req[#req + 1] = requestView(r) end
    end
    local function dept(j)
        local a = Bank.accounts[j]
        local i, o = Society.weekTotals(a and a.transactions, since)
        local duty = 0
        for _, m in ipairs(GetOnlineMembers(j)) do if m.onduty then duty = duty + 1 end end
        return { id = j, name = Bank.accountName(j) or j, balance = a and a.amount or 0, share = tonumber(state.shares[j]) or 0, on = duty, inn = i, out = o, wages = wages[j] or 0, month = approved[j] or 0 }
    end
    local depts, others, biz = {}, {}, {}
    for _, j in ipairs(order) do depts[#depts + 1] = dept(j) end
    for _, r in ipairs(req) do if not isDept[r.d] and not others[r.d] and Bank.accounts[r.d] then others[r.d] = dept(r.d) end end -- a business that asked
    if on('money') then
        local paid = {}
        for _, r in ipairs(MySQL.query.await("SELECT note, SUM(amount) AS s FROM blaze_bank_tax WHERE kind = 'business' AND created_at >= ? GROUP BY note", { since }) or {}) do if r.note then paid[r.note] = tonumber(r.s) or 0 end end
        local jobs = GetFrameworkGroups()
        for j in pairs(jobs) do
            local a = Bank.accounts[j]
            if a and not isDept[j] and not G.jobs[j] and j ~= id then
                local i = Society.weekTotals(a.transactions, since)
                if i > 0 then biz[#biz + 1] = { name = Bank.accountName(j) or j, earned = i, tax = paid[j] or 0, staff = #GetOnlineMembers(j) } end
            end
        end
        table.sort(biz, function(a, b) return a.earned > b.earned end)
        while #biz > 8 do biz[#biz] = nil end
    end
    local moves, log, access = {}, {}, {}
    for i = 1, math.min(#acc.transactions, 12) do
        local t = acc.transactions[i]
        moves[i] = { at = t.time, text = t.title ~= Config.bankName and t.title or t.message, amount = t.trans_type == 'deposit' and t.amount or -t.amount }
    end
    for _, r in ipairs(MySQL.query.await('SELECT who, what, created_at FROM blaze_bank_gov_log ORDER BY id DESC LIMIT 60') or {}) do log[#log + 1] = { at = r.created_at, text = r.what, who = r.who } end
    if me.full then
        local grades, top = GetGrades(me.job), 0
        for _, g in ipairs(grades) do top = math.max(top, g.level) end
        for _, g in ipairs(grades) do
            local full = g.isboss == true or g.level == top
            local a = state.access[('%s:%s'):format(me.job, g.level)] or { see = true }
            access[#access + 1] = { grade = g.level, name = g.name, full = full, can = { see = a.see == true, tax = a.tax == true, send = a.send == true, say = a.say == true, fund = a.fund == true } }
        end
    end
    local wait = state.changedAt + (tonumber(O.rateHours) or 24) * 3600 - now
    return {
        name = me.name, title = me.title, full = me.full, can = me.can, label = G.stateLabel or 'State of San Andreas', treasuryLabel = acc.name, treasury = acc.amount, inn = inn, out = out,
        on = { taxes = on('taxes'), budgets = on('budgets') and not economyRuns(), requests = on('requests'), auto = on('requests') and on('autoApprove'), send = on('send'), say = on('announcements'), money = on('money'), public = on('taxes') and on('publicRates'), form = on('approvalForm') and ItemExists(O.formItem or 'blaze_approval') },
        taxes = taxes, days = days, elsewhere = economyRuns(), wait = wait > 0 and wait or 0, rateHours = tonumber(O.rateHours) or 24, order = state.orders + 1, budgetHour = O.budgetHour or 6, sayEvery = tonumber(O.announceMinutes) or 15,
        stats = cityStats(), depts = depts, others = others, biz = biz, moves = moves, req = req, auto = on('autoApprove') and state.auto or 0, access = access, public = state.public, log = log,
        signature = Collect.signature(me.cid),
    }
end

lib.callback.register('blaze_banking:server:office', function(src)
    local me = office(src)
    return me and Gov.data(me) or nil
end)

---------------------------------------------------------------------------
-- What the office can do. Each checks its own switch and the rank's rights
---------------------------------------------------------------------------
local function clean(v, max) return type(v) == 'string' and Bank.clean(v):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, max) or '' end
local function tellCity(text, title) TriggerClientEvent('blaze_banking:client:cityNews', -1, { title = title or 'Office of the Governor', text = text }) end
local GA = {}

GA.taxes = function(me, d)
    if not on('taxes') then return false, 'Changing taxes is turned off.' end
    if not me.can.tax then return false, 'Your rank can\'t change taxes.' end
    if economyRuns() then return false, 'Blaze Economy sets the tax rates while it runs.' end
    local wait = state.changedAt + (tonumber(O.rateHours) or 24) * 3600 - os.time()
    if wait > 0 then return false, ('Taxes can be changed again in %d %s.'):format(math.ceil(wait / 3600), wait <= 3600 and 'hour' or 'hours') end
    local new, words = {}, {}
    for _, k in ipairs(KINDS) do
        local v = type(d.rates) == 'table' and tonumber(d.rates[k.id])
        if v and (not k.weekly or weeklyWorks()) then
            v = math.floor(v * 2 + 0.5) / 2
            local old = Gov.rate(k.id)
            if v ~= v or v < 0 or v > (tonumber(G.rateMax[k.id]) or 100) then return false, ('%s goes from 0%% to %s%%.'):format(k.name, G.rateMax[k.id] or 100) end
            if v ~= old then new[k.id] = v words[#words + 1] = ('%s %s from %s%% to %s%%'):format(v > old and 'Raised' or 'Lowered', k.name:lower(), ('%g'):format(old), ('%g'):format(v)) end
        end
    end
    if #words == 0 then return false, 'Move a rate first.' end
    for k, v in pairs(new) do state.rates[k] = v end
    state.changedAt, state.orders = os.time(), state.orders + 1
    keep('rates') keep('changedAt') keep('orders')
    for _, w in ipairs(words) do record(me.by, w, me.src) end
    if d.tell == true and on('announcements') then tellCity(table.concat(words, '. ') .. '.', ('Tax Order No. %d'):format(state.orders)) end
    return true, d.tell == true and on('announcements') and 'Signed. The whole city has been told.' or 'Signed.'
end

GA.share = function(me, d)
    if not on('budgets') or economyRuns() then return false, 'Daily budgets are turned off.' end
    if not me.can.send then return false, 'Your rank can\'t change budgets.' end
    local _, known = departments()
    local v = math.floor(tonumber(d.share) or -1)
    if not known[d.job] then return false, 'That department doesn\'t exist.' end
    if v < 0 or v > 100 then return false, 'A share is 0% to 100%.' end
    local all = v
    for j in pairs(known) do if j ~= d.job then all = all + (tonumber(state.shares[j]) or 0) end end
    if all > 100 then return false, 'Shares can\'t go over 100%.' end
    state.shares[d.job] = v
    keep('shares')
    record(me.by, ('Daily share of %s is now %d%%'):format(Bank.accountName(d.job), v), me.src)
    return true
end

GA.send = function(me, d)
    if not on('send') then return false, 'Sending money is turned off.' end
    if not me.can.send then return false, 'Your rank can\'t send money.' end
    local _, known = departments()
    local a, note = math.floor(tonumber(d.amount) or 0), clean(d.note, 60)
    if not known[d.job] then return false, 'Pick a department.' end
    if a < 1 then return false, 'Enter an amount.' end
    local ok, err = pay(d.job, a, 'From the governor', note ~= '' and note or nil)
    if not ok then return false, err end
    record(me.by, ('Sent %s to %s%s'):format(money(a), Bank.accountName(d.job), note ~= '' and ' · ' .. note or ''), me.src)
    return true, ('%s sent to %s.'):format(money(a), Bank.accountName(d.job))
end

local lastSay = 0
GA.say = function(me, d)
    if not on('announcements') then return false, 'Announcements are turned off.' end
    if not me.can.say then return false, 'Your rank can\'t make announcements.' end
    local text = clean(d.text, 160)
    if #text < 3 then return false, 'Write a message first.' end
    local wait = lastSay + (tonumber(O.announceMinutes) or 15) * 60 - os.time()
    if wait > 0 then return false, ('You can speak to the city again in %d min.'):format(math.ceil(wait / 60)) end
    lastSay = os.time()
    tellCity(text)
    record(me.by, 'Announcement: ' .. text, me.src)
    return true, 'Sent to everyone.'
end

GA.access = function(me, d)
    if not me.full then return false, 'Only the governor decides this.' end
    local ok = false
    for _, k in ipairs(CAN) do if k == d.key then ok = true end end
    local g
    for _, x in ipairs(GetGrades(me.job)) do if x.level == tonumber(d.grade) then g = x end end
    if not ok or not g or g.isboss then return false, 'That rank always has full access.' end
    local id = ('%s:%s'):format(me.job, g.level)
    local a = state.access[id] or { see = true }
    a[d.key] = d.value == true
    state.access[id] = a
    keep('access')
    record(me.by, ('%s: "%s" turned %s'):format(g.name, ({ see = 'see the office', tax = 'change taxes', send = 'send money', say = 'announce', fund = 'approve funds' })[d.key], d.value == true and 'on' or 'off'), me.src)
    return true
end

GA.public = function(me, d)
    if not me.full then return false, 'Only the governor decides this.' end
    if not on('publicRates') then return false, 'That is turned off.' end
    state.public = d.value == true
    keep('public')
    record(me.by, state.public and 'Citizens can see the tax rates' or 'Hid the tax rates from citizens', me.src)
    return true
end

GA.auto = function(me, d)
    if not me.full then return false, 'Only the governor decides this.' end
    if not on('requests') or not on('autoApprove') then return false, 'That is turned off.' end
    local v = math.floor(tonumber(d.value) or 0)
    if not AUTO[v] then return false, 'Pick one of the amounts.' end
    state.auto = v
    keep('auto')
    record(me.by, v == 0 and 'Turned off automatic approvals' or ('Requests up to %s are approved automatically'):format(money(v)), me.src)
    return true
end

---------------------------------------------------------------------------
-- Fund requests
---------------------------------------------------------------------------
--- The signed paper as an item. Returns whether they got it
local function giveForm(src, r)
    local item = O.formItem or 'blaze_approval'
    if not on('approvalForm') or not ItemExists(item) then return false end
    local ok = exports.ox_inventory:AddItem(src, item, 1, { label = ('Funding Approval No. %d'):format(r.id), approval = r.id,
        description = ('%s  \n%s for %s  \nApproved by %s'):format(r.job_label or r.job, money(r.got), r.what, r.by_name or 'the governor') })
    if ok then MySQL.update.await('UPDATE blaze_bank_fund_requests SET copied = 1 WHERE id = ?', { r.id }) end
    return ok and true or false
end

--- Pay a request and close it. Claimed first, so two people can't approve it twice
local function approve(r, give, note, name, title, sig)
    if MySQL.update.await("UPDATE blaze_bank_fund_requests SET status = 'paying' WHERE id = ? AND status = 'open'", { r.id }) ~= 1 then return false, 'Someone already answered this one.' end
    local ok, err = pay(r.job, give, 'State funding', ('Request %d · %s'):format(r.id, r.what))
    if not ok then MySQL.update.await("UPDATE blaze_bank_fund_requests SET status = 'open' WHERE id = ?", { r.id }) return false, err end
    r.got, r.note, r.by_name, r.status = give, note ~= '' and note or nil, name, 'yes'
    MySQL.update.await("UPDATE blaze_bank_fund_requests SET status = 'yes', got = ?, note = ?, by_name = ?, by_title = ?, sig = ?, decided_at = ? WHERE id = ?",
        { give, r.note, name, title, sig and json.encode(sig) or nil, os.time(), r.id })
    local P = GetPlayerObjectFromID(r.citizenid)
    if P then
        local got = giveForm(GetSource(P), r)
        Notify(GetSource(P), { title = 'Office of the Governor', type = 'success', duration = 9000,
            description = ('%s for %s was approved. The money is in the account%s.'):format(money(give), r.what:lower(), got and ' and you got a copy of the form' or '') })
    end
    return true
end

local function openRequest(id) return MySQL.single.await("SELECT * FROM blaze_bank_fund_requests WHERE id = ? AND status = 'open'", { tonumber(id) or 0 }) end

GA.approve = function(me, d)
    if not on('requests') then return false, 'Fund requests are turned off.' end
    if not me.can.fund then return false, 'Your rank can\'t approve funds.' end
    local r = openRequest(d.no)
    if not r then return false, 'Someone already answered this one.' end
    local give = math.floor(tonumber(d.amount) or 0)
    if give < 1 then return false, 'Enter an amount.' end
    if give > r.amount then return false, 'You can\'t give more than they asked for.' end
    local ok, err = approve(r, give, clean(d.note, 120), me.name, me.title, Collect.signature(me.cid) or 'type')
    if not ok then return false, err end
    record(me.by, ('Approved %s for %s · %s'):format(money(give), r.job_label or r.job, r.what), me.src)
    return true, ('%s is in %s\'s account.'):format(money(give), r.job_label or r.job)
end

GA.deny = function(me, d)
    if not on('requests') then return false, 'Fund requests are turned off.' end
    if not me.can.fund then return false, 'Your rank can\'t decide this.' end
    local note = clean(d.note, 120)
    if #note < 3 then return false, 'Tell them why in the note first.' end
    local r = openRequest(d.no)
    if not r or MySQL.update.await("UPDATE blaze_bank_fund_requests SET status = 'no', note = ?, by_name = ?, by_title = ?, decided_at = ? WHERE id = ? AND status = 'open'",
        { note, me.name, me.title, os.time(), r.id }) ~= 1 then return false, 'Someone already answered this one.' end
    local P = GetPlayerObjectFromID(r.citizenid)
    if P then Notify(GetSource(P), { title = 'Office of the Governor', type = 'error', duration = 9000, description = ('Your request for %s was denied: "%s"'):format(money(r.amount), note) }) end
    record(me.by, ('Denied %s for %s'):format(money(r.amount), r.job_label or r.job), me.src)
    return true, 'Denied. They\'ve been told why.'
end

local function run(list, src, me, name, d)
    local fn = type(name) == 'string' and list[name]
    if not fn then return { ok = false, msg = 'Unknown action.' } end
    local ok, res, msg = pcall(fn, me, type(d) == 'table' and d or {})
    if not ok then print(('^1[blaze_banking]^7 governor %s: %s'):format(name, res)) return { ok = false, msg = 'Something went wrong.' } end
    return { ok = res == true, msg = msg }
end

local busy = {}
lib.callback.register('blaze_banking:server:officeAction', function(src, name, d)
    local me = office(src)
    if not me then return { ok = false, msg = 'You don\'t work in this office.' } end
    if busy[src] then return { ok = false, msg = 'One moment.' } end
    busy[src] = true
    local r = run(GA, src, me, name, d)
    busy[src] = nil
    me = office(src)
    r.office = me and Gov.data(me) or nil
    return r
end)

---------------------------------------------------------------------------
-- The pad on the front desk: bosses ask for money
---------------------------------------------------------------------------
--- Placed with /bankadmin. The asking itself is checked against the pad's place
local function atDesk(src)
    local at = GetEntityCoords(GetPlayerPed(src))
    for _, l in ipairs(Locations.desks) do if #(at - vector3(l.coords.x, l.coords.y, l.coords.z)) < 8.0 then return true end end
    return false
end

local function boss(src)
    if not ready or not on('requests') then return nil, 'The office isn\'t taking requests right now.' end
    if not atDesk(src) then return nil, 'Go to the pad at the governor\'s office.' end
    local P = GetPlayerObject(src)
    local j = P and GetJobInfo(P)
    if not j or G.jobs[j.name] or not Bank.accounts[j.name] or not IsBoss(src, j.name) then return nil, 'Only the boss of a department can ask for state money.' end
    return { src = src, cid = GetIdentifier(P), name = GetCharacterName(P), job = j.name, label = Bank.accountName(j.name) or j.label }
end

local function deskData(b)
    local list = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM blaze_bank_fund_requests WHERE job = ? AND status <> 'back' ORDER BY id DESC LIMIT 12", { b.job }) or {}) do
        if r.status == 'yes' and r.copied == 0 and r.citizenid == b.cid then giveForm(b.src, r) end -- they were away when it was approved
        list[#list + 1] = requestView(r, true)
    end
    return { job = b.job, dept = b.label, name = b.name, balance = GetAccountMoney(b.job) or 0, max = tonumber(O.maxRequest) or 1000000, what = Gov.what, list = list, signature = Collect.signature(b.cid), label = G.stateLabel or 'State of San Andreas' }
end

lib.callback.register('blaze_banking:server:desk', function(src)
    local b, why = boss(src)
    if not b then return nil, why end
    return deskData(b)
end)

local DA = {}
DA.ask = function(b, d)
    local a, why = math.floor(tonumber(d.amount) or 0), clean(d.why, 240)
    local max, known = tonumber(O.maxRequest) or 1000000, false
    for _, w in ipairs(Gov.what) do if w == d.what then known = true end end
    if a < 1 or a > max then return false, ('Enter an amount up to %s.'):format(money(max)) end
    if not known then return false, 'Pick what it\'s for.' end
    if not SOON[d.soon] then return false, 'Pick how soon.' end
    if #why < 10 then return false, 'Write a short reason.' end
    if MySQL.scalar.await("SELECT id FROM blaze_bank_fund_requests WHERE job = ? AND status IN ('open', 'paying') LIMIT 1", { b.job }) then return false, 'Your last request is still with the governor.' end
    local id = MySQL.insert.await('INSERT INTO blaze_bank_fund_requests (job, job_label, citizenid, name, amount, what, soon, why, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { b.job, b.label, b.cid, b.name, a, d.what, d.soon, why, os.time() })
    if not id then return false, 'Could not send it. Try again.' end
    Logs.log('government', b.src, ('%s asked for %s'):format(b.label, money(a)), { { 'For', d.what }, { 'Why', why } })
    -- small ones by themselves, once a day per department (businesses always wait for a person)
    local isDept = false
    for _, j in ipairs(G.departments or {}) do isDept = isDept or j == b.job end
    if isDept and on('autoApprove') and state.auto > 0 and a <= state.auto and a <= (GetAccountMoney(city()) or 0)
        and not MySQL.scalar.await("SELECT id FROM blaze_bank_fund_requests WHERE job = ? AND status = 'yes' AND by_title = 'Automatic' AND decided_at >= ? LIMIT 1", { b.job, os.time() - DAY }) then
        local r = openRequest(id)
        if r and approve(r, a, 'Approved automatically', 'Office of the Governor', 'Automatic') then
            record('Automatic', ('Approved %s for %s · %s'):format(money(a), b.label, d.what))
            return true, ('Approved. %s is in your department\'s account.'):format(money(a))
        end
    end
    for _, p in ipairs(GetPlayers()) do
        local me = office(tonumber(p))
        if me and me.can.fund then Notify(me.src, { title = 'Governor\'s Office', type = 'inform', duration = 9000, description = ('%s asks for %s (%s).'):format(b.label, money(a), d.what:lower()) }) end
    end
    return true, 'Sent to the governor.'
end
DA.back = function(b)
    if MySQL.update.await("UPDATE blaze_bank_fund_requests SET status = 'back', decided_at = ? WHERE job = ? AND status = 'open'", { os.time(), b.job }) < 1 then return false, 'The governor already answered it.' end
    Logs.log('government', b.src, ('%s took its request back'):format(b.label))
    return true, 'Taken back.'
end

lib.callback.register('blaze_banking:server:deskAction', function(src, name, d)
    local b, why = boss(src)
    if not b then return { ok = false, msg = why } end
    if busy[src] then return { ok = false, msg = 'One moment.' } end
    busy[src] = true
    local r = run(DA, src, b, name, d)
    busy[src] = nil
    r.desk = deskData(b)
    return r
end)
AddEventHandler('playerDropped', function() busy[source] = nil end)

--- The approval form: read by whoever holds the item, or by the office
lib.callback.register('blaze_banking:server:approval', function(src, id)
    id = math.floor(tonumber(id) or 0)
    local may = office(src) ~= nil
    if not may and GetResourceState('ox_inventory') == 'started' then
        for _, s in pairs(exports.ox_inventory:Search(src, 'slots', O.formItem or 'blaze_approval') or {}) do if s.metadata and s.metadata.approval == id then may = true end end
    end
    local r = may and MySQL.single.await("SELECT * FROM blaze_bank_fund_requests WHERE id = ? AND status = 'yes'", { id })
    return r and requestView(r, true) or nil
end)

---------------------------------------------------------------------------
-- The bank app: a small "Taxes" box for everyone
---------------------------------------------------------------------------
table.insert(DataHooks, function(_, d, ctx)
    d.office = d.government and on('enabled')
    if ctx.session.atm or not state.public or not on('taxes') or not on('publicRates') then return end
    local list = {}
    for _, k in ipairs(KINDS) do
        local r = Econ.rate(k.id)
        if r > 0 then list[#list + 1] = { name = k.name, rate = r } end
    end
    if #list > 0 then d.taxes = list end
end)

CreateThread(function()
    Settings.wait()
    if not O.command then return end
    lib.addCommand(O.command, { help = 'Open the Governor\'s Office (government jobs)' }, function(src) TriggerClientEvent('blaze_banking:client:openCity', src) end)
end)
