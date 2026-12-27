-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Pay stubs: every automatic paycheck, payroll run and bonus. Shown in the app, printable as an item.
Stubs = {}
local P = Config.paystubs
local money = Bank.money

--- Record a stub and the matching line in the employee's history.
--- s: citizenid, gross, tax, net, kind ('paycheck'|'payroll'|'bonus'), job, jobLabel, gradeLabel, paidFrom, issuedBy, note, hours, period, name
---    held = true: the paycheck waits at the bank (server/collect.lua), so no bank history line until it's collected
function Stubs.add(s)
    if not s or not s.citizenid then return end
    if not P.enabled then -- no stubs: still tell the player (paid in, or waiting at the bank)
        local Player = GetPlayerObjectFromID(s.citizenid)
        if Player then TriggerClientEvent('blaze_banking:client:payStub', GetSource(Player), { kind = s.kind or 'paycheck', net = math.floor(tonumber(s.net) or 0),
            gross = math.floor(tonumber(s.gross) or 0), tax = math.floor(tonumber(s.tax) or 0), job = s.jobLabel, held = s.held == true, noStub = true }) end
        return
    end
    local gross, tax = math.floor(tonumber(s.gross) or 0), math.floor(tonumber(s.tax) or 0)
    local net = math.floor(tonumber(s.net) or (gross - tax))
    local id = MySQL.insert.await([[INSERT INTO blaze_bank_paystubs (citizenid, name, job, job_label, grade_label, kind, gross, tax, net, paid_from, issued_by, note, hours, period, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
        s.citizenid, s.name, s.job, s.jobLabel, s.gradeLabel, s.kind or 'paycheck', gross, tax, net, s.paidFrom, s.issuedBy,
        s.note and Bank.clean(s.note):sub(1, 160) or nil, s.hours, s.period, os.time() })
    local title = ({ paycheck = 'Paycheck', payroll = 'Payroll', bonus = 'Bonus' })[s.kind or 'paycheck'] or 'Pay'
    if not s.held then Bank.transaction(s.citizenid, title, net, ('%s%s · stub #%s%s'):format((s.kind or 'paycheck') == 'paycheck' and Collect.memo(s.job) .. ' · ' or '', s.jobLabel or s.job or 'Employer', id or '?', tax > 0 and (' · ' .. money(tax) .. ' tax') or ''),
        s.jobLabel or s.job or 'Employer', s.name or s.citizenid, 'deposit', nil, s.kind == 'bonus' and 'bonus' or 'paycheck') end
    local Player = GetPlayerObjectFromID(s.citizenid)
    if Player then TriggerClientEvent('blaze_banking:client:payStub', GetSource(Player), { id = id, kind = s.kind or 'paycheck', net = net, gross = gross, tax = tax, job = s.jobLabel, held = s.held == true }) end
    return id
end
exports('AddPayStub', Stubs.add)

--- Paycheck for qbx_core's sendPaycheck when Blaze Economy isn't running (README > Paychecks).
--- Takes the governor's income tax, pays the bank and writes the stub. With Blaze Economy, keep its PayPaycheck: it sends the stub with the tax.
exports('PayPaycheck', function(player, payment)
    payment = math.floor(tonumber(payment) or 0)
    if payment <= 0 or not player then return end
    local job = player.PlayerData.job or {}
    local tax = Gov and not Gov.exempt(job.name) and Econ.tax(payment, 'income') or 0
    local net = payment - tax
    if tax > 0 then Econ.collect('income', payment, tax, job.name) end
    local held = Collect.pay(player, net, job.name, job.label) -- deposit, or wait at the bank (Config.paychecks)
    Stubs.add({ held = held, citizenid = player.PlayerData.citizenid, name = GetCharacterName(player), gross = payment, tax = tax, net = net, kind = 'paycheck',
        job = job.name, jobLabel = job.label, gradeLabel = job.grade and job.grade.name, paidFrom = job.name,
        issuedBy = 'Automatic', period = ('Every %d min on duty'):format(math.floor(Econ.interval())) })
end)

table.insert(DataHooks, function(_, d, ctx)
    if not P.enabled or ctx.session.atm then return end
    local rows = MySQL.query.await('SELECT * FROM blaze_bank_paystubs WHERE citizenid = ? ORDER BY id DESC LIMIT 40', { ctx.cid }) or {}
    local monthStart = os.time({ year = tonumber(os.date('%Y')), month = tonumber(os.date('%m')), day = 1, hour = 0 })
    local yearStart = os.time({ year = tonumber(os.date('%Y')), month = 1, day = 1, hour = 0 })
    local tot = MySQL.single.await([[SELECT COALESCE(SUM(CASE WHEN created_at >= ? THEN net END),0) AS mNet, COALESCE(SUM(CASE WHEN created_at >= ? THEN tax END),0) AS mTax,
        COALESCE(SUM(gross),0) AS yGross, COALESCE(SUM(tax),0) AS yTax FROM blaze_bank_paystubs WHERE citizenid = ? AND created_at >= ?]], { monthStart, monthStart, ctx.cid, yearStart }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { id = r.id, kind = r.kind, job = r.job_label or r.job, grade = r.grade_label, gross = r.gross, tax = r.tax, net = r.net,
            paidFrom = r.paid_from, issuedBy = r.issued_by, note = r.note, hours = r.hours and tonumber(r.hours), period = r.period, time = r.created_at, name = r.name }
    end
    d.stubs = { list = list, monthNet = tot.mNet or 0, monthTax = tot.mTax or 0, yearGross = tot.yGross or 0, yearTax = tot.yTax or 0 }
end)

Actions.printStub = function(src, data)
    if not ItemExists(P.printItem) then return false, 'Printing is turned off.' end
    local cid = Bank.cidOf(src)
    local r = MySQL.single.await('SELECT * FROM blaze_bank_paystubs WHERE id = ? AND citizenid = ?', { tonumber(data.id), cid })
    if not r then return false, 'Stub not found.' end
    local desc = ('%s · %s\n%s · %s\nGross %s · Tax %s\nNet %s'):format(r.job_label or r.job or 'Employer', os.date('%b %d %Y', r.created_at), r.name or cid,
        r.grade_label or '', money(r.gross), money(r.tax), money(r.net))
    if r.note then desc = desc .. '\n"' .. r.note .. '"' end
    local ok = exports.ox_inventory:AddItem(src, P.printItem, 1, { label = ('Pay stub #%d'):format(r.id), description = desc, stub = r.id })
    if not ok then return false, 'No room in your pockets.' end
    return true, 'Printed.'
end

CreateThread(function()
    Wait(20000)
    MySQL.query('DELETE FROM blaze_bank_paystubs WHERE created_at < ?', { os.time() - (P.keepDays or 90) * 86400 })
    MySQL.query('DELETE FROM blaze_bank_card_spend WHERE created_at < ?', { os.time() - 60 * 86400 })
end)
