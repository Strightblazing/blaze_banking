-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Society screen (bosses): funds and who can touch them, payroll, bonuses, department cards.
-- City screen (government jobs): read-only view of the city account and every department.
-- Opened from blaze_bossmenu, /society, or the client export OpenSociety(job).
Society = {}
local money = Bank.money
local PR = Config.payroll
local WEEK = 7 * 86400

local function cidName(src)
    local Player = GetPlayerObject(src)
    return Player and GetIdentifier(Player), Player and GetCharacterName(Player)
end

local function saveSociety(job, fields)
    MySQL.insert.await('INSERT INTO blaze_bank_society (job, access, last_payroll) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE access = COALESCE(VALUES(access), access), last_payroll = COALESCE(VALUES(last_payroll), last_payroll)',
        { job, fields.access and json.encode(fields.access) or nil, fields.last_payroll })
end

--- Hours on duty since a time (qbx_management / blaze_bossmenu time clock table)
local function hoursSince(job, since)
    local ok, rows = pcall(function()
        return MySQL.query.await([[SELECT citizenid, SUM(GREATEST(0, COALESCE(last_checkout, UNIX_TIMESTAMP()) - GREATEST(last_checkin, ?))) AS secs
            FROM player_jobs_activity WHERE job = ? AND (last_checkout IS NULL OR last_checkout >= ?) GROUP BY citizenid]], { since, job, since })
    end)
    local out = {}
    if ok and rows then for _, r in ipairs(rows) do out[r.citizenid] = math.floor((tonumber(r.secs) or 0) / 36) / 100 end end
    return out
end

local function hourlyRate(grade)
    return math.floor((grade and grade.payment or 0) * (60 / Econ.interval()))
end

--- Pay an employee from the society: income tax, stub, history lines.
--- Returns ok, msg, net
function Society.pay(job, cid, gross, kind, opts)
    opts = opts or {}
    gross = math.floor(tonumber(gross) or 0)
    if gross <= 0 then return false, 'Nothing to pay.' end
    local cap = kind == 'bonus' and PR.maxBonus or PR.maxPerPerson
    if gross > cap then return false, ('At most %s per person.'):format(money(cap)) end
    if Bank.isFrozen(job) then return false, 'The department account is frozen.' end
    if not RemoveAccountMoney(job, gross) then return false, ('%s doesn\'t have %s.'):format(Bank.accountName(job), money(gross)) end
    local tax = PR.tax and not (Gov and Gov.exempt(job)) and Econ.tax(gross, 'income') or 0
    local net = gross - tax
    if not AddBankByCid(cid, net, kind == 'bonus' and 'bonus' or 'payroll') then
        AddAccountMoney(job, gross)
        return false, 'Could not reach their bank account.'
    end
    if tax > 0 then Econ.collect('income', gross, tax, job) end
    local name = opts.name or GetNameByCid(cid)
    Stubs.add({ citizenid = cid, name = name, gross = gross, tax = tax, net = net, kind = kind, job = job, jobLabel = Bank.accountName(job),
        gradeLabel = opts.gradeLabel, paidFrom = job, issuedBy = opts.issuedByName or 'Boss', note = opts.note, hours = opts.hours, period = opts.period })
    Bank.transaction(job, kind == 'bonus' and ('Bonus · %s'):format(name) or ('Payroll · %s'):format(name), gross,
        opts.note or (kind == 'bonus' and 'Bonus' or 'Payroll'), Bank.accountName(job), name, 'withdraw', nil, kind == 'bonus' and 'bonus' or 'payroll')
    Bank.societyLog(job, opts.issuedBy, opts.issuedByName, kind, gross, ('%s · %s'):format(name, opts.note or ''))
    return true, nil, net
end

