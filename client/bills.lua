-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Bills with ox_lib menus: /bill sends one to someone near you, /bills lists yours to pay. Also in the app's Bills tab.
local BL = Config.bills or {}
if BL.enabled == false or BL.own == false then return end

local function money(n) return '$' .. lib.math.groupdigits(math.floor(n or 0)) end
local function notify(msg, kind) lib.notify({ title = 'Bills', description = msg, type = kind or 'inform' }) end

local function sendBill()
    local o, err = lib.callback.await('blaze_banking:server:billOptions', false)
    if not o then return notify(err or 'You can\'t send bills.', 'error') end
    if #o.targets == 0 then return notify(('Nobody within %.0f m to bill.'):format(BL.distance or 5.0), 'error') end
    local v = lib.inputDialog('Send a bill', {
        { type = 'select', label = 'Who', options = o.targets, default = o.targets[1].value, required = true },
        { type = 'select', label = 'Bill as', options = o.as, default = o.as[1].value, required = true, description = 'The money goes to this account' },
        { type = 'number', label = ('Amount (max %s)'):format(money(o.max)), min = 1, max = o.max, required = true, icon = 'dollar-sign' },
        { type = 'input', label = 'Reason', required = true, min = 2, max = 128, placeholder = 'Engine repair, treatment, ...' },
    })
    if not v then return end
    local ok, msg = lib.callback.await('blaze_banking:server:sendBill', false, { target = v[1], as = v[2], amount = v[3], reason = v[4] })
    notify(msg or (ok and 'Bill sent.' or 'Could not send the bill.'), ok and 'success' or 'error')
end

local function pay(b)
    local yes = lib.alertDialog({ header = ('Pay %s?'):format(money(b.amount)), content = ('Bill #%d from **%s**  \n%s  \n\nPaid from your bank account.'):format(b.id, b.from, b.reason or ''),
        centered = true, cancel = true, labels = { confirm = 'Pay', cancel = 'Later' } })
    if yes ~= 'confirm' then return false end
    local ok, msg = lib.callback.await('blaze_banking:server:payBill', false, b.id)
    notify(msg or (ok and 'Paid.' or 'Could not pay.'), ok and 'success' or 'error')
    return ok
end

local function myBills()
    local list = lib.callback.await('blaze_banking:server:myBills', false) or {}
    if #list == 0 then return notify('You have no open bills.', 'success') end
    local total, options = 0, {}
    for _, b in ipairs(list) do
        total = total + b.amount
        options[#options + 1] = { title = ('%s · %s'):format(money(b.amount), b.from), description = ('#%d · %s'):format(b.id, b.reason or ''), icon = 'file-invoice-dollar',
            onSelect = function() pay(b) myBills() end }
    end
    lib.registerContext({ id = 'bb_bills', title = ('Open bills · %s'):format(money(total)), options = options })
    lib.showContext('bb_bills')
end

RegisterCommand(BL.command or 'bill', sendBill, false)
RegisterCommand(BL.payCommand or 'bills', myBills, false)
exports('SendBill', sendBill)
exports('OpenBills', myBills)

-- a new bill: offer to pay it now
RegisterNetEvent('blaze_banking:client:billIn', function(b)
    lib.notify({ title = 'New bill', description = ('%s from %s: %s'):format(money(b.amount), b.from, b.reason or ''), type = 'inform', duration = 8000 })
    pay(b)
end)

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/' .. (BL.command or 'bill'), 'Send a bill to someone near you')
    TriggerEvent('chat:addSuggestion', '/' .. (BL.payCommand or 'bills'), 'Your open bills')
end)
