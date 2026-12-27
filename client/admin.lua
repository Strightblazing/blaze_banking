-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- /bankadmin (admins): the whole bank set up with ox_lib menus. The pages are built from the list in shared/settings.lua.
-- The server checks for an admin and checks every value again (server/settings.lua, server/admin.lua).
local info = { jobs = {}, checks = {} }
local GREEN, RED, BLUE = '#30A46C', '#E5484D', '#4C9AFF'

local function notify(msg, kind) lib.notify({ title = 'Bank setup', description = msg, type = kind or 'inform' }) end
local function money(n) return (n and n < 0 and '-$' or '$') .. lib.math.groupdigits(math.floor(math.abs(n or 0))) end

--- Ask the server. Shows its message and returns whether it worked
local function ask(name, ...)
    local ok, msg = lib.callback.await('blaze_banking:server:' .. name, false, ...)
    if msg then notify(msg, ok and 'success' or 'error') end
    return ok
end
local function read(name, ...)
    local d, msg = lib.callback.await('blaze_banking:server:' .. name, false, ...)
    if not d then notify(msg or 'Could not load that.', 'error') end
    return d
end

local function sure(header, content, confirm)
    return lib.alertDialog({ header = header, content = content, centered = true, cancel = true, labels = { confirm = confirm, cancel = 'Cancel' } }) == 'confirm'
end

--- refresh: redraws the parent before going back to it
local function open(id, title, parent, options, refresh)
    lib.registerContext({ id = id, title = title, menu = parent, options = options, onBack = refresh })
    lib.showContext(id)
end

---------------------------------------------------------------------------
-- Settings from the server, at start and whenever an admin changes something
---------------------------------------------------------------------------
local function apply(list)
    for _, c in ipairs(list or {}) do
        if Settings.field(c.path) then if c.reset then Settings.apply(c.path, nil) else Settings.apply(c.path, c.value) end end
    end
end

CreateThread(function()
    apply(lib.callback.await('blaze_banking:server:settings', false))
    Settings.ready = true
end)

RegisterNetEvent('blaze_banking:client:settings', function(list)
    if not Settings.ready then return end -- the first load brings it
    apply(list)
    local look, props, faces, places
    for _, c in ipairs(list) do
        look = look or c.path == 'bank' or c.path == 'bankName' or c.path == 'currency' or c.path:find('^colors%.') ~= nil
        props, faces, places = props or c.path == 'atm.extraModels', faces or c.path == 'atm.portraits', places or c.path == 'hiddenBranches' or c.path == 'government.enabled' or c.path == 'government.office.enabled'
    end
    if look then SendBankLook() end
    if look or places then RefreshBranches() end
    if props then SetAtmTargets() end
    if faces then ResetPortraits() end
end)

---------------------------------------------------------------------------
-- Settings pages
---------------------------------------------------------------------------
local function jobLabel(job) for _, j in ipairs(info.jobs) do if j.value == job then return j.label end end return job end

local function optionLabel(f, v)
    for _, o in ipairs(Settings.options(f)) do if o.value == v then return o.label end end
    return tostring(v)
end

local function lookLabel(v) for _, l in ipairs(Settings.looks) do if l.value == v then return l.label end end return v end

local function amount(f, v)
    if f.unit == '$' then return money(v) end
    if f.unit == '%' then return ('%s%%'):format(v) end
    return f.unit and f.unit ~= 'x' and ('%s %s'):format(v, f.unit) or tostring(v)
end

