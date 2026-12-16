-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Bills: our own invoices (sent with /bill, paid in the app, with /bills or straight from the "new bill" popup),
-- plus bs_billing invoices when that resource runs. Ids: our bills are numbers with src 'blaze'; bs_billing ones src 'bs'.
Bills = {}
local BL = Config.bills or {}

local function ownOn() return BL.enabled ~= false and BL.own ~= false end
local function bsOn() return BL.enabled ~= false and BL.bsBilling ~= false and GetResourceState('bs_billing') == 'started' end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_bills` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `payer` varchar(50) NOT NULL, `payer_name` varchar(64) NULL,
        `issuer` varchar(50) NULL, `issuer_name` varchar(64) NULL, `account` varchar(50) NOT NULL, `account_label` varchar(64) NULL,
        `amount` int NOT NULL, `reason` varchar(128) NULL, `status` varchar(12) NOT NULL DEFAULT 'open',
        `created_at` int NOT NULL, `paid_at` int NULL,
        PRIMARY KEY (`id`), INDEX `payer` (`payer`, `status`), INDEX `issuer` (`issuer`, `status`), INDEX `account` (`account`, `status`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
end)

local function money(n) return Bank.money(n) end

local function view(b)
    return { id = b.id, src = 'blaze', amount = b.amount, reason = b.reason, status = b.status, from = b.account_label or b.issuer_name or 'Unknown',
        issuer = b.issuer_name, to = b.payer_name, created = b.created_at, paid = b.paid_at }
end

--- Create a bill. issuer: source of who sent it (nil = a script). account: where the money goes (a job / shared account id or a citizen id).
--- Returns id or nil, reason
function Bills.create(issuerSrc, payerCid, amount, reason, account, accountLabel, issuerName)
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then return nil, 'Enter an amount.' end
    if amount > (BL.maxAmount or 100000) then return nil, ('A bill can be at most %s.'):format(money(BL.maxAmount or 100000)) end
    if not payerCid or not account then return nil, 'Missing payer or account.' end
    local issuerCid
    if issuerSrc then
        local P = GetPlayerObject(issuerSrc)
        issuerCid = P and GetIdentifier(P)
        issuerName = issuerName or (P and GetCharacterName(P))
    end
    reason = reason and Bank.clean(tostring(reason)):sub(1, 128) or nil
    local id = MySQL.insert.await([[INSERT INTO blaze_bank_bills (payer, payer_name, issuer, issuer_name, account, account_label, amount, reason, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]], { payerCid, GetNameByCid(payerCid), issuerCid, issuerName, account, accountLabel or Bank.accountName(account), amount, reason, os.time() })
    if not id then return nil, 'Could not save the bill.' end
    local payer = GetPlayerObjectFromID(payerCid)
    if payer then
        TriggerClientEvent('blaze_banking:client:billIn', GetSource(payer), { id = id, amount = amount, reason = reason, from = accountLabel or issuerName or 'Business' })
    end
    return id
end
exports('CreateBill', function(issuerSrc, payerCid, amount, reason, account, accountLabel, issuerName)
    return Bills.create(issuerSrc, payerCid, amount, reason, account, accountLabel, issuerName)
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
    if not Bank.putInto(nil, b.account, b.amount, 'bill #' .. b.id) then
        AddMoney(P, b.amount, 'bank', 'bill refund')
        MySQL.update.await('UPDATE blaze_bank_bills SET status = ?, paid_at = NULL WHERE id = ?', { 'open', b.id })
        return false, 'The business account could not take the payment.'
    end
    MySQL.update.await('UPDATE blaze_bank_bills SET status = ? WHERE id = ?', { 'paid', b.id })
    local payerName = GetCharacterName(P)
    local label = b.account_label or b.account
    Bank.transaction(cid, ('Bill · %s'):format(label), b.amount, ('Bill #%d · %s'):format(b.id, b.reason or ''), payerName, label, 'withdraw', nil, 'bill')
    Bank.transaction(b.account, ('Bill paid · %s'):format(payerName), b.amount, ('Bill #%d · %s'):format(b.id, b.reason or ''), payerName, label, 'deposit', nil, 'bill')
    if Bank.accounts[b.account] and Bank.societyLog then Bank.societyLog(b.account, cid, payerName, 'bill', b.amount, ('Bill #%d · %s'):format(b.id, b.reason or '')) end
    local issuer = b.issuer and GetPlayerObjectFromID(b.issuer)
    if issuer then Notify(GetSource(issuer), { description = ('%s paid bill #%d (%s).'):format(payerName, b.id, money(b.amount)), type = 'success' }) end
    return true, ('Paid %s to %s.'):format(money(b.amount), label)
end

--- Cancel a bill: whoever sent it, or a boss of the account it pays into
function Bills.cancel(src, id)
    local cid = Bank.cidOf(src)
    local b = MySQL.single.await('SELECT * FROM blaze_bank_bills WHERE id = ?', { tonumber(id) })
    if not b or b.status ~= 'open' then return false, 'That bill is not open.' end
    if b.issuer ~= cid and not IsBoss(src, b.account) then return false, 'Only who sent it, or a boss, can cancel it.' end
    MySQL.update.await('UPDATE blaze_bank_bills SET status = ? WHERE id = ? AND status = ?', { 'cancelled', b.id, 'open' })
    local payer = GetPlayerObjectFromID(b.payer)
    if payer then Notify(GetSource(payer), { description = ('Bill #%d from %s was cancelled.'):format(b.id, b.account_label or 'a business'), type = 'inform' }) end
    return true, 'Bill cancelled.'
end

function Bills.openFor(cid)
    local out = {}
    for _, b in ipairs(MySQL.query.await("SELECT * FROM blaze_bank_bills WHERE payer = ? AND status = 'open' ORDER BY id DESC LIMIT 50", { cid }) or {}) do out[#out + 1] = view(b) end
    return out
end
exports('GetOpenBills', function(cid) return Bills.openFor(cid) end)

---------------------------------------------------------------------------
-- bs_billing
---------------------------------------------------------------------------
local function ts(v)
    if type(v) == 'number' then return v > 1e11 and math.floor(v / 1000) or v end
    if type(v) == 'string' then
        local y, mo, dd, h, mi, s = v:match('(%d+)-(%d+)-(%d+)[ T](%d+):(%d+):(%d+)')
        if y then return os.time({ year = y, month = mo, day = dd, hour = h, min = mi, sec = s }) end
    end
end

local function bsView(b)
    return { id = b.id, src = 'bs', amount = tonumber(b.amount) or 0, reason = b.reason, status = b.status,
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
-- App: Bills tab (open, paid, and bills you sent)
---------------------------------------------------------------------------
table.insert(DataHooks, function(src, d, ctx)
    if BL.enabled == false or ctx.session.atm then return end
    local open, paid, sent = {}, {}, {}
    if ownOn() then
        for _, b in ipairs(MySQL.query.await("SELECT * FROM blaze_bank_bills WHERE payer = ? AND status IN ('open', 'paid') ORDER BY id DESC LIMIT 40", { ctx.cid }) or {}) do
            local v = view(b)
            if b.status == 'open' then open[#open + 1] = v else paid[#paid + 1] = v end
        end
        for _, b in ipairs(MySQL.query.await("SELECT * FROM blaze_bank_bills WHERE issuer = ? ORDER BY id DESC LIMIT 25", { ctx.cid }) or {}) do sent[#sent + 1] = view(b) end
    end
    if bsOn() then
        local o = exports.bs_billing:GetOutstandingBillsBySource(src) or {}
        local h = exports.bs_billing:GetBillHistoryBySource(src, 15, 0) or {}
        for _, b in ipairs(o.data or {}) do open[#open + 1] = bsView(b) end
        for _, b in ipairs(h.data or {}) do if b.status == 'paid' then paid[#paid + 1] = bsView(b) end end
    end
    table.sort(paid, function(a, b) return (a.paid or 0) > (b.paid or 0) end)
    d.bills = { open = open, paid = paid, sent = sent, canSend = ownOn() }
end)

Actions.payBill = function(src, data)
    if data.src == 'bs' then
        if not bsOn() then return false, 'bs_billing is not running.' end
        return payBs(src, data.id)
    end
    if not ownOn() then return false, 'Bills are turned off.' end
    return Bills.payOwn(src, data.id)
end

Actions.cancelBill = function(src, data)
    if not ownOn() then return false, 'Bills are turned off.' end
    return Bills.cancel(src, data.id)
end

---------------------------------------------------------------------------
-- /bill (send) and /bills (pay) with ox_lib menus
---------------------------------------------------------------------------
--- Who can I bill, and as whom? (players within BL.distance)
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
            local TP = ped ~= 0 and #(GetEntityCoords(ped) - me) <= (BL.distance or 5.0) and GetPlayerObject(t)
            if TP then targets[#targets + 1] = { value = t, label = ('%s (%d)'):format(GetCharacterName(TP), t) } end
        end
    end
    local as = {}
    local job = GetJobInfo(P)
    local jobOk = job and job.name and Bank.accounts[job.name] and (not BL.jobs or BL.jobs[job.name])
        and (not BL.requireDuty or job.onduty)
    if jobOk then as[#as + 1] = { value = job.name, label = Bank.accountName(job.name) } end
    if BL.personal ~= false then as[#as + 1] = { value = 'me', label = 'Me (' .. GetCharacterName(P) .. ')' } end
    if #as == 0 then return false, 'You can\'t send bills.' end
    return { targets = targets, as = as, max = BL.maxAmount or 100000 }
end)

lib.callback.register('blaze_banking:server:sendBill', function(src, d)
    if not ownOn() or type(d) ~= 'table' then return false, 'Bills are turned off.' end
    local P, T = GetPlayerObject(src), GetPlayerObject(tonumber(d.target))
    if not P or not T then return false, 'Nobody there.' end
    if tonumber(d.target) == src then return false, 'You can\'t bill yourself.' end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(tonumber(d.target)))) > (BL.distance or 5.0) + 2.0 then return false, 'They are too far away.' end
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
    local reason = d.reason and tostring(d.reason) or ''
    if #reason < 2 then return false, 'Add a reason.' end
    local id, err = Bills.create(src, GetIdentifier(T), d.amount, reason, account, label)
    if not id then return false, err end
    return true, ('Bill #%d for %s sent to %s.'):format(id, money(math.floor(tonumber(d.amount))), GetCharacterName(T))
end)

lib.callback.register('blaze_banking:server:myBills', function(src)
    local cid = Bank.cidOf(src)
    return cid and ownOn() and Bills.openFor(cid) or {}
end)

lib.callback.register('blaze_banking:server:payBill', function(src, id)
    if not ownOn() then return false, 'Bills are turned off.' end
    return Bills.payOwn(src, id)
end)
