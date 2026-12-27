-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Bills with ox_lib menus.
--   /bill   the billing menu: bill someone (price lists, several items, note, due date), pay your bills, bills you sent,
--           and one row for your business if you're its boss (prices, unpaid bills, all bills, staff)
--   /bills  straight to your bills to pay
-- The app's Bills tab shows the same bills.
local BL = Config.bills or {}

local function money(n) return '$' .. lib.math.groupdigits(math.floor(n or 0)) end
local function notify(msg, kind) BankNotify({ title = 'Bills', description = msg, type = kind or 'inform' }) end
local function cap(s) return s and (s:sub(1, 1):upper() .. s:sub(2)) or '' end

local mainMenu -- forward

--- "due in 2 days", "due today", "3 days late"
local function dueLine(b)
    if not b.dueIn then return nil end
    local days = math.floor(math.abs(b.dueIn) / 86400)
    if b.dueIn < 0 then return days < 1 and 'Overdue' or ('%d day%s late'):format(days, days == 1 and '' or 's') end
    if days < 1 then return 'Due today' end
    return ('Due in %d day%s (%s)'):format(days, days == 1 and '' or 's', b.dueText or '')
end

local function linesText(b)
    local out = {}
    for _, l in ipairs(b.items or {}) do
        out[#out + 1] = ('- %s%s · %s'):format(l.label, l.qty > 1 and (' ×' .. l.qty) or '', money(l.qty * l.price))
    end
    if #out == 0 and b.reason then out[1] = '- ' .. b.reason end
    return table.concat(out, '  \n')
end

---------------------------------------------------------------------------
-- Pay
---------------------------------------------------------------------------
local function pay(b)
    local due = dueLine(b)
    local yes = lib.alertDialog({
        header = ('Pay %s to %s?'):format(money(b.amount), b.from or 'them'),
        content = ('**Bill #%d**%s  \n%s%s  \n\nPaid from your bank account.'):format(b.id, due and (' · ' .. due) or '', linesText(b),
            b.note and ('  \n\n*%s*'):format(b.note) or ''),
        centered = true, cancel = true, labels = { confirm = 'Pay ' .. money(b.amount), cancel = 'Later' },
    })
    if yes ~= 'confirm' then return false end
    local ok, msg = lib.callback.await('blaze_banking:server:billAction', false, 'pay', b.id)
    notify(msg or (ok and 'Paid.' or 'Could not pay.'), ok and 'success' or 'error')
    return ok
end

---------------------------------------------------------------------------
-- One bill: details and what you can do with it
---------------------------------------------------------------------------
--- role: 'payer' (your bill to pay) or 'manage' (you sent it, or you're the boss of the business it pays)
local function detail(b, role, back)
    local options = {
        { title = ('%s · %s'):format(money(b.amount), cap(b.status)), description = role == 'payer' and ('From ' .. (b.from or '?')) or ('To %s · for %s'):format(b.to or '?', b.from or '?'),
            icon = b.overdue and 'triangle-exclamation' or 'file-invoice-dollar', iconColor = b.overdue and '#E5484D' or nil, readOnly = true },
    }
    for _, l in ipairs(b.items or {}) do
        options[#options + 1] = { title = ('%s%s'):format(l.label, l.qty > 1 and (' ×' .. l.qty) or ''), description = l.qty > 1 and ('%s each'):format(money(l.price)) or nil,
            icon = 'receipt', readOnly = true, metadata = { { label = 'Line', value = money(l.qty * l.price) } } }
    end
    if not b.items and b.reason then options[#options + 1] = { title = b.reason, icon = 'receipt', readOnly = true } end
    if b.note then options[#options + 1] = { title = 'Note', description = b.note, icon = 'note-sticky', readOnly = true } end
    local when = ('Sent %s%s'):format(b.createdText or '', b.issuer and (' by ' .. b.issuer) or '')
    if b.status == 'paid' and b.paidText then when = when .. ' · paid ' .. b.paidText end
    if b.status == 'cancelled' and b.closedBy then when = when .. ' · cancelled by ' .. b.closedBy end
    options[#options + 1] = { title = when, description = b.status == 'open' and dueLine(b) or nil, icon = 'clock', readOnly = true }

    if b.status == 'open' and role == 'payer' then
        options[#options + 1] = { title = 'Pay ' .. money(b.amount), description = 'From your bank account', icon = 'credit-card', iconColor = '#30A46C',
            onSelect = function() if pay(b) then mainMenu() else lib.showContext('bb_bill_detail') end end }
    elseif b.status == 'open' and role == 'manage' then
        options[#options + 1] = { title = 'Send a reminder', description = 'They get a notice with the bill', icon = 'bell',
            onSelect = function()
                local ok, msg = lib.callback.await('blaze_banking:server:billAction', false, 'remind', b.id)
                notify(msg, ok and 'success' or 'error')
                lib.showContext('bb_bill_detail')
            end }
        options[#options + 1] = { title = 'Cancel bill', description = 'They can no longer pay it', icon = 'ban', iconColor = '#E5484D',
            onSelect = function()
                local yes = lib.alertDialog({ header = ('Cancel bill #%d?'):format(b.id), content = ('%s to %s. They will no longer be able to pay it.'):format(money(b.amount), b.to or 'them'),
                    centered = true, cancel = true, labels = { confirm = 'Cancel bill', cancel = 'Keep it' } })
                if yes ~= 'confirm' then return lib.showContext('bb_bill_detail') end
                local ok, msg = lib.callback.await('blaze_banking:server:billAction', false, 'cancel', b.id)
                notify(msg, ok and 'success' or 'error')
                mainMenu()
            end }
    end
    lib.registerContext({ id = 'bb_bill_detail', title = ('Bill #%d'):format(b.id), menu = back, options = options })
    lib.showContext('bb_bill_detail')
end

local function billRow(b, role, back)
    local who = role == 'payer' and (b.from or '?') or (b.to or '?')
    local bits = { '#' .. b.id }
    if b.status ~= 'open' then bits[#bits + 1] = cap(b.status) elseif dueLine(b) then bits[#bits + 1] = dueLine(b) end
    if b.reason then bits[#bits + 1] = b.reason end
    return { title = ('%s · %s'):format(money(b.amount), who), description = table.concat(bits, ' · '), arrow = true,
        icon = b.status == 'paid' and 'circle-check' or b.status == 'cancelled' and 'circle-xmark' or b.overdue and 'triangle-exclamation' or 'file-invoice-dollar',
        iconColor = b.status == 'paid' and '#30A46C' or b.overdue and '#E5484D' or nil,
        onSelect = function() detail(b, role, back) end }
end

---------------------------------------------------------------------------
-- Lists
---------------------------------------------------------------------------
local function toPay(list, back)
    list = list or lib.callback.await('blaze_banking:server:myBills', false) or {}
    if #list == 0 then
        notify('You have no open bills.', 'success')
        if back then lib.showContext(back) end
        return
    end
    local total, overdue, options = 0, 0, {}
    for _, b in ipairs(list) do total = total + b.amount if b.overdue then overdue = overdue + 1 end end
    if #list > 1 then
        options[#options + 1] = { title = ('Pay all %d · %s'):format(#list, money(total)), description = 'Oldest first, until your bank runs out', icon = 'money-check-dollar', iconColor = '#30A46C',
            onSelect = function()
                local yes = lib.alertDialog({ header = ('Pay all %d bills?'):format(#list), content = ('%s from your bank account.'):format(money(total)), centered = true, cancel = true,
                    labels = { confirm = 'Pay ' .. money(total), cancel = 'Back' } })
                if yes ~= 'confirm' then return lib.showContext('bb_bill_pay') end
                local ok, msg = lib.callback.await('blaze_banking:server:billAction', false, 'payAll')
                notify(msg, ok and 'success' or 'error')
                mainMenu()
            end }
    end
    for _, b in ipairs(list) do options[#options + 1] = billRow(b, 'payer', 'bb_bill_pay') end
    lib.registerContext({ id = 'bb_bill_pay', title = ('To pay · %s%s'):format(money(total), overdue > 0 and (' · %d overdue'):format(overdue) or ''), menu = back, options = options })
    lib.showContext('bb_bill_pay')
end

local function sentList(list, back)
    local options = {}
    for _, b in ipairs(list) do options[#options + 1] = billRow(b, 'manage', 'bb_bill_sent') end
    if #options == 0 then options[1] = { title = 'You haven\'t sent any bills yet.', readOnly = true } end
    lib.registerContext({ id = 'bb_bill_sent', title = 'Bills you sent', menu = back, options = options })
    lib.showContext('bb_bill_sent')
end

--- Bills of a business, as a list
local function bizList(title, list, empty)
    local options = {}
    for _, b in ipairs(list) do options[#options + 1] = billRow(b, 'manage', 'bb_bill_biz_list') end
    if #options == 0 then options[1] = { title = empty, readOnly = true } end
    lib.registerContext({ id = 'bb_bill_biz_list', title = title, menu = 'bb_bill_biz', options = options })
    lib.showContext('bb_bill_biz_list')
end

--- Everything a boss does for one business. p = { label, biz = its bills (or nil), job = whose price list can be changed (or nil) }
local function businessMenu(p)
    local options, biz = {}, p.biz
    if p.job then
        options[#options + 1] = { title = 'Change prices', description = 'What your staff pick from when they bill someone', icon = 'tags', arrow = true,
            onSelect = function() OpenPriceList(p.job, 'bb_bill_biz') end }
    end
    if biz then
        local open = {}
        for _, b in ipairs(biz.bills) do if b.status == 'open' then open[#open + 1] = b end end
        options[#options + 1] = { title = biz.openCount == 0 and 'No unpaid bills' or ('Unpaid bills · %s'):format(money(biz.openTotal)), icon = biz.overdueCount > 0 and 'triangle-exclamation' or 'hourglass-half',
            description = biz.openCount == 0 and 'Nobody owes anything' or biz.overdueCount > 0 and ('%d waiting, %d of them late'):format(biz.openCount, biz.overdueCount) or ('%d waiting'):format(biz.openCount),
            iconColor = biz.overdueCount > 0 and '#E5484D' or nil, readOnly = biz.openCount == 0, arrow = biz.openCount > 0,
            onSelect = biz.openCount > 0 and function() bizList(#open < biz.openCount and ('Unpaid bills · newest %d'):format(#open) or 'Unpaid bills', open, 'No unpaid bills.') end or nil }
        options[#options + 1] = { title = 'All bills', description = ('%s paid this week'):format(money(biz.paidWeek)), icon = 'file-invoice-dollar', arrow = true,
            onSelect = function() bizList('All bills', biz.bills, 'No bills yet.') end }
        if #biz.staff > 0 then
            options[#options + 1] = { title = 'Staff', description = 'Who billed how much in the last 30 days', icon = 'users', arrow = true, onSelect = function()
                local rows = {}
                for _, s in ipairs(biz.staff) do
                    rows[#rows + 1] = { title = s.name, description = ('%d bill%s for %s · %s paid'):format(s.count, s.count == 1 and '' or 's', money(s.total), money(s.paid)), icon = 'user', readOnly = true }
                end
                lib.registerContext({ id = 'bb_bill_staff', title = 'Staff · last 30 days', menu = 'bb_bill_biz', options = rows })
                lib.showContext('bb_bill_staff')
            end }
        end
    end
    lib.registerContext({ id = 'bb_bill_biz', title = p.label, menu = 'bb_bill_main', options = options })
    lib.showContext('bb_bill_biz')
end

---------------------------------------------------------------------------
-- Send a bill: who > as whom > lines (price list or custom) > note, due date > send
---------------------------------------------------------------------------
local builder -- forward

local function lineMenu(draft, i)
    local l = draft.items[i]
    lib.registerContext({ id = 'bb_bill_line', title = l.label, menu = 'bb_bill_build', options = {
        { title = 'Change quantity or price', icon = 'pen', onSelect = function()
            local v = lib.inputDialog(l.label, {
                { type = 'number', label = 'Quantity', default = l.qty, min = 1, max = 99, required = true },
                { type = 'number', label = 'Price each', default = l.price, min = 0, max = draft.max, required = true, icon = 'dollar-sign' },
            })
            if v then l.qty, l.price = math.floor(v[1]), math.floor(v[2]) end
            builder(draft)
        end },
        { title = 'Remove line', icon = 'trash', iconColor = '#E5484D', onSelect = function() table.remove(draft.items, i) builder(draft) end },
    } })
    lib.showContext('bb_bill_line')
end

local function addLine(draft, label, price)
    if #draft.items >= draft.maxLines then notify(('At most %d lines on a bill.'):format(draft.maxLines), 'error') return builder(draft) end
    local v = lib.inputDialog(label and ('Add · ' .. label) or 'Add a line', {
        { type = 'input', label = 'Item', default = label, required = true, min = 2, max = 48, placeholder = 'Engine repair, treatment, ...' },
        { type = 'number', label = 'Quantity', default = 1, min = 1, max = 99, required = true },
        { type = 'number', label = 'Price each', default = price, min = 0, max = draft.max, required = true, icon = 'dollar-sign' },
    })
    if v then draft.items[#draft.items + 1] = { label = v[1], qty = math.floor(v[2]), price = math.floor(v[3]) } end
    builder(draft)
end

--- Items in the order of the list, sorted into their groups: { { name, items = { { label, price, i } } } }
local function grouped(list)
    local out, at = {}, {}
    for i, p in ipairs(list or {}) do
        local g = p.group or 'Other'
        if not at[g] then at[g] = #out + 1 out[#out + 1] = { name = g, items = {} } end
        local items = out[at[g]].items
        items[#items + 1] = { label = p.label, price = p.price, i = i }
    end
    return out
end

local function draftTotal(draft)
    local total = 0
    for _, l in ipairs(draft.items) do total = total + l.qty * l.price end
    return total
end

local function presetLine(draft, label)
    for _, l in ipairs(draft.items) do if l.preset == label then return l end end
end

--- One tap adds one. The menu stays open so several items can be picked in a row.
local function tapPreset(draft, p, again)
    local l = presetLine(draft, p.label)
    if l then
        if l.qty < 99 then l.qty = l.qty + 1 end
    elseif #draft.items >= draft.maxLines then
        notify(('At most %d lines on a bill.'):format(draft.maxLines), 'error')
    else
        draft.items[#draft.items + 1] = { label = p.label, qty = 1, price = p.price, preset = p.label }
    end
    again()
end

local function presetOptions(draft, items, again)
    local options = {}
    for _, p in ipairs(items) do
        local l = presetLine(draft, p.label)
        options[#options + 1] = { title = l and ('%s  ×%d'):format(p.label, l.qty) or p.label, description = money(p.price), icon = l and 'circle-check' or 'plus',
            iconColor = l and '#30A46C' or nil, onSelect = function() tapPreset(draft, p, again) end }
    end
    return options
end

local function doneOption(draft)
    return { title = ('Next · %s'):format(money(draftTotal(draft))), description = 'Check the bill and send it', icon = 'file-invoice-dollar', iconColor = '#30A46C', arrow = true,
        onSelect = function() builder(draft) end }
end

local pickPreset -- forward

--- Who gets the money: your job or yourself. Tap to switch
local function billAs(draft, again)
    return { title = 'Money goes to: ' .. draft.as.label, description = 'Tap to change', icon = 'building', onSelect = function()
        local idx = 1
        for i, a in ipairs(draft.asList) do if a.value == draft.as.value then idx = i end end
        draft.as = draft.asList[idx % #draft.asList + 1]
        again()
    end }
end

local function pickGroup(draft, name)
    local group
    for _, g in ipairs(grouped(draft.as.presets)) do if g.name == name then group = g end end
    if not group then return pickPreset(draft) end
    local options = presetOptions(draft, group.items, function() pickGroup(draft, name) end)
    if #draft.items > 0 then table.insert(options, 1, doneOption(draft)) end
    lib.registerContext({ id = 'bb_bill_group', title = name, menu = 'bb_bill_presets', onBack = function() pickPreset(draft) end, options = options })
    lib.showContext('bb_bill_group')
end

local function searchPresets(draft, q)
    if not q then
        local v = lib.inputDialog('Search the price list', { { type = 'input', label = 'Item', required = true } })
        if not v then return pickPreset(draft) end
        q = v[1]
    end
    local found = {}
    for _, p in ipairs(draft.as.presets) do if p.label:lower():find(q:lower(), 1, true) then found[#found + 1] = p end end
    if #found == 0 then notify(('Nothing called "%s" on the list.'):format(q), 'error') return pickPreset(draft) end
    local options = presetOptions(draft, found, function() searchPresets(draft, q) end)
    if #draft.items > 0 then table.insert(options, 1, doneOption(draft)) end
    lib.registerContext({ id = 'bb_bill_group', title = 'Search · ' .. q, menu = 'bb_bill_presets', onBack = function() pickPreset(draft) end, options = options })
    lib.showContext('bb_bill_group')
end

pickPreset = function(draft)
    local list, groups = draft.as.presets or {}, grouped(draft.as.presets)
    local options = {}
    if #draft.items > 0 then options[1] = doneOption(draft) end
    if #list > 10 then options[#options + 1] = { title = 'Search', icon = 'magnifying-glass', onSelect = function() searchPresets(draft) end } end
    if #groups > 1 then
        for _, g in ipairs(groups) do
            local n, names = 0, {}
            for i, p in ipairs(g.items) do
                local l = presetLine(draft, p.label)
                if l then n = n + l.qty end
                if i <= 3 then names[i] = p.label end
            end
            options[#options + 1] = { title = n > 0 and ('%s  ×%d'):format(g.name, n) or g.name, description = table.concat(names, ', ') .. (#g.items > 3 and ', ...' or ''),
                icon = 'folder', iconColor = n > 0 and '#30A46C' or nil, arrow = true, onSelect = function() pickGroup(draft, g.name) end }
        end
    else
        for _, o in ipairs(presetOptions(draft, list, function() pickPreset(draft) end)) do options[#options + 1] = o end
    end
    options[#options + 1] = { title = 'Something else', description = 'Type your own item and price', icon = 'pen', onSelect = function() addLine(draft) end }
    if #draft.asList > 1 then options[#options + 1] = billAs(draft, function() if #(draft.as.presets or {}) > 0 then pickPreset(draft) else builder(draft) end end) end
    lib.registerContext({ id = 'bb_bill_presets', title = 'What is it for?', menu = 'bb_bill_build', onBack = function() builder(draft) end, options = options })
    lib.showContext('bb_bill_presets')
end

local function send(draft, total)
    local yes = lib.alertDialog({
        header = ('Send %s to %s?'):format(money(total), draft.target.label),
        content = ('For **%s**%s  \n%s%s'):format(draft.as.label, draft.due > 0 and (' · due in %d day%s'):format(draft.due, draft.due == 1 and '' or 's') or ' · no due date',
            linesText({ items = draft.items }), draft.note and ('  \n\n*%s*'):format(draft.note) or ''),
        centered = true, cancel = true, labels = { confirm = 'Send bill', cancel = 'Back' },
    })
    if yes ~= 'confirm' then return builder(draft) end
    local ok, msg = lib.callback.await('blaze_banking:server:sendBill', false, { target = draft.target.value, as = draft.as.value, items = draft.items, note = draft.note, due = draft.due })
    notify(msg or (ok and 'Bill sent.' or 'Could not send the bill.'), ok and 'success' or 'error')
    if not ok then builder(draft) end
end

builder = function(draft)
    local total = draftTotal(draft)
    local options = {
    }
    if #draft.items > 0 then
        options[1] = { title = ('Send bill · %s'):format(money(total)), icon = 'paper-plane', iconColor = '#30A46C', disabled = total < 1 or total > draft.max,
            description = total > draft.max and ('A bill can be at most %s'):format(money(draft.max)) or 'To ' .. draft.target.label, onSelect = function() send(draft, total) end }
    end
    for i, l in ipairs(draft.items) do
        options[#options + 1] = { title = ('%s%s'):format(l.label, l.qty > 1 and (' ×' .. l.qty) or ''), description = ('%s each · %s'):format(money(l.price), money(l.qty * l.price)),
            icon = 'receipt', arrow = true, onSelect = function() lineMenu(draft, i) end }
    end
    if draft.as.presets and #draft.as.presets > 0 then
        options[#options + 1] = { title = #draft.items > 0 and 'Add more' or 'Pick from the price list', icon = 'list', arrow = true, onSelect = function() pickPreset(draft) end }
    end
    options[#options + 1] = { title = 'Something else', description = 'Type your own item and price', icon = 'plus', onSelect = function() addLine(draft) end }
    options[#options + 1] = { title = draft.note and 'Note' or 'Add a note', description = draft.note or 'Optional', icon = 'note-sticky', onSelect = function()
        local v = lib.inputDialog('Note', { { type = 'textarea', label = 'Note', default = draft.note, max = 255, autosize = true } })
        if v then draft.note = (v[1] and #v[1] > 0) and v[1] or nil end
        builder(draft)
    end }
    options[#options + 1] = { title = draft.due > 0 and ('Due in %d day%s'):format(draft.due, draft.due == 1 and '' or 's') or 'No due date', description = 'Tap to change', icon = 'calendar', onSelect = function()
        local v = lib.inputDialog('Due date', { { type = 'number', label = 'Days to pay (0 = no due date)', default = draft.due, min = 0, max = draft.maxDue, required = true } })
        if v then draft.due = math.floor(v[1]) end
        builder(draft)
    end }
    if #draft.asList > 1 then options[#options + 1] = billAs(draft, function() builder(draft) end) end
    lib.registerContext({ id = 'bb_bill_build', title = 'Bill for ' .. draft.target.label, menu = 'bb_bill_who', options = options })
    lib.showContext('bb_bill_build')
end

local function sendBill()
    local o, err = lib.callback.await('blaze_banking:server:billOptions', false)
    if not o then return notify(err or 'You can\'t send bills.', 'error') end
    if #o.targets == 0 then return notify(('Nobody within %.0f m to bill.'):format(BL.distance or 5.0), 'error') end
    local options = {}
    for _, t in ipairs(o.targets) do
        options[#options + 1] = { title = t.label, description = ('ID %d · %.1f m away'):format(t.id, t.dist), icon = 'user', arrow = true, onSelect = function()
            local draft = { target = t, as = o.as[1], asList = o.as, items = {}, note = nil, due = o.dueDays, maxDue = o.maxDueDays, max = o.max, maxLines = o.maxLines }
            if #(draft.as.presets or {}) > 0 then pickPreset(draft) else builder(draft) end -- straight to the price list
        end }
    end
    lib.registerContext({ id = 'bb_bill_who', title = 'Who are you billing?', menu = 'bb_bill_main', options = options })
    lib.showContext('bb_bill_who')
end

---------------------------------------------------------------------------
-- Price list (bosses): every change is saved right away
---------------------------------------------------------------------------
local priceMenu, priceGroup -- forward
local priceParent = 'bb_bill_main' -- the menu the price list goes back to

local function savePrices(d, list)
    local ok, msg = lib.callback.await('blaze_banking:server:savePrices', false, d.job, list)
    notify(msg or 'Could not save the price list.', ok and 'success' or 'error')
    return ok
end

--- A copy of the list, so a change the server refuses leaves the old one in place
local function copyList(list)
    local out = {}
    for i, p in ipairs(list) do out[i] = { label = p.label, price = p.price, group = p.group } end
    return out
end

--- Add (i = nil) or change an item
local function priceForm(d, i, group)
    local p = i and d.list[i] or { group = group }
    local names = {}
    for _, g in ipairs(grouped(d.list)) do names[#names + 1] = { value = g.name, label = g.name } end
    local rows = {
        { type = 'input', label = 'Name', default = p.label, required = true, min = 2, max = 48, placeholder = 'Engine repair, treatment, ...' },
        { type = 'number', label = 'Price', default = p.price, min = 0, max = d.max, required = true, icon = 'dollar-sign' },
        { type = 'input', label = 'New group (optional)', max = 24, placeholder = 'Leave empty to use the one below' },
    }
    if #names > 0 then rows[4] = { type = 'select', label = 'Group', options = names, default = p.group or (i and 'Other') or names[1].value } end
    local v = lib.inputDialog(i and p.label or 'Add an item', rows)
    if not v then return i and priceGroup(d, p.group or 'Other') or priceMenu(d.job) end
    local new = v[3] and v[3]:gsub('^%s+', ''):gsub('%s+$', '') or ''
    local g = new ~= '' and new or v[4]
    if g == 'Other' then g = nil end
    local list = copyList(d.list)
    list[i or #list + 1] = { label = v[1], price = math.floor(v[2]), group = g }
    if savePrices(d, list) then d.list = list end
    priceGroup(d, g or 'Other')
end

local function priceItem(d, i)
    local p = d.list[i]
    local back = p.group or 'Other'
    lib.registerContext({ id = 'bb_price_item', title = p.label, menu = 'bb_price_group', onBack = function() priceGroup(d, back) end, options = {
        { title = 'Change name, price or group', description = money(p.price), icon = 'pen', onSelect = function() priceForm(d, i) end },
        { title = 'Remove from the list', icon = 'trash', iconColor = '#E5484D', onSelect = function()
            local list = copyList(d.list)
            table.remove(list, i)
            if savePrices(d, list) then d.list = list end
            priceGroup(d, back)
        end },
    } })
    lib.showContext('bb_price_item')
end

priceGroup = function(d, name)
    local group
    for _, g in ipairs(grouped(d.list)) do if g.name == name then group = g end end
    if not group then return priceMenu(d.job) end
    local options = {}
    for _, p in ipairs(group.items) do
        options[#options + 1] = { title = p.label, description = money(p.price), icon = 'tag', arrow = true, onSelect = function() priceItem(d, p.i) end }
    end
    options[#options + 1] = { title = 'Add an item', icon = 'plus', iconColor = '#30A46C', onSelect = function() priceForm(d, nil, name) end }
    options[#options + 1] = { title = 'Rename this group', icon = 'pen', onSelect = function()
        local v = lib.inputDialog('Rename ' .. name, { { type = 'input', label = 'Name', default = name, required = true, min = 2, max = 24 } })
        if not v then return priceGroup(d, name) end
        local list = copyList(d.list)
        for _, p in ipairs(list) do if (p.group or 'Other') == name then p.group = v[1] ~= 'Other' and v[1] or nil end end
        if savePrices(d, list) then d.list = list name = v[1] end
        priceGroup(d, name)
    end }
    lib.registerContext({ id = 'bb_price_group', title = name, menu = 'bb_price_main', onBack = function() priceMenu(d.job) end, options = options })
    lib.showContext('bb_price_group')
end

priceMenu = function(job)
    local d = lib.callback.await('blaze_banking:server:priceList', false, job)
    if not d then return notify('Only a boss can change the price list.', 'error') end
    local options = {}
    for _, g in ipairs(grouped(d.list)) do
        options[#options + 1] = { title = g.name, description = ('%d item%s'):format(#g.items, #g.items == 1 and '' or 's'), icon = 'folder', arrow = true, onSelect = function() priceGroup(d, g.name) end }
    end
    options[#options + 1] = { title = 'Add an item', description = ('%d of %d'):format(#d.list, d.maxItems), icon = 'plus', iconColor = '#30A46C', disabled = #d.list >= d.maxItems,
        onSelect = function() priceForm(d) end }
    if d.custom then
        options[#options + 1] = { title = 'Go back to the starting list', description = 'Throws away your changes', icon = 'rotate-left', onSelect = function()
            local yes = lib.alertDialog({ header = 'Go back to the starting list?', content = 'Every item and price you changed is lost.', centered = true, cancel = true,
                labels = { confirm = 'Go back to it', cancel = 'Keep mine' } })
            if yes == 'confirm' then savePrices(d, nil) end
            priceMenu(job)
        end }
    end
    lib.registerContext({ id = 'bb_price_main', title = d.label .. ' · price list', menu = priceParent, options = options })
    lib.showContext('bb_price_main')
end

---------------------------------------------------------------------------
-- /bill main menu
---------------------------------------------------------------------------
mainMenu = function()
    local m = lib.callback.await('blaze_banking:server:billMenu', false)
    if not m then return notify('Bills are turned off.', 'error') end
    local options = { { title = 'Bill someone', description = 'Charge a person near you', icon = 'file-signature', arrow = true, onSelect = sendBill } }
    -- only what there is something in
    if #m.open > 0 then
        local owe, overdue = 0, 0
        for _, b in ipairs(m.open) do owe = owe + b.amount if b.overdue then overdue = overdue + 1 end end
        options[#options + 1] = { title = ('Pay my bills · %s'):format(money(owe)), description = ('%d to pay%s'):format(#m.open, overdue > 0 and (', %d late'):format(overdue) or ''),
            icon = overdue > 0 and 'triangle-exclamation' or 'wallet', iconColor = overdue > 0 and '#E5484D' or nil, arrow = true, onSelect = function() toPay(m.open, 'bb_bill_main') end }
    end
    if #m.sent > 0 then
        local waiting = 0
        for _, b in ipairs(m.sent) do if b.status == 'open' then waiting = waiting + 1 end end
        options[#options + 1] = { title = 'Bills I sent', description = waiting > 0 and ('%d not paid yet'):format(waiting) or 'None waiting to be paid', icon = 'paper-plane', arrow = true,
            onSelect = function() sentList(m.sent, 'bb_bill_main') end }
    end
    -- bosses: one row for each business, with its bills and prices inside
    local places, at = {}, {}
    local function place(job, label)
        if not at[job] then at[job] = { label = label } places[#places + 1] = at[job] end
        return at[job]
    end
    for _, biz in ipairs(m.business) do place(biz.job, biz.label).biz = biz end
    for _, j in ipairs(m.priceJobs or {}) do place(j.job, j.label).job = j.job end
    for _, p in ipairs(places) do
        local late = p.biz and p.biz.overdueCount or 0
        options[#options + 1] = { title = p.label, description = (p.biz and p.job and 'Bills and prices' or p.biz and 'Bills' or 'Prices') .. (late > 0 and (' · %d late'):format(late) or ''),
            icon = 'building', arrow = true, onSelect = function() businessMenu(p) end }
    end
    lib.registerContext({ id = 'bb_bill_main', title = 'Billing', options = options })
    lib.showContext('bb_bill_main')
end

--- /bankadmin opens any job's list
function OpenPriceList(job, parent)
    priceParent = parent
    priceMenu(job)
end

exports('OpenBilling', function() mainMenu() end)
exports('SendBill', sendBill)
exports('OpenBills', function() toPay() end)

-- a new bill: offer to pay it now
RegisterNetEvent('blaze_banking:client:billIn', function(b)
    BankNotify({ kind = 'bills', title = 'New bill', description = ('%s from %s: %s'):format(money(b.amount), b.from, b.reason or ''), type = 'inform', duration = 8000 })
    if not BankIsOpen() then pay(b) end -- in the bank it's on the Bills page
end)

-- a reminder from whoever sent it
RegisterNetEvent('blaze_banking:client:billReminder', function(b)
    BankNotify({ kind = 'bills', title = 'Bill reminder', description = ('%s from %s is still unpaid%s.'):format(money(b.amount), b.from, dueLine(b) and (' (' .. dueLine(b):lower() .. ')') or ''),
        type = 'warning', duration = 9000 })
    if not BankIsOpen() then pay(b) end -- in the bank it's on the Bills page
end)

CreateThread(function()
    Settings.wait() -- the names can be changed in /bankadmin
    RegisterCommand(BL.command or 'bill', function() mainMenu() end, false)
    RegisterCommand(BL.payCommand or 'bills', function() toPay() end, false)
    if BL.enabled == false or BL.own == false then return end
    TriggerEvent('chat:addSuggestion', '/' .. (BL.command or 'bill'), 'Billing: send a bill, pay yours, see your business\'s bills')
    TriggerEvent('chat:addSuggestion', '/' .. (BL.payCommand or 'bills'), 'Your open bills')
end)
