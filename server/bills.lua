-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Bills: our own invoices with line items, due dates and reminders. Sent and managed with /bill (ox_lib menus),
-- paid in the app, with /bills or straight from the "new bill" popup. Bosses see their business's bills in /bill and
-- on the society screen. bs_billing invoices still show while that resource runs; with it stopped, its unpaid invoices
-- are moved over once (Config.bills.importBsBilling).
Bills = {}
local BL = Config.bills or {}
local DAY = 86400

local function ownOn() return BL.enabled ~= false and BL.own ~= false end
local function bsOn() return BL.enabled ~= false and BL.bsBilling ~= false and GetResourceState('bs_billing') == 'started' end
local function money(n) return Bank.money(n) end
local function maxAmount() return BL.maxAmount or 100000 end

---------------------------------------------------------------------------
-- Table (+ columns added in 1.3.0) and the one-time bs_billing import
---------------------------------------------------------------------------
local function addColumn(name, def)
    local has = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'blaze_bank_bills' AND COLUMN_NAME = ?]], { name })
    if (tonumber(has) or 0) == 0 then MySQL.query.await(('ALTER TABLE `blaze_bank_bills` ADD COLUMN `%s` %s'):format(name, def)) end
end

local function importBs()
    if BL.importBsBilling == false or GetResourceState('bs_billing') == 'started' then return end
    local has = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bs_billing_invoices']])
    if (tonumber(has) or 0) == 0 then return end
    local n = MySQL.update.await([[INSERT INTO blaze_bank_bills (payer, payer_name, issuer, issuer_name, account, account_label, amount, reason, status, created_at, ref)
        SELECT i.recipient_id, i.recipient_name_snapshot, i.issuer_id, i.issuer_name_snapshot,
            IF(i.issuer_type = 'business' AND i.issuer_job IS NOT NULL AND i.issuer_job <> '', i.issuer_job, i.issuer_id),
            i.issuer_name_snapshot, i.amount, LEFT(i.reason, 128), 'open', UNIX_TIMESTAMP(i.created_at), CONCAT('bs:', i.id)
        FROM bs_billing_invoices i
        WHERE i.status = 'outstanding' AND i.amount > 0
            AND COALESCE(IF(i.issuer_type = 'business' AND i.issuer_job IS NOT NULL AND i.issuer_job <> '', i.issuer_job, i.issuer_id), '') <> ''
            AND NOT EXISTS (SELECT 1 FROM blaze_bank_bills b WHERE b.ref = CONCAT('bs:', i.id))]])
    if (tonumber(n) or 0) > 0 then print(('^2[blaze_banking]^7 moved %d unpaid bs_billing invoice(s) into Blaze Banking bills.'):format(n)) end
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_bills` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `payer` varchar(50) NOT NULL, `payer_name` varchar(64) NULL,
        `issuer` varchar(50) NULL, `issuer_name` varchar(64) NULL, `account` varchar(50) NOT NULL, `account_label` varchar(64) NULL,
        `amount` int NOT NULL, `reason` varchar(128) NULL, `status` varchar(12) NOT NULL DEFAULT 'open',
        `created_at` int NOT NULL, `paid_at` int NULL,
        PRIMARY KEY (`id`), INDEX `payer` (`payer`, `status`), INDEX `issuer` (`issuer`, `status`), INDEX `account` (`account`, `status`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    addColumn('items', 'TEXT NULL')
    addColumn('note', 'varchar(255) NULL')
    addColumn('due_at', 'int NULL')
    addColumn('reminded_at', 'int NULL')
    addColumn('closed_by', 'varchar(64) NULL')
    addColumn('ref', 'varchar(40) NULL')
    local ok, err = pcall(importBs)
    if not ok then print(('^3[blaze_banking]^7 bs_billing import skipped: %s'):format(err)) end
end)

---------------------------------------------------------------------------
-- Views
---------------------------------------------------------------------------
local function decode(s)
    if type(s) ~= 'string' or s == '' then return nil end
    local ok, v = pcall(json.decode, s)
    return ok and type(v) == 'table' and v or nil
end

local function view(b)
    local now = os.time()
    return { id = b.id, src = 'blaze', amount = b.amount, reason = b.reason, status = b.status, from = b.account_label or b.issuer_name or 'Unknown',
        account = b.account, issuer = b.issuer_name, to = b.payer_name, created = b.created_at, paid = b.paid_at, due = b.due_at,
        overdue = b.status == 'open' and b.due_at ~= nil and b.due_at < now or nil, items = decode(b.items), note = b.note,
        reminded = b.reminded_at, closedBy = b.closed_by, imported = b.ref and b.ref:sub(1, 3) == 'bs:' or nil,
        -- for the ox_lib menus (client Lua has no os.date)
        dueIn = b.due_at and b.due_at - now or nil, createdText = b.created_at and os.date('%b %d, %H:%M', b.created_at) or nil,
        dueText = b.due_at and os.date('%b %d', b.due_at) or nil, paidText = b.paid_at and os.date('%b %d, %H:%M', b.paid_at) or nil }
end

local function list(sql, args)
    local out = {}
    for _, b in ipairs(MySQL.query.await(sql, args) or {}) do out[#out + 1] = view(b) end
    return out
end

---------------------------------------------------------------------------
-- Lines: { label, qty, price }. Clean them and add them up.
---------------------------------------------------------------------------
local function cleanItems(items)
    if type(items) ~= 'table' then return nil, 'Add at least one line.' end
    local out, total = {}, 0
    for i, l in ipairs(items) do
        if i > (BL.maxLines or 8) then return nil, ('At most %d lines on a bill.'):format(BL.maxLines or 8) end
        local label = Bank.clean(tostring(l.label or '')):sub(1, 48)
        local qty = math.floor(tonumber(l.qty) or 1)
        local price = math.floor(tonumber(l.price) or 0)
        if #label < 2 then return nil, 'Every line needs a name.' end
        if qty < 1 or qty > 99 then return nil, 'Quantity is 1 to 99.' end
        if price < 0 or price > maxAmount() then return nil, 'A price is out of range.' end
        out[#out + 1] = { label = label, qty = qty, price = price }
        total = total + qty * price
    end
    if #out == 0 then return nil, 'Add at least one line.' end
    return out, total
end

local function summary(items)
    local first = items[1]
    local s = first.qty > 1 and ('%s ×%d'):format(first.label, first.qty) or first.label
    if #items > 1 then s = ('%s + %d more'):format(s, #items - 1) end
    return s
end

---------------------------------------------------------------------------
-- Create / pay / cancel / remind
---------------------------------------------------------------------------
--- Create a bill. issuer: source of who sent it (nil = a script). account: where the money goes (a job / shared account id or a citizen id).
--- opts (optional): { items = { {label, qty, price}, ... } (amount becomes their total), note, dueDays, ref }
--- Returns id or nil, reason
function Bills.create(issuerSrc, payerCid, amount, reason, account, accountLabel, issuerName, opts)
    opts = type(opts) == 'table' and opts or {}
    local items
    if opts.items then
        local total
        items, total = cleanItems(opts.items)
        if not items then return nil, total end
        amount = total
        reason = reason or summary(items)
    end
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then return nil, 'Enter an amount.' end
    if amount > maxAmount() then return nil, ('A bill can be at most %s.'):format(money(maxAmount())) end
    if not payerCid or not account then return nil, 'Missing payer or account.' end
    local issuerCid
    if issuerSrc then
        local P = GetPlayerObject(issuerSrc)
        issuerCid = P and GetIdentifier(P)
        issuerName = issuerName or (P and GetCharacterName(P))
    end
    reason = reason and Bank.clean(tostring(reason)):sub(1, 128) or nil
    local note = opts.note and Bank.clean(tostring(opts.note)):sub(1, 255) or nil
    if note == '' then note = nil end
    local days = tonumber(opts.dueDays) or BL.dueDays or 3
    local due = days > 0 and os.time() + math.floor(days * DAY) or nil
    local id = MySQL.insert.await([[INSERT INTO blaze_bank_bills (payer, payer_name, issuer, issuer_name, account, account_label, amount, reason, created_at, items, note, due_at, ref)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], { payerCid, GetNameByCid(payerCid), issuerCid, issuerName, account, accountLabel or Bank.accountName(account),
        amount, reason, os.time(), items and json.encode(items) or nil, note, due, opts.ref })
    if not id then return nil, 'Could not save the bill.' end
    Logs.log('bill', issuerSrc, ('Bill #%d sent: %s'):format(id, money(amount)), { { 'To', GetNameByCid(payerCid) }, { 'Pays into', accountLabel or Bank.accountName(account) }, { 'For', reason }, { 'Note', note } })
    local payer = GetPlayerObjectFromID(payerCid)
    if payer then
        TriggerClientEvent('blaze_banking:client:billIn', GetSource(payer), { id = id, amount = amount, reason = reason, from = accountLabel or issuerName or 'Business',
            issuer = issuerName, items = items, note = note, due = due, dueIn = due and due - os.time() or nil, dueText = due and os.date('%b %d', due) or nil })
    end
    return id
end
exports('CreateBill', function(issuerSrc, payerCid, amount, reason, account, accountLabel, issuerName, opts)
    return Bills.create(issuerSrc, payerCid, amount, reason, account, accountLabel, issuerName, opts)
end)

--- Pay one of our bills from the payer's bank. Returns ok, msg
function Bills.payOwn(src, id)
    local cid, P = Bank.cidOf(src)
    if not cid then return false, 'No character.' end
    local b = MySQL.single.await('SELECT * FROM blaze_bank_bills WHERE id = ?', { tonumber(id) })
    if not b or b.payer ~= cid then return false, 'That bill isn\'t yours.' end
    if b.status ~= 'open' then return false, 'That bill is already ' .. b.status .. '.' end
    -- claim it first so a double click can't pay twice
    local claimed = MySQL.update.await('UPDATE blaze_bank_bills SET status = ?, paid_at = ? WHERE id = ? AND status = ?', { 'paying', os.time(), b.id, 'open' })
    if claimed ~= 1 then return false, 'That bill is being paid.' end
    if not RemoveMoney(P, b.amount, 'bank', 'bill #' .. b.id) then
        MySQL.update.await('UPDATE blaze_bank_bills SET status = ?, paid_at = NULL WHERE id = ?', { 'open', b.id })
        return false, ('You need %s in the bank.'):format(money(b.amount))
    end
    local tax = Gov and Gov.billTax(b.account, b.amount) or 0 -- business tax: the business gets the rest
    if not Bank.putInto(nil, b.account, b.amount - tax, 'bill #' .. b.id) then
        AddMoney(P, b.amount, 'bank', 'bill refund')
        MySQL.update.await('UPDATE blaze_bank_bills SET status = ?, paid_at = NULL WHERE id = ?', { 'open', b.id })
        return false, 'The business account could not take the payment.'
    end
    MySQL.update.await('UPDATE blaze_bank_bills SET status = ? WHERE id = ?', { 'paid', b.id })
    local payerName = GetCharacterName(P)
    local label = b.account_label or b.account
    Bank.transaction(cid, ('Bill · %s'):format(label), b.amount, ('Bill #%d · %s'):format(b.id, b.reason or ''), payerName, label, 'withdraw', nil, 'bill')
    Bank.transaction(b.account, ('Bill paid · %s'):format(payerName), b.amount - tax, ('Bill #%d · %s%s'):format(b.id, b.reason or '', tax > 0 and (' · %s business tax taken from %s'):format(money(tax), money(b.amount)) or ''), payerName, label, 'deposit', nil, 'bill')
    if tax > 0 then Econ.collect('business', b.amount, tax, b.account) end
    if Bank.accounts[b.account] and Bank.societyLog then Bank.societyLog(b.account, cid, payerName, 'bill', b.amount, ('Bill #%d · %s'):format(b.id, b.reason or '')) end
    local issuer = b.issuer and GetPlayerObjectFromID(b.issuer)
    if issuer then Notify(GetSource(issuer), { kind = 'bills', description = ('%s paid bill #%d (%s).'):format(payerName, b.id, money(b.amount)), type = 'success' }) end
    Logs.log('bill', src, ('Bill #%d paid: %s'):format(b.id, money(b.amount)), { { 'Paid to', label }, { 'For', b.reason } })
    TriggerEvent('blaze_banking:server:billPaid', { id = b.id, payer = cid, account = b.account, amount = b.amount, ref = b.ref })
    return true, ('Paid %s to %s.'):format(money(b.amount), label)
end

--- Pay every open bill, oldest first, until the bank runs out. Returns ok, msg
function Bills.payAll(src)
    local cid = Bank.cidOf(src)
    if not cid then return false, 'No character.' end
    local open = MySQL.query.await("SELECT id, amount FROM blaze_bank_bills WHERE payer = ? AND status = 'open' ORDER BY id ASC", { cid }) or {}
    if #open == 0 then return false, 'You have no open bills.' end
    local n, total, stop = 0, 0, nil
    for _, b in ipairs(open) do
        local ok, msg = Bills.payOwn(src, b.id)
        if not ok then stop = msg break end
        n = n + 1
        total = total + b.amount
    end
    if n == 0 then return false, stop end
    if stop then return true, ('Paid %d of %d bills (%s). %s'):format(n, #open, money(total), stop) end
    return true, ('Paid all %d bills (%s).'):format(n, money(total))
end

--- May this player manage (cancel / remind) a bill? Its sender always may; for a business, its boss
--- (or anyone on the job with businessView = 'all').
local function canManage(src, cid, b)
    if b.issuer == cid then return true end
    if not Bank.accounts[b.account] then return false end
    if BL.businessView == 'all' then
        local P = GetPlayerObject(src)
        for _, j in ipairs(P and GetJobs(P) or {}) do if j.name == b.account then return true end end
        return false
    end
    return IsBoss(src, b.account)
end

--- Cancel a bill: whoever sent it, or a boss of the account it pays into
function Bills.cancel(src, id)
    local cid, P = Bank.cidOf(src)
    local b = MySQL.single.await('SELECT * FROM blaze_bank_bills WHERE id = ?', { tonumber(id) })
    if not b or b.status ~= 'open' then return false, 'That bill is not open.' end
    if not canManage(src, cid, b) then return false, 'Only who sent it, or a boss, can cancel it.' end
    MySQL.update.await('UPDATE blaze_bank_bills SET status = ?, paid_at = ?, closed_by = ? WHERE id = ? AND status = ?', { 'cancelled', os.time(), P and GetCharacterName(P), b.id, 'open' })
    local payer = GetPlayerObjectFromID(b.payer)
    if payer then Notify(GetSource(payer), { kind = 'bills', description = ('Bill #%d from %s was cancelled.'):format(b.id, b.account_label or 'a business'), type = 'inform' }) end
    Logs.log('bill', src, ('Bill #%d cancelled: %s'):format(b.id, money(b.amount)), { { 'Was for', b.payer_name }, { 'Reason', b.reason } })
    return true, 'Bill cancelled.'
end

--- Remind the payer (once every Config.bills.remindCooldown minutes)
function Bills.remind(src, id)
    local cid = Bank.cidOf(src)
    local b = MySQL.single.await('SELECT * FROM blaze_bank_bills WHERE id = ?', { tonumber(id) })
    if not b or b.status ~= 'open' then return false, 'That bill is not open.' end
    if not canManage(src, cid, b) then return false, 'Only who sent it, or a boss, can send a reminder.' end
    local wait = (BL.remindCooldown or 10) * 60
    if b.reminded_at and os.time() - b.reminded_at < wait then
        return false, ('You can remind them again in %d min.'):format(math.ceil((wait - (os.time() - b.reminded_at)) / 60))
    end
    local payer = GetPlayerObjectFromID(b.payer)
    if not payer then return false, ('%s is not in the city right now.'):format(b.payer_name or 'They') end
    MySQL.update.await('UPDATE blaze_bank_bills SET reminded_at = ? WHERE id = ?', { os.time(), b.id })
    TriggerClientEvent('blaze_banking:client:billReminder', GetSource(payer), view(b))
    return true, ('Reminder sent to %s.'):format(b.payer_name or 'them')
end

function Bills.openFor(cid)
    return list("SELECT * FROM blaze_bank_bills WHERE payer = ? AND status = 'open' ORDER BY id DESC LIMIT 50", { cid })
end
exports('GetOpenBills', function(cid) return Bills.openFor(cid) end)

function Bills.sentBy(cid, limit)
    return list('SELECT * FROM blaze_bank_bills WHERE issuer = ? ORDER BY id DESC LIMIT ?', { cid, limit or 30 })
end

--- A business's bills: totals, who sent what (30 days), and the latest ones (open first)
function Bills.business(job, limit)
    local now = os.time()
    local s = MySQL.single.await([[SELECT
        COALESCE(SUM(CASE WHEN status = 'open' THEN amount END), 0) AS openTotal,
        COALESCE(SUM(CASE WHEN status = 'open' THEN 1 END), 0) AS openCount,
        COALESCE(SUM(CASE WHEN status = 'open' AND due_at IS NOT NULL AND due_at < ? THEN 1 END), 0) AS overdueCount,
        COALESCE(SUM(CASE WHEN status = 'open' AND due_at IS NOT NULL AND due_at < ? THEN amount END), 0) AS overdueTotal,
        COALESCE(SUM(CASE WHEN status = 'paid' AND paid_at >= ? THEN amount END), 0) AS paidWeek,
        COALESCE(SUM(CASE WHEN status = 'paid' AND paid_at >= ? THEN 1 END), 0) AS paidWeekCount
        FROM blaze_bank_bills WHERE account = ?]], { now, now, now - 7 * DAY, now - 7 * DAY, job }) or {}
    local staff = {}
    for _, r in ipairs(MySQL.query.await([[SELECT COALESCE(issuer_name, 'Unknown') AS name, COUNT(*) AS n, SUM(amount) AS total,
        SUM(CASE WHEN status = 'paid' THEN amount ELSE 0 END) AS paid
        FROM blaze_bank_bills WHERE account = ? AND created_at >= ? AND status <> 'cancelled' GROUP BY issuer_name ORDER BY total DESC LIMIT 12]], { job, now - 30 * DAY }) or {}) do
        staff[#staff + 1] = { name = r.name, count = tonumber(r.n) or 0, total = tonumber(r.total) or 0, paid = tonumber(r.paid) or 0 }
    end
    return {
        job = job, label = Bank.accountName(job),
        openTotal = tonumber(s.openTotal) or 0, openCount = tonumber(s.openCount) or 0,
        overdueCount = tonumber(s.overdueCount) or 0, overdueTotal = tonumber(s.overdueTotal) or 0,
        paidWeek = tonumber(s.paidWeek) or 0, paidWeekCount = tonumber(s.paidWeekCount) or 0,
        staff = staff,
        bills = list([[SELECT * FROM blaze_bank_bills WHERE account = ? ORDER BY (status = 'open') DESC, id DESC LIMIT ?]], { job, limit or 60 }),
    }
end

--- Jobs whose bills this player may see (boss, or anyone on the job with businessView = 'all')
local function businessJobs(src)
    local P = GetPlayerObject(src)
    local out = {}
    for _, j in ipairs(P and GetJobs(P) or {}) do
        if Bank.accounts[j.name] and (BL.businessView == 'all' or IsBoss(src, j.name)) then out[#out + 1] = j.name end
    end
    return out
end

---------------------------------------------------------------------------
-- bs_billing (only while it still runs)
---------------------------------------------------------------------------
local function ts(v)
    if type(v) == 'number' then return v > 1e11 and math.floor(v / 1000) or v end
    if type(v) == 'string' then
        local y, mo, dd, h, mi, s = v:match('(%d+)-(%d+)-(%d+)[ T](%d+):(%d+):(%d+)')
        if y then return os.time({ year = y, month = mo, day = dd, hour = h, min = mi, sec = s }) end
    end
end

local function bsView(b)
    return { id = b.id, src = 'bs', amount = tonumber(b.amount) or 0, reason = b.reason, status = b.status == 'outstanding' and 'open' or b.status,
        from = b.issuer_name_snapshot or b.issuerName or b.issuer_name or 'Unknown', created = ts(b.created_at or b.createdAt), paid = ts(b.paid_at or b.paidAt) }
end

local function payBs(src, id)
    local res = exports.bs_billing:PayBill(src, tonumber(id)) or {}
    if not res.success then return false, tostring(res.error or 'Could not pay the bill.') end
    local cid, P = Bank.cidOf(src)
    local b = res.data or {}
    Bank.transaction(cid, ('Bill · %s'):format(b.issuer_name_snapshot or 'Invoice'), tonumber(b.amount) or 0, ('Invoice #%s · %s'):format(id, b.reason or ''),
        GetCharacterName(P), b.issuer_name_snapshot or 'Business', 'withdraw', nil, 'bill')
    return true, 'Bill paid.'
end

---------------------------------------------------------------------------
-- App: Bills tab (to pay, paid, sent, business)
---------------------------------------------------------------------------
table.insert(DataHooks, function(src, d, ctx)
    if BL.enabled == false or ctx.session.atm then return end
    local open, paid, sent, business = {}, {}, {}, {}
    if ownOn() then
        for _, b in ipairs(MySQL.query.await("SELECT * FROM blaze_bank_bills WHERE payer = ? AND status IN ('open', 'paid') ORDER BY id DESC LIMIT 60", { ctx.cid }) or {}) do
            local v = view(b)
            if b.status == 'open' then open[#open + 1] = v else paid[#paid + 1] = v end
        end
        sent = Bills.sentBy(ctx.cid, 30)
        for _, job in ipairs(businessJobs(src)) do business[#business + 1] = Bills.business(job, 40) end
    end
    if bsOn() then
        local o = exports.bs_billing:GetOutstandingBillsBySource(src) or {}
        local h = exports.bs_billing:GetBillHistoryBySource(src, 15, 0) or {}
        for _, b in ipairs(o.data or {}) do open[#open + 1] = bsView(b) end
        for _, b in ipairs(h.data or {}) do if b.status == 'paid' then paid[#paid + 1] = bsView(b) end end
    end
    table.sort(paid, function(a, b) return (a.paid or 0) > (b.paid or 0) end)
    d.bills = { open = open, paid = paid, sent = sent, business = business, canSend = ownOn(), command = BL.command or 'bill', dueDays = BL.dueDays or 3 }
end)

Actions.payBill = function(src, data)
    if data.src == 'bs' then
        if not bsOn() then return false, 'bs_billing is not running.' end
        return payBs(src, data.id)
    end
    if not ownOn() then return false, 'Bills are turned off.' end
    return Bills.payOwn(src, data.id)
end
Actions.payAllBills = function(src) if not ownOn() then return false, 'Bills are turned off.' end return Bills.payAll(src) end
Actions.cancelBill = function(src, data) if not ownOn() then return false, 'Bills are turned off.' end return Bills.cancel(src, data.id) end
Actions.remindBill = function(src, data) if not ownOn() then return false, 'Bills are turned off.' end return Bills.remind(src, data.id) end

-- Society screen: a Bills tab with the business's bills
if Society and Society.data then
    local base = Society.data
    Society.data = function(src, job)
        local s = base(src, job)
        if s and ownOn() then s.billsOn = true s.bills = Bills.business(job, 60) end
        return s
    end
end
if Society and Society.actions then
    Society.actions.cancelBill = function(src, _, d) return Bills.cancel(src, d.id) end
    Society.actions.remindBill = function(src, _, d) return Bills.remind(src, d.id) end
end

---------------------------------------------------------------------------
-- /bill and /bills (ox_lib menus)
---------------------------------------------------------------------------
--- Who can I bill, as whom, and the price lists
--- Who a player can bill for: their job (first) and themselves. Also the job's name when only being off duty keeps it out, and the job
local function billAs(P)
    local as, job = {}, GetJobInfo(P)
    local hasJob = job and job.name and Bank.accounts[job.name] and (not BL.jobs or BL.jobs[job.name])
    local onDuty = not BL.requireDuty or job and job.onduty
    if hasJob and onDuty then as[1] = { value = job.name, label = Bank.accountName(job.name), presets = Prices.get(job.name) } end
    if BL.personal ~= false then as[#as + 1] = { value = 'me', label = 'Me (' .. GetCharacterName(P) .. ')', presets = Prices.get('personal') } end
    return as, hasJob and not onDuty and Bank.accountName(job.name) or nil, job
end

lib.callback.register('blaze_banking:server:billOptions', function(src)
    if not ownOn() then return false, 'Bills are turned off.' end
    local P = GetPlayerObject(src)
    if not P then return false end
    local me = GetEntityCoords(GetPlayerPed(src))
    local targets = {}
    for _, id in ipairs(GetPlayers()) do
        local t = tonumber(id)
        if t ~= src then
            local ped = GetPlayerPed(t)
            local dist = ped ~= 0 and #(GetEntityCoords(ped) - me)
            local TP = dist and dist <= (BL.distance or 5.0) and GetPlayerObject(t)
            if TP then targets[#targets + 1] = { value = t, label = GetCharacterName(TP), id = t, dist = math.floor(dist * 10) / 10 } end
        end
    end
    table.sort(targets, function(a, b) return a.dist < b.dist end)
    local as, offDuty, job = billAs(P)
    if #as == 0 then
        if job and job.name and Bank.accounts[job.name] and BL.requireDuty and not job.onduty then return false, 'Go on duty to bill for your job.' end
        return false, 'You can\'t send bills.'
    end
    return { offDuty = offDuty, targets = targets, as = as, max = maxAmount(), maxLines = BL.maxLines or 8, dueDays = BL.dueDays or 3, maxDueDays = BL.maxDueDays or 14 }
end)

lib.callback.register('blaze_banking:server:sendBill', function(src, d)
    if not ownOn() or type(d) ~= 'table' then return false, 'Bills are turned off.' end
    local target = tonumber(d.target)
    local P, T = GetPlayerObject(src), target and GetPlayerObject(target)
    if not P or not T then return false, 'Nobody there.' end
    if target == src then return false, 'You can\'t bill yourself.' end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(target))) > (BL.distance or 5.0) + 2.0 then return false, 'They are too far away.' end
    local account, label
    if d.as == 'me' then
        if BL.personal == false then return false, 'Personal bills are turned off.' end
        account, label = GetIdentifier(P), GetCharacterName(P)
    else
        local job = GetJobInfo(P)
        if not job or job.name ~= d.as or not Bank.accounts[job.name] or (BL.jobs and not BL.jobs[job.name]) then return false, 'You can\'t bill for that job.' end
        if BL.requireDuty and not job.onduty then return false, 'Go on duty first.' end
        account, label = job.name, Bank.accountName(job.name)
    end
    local items = d.items
    if type(items) ~= 'table' then
        -- single-line form: amount + reason
        local reason = d.reason and tostring(d.reason) or ''
        if #reason < 2 then return false, 'Add a reason.' end
        items = { { label = reason, qty = 1, price = d.amount } }
    end
    local days = math.floor(tonumber(d.due) or BL.dueDays or 3)
    days = math.max(0, math.min(days, BL.maxDueDays or 14))
    local id, err = Bills.create(src, GetIdentifier(T), nil, nil, account, label, nil, { items = items, note = d.note, dueDays = days })
    if not id then return false, err end
    local b = MySQL.single.await('SELECT amount FROM blaze_bank_bills WHERE id = ?', { id })
    return true, ('Bill #%d for %s sent to %s.'):format(id, money(b and b.amount or 0), GetCharacterName(T))
end)

--- Everything the /bill menu shows
lib.callback.register('blaze_banking:server:billMenu', function(src)
    local cid = Bank.cidOf(src)
    if not cid or not ownOn() then return false end
    local business = {}
    for _, job in ipairs(businessJobs(src)) do business[#business + 1] = Bills.business(job, 40) end
    local as, offDuty = billAs(GetPlayerObject(src))
    local billFor = {}
    for i, a in ipairs(as) do billFor[i] = { value = a.value, label = a.label } end
    return { billFor = billFor, offDuty = offDuty, open = Bills.openFor(cid), sent = Bills.sentBy(cid, 30), business = business, priceJobs = Prices.jobsFor(src) }
end)

lib.callback.register('blaze_banking:server:myBills', function(src)
    local cid = Bank.cidOf(src)
    return cid and ownOn() and Bills.openFor(cid) or {}
end)

local BA = { pay = Bills.payOwn, payAll = Bills.payAll, cancel = Bills.cancel, remind = Bills.remind }
lib.callback.register('blaze_banking:server:billAction', function(src, name, id)
    if not ownOn() then return false, 'Bills are turned off.' end
    local fn = BA[name]
    if not fn then return false, 'Unknown action.' end
    return fn(src, id)
end)

-- Kept for scripts written against 1.1.x
lib.callback.register('blaze_banking:server:payBill', function(src, id)
    if not ownOn() then return false, 'Bills are turned off.' end
    return Bills.payOwn(src, id)
end)