--- Bonus from a society to one employee (used by blaze_bossmenu's Give bonus). Server-side only.
--- by: source of the boss (nil = system). Returns ok, msg
local function payBonus(by, job, cid, amount, reason)
    local bcid, bname = nil, 'Boss'
    if by then bcid, bname = cidName(by) end
    local ok, msg = Society.pay(job, cid, amount, 'bonus', { note = reason, issuedBy = bcid, issuedByName = bname })
    return ok, msg
end
exports('PayBonus', function(by, job, cid, amount, reason)
    if type(by) == 'number' then return Bank.as(by, payBonus, by, job, cid, amount, reason) end
    return payBonus(by, job, cid, amount, reason)
end)

--- Pay anyone from a society with a stub (kind 'payroll'). Server-side only.
exports('PayEmployee', function(job, cid, amount, opts)
    return Society.pay(job, cid, amount, 'payroll', opts)
end)

---------------------------------------------------------------------------
-- Society data
---------------------------------------------------------------------------
local function weekTotals(list, since)
    local inn, out = 0, 0
    for _, t in ipairs(list or {}) do
        if (t.time or 0) < since then break end
        if t.trans_type == 'deposit' then inn = inn + t.amount else out = out + t.amount end
    end
    return inn, out
end

Society.weekTotals = weekTotals

function Society.data(src, job)
    local acc = Bank.accounts[job]
    if not acc then return end
    local now = os.time()
    local inn, out = weekTotals(acc.transactions, now - WEEK)
    local row = MySQL.single.await('SELECT last_payroll FROM blaze_bank_society WHERE job = ?', { job }) or {}
    local since = row.last_payroll or (now - WEEK)
    local grades = GetGrades(job)
    local byLevel = {}
    for _, g in ipairs(grades) do
        byLevel[g.level] = g
        local a = Bank.gradeAccess(job, g.level)
        g.view, g.deposit, g.withdrawDaily = g.isboss or a.view, g.isboss or a.deposit, g.isboss and -1 or a.withdrawDaily
    end
    local hours = hoursSince(job, since)
    local staff = {}
    local myCid = Bank.cidOf(src)
    for _, m in ipairs(GetAllMembers(job)) do
        local g = byLevel[tonumber(m.grade)]
        staff[#staff + 1] = { cid = m.cid, name = m.name, grade = tonumber(m.grade), gradeLabel = m.gradeLabel, online = m.src ~= nil, onduty = m.onduty,
            hours = hours[m.cid] or 0, rate = hourlyRate(g), isMe = m.cid == myCid }
    end
    table.sort(staff, function(a, b) return (a.grade or 0) > (b.grade or 0) end)
    local cards = {}
    if Config.cards.enabled then
        local ws = now - (now % 86400) - tonumber(os.date('%w', now)) * 86400
        for _, r in ipairs(MySQL.query.await([[SELECT c.*, (SELECT COALESCE(SUM(s.amount),0) FROM blaze_bank_card_spend s WHERE s.card = c.id AND s.created_at >= ?) AS spent
            FROM blaze_bank_cards c WHERE c.account = ? AND c.kind = 'dept' ORDER BY (c.status = 'active') DESC, c.created_at DESC LIMIT 60]], { ws, job }) or {}) do
            cards[#cards + 1] = { id = r.id, holder = r.holder_name, holderCid = r.holder, purpose = r.purpose, limit = r.week_limit, spent = tonumber(r.spent) or 0,
                status = r.status ~= 'active' and r.status or (r.frozen == 1 and 'frozen' or 'active'), allowed = r.allowed and json.decode(r.allowed) or {},
                issuedBy = r.issued_by_name, created = r.created_at }
        end
    end
    local history = {}
    for i = 1, math.min(#acc.transactions, 200) do
        local t = acc.transactions[i]
        history[#history + 1] = { id = t.trans_id, title = t.title, message = t.message, amount = t.amount, type = t.trans_type, issuer = t.issuer, receiver = t.receiver, time = t.time, category = t.category,
            by = t.by, byRank = t.byRank, source = t.source }
    end
    local weekly = inn > 0 and out > 0 and out - inn or 0
    return {
        job = job, label = Bank.accountName(job) or acc.name, balance = acc.amount, weekIn = inn, weekOut = out, lowWarn = Config.society.lowBalanceWarn,
        runwayWeeks = weekly > 0 and math.floor(acc.amount / weekly) or nil,
        grades = grades, staff = staff, payrollSince = since, cards = cards, history = history,
        categories = Config.cards.categories, cardsOn = Cards.deptOn(), cardLook = Cards.look(job), maxCardLimit = Config.cards.deptMaxLimit, payrollOn = PR.enabled, maxBonus = PR.maxBonus, maxPay = PR.maxPerPerson,
        defaultCardLimit = Config.cards.deptDefaultLimit, maxCardLimit = Config.cards.deptMaxLimit,
        incomeRate = PR.tax and Econ.rate('income') or 0, economyOn = Econ.on(),
        collectOn = Collect.enabled(), paycheckMode = Collect.mode(job), paycheckWaiting = Collect.enabled() and Collect.jobWaiting(job) or nil,
    }
end

lib.callback.register('blaze_banking:server:society', function(src, job)
    if type(job) ~= 'string' or not IsBoss(src, job) then return nil end
    return Society.data(src, job)
end)

---------------------------------------------------------------------------
-- Society actions
---------------------------------------------------------------------------
local SA = {}
Society.actions = SA -- other files add theirs (bills.lua: cancelBill, remindBill)

SA.setAccess = function(src, job, d)
    local grade = tonumber(d.grade)
    if not grade then return false, 'Pick a grade.' end
    Bank.societyAccess[job] = Bank.societyAccess[job] or {}
    local daily = math.floor(tonumber(d.withdrawDaily) or 0)
    if daily < -1 then daily = -1 end
    Bank.societyAccess[job][tostring(grade)] = { view = d.view ~= false, deposit = d.deposit == true, withdrawDaily = daily }
    saveSociety(job, { access = Bank.societyAccess[job] })
    return true, 'Saved.'
end

SA.payroll = function(src, job, d)
    if not PR.enabled then return false, 'Payroll is turned off.' end
    local cid, name = cidName(src)
    local lines = type(d.lines) == 'table' and d.lines or {}
    local members = {}
    for _, m in ipairs(GetAllMembers(job)) do members[m.cid] = m end
    local total = 0
    for _, l in ipairs(lines) do
        l.amount = math.floor(tonumber(l.amount) or 0)
        if not members[l.cid] then return false, 'Someone on the list isn\'t in this job any more.' end
        if l.amount < 0 or l.amount > PR.maxPerPerson then return false, ('At most %s per person.'):format(money(PR.maxPerPerson)) end
        total = total + l.amount
    end
    if total <= 0 then return false, 'Nobody to pay.' end
    if (GetAccountMoney(job) or 0) < total then return false, ('%s has %s; this payroll needs %s.'):format(Bank.accountName(job), money(GetAccountMoney(job) or 0), money(total)) end
    local paid, people = 0, 0
    local period = ('%s – %s'):format(os.date('%b %d', tonumber(d.since) or os.time() - WEEK), os.date('%b %d'))
    local note = d.note and Bank.clean(d.note):sub(1, 120) or nil
    for _, l in ipairs(lines) do
        if l.amount > 0 then
            local m = members[l.cid]
            local ok = Society.pay(job, l.cid, l.amount, 'payroll', { name = m.name, gradeLabel = m.gradeLabel, issuedBy = cid, issuedByName = name, note = note,
                hours = tonumber(l.hours), period = period })
            if ok then paid = paid + l.amount; people = people + 1 end
        end
    end
    saveSociety(job, { last_payroll = os.time() })
    return true, ('Paid %s to %d %s. Pay stubs sent.'):format(money(paid), people, people == 1 and 'person' or 'people')
end

SA.bonus = function(src, job, d)
    local cid, name = cidName(src)
    local targets = type(d.cids) == 'table' and d.cids or { d.cid }
    local amount = math.floor(tonumber(d.amount) or 0)
    if amount < 1 or amount > PR.maxBonus then return false, ('Pick $1 to %s.'):format(money(PR.maxBonus)) end
    local note = d.note and Bank.clean(d.note):sub(1, 120) or nil
    local members = {}
    for _, m in ipairs(GetAllMembers(job)) do members[m.cid] = m end
    local n = 0
    for _, t in ipairs(targets) do
        if t == cid then return false, 'You can\'t give yourself a bonus.' end
        local m = members[t]
        if m and Society.pay(job, t, amount, 'bonus', { name = m.name, gradeLabel = m.gradeLabel, issuedBy = cid, issuedByName = name, note = note }) then n = n + 1 end
    end
    if n == 0 then return false, 'Nobody was paid.' end
    return true, ('Paid a %s bonus to %d %s.'):format(money(amount), n, n == 1 and 'person' or 'people')
end

SA.issueCard = function(src, job, d)
    if not Cards.deptOn() then return false, 'Department cards are turned off.' end
    local cid, name = cidName(src)
    local member
    for _, m in ipairs(GetOnlineMembers(job)) do if m.cid == d.cid then member = m end end
    if not member then return false, 'They must be online and in this job to get the card.' end
    local limit = math.floor(tonumber(d.weekLimit) or Config.cards.deptDefaultLimit)
    if limit < 1 or limit > Config.cards.deptMaxLimit then return false, ('Weekly limit: $1 to %s.'):format(money(Config.cards.deptMaxLimit)) end
    local allowed = {}
    for k in pairs(Config.cards.categories) do if type(d.allowed) == 'table' and d.allowed[k] then allowed[k] = true end end
    if not next(allowed) then return false, 'Pick at least one place the card works.' end
    local ok, msg, r = Cards.issue({ kind = 'dept', account = job, holder = member.cid, holderSrc = member.src, holderName = member.name,
        issuedBy = cid, issuedByName = name, weekLimit = limit, allowed = allowed, purpose = d.purpose and Bank.clean(d.purpose):sub(1, 60) or nil,
        expiresDays = tonumber(d.expiresDays) or 0 })
    if not ok then return false, msg end
    Bank.societyLog(job, cid, name, 'card', 0, ('Issued card %s to %s (%s/week)'):format(r.id, member.name, money(limit)))
    Notify(member.src, { kind = 'cards', description = ('%s gave you a %s card (%s a week).'):format(name, Bank.accountName(job), money(limit)), type = 'success' })
    return true, msg or ('Card %s issued to %s.'):format(r.id, member.name), { id = r.id }
end

SA.updateCard = function(src, job, d)
    local r = Cards.load(d.id)
    if not r or r.account ~= job or r.kind ~= 'dept' then return false, 'Card not found.' end
    if r.status == 'cancelled' then return false, 'This card was cancelled.' end
    local wasFrozen, oldLimit = r.frozen == 1, r.week_limit
    if d.weekLimit then
        local limit = math.floor(tonumber(d.weekLimit) or 0)
        if limit < 1 or limit > Config.cards.deptMaxLimit then return false, ('Weekly limit: $1 to %s.'):format(money(Config.cards.deptMaxLimit)) end
        r.week_limit = limit
    end
    if type(d.allowed) == 'table' then
        local allowed = {}
        for k in pairs(Config.cards.categories) do if d.allowed[k] then allowed[k] = true end end
        r.allowed = allowed
    end
    if d.frozen ~= nil then
        r.frozen = d.frozen and 1 or 0
        r.note = d.frozen and 'boss' or nil
        if not d.frozen and r.status == 'lost' then r.status = 'active' end
    end
    if d.unlock then r.wrong_pins = 0 end
    Cards.save(r)
    local card = ('Your %s card '):format(Bank.accountName(job))
    if (r.frozen == 1) ~= wasFrozen then Alerts.cid(r.holder, src, { kind = 'cards', type = r.frozen == 1 and 'warning' or 'success', description = card .. (r.frozen == 1 and 'was frozen.' or 'works again.') })
    elseif r.week_limit ~= oldLimit then Alerts.cid(r.holder, src, { kind = 'cards', type = 'inform', description = ('%snow has a limit of %s a week.'):format(card, money(r.week_limit)) }) end
    return true, 'Card updated.'
end

SA.cancelCard = function(src, job, d)
    local r = Cards.load(d.id)
    if not r or r.account ~= job or r.kind ~= 'dept' then return false, 'Card not found.' end
    Cards.cancel(r.id, 'Cancelled by boss')
    Alerts.cid(r.holder, src, { kind = 'cards', type = 'warning', description = ('Your %s card was cancelled.'):format(Bank.accountName(job)) })
    local cid, name = cidName(src)
    Bank.societyLog(job, cid, name, 'card', 0, ('Cancelled card %s (%s)'):format(r.id, r.holder_name or '?'))
    return true, 'Card cancelled. It stops working at once.'
end

lib.callback.register('blaze_banking:server:societyAction', function(src, job, name, d)
    if type(job) ~= 'string' or not IsBoss(src, job) then return { ok = false, msg = 'You are not a boss here.' } end
    local fn = SA[name]
    if not fn then return { ok = false, msg = 'Unknown action.' } end
    local ok, res, msg, extra = pcall(fn, src, job, type(d) == 'table' and d or {})
    if not ok then print(('^1[blaze_banking]^7 society %s: %s'):format(name, res)) return { ok = false, msg = 'Something went wrong.' } end
    if res == true then Logs.society(src, job, name, type(d) == 'table' and d or {}, msg) end
    return { ok = res == true, msg = msg, extra = extra, society = Society.data(src, job) }
end)

---------------------------------------------------------------------------
-- Boss shortcut in the app + /society
---------------------------------------------------------------------------
table.insert(DataHooks, function(src, d, ctx)
    if ctx.session.atm then return end
    local list = {}
    for _, j in ipairs(GetJobs(ctx.Player)) do
        if Bank.accounts[j.name] and IsBoss(src, j.name) then list[#list + 1] = { job = j.name, label = Bank.accountName(j.name) } end
    end
    d.bossOf = list
    d.government = Society.isGov(ctx.Player)
end)

CreateThread(function()
    Settings.wait() -- the command name can be changed in /bankadmin
    if not Config.society.command then return end
    lib.addCommand(Config.society.command, { help = 'Open your society account (bosses)' }, function(src)
        local Player = GetPlayerObject(src)
        local job = Player and GetJobInfo(Player)
        if not job or not IsBoss(src, job.name) then return Notify(src, { description = 'Only bosses can open the society account.', type = 'error' }) end
        TriggerClientEvent('blaze_banking:client:openSociety', src, job.name)
    end)
end)

---------------------------------------------------------------------------
-- City (government jobs): read only
---------------------------------------------------------------------------
local G = Config.government

function Society.isGov(Player)
    if not G.enabled or not Player then return false end
    local j = GetJobInfo(Player)
    local min = j and G.jobs[j.name]
    return min ~= nil and (tonumber(j.grade) or 0) >= min
end

local function taxByKind(since)
    local ok, rows = pcall(function()
        return MySQL.query.await(Econ.on() and 'SELECT kind, SUM(amount) AS total FROM blaze_economy_tax WHERE ts >= FROM_UNIXTIME(?) GROUP BY kind ORDER BY total DESC'
            or 'SELECT kind, SUM(amount) AS total FROM blaze_bank_tax WHERE created_at >= ? GROUP BY kind ORDER BY total DESC', { since })
    end)
    local out = {}
    if ok and rows then for _, r in ipairs(rows) do out[#out + 1] = { kind = r.kind, total = tonumber(r.total) or 0 } end end
    return out
end

lib.callback.register('blaze_banking:server:city', function(src)
    local Player = GetPlayerObject(src)
    if not Society.isGov(Player) then return nil end
    local now = os.time()
    local since = now - WEEK
    local jobs = GetFrameworkGroups()
    local order, seen = {}, {}
    for _, j in ipairs(G.departments or {}) do if Bank.accounts[j] then order[#order + 1] = j seen[j] = true end end
    local rest = {}
    for name in pairs(jobs) do if not seen[name] and Bank.accounts[name] and name ~= G.cityAccount and name ~= 'unemployed' then rest[#rest + 1] = name end end
    table.sort(rest)
    for _, j in ipairs(rest) do order[#order + 1] = j end

    local payroll, cards = {}, {}
    for _, r in ipairs(MySQL.query.await('SELECT job, SUM(gross) AS g, COUNT(*) AS n FROM blaze_bank_paystubs WHERE created_at >= ? GROUP BY job', { since }) or {}) do
        payroll[r.job] = { gross = tonumber(r.g) or 0, stubs = tonumber(r.n) or 0 }
    end
    for _, r in ipairs(MySQL.query.await([[SELECT c.account, COUNT(DISTINCT c.id) AS cards, COALESCE(SUM(s.amount), 0) AS spent FROM blaze_bank_cards c
        LEFT JOIN blaze_bank_card_spend s ON s.card = c.id AND s.created_at >= ? WHERE c.kind = 'dept' AND c.status = 'active' GROUP BY c.account]], { since }) or {}) do
        cards[r.account] = { cards = tonumber(r.cards) or 0, spent = tonumber(r.spent) or 0 }
    end
    local depts = {}
    for _, j in ipairs(order) do
        local acc = Bank.accounts[j]
        local inn, out = weekTotals(acc.transactions, since)
        local p, c = payroll[j] or {}, cards[j] or {}
        if acc.amount ~= 0 or inn > 0 or out > 0 or seen[j] then
            depts[#depts + 1] = { job = j, label = acc.name, balance = acc.amount, weekIn = inn, weekOut = out, payroll = p.gross or 0, stubs = p.stubs or 0,
                cards = c.cards or 0, cardSpend = c.spent or 0, staff = #GetOnlineMembers(j), featured = seen[j] == true }
        end
    end
    local city = Bank.accounts[G.cityAccount]
    local cityIn, cityOut = 0, 0
    if city then cityIn, cityOut = weekTotals(city.transactions, since) end
    local recent = {}
    if city then
        for i = 1, math.min(#city.transactions, 25) do
            local t = city.transactions[i]
            recent[#recent + 1] = { title = t.title, message = t.message, amount = t.amount, type = t.trans_type, time = t.time }
        end
    end
    return {
        cityLabel = city and city.name or 'City', cityBalance = city and city.amount or 0, cityIn = cityIn, cityOut = cityOut,
        taxes = taxByKind(since), departments = depts, recent = recent, economyOn = Econ.on(),
        rates = (Econ.on() or Gov) and { income = Econ.rate('income'), sales = Econ.rate('sales'), transfer = Econ.rate('transfer'), business = Econ.rate('business') } or nil,
    }
end)