--- The value in words
local function words(f, v)
    local t = f.type
    if t == 'bool' then return v and 'On' or 'Off' end
    if t == 'int' or t == 'number' then return amount(f, v) end
    if t == 'select' then return optionLabel(f, v) end
    if t == 'command' then return v and '/' .. v or 'No command' end
    if t == 'look' then return lookLabel(v) end
    if t == 'color' or t == 'text' or t == 'item' then return v or 'Not set' end
    if t == 'notes' then return v and 'Photos of game characters' or 'Drawn faces' end
    if t == 'jobs' and #v == 0 then return f.none or 'Every job' end
    local n = 0
    for _ in pairs(v or {}) do n = n + 1 end
    if t == 'joblist' or t == 'jobs' then
        local names = {}
        for i = 1, math.min(#v, 3) do names[i] = v[i] end
        return n == 0 and 'None' or table.concat(names, ', ') .. (#v > 3 and (' and %d more'):format(#v - 3) or '')
    end
    return n == 0 and 'None' or n .. (n == 1 and ' entry' or ' entries')
end

local function save(path, value) return ask('adminSave', { { path = path, value = value } }) end

--- One input row for a simple value
local function row(f, v, label)
    local t = f.type
    label = label or f.label
    if t == 'bool' then return { type = 'checkbox', label = label, checked = v == true } end
    if t == 'int' then return { type = 'number', label = label, description = f.help, default = v or nil, min = f.min, max = f.max, required = true, icon = f.unit == '$' and 'dollar-sign' or nil } end
    if t == 'number' then return { type = 'number', label = label, description = f.help, default = v or nil, min = f.min, max = f.max, required = true, precision = 2, step = 0.1 } end
    if t == 'select' then return { type = 'select', label = label, description = f.help, options = Settings.options(f), default = v or nil, required = true } end
    if t == 'color' then return { type = 'color', label = label, description = f.help, default = v or nil, format = 'hex', required = not f.optional } end
    return { type = 'input', label = label, description = f.help, default = v or nil, max = f.max, required = not f.optional }
end

local editors = {}

--- { key = value } lists: one line each
function editors.map(f, back, refresh)
    local v = Settings.get(f.path) or {}
    local keys, options = {}, {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys)
    local function again() editors.map(f, back, refresh) end
    local function value(k)
        local x = f.value
        if x.type == 'look' then
            local opts = { { value = 'own', label = 'A colour of my own' } }
            for _, l in ipairs(Settings.looks) do opts[#opts + 1] = l end
            local own = type(v[k]) == 'string' and v[k]:sub(1, 1) == '#'
            local a = lib.inputDialog(f.key == 'job' and jobLabel(k) or k, { { type = 'select', label = x.label, options = opts, default = own and 'own' or v[k], required = true },
                { type = 'color', label = 'Colour (for "a colour of my own")', format = 'hex', default = own and v[k] or '#5B3B73' } })
            if not a then return end
            if a[1] == 'own' then return a[2] end
            return a[1]
        end
        local a = lib.inputDialog(f.key == 'job' and jobLabel(k) or k, { row(x, v[k], x.label) })
        return a and a[1]
    end
    for _, k in ipairs(keys) do
        options[#options + 1] = { title = f.key == 'job' and jobLabel(k) or k, description = words(f.value, v[k]), icon = f.key == 'job' and 'briefcase' or 'tag', arrow = true, onSelect = function()
            open('bb_admin_entry', k, 'bb_admin_edit', {
                { title = 'Change', description = words(f.value, v[k]), icon = 'pen', onSelect = function()
                    local new = value(k)
                    if new ~= nil then v[k] = new save(f.path, v) end
                    again()
                end },
                { title = 'Remove', icon = 'trash', iconColor = RED, onSelect = function() v[k] = nil save(f.path, v) again() end },
            })
        end }
    end
    options[#options + 1] = { title = 'Add', icon = 'plus', iconColor = GREEN, onSelect = function()
        local a
        if f.key == 'job' then
            local free = {}
            for _, j in ipairs(info.jobs) do if v[j.value] == nil then free[#free + 1] = j end end
            a = lib.inputDialog(f.label, { { type = 'select', label = 'Job', options = free, searchable = true, required = true } })
        else a = lib.inputDialog(f.label, { { type = 'input', label = f.keyLabel or 'Name', required = true, max = 50 } }) end
        if a and a[1] then
            local new = value(a[1])
            if new ~= nil then v[a[1]] = new save(f.path, v) end
        end
        again()
    end }
    open('bb_admin_edit', f.label, back, options, refresh)
end

--- Jobs: pick from the server's own list
function editors.joblist(f)
    local v, opts, seen = Settings.get(f.path) or {}, {}, {}
    for _, j in ipairs(info.jobs) do opts[#opts + 1] = j seen[j.value] = true end
    for _, j in ipairs(v) do if not seen[j] then opts[#opts + 1] = { value = j, label = j .. ' (not on this server)' } end end
    local a = lib.inputDialog(f.label, { { type = 'multi-select', label = 'Jobs', description = f.help, options = opts, default = v, searchable = true, clearable = true } })
    if a then save(f.path, a[1] or {}) end
end
editors.jobs = editors.joblist

function editors.items(f)
    local v, opts, seen = Settings.get(f.path) or {}, {}, {}
    local ok, items = pcall(function() return exports.ox_inventory:Items() end)
    for name, i in pairs(ok and items or {}) do opts[#opts + 1] = { value = name, label = ('%s (%s)'):format(i.label or name, name) } seen[name] = true end
    for _, n in ipairs(v) do if not seen[n] then opts[#opts + 1] = { value = n, label = n .. ' (not on this server)' } end end
    table.sort(opts, function(a, b) return a.label:lower() < b.label:lower() end)
    local a = lib.inputDialog(f.label, { { type = 'multi-select', label = 'Items', description = 'Type to search', options = opts, default = v, searchable = true, clearable = true } })
    if a then save(f.path, a[1] or {}) end
end

--- Model names, one per line
function editors.models(f)
    local a = lib.inputDialog(f.label, { { type = 'textarea', label = 'Prop names, one per line', description = f.help, default = table.concat(Settings.get(f.path) or {}, '\n'), autosize = true, min = 3 } })
    if not a then return end
    local out = {}
    for m in (a[1] or ''):gmatch('[^%s,]+') do
        if not IsModelInCdimage(joaat(m)) then return notify(('"%s" isn\'t a model in the game.'):format(m), 'error') end
        out[#out + 1] = m
    end
    save(f.path, out)
end

function editors.notes(f, back, refresh)
    local v, options = Settings.get(f.path), {}
    local function again() editors.notes(f, back, refresh) end
    options[1] = { title = 'Photos of game characters', description = v and 'On' or 'Off: drawn faces', icon = v and 'toggle-on' or 'toggle-off', iconColor = v and GREEN or nil, onSelect = function()
        save(f.path, not v and (Settings.fileValue(f.path) or {}) or false)
        again()
    end }
    for _, n in ipairs(v and Settings.notes or {}) do
        local at, now
        for i, x in ipairs(v) do if x.note == n then at, now = i, x end end
        options[#options + 1] = { title = ('$%d'):format(n), description = now and ('%s · %s'):format(now.name, now.model) or 'Drawn face', icon = 'user', arrow = true, onSelect = function()
            local a = lib.inputDialog(('Face on the $%d'):format(n), { { type = 'input', label = 'Name on the note', default = now and now.name, required = true, max = 24 },
                { type = 'input', label = 'Ped model', description = 'For example ig_lestercrest', default = now and now.model, required = true } })
            if a then
                if not IsModelAPed(joaat(a[2])) then notify('That isn\'t a ped model in the game.', 'error')
                else v[at or #v + 1] = { note = n, name = a[1], model = a[2] } save(f.path, v) end
            end
            again()
        end }
    end
    open('bb_admin_edit', f.label, back, options, refresh)
end

function editors.designs(f, back, refresh)
    local v, options, have = Settings.get(f.path), {}, {}
    local function again() editors.designs(f, back, refresh) end
    for i, d in ipairs(v) do
        have[d.id] = true
        options[#options + 1] = { title = d.label, description = ('%s · %s'):format(d.id, d.price > 0 and '+ ' .. money(d.price) or 'no extra cost'), icon = 'credit-card', iconColor = GREEN, arrow = true, onSelect = function()
            local a = lib.inputDialog(d.label, { { type = 'input', label = 'Name', default = d.label, required = true, max = 24 }, { type = 'number', label = 'Extra price', default = d.price, min = 0, max = 1000000, required = true, icon = 'dollar-sign' },
                { type = 'checkbox', label = 'People can pick it', checked = true } })
            if a then
                if a[3] then v[i] = { id = d.id, label = a[1], price = a[2] } else table.remove(v, i) end
                save(f.path, v)
            end
            again()
        end }
    end
    for _, d in ipairs({ { 'ember', 'Contour' }, { 'night', 'Night Shift' }, { 'coast', 'Sundown' }, { 'steel', 'Cold Steel' } }) do
        if not have[d[1]] then
            options[#options + 1] = { title = d[2], description = 'Not offered. Tap to add it', icon = 'plus', onSelect = function() v[#v + 1] = { id = d[1], label = d[2], price = 0 } save(f.path, v) again() end }
        end
    end
    open('bb_admin_edit', f.label, back, options, refresh)
end

local function edit(f, back, refresh)
    local v = Settings.get(f.path)
    if editors[f.type] then
        editors[f.type](f, back, refresh)
        return f.type == 'map' or f.type == 'notes' or f.type == 'designs' -- these stay open themselves
    end
    if f.type == 'bool' then save(f.path, not v) return end
    local a = lib.inputDialog(f.label, { row(f, v) })
    if a then save(f.path, a[1] == nil and false or a[1]) end
end

local function fieldRow(f, back, again)
    local v = Settings.get(f.path)
    local changed = Settings.changed[f.path]
    local help = f.econ and info.economy and 'Set by Blaze Economy right now' or f.help
    return {
        title = f.type == 'bool' and f.label or ('%s: %s'):format(f.label, words(f, v)),
        description = (help or '') .. (f.restart and (help and '. ' or '') .. 'Works after a restart' or '') .. (changed and (help or f.restart) and ' · changed' or changed and 'Changed' or ''),
        icon = f.type == 'bool' and (v and 'toggle-on' or 'toggle-off') or f.type == 'color' and 'droplet' or 'pen', iconColor = f.type == 'bool' and v and GREEN or f.type == 'color' and v or nil,
        arrow = f.type ~= 'bool', onSelect = function()
            if not edit(f, back, again) then again() end
        end,
    }
end

local settingsMenu -- forward
local function page(s)
    local id, options = 'bb_admin_page', {}
    local changed = false
    for _, f in ipairs(s.fields) do
        options[#options + 1] = fieldRow(f, id, function() page(s) end)
        changed = changed or Settings.changed[f.path]
    end
    if changed then
        options[#options + 1] = { title = 'Put this page back', description = 'To what config.lua says', icon = 'rotate-left', iconColor = RED, onSelect = function()
            if sure('Put this page back?', ('Everything you changed under "%s" goes back to config.lua.'):format(s.label), 'Put it back') then ask('adminReset', s.id) end
            page(s)
        end }
    end
    open(id, s.label, 'bb_admin_settings', options, function() settingsMenu() end)
end

local function search()
    local a = lib.inputDialog('Find a setting', { { type = 'input', label = 'What are you looking for?', placeholder = 'fee, limit, interest ...', required = true, min = 2 } })
    if not a then return settingsMenu() end
    local options, q = {}, a[1]:lower()
    local function results()
        options = {}
        for _, s in ipairs(Settings.sections) do
            for _, f in ipairs(s.hidden and {} or s.fields) do
                if (f.label .. ' ' .. (f.help or '') .. ' ' .. s.label):lower():find(q, 1, true) then options[#options + 1] = fieldRow(f, 'bb_admin_page', results) end
            end
        end
        if #options == 0 then options[1] = { title = 'Nothing found', readOnly = true } end
        open('bb_admin_page', ('Results for "%s"'):format(a[1]), 'bb_admin_settings', options)
    end
    results()
end

settingsMenu = function()
    local options = { { title = 'Find a setting', icon = 'magnifying-glass', onSelect = search } }
    for _, s in ipairs(Settings.sections) do
        if not s.hidden then
            local n = 0
            for _, f in ipairs(s.fields) do if Settings.changed[f.path] then n = n + 1 end end
            options[#options + 1] = { title = s.label, description = n > 0 and ('%d changed'):format(n) or nil, icon = s.icon, arrow = true, onSelect = function() page(s) end }
        end
    end
    open('bb_admin_settings', 'Settings', 'bb_admin', options)
end

---------------------------------------------------------------------------
-- Quick setup: the choices most servers want to make, on one form
---------------------------------------------------------------------------
local QUICK = { 'bank', 'bankName', 'cards.requireCardAtAtm', 'cards.orderFee', 'cards.atmDailyLimit', 'atm.fee', 'paychecks.default', 'paychecks.playerChoice', 'paychecks.sign', 'savings.enabled', 'bills.enabled', 'wallet.enabled' }

local main -- forward
local function quick()
    local rows, old = {}, {}
    for i, path in ipairs(QUICK) do old[i] = Settings.get(path) rows[i] = row(Settings.field(path), old[i]) end
    local a = lib.inputDialog('Quick setup', rows)
    if a then
        local list = {}
        for i, path in ipairs(QUICK) do
            local v = a[i]
            if v == nil or v == '' then v = false end
            if v ~= old[i] then list[#list + 1] = { path = path, value = v } end
        end
        if #list > 0 then ask('adminSave', list) else notify('Nothing changed.') end
    end
    main()
end

---------------------------------------------------------------------------
-- Players and accounts
---------------------------------------------------------------------------
local function history(list, parent, title)
    local options = {}
    for _, t in ipairs(list or {}) do
        local isIn = t.type == 'deposit'
        options[#options + 1] = { title = ('%s %s · %s'):format(isIn and '+' or '-', money(t.amount), t.title), description = ('%s · %s'):format(t.when, t.message or ''), icon = isIn and 'arrow-down' or 'arrow-up', iconColor = isIn and GREEN or RED, readOnly = true }
    end
    if #options == 0 then options[1] = { title = 'Nothing yet', readOnly = true } end
    open('bb_admin_history', title, parent, options)
end

--- Put in / take out, with a reason
local function moneyForm(account, name, way, again)
    local a = lib.inputDialog(('%s %s'):format(way == 'add' and 'Put money into' or 'Take money from', name), {
        { type = 'number', label = 'Amount', min = 1, max = 100000000, required = true, icon = 'dollar-sign' },
        { type = 'input', label = 'Reason', description = 'Shows in their history and in the admin history', required = true, min = 3, max = 100 } })
    if a and sure(('%s %s?'):format(way == 'add' and 'Add' or 'Take', money(a[1])), ('%s %s  \nReason: %s'):format(way == 'add' and 'To' or 'From', name, a[2]), way == 'add' and 'Add it' or 'Take it') then
        ask('adminMoney', account, way, a[1], a[2])
    end
    again()
end

local function freezeRow(account, name, frozen, again)
    return { title = frozen and 'Unfreeze the account' or 'Freeze the account', description = frozen and 'Frozen: no money can be taken out at the bank' or 'Stops withdrawals, transfers, payroll and department cards', icon = 'snowflake', iconColor = frozen and BLUE or nil, onSelect = function()
        if frozen or sure('Freeze this account?', ('Money can still come in, but nobody can take any out of **%s** at the bank.'):format(name), 'Freeze it') then ask('adminFreeze', account, not frozen) end
        again()
    end }
end

local player
local function cardMenu(p, c)
    local function act(what) ask('adminCard', c.id, what) player(p.cid) end
    local options = { { title = c.why or 'Works', icon = c.why and 'triangle-exclamation' or 'check', iconColor = c.why and RED or GREEN, readOnly = true } }
    if not c.cancelled then
        if (c.wrong or 0) > 0 then options[#options + 1] = { title = 'Unlock the PIN', description = ('%d wrong tries'):format(c.wrong), icon = 'unlock', onSelect = function() act('unlock') end } end
        options[#options + 1] = { title = c.frozen and 'Unfreeze' or 'Freeze', icon = 'snowflake', onSelect = function() act(c.frozen and 'unfreeze' or 'freeze') end }
        options[#options + 1] = { title = 'Cancel for good', icon = 'trash', iconColor = RED, onSelect = function()
            if sure('Cancel this card?', 'It never works again. They can order a new one at a branch.', 'Cancel the card') then act('cancel') else player(p.cid) end
        end }
    end
    open('bb_admin_card', 'Card ' .. c.id, 'bb_admin_player', options)
end

player = function(cid)
    local p = read('adminPlayer', cid)
    if not p then return end
    local function again() player(cid) end
    local options = {
        { title = ('%s in the bank'):format(money(p.bank)), description = ('%s · %s%s'):format(p.cid, p.src and 'online, ID ' .. p.src or 'offline', p.cash and (' · %s in cash'):format(money(p.cash)) or ''), icon = 'building-columns', iconColor = p.frozen and BLUE or nil, readOnly = true },
        { title = 'Put money in', icon = 'plus', iconColor = GREEN, onSelect = function() moneyForm(cid, p.name, 'add', again) end },
        { title = 'Take money out', icon = 'minus', iconColor = RED, onSelect = function() moneyForm(cid, p.name, 'take', again) end },
        freezeRow(cid, p.name, p.frozen, again),
        { title = 'Bank history', description = 'The last 15', icon = 'list', arrow = true, onSelect = function() history(p.history, 'bb_admin_player', p.name) end },
    }
    for _, a in ipairs(p.accounts) do
        options[#options + 1] = { title = ('%s · %s'):format(a.name, money(a.amount)), description = (a.kind == 'savings' and 'Savings account' or 'Shared account') .. (a.frozen and ' · frozen' or ''), icon = a.kind == 'savings' and 'piggy-bank' or 'users', arrow = true, onSelect = function()
            open('bb_admin_card', a.name, 'bb_admin_player', { { title = 'Put money in', icon = 'plus', iconColor = GREEN, onSelect = function() moneyForm(a.id, a.name, 'add', again) end },
                { title = 'Take money out', icon = 'minus', iconColor = RED, onSelect = function() moneyForm(a.id, a.name, 'take', again) end }, freezeRow(a.id, a.name, a.frozen, again) })
        end }
    end
    for _, c in ipairs(p.cards) do
        options[#options + 1] = { title = ('%s card · %s'):format(c.dept or 'Bank', c.id), description = c.why or 'Works', icon = 'credit-card', iconColor = c.why and RED or nil, arrow = true, onSelect = function() cardMenu(p, c) end }
    end
    if p.held.count > 0 or p.bills > 0 then
        options[#options + 1] = { title = 'Waiting', description = ('%s in paychecks to collect · %s in bills to pay'):format(money(p.held.total), money(p.bills)), icon = 'clock', readOnly = true }
    end
    options[#options + 1] = { title = 'Start over at the bank', description = p.src and 'Clears cards, history and pay stubs. Money stays' or 'They have to be online', icon = 'rotate-left', iconColor = RED, disabled = not p.src, onSelect = function()
        if sure('Start over for ' .. p.name .. '?', 'Clears their cards, bank history, pay stubs and repeating transfers. Money, bills and savings stay. A copy is kept in the database.', 'Start over') then ask('adminStartOver', cid) end
        again()
    end }
    open('bb_admin_player', p.name, 'bb_admin_players', options)
end

local function players(q)
    local list = read('adminPlayers', q)
    if not list then return end
    local options = { { title = 'Find someone', description = 'Name, citizen ID or server ID. Offline players too', icon = 'magnifying-glass', onSelect = function()
        local a = lib.inputDialog('Find someone', { { type = 'input', label = 'Name or ID', required = true, min = 1 } })
        players(a and a[1] or q)
    end } }
    for _, p in ipairs(list) do
        options[#options + 1] = { title = p.name, description = p.src and ('ID %d · %s'):format(p.src, p.cid) or ('Offline · %s'):format(p.cid), icon = 'user', iconColor = p.src and GREEN or nil, arrow = true, onSelect = function() player(p.cid) end }
    end
    if #list == 0 then options[2] = { title = 'Nobody found', readOnly = true } end
    open('bb_admin_players', q and ('Players: "%s"'):format(q) or 'Players online', 'bb_admin', options)
end

local societies -- forward

---------------------------------------------------------------------------
-- Add a job: one you already have, or a brand new one, with its account and everything the bank does for a job
---------------------------------------------------------------------------
local function addJob()
    local kind = lib.inputDialog('Add a job', { { type = 'select', label = 'Which job?', required = true, default = 'have', options = {
        { value = 'have', label = 'A job I already have' }, { value = 'new', label = 'A brand new job' } } } })
    if not kind then return societies() end
    local d
    if kind[1] == 'new' then
        local a = lib.inputDialog('New job', {
            { type = 'input', label = 'Name people see', placeholder = 'San Andreas Fire Department', required = true, min = 2, max = 50 },
            { type = 'input', label = 'Short name', description = 'For commands. Small letters, no spaces', placeholder = 'firefighter', required = true, min = 2, max = 40 },
            { type = 'textarea', label = 'Ranks and pay', description = 'One per line, lowest first. The last one is the boss', default = 'Recruit = 50\nMember = 75\nSupervisor = 100\nChief = 150', required = true, autosize = true, min = 4, max = 10 },
        })
        if not a then return societies() end
        d = { name = a[2]:lower(), title = a[1], new = { label = a[1], ranks = a[3] } }
    else
        local list = {}
        for _, j in ipairs(info.jobs) do if j.value ~= 'unemployed' then list[#list + 1] = j end end
        local a = lib.inputDialog('A job I already have', { { type = 'select', label = 'Job', options = list, searchable = true, required = true } })
        if not a then return societies() end
        d = { name = a[1], title = jobLabel(a[1]) }
    end
    local isDept = false
    for _, j in ipairs(Settings.get('government.departments') or {}) do isDept = isDept or j == d.name end
    local looks = {}
    for i, l in ipairs(Settings.looks) do looks[i] = l end
    local a = lib.inputDialog(d.title, {
        { type = 'checkbox', label = 'State department (can get a share of the taxes, pays no business tax)', checked = d.new ~= nil or isDept },
        { type = 'checkbox', label = 'Can send bills', checked = true },
        { type = 'select', label = 'Paychecks', options = { { value = 'same', label = 'Like every other job' }, { value = 'deposit', label = 'Direct deposit' }, { value = 'collect', label = 'Collect at the bank' } }, default = 'same', required = true },
        { type = 'select', label = 'Department card look', options = looks, clearable = true, default = (Settings.get('cards.deptLooks') or {})[d.name] },
        { type = 'number', label = 'Put starting money in the account', default = 0, min = 0, max = 100000000, icon = 'dollar-sign' },
    })
    if not a then return societies() end
    d.department, d.bills, d.pay, d.look, d.start = a[1] == true, a[2] == true, a[3] ~= 'same' and a[3] or nil, a[4], a[5]
    if ask('adminJobAdd', d) then
        local fresh = lib.callback.await('blaze_banking:server:adminInfo', false)
        if fresh then info = fresh end
    end
    societies()
end
local function society(id)
    local s = read('adminSociety', id)
    if not s then return end
    local function again() society(id) end
    local options = {
        { title = money(s.amount), description = s.job and ('%d online · %d department cards'):format(s.staff or 0, s.cards) or nil, icon = 'building-columns', readOnly = true },
        { title = 'Put money in', icon = 'plus', iconColor = GREEN, onSelect = function() moneyForm(id, s.name, 'add', again) end },
        { title = 'Take money out', icon = 'minus', iconColor = RED, onSelect = function() moneyForm(id, s.name, 'take', again) end },
        freezeRow(id, s.name, s.frozen, again),
        { title = 'History', description = 'The last 15', icon = 'list', arrow = true, onSelect = function() history(s.history, 'bb_admin_society', s.name) end },
    }
    if s.job then
        options[#options + 1] = { title = 'Price list for bills', icon = 'tags', arrow = true, onSelect = function() OpenPriceList(id, 'bb_admin_society') end }
        if s.collectOn then
            options[#options + 1] = { title = ('Paychecks: %s'):format(s.mode == 'collect' and 'collect at the bank' or 'direct deposit'), description = 'Tap to switch. A player\'s own pick still wins', icon = 'money-check-dollar',
                onSelect = function() ask('adminPayMode', id, s.mode == 'collect' and 'deposit' or 'collect') again() end }
        end
    end
    if s.made then
        options[#options + 1] = { title = 'Remove this job', description = 'Made in this menu. Only when nobody has it and the account is empty', icon = 'trash', iconColor = RED, onSelect = function()
            if sure('Remove ' .. s.name .. '?', 'The job and its account are gone for good.', 'Remove it') and ask('adminJobRemove', id) then return societies() end
            again()
        end }
    end
    open('bb_admin_society', s.name, 'bb_admin_societies', options, function() societies() end)
end

societies = function()
    local list = read('adminSocieties')
    if not list then return end
    local options = { { title = 'Add a job', description = 'One you already have, or a brand new one. It gets its own account', icon = 'plus', iconColor = '#FF7A3D', onSelect = addJob } }
    for _, s in ipairs(list) do
        options[#options + 1] = { title = s.name, description = money(s.amount) .. (s.frozen and ' · frozen' or ''), icon = s.job and 'briefcase' or 'landmark', iconColor = s.frozen and BLUE or nil, arrow = true, onSelect = function() society(s.id) end }
    end
    open('bb_admin_societies', 'Jobs and department accounts', 'bb_admin', options)
end

local function prices()
    local options = { { title = 'Bills as yourself', description = 'For people without a job list', icon = 'user', arrow = true, onSelect = function() OpenPriceList('personal', 'bb_admin_prices') end } }
    for _, j in ipairs(info.jobs) do
        if j.value ~= 'unemployed' then options[#options + 1] = { title = j.label, icon = 'briefcase', arrow = true, onSelect = function() OpenPriceList(j.value, 'bb_admin_prices') end } end
    end
    open('bb_admin_prices', 'Price lists for /' .. (Config.bills.command or 'bill'), 'bb_admin', options)
end

---------------------------------------------------------------------------
-- Overview, setup check, history, copy to another server
---------------------------------------------------------------------------
local function overview()
    local s = read('adminStats')
    if not s then return end
    local function line(title, text, icon) return { title = title, description = text, icon = icon, readOnly = true } end
    open('bb_admin_stats', 'Overview', 'bb_admin', {
        line(money(s.people), 'In everyone\'s own accounts', 'user'), line(money(s.society), 'In department and business accounts', 'briefcase'),
        line(money(s.shared + s.savings), ('Shared %s · savings %s'):format(money(s.shared), money(s.savings)), 'piggy-bank'),
        line(('%d cards in use'):format(s.cards), ('%d reported lost or stolen · %s taken from ATMs in 24 hours'):format(s.lost, money(s.cash)), 'credit-card'),
        line(('%s in paychecks today'):format(money(s.pay)), ('%s waiting at the bank'):format(money(s.held)), 'money-check-dollar'),
        line(('%d unpaid bills'):format(s.bills), money(s.billsSum), 'file-invoice-dollar'), line(('%d frozen accounts'):format(s.frozen), nil, 'snowflake'),
    })
end

local function setupCheck()
    local options = {}
    local icons = { ok = { 'circle-check', GREEN }, bad = { 'circle-xmark', RED }, info = { 'circle-info', BLUE } }
    for _, c in ipairs(info.checks) do options[#options + 1] = { title = c.title, description = c.text, icon = icons[c.state][1], iconColor = icons[c.state][2], readOnly = true } end
    open('bb_admin_check', 'Setup check', 'bb_admin', options)
end

local function log()
    local list = read('adminLog')
    if not list then return end
    local options = {}
    for _, l in ipairs(list) do options[#options + 1] = { title = l.what, description = ('%s · %s'):format(l.when, l.name or '?'), icon = 'clock-rotate-left', readOnly = true } end
    if #options == 0 then options[1] = { title = 'Nothing yet', readOnly = true } end
    open('bb_admin_log', 'Admin history', 'bb_admin', options)
end

local function backup()
    open('bb_admin_copy', 'Copy or reset settings', 'bb_admin', {
        { title = 'Copy my settings', description = 'Puts what you changed on your clipboard, to keep or use on another server', icon = 'copy', onSelect = function()
            local s = read('adminExport')
            if s then lib.setClipboard(s) notify('Copied.', 'success') end
            backup()
        end },
        { title = 'Paste settings', icon = 'paste', onSelect = function()
            local a = lib.inputDialog('Paste settings', { { type = 'textarea', label = 'The copied text', required = true, min = 4, max = 8 } })
            if a and sure('Use these settings?', 'They replace the ones you have now.', 'Use them') then ask('adminImport', a[1]) end
            backup()
        end },
        { title = 'Put every setting back', description = 'To what config.lua says', icon = 'rotate-left', iconColor = RED, onSelect = function()
            if sure('Put every setting back?', 'Everything changed in this menu goes back to config.lua. ATMs, branches, price lists and money stay.', 'Put it all back') then ask('adminReset') end
            backup()
        end },
    })
end

main = function()
    local d = read('adminInfo')
    if not d then return end
    info = d
    local bad = 0
    for _, c in ipairs(d.checks) do if c.state == 'bad' then bad = bad + 1 end end
    open('bb_admin', Config.bankName .. ' · setup', nil, {
        { title = 'Setup check', description = bad > 0 and ('%d thing%s to fix'):format(bad, bad == 1 and '' or 's') or 'Everything it needs is there', icon = bad > 0 and 'triangle-exclamation' or 'circle-check', iconColor = bad > 0 and RED or GREEN, arrow = true, onSelect = setupCheck },
        { title = 'Quick setup', description = 'The main choices on one form', icon = 'wand-magic-sparkles', arrow = true, onSelect = quick },
        { title = 'Settings', description = 'Turn almost any part on or off, and change its numbers', icon = 'sliders', arrow = true, onSelect = settingsMenu },
        { title = 'Banking creator', description = 'Place and move ATMs, branches and the governor\'s request pad', icon = 'location-dot', arrow = true, onSelect = function() OpenBankCreator('bb_admin') end },
        { title = 'Price lists', description = 'What each job can put on a bill', icon = 'tags', arrow = true, onSelect = prices },
        { title = 'Players', description = 'Balance, cards, history, freeze', icon = 'users', arrow = true, onSelect = function() players() end },
        { title = 'Jobs and department accounts', description = 'Add a job with its own account, move money, price lists', icon = 'briefcase', arrow = true, onSelect = societies },
        { title = 'Overview', description = 'How much money there is, and where', icon = 'chart-pie', arrow = true, onSelect = overview },
        { title = 'Admin history', description = 'Who changed what', icon = 'clock-rotate-left', arrow = true, onSelect = log },
        { title = 'Copy or reset settings', icon = 'copy', arrow = true, onSelect = backup },
    })
end

RegisterNetEvent('blaze_banking:client:admin', function() main() end)
