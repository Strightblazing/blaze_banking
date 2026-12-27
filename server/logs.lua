-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Logs: who did what with the bank. Destinations (config.lua > Config.logs):
--   ox_lib logger : whatever the server set up for ox_lib (Datadog, Fivemanage, Grafana Loki) via the ox:logger convar
--   Discord       : a webhook; put its URL in server.cfg, not in the config, so it never ends up in a public repo:
--                   set blaze_banking_webhook "https://discord.com/api/webhooks/..."
--   console       : prints to the server console
-- PINs and signatures are never logged. What gets logged can be changed in /bankadmin > Settings > Logs.
local RES = GetCurrentResourceName()
Config.logs = Config.logs or {}
local L = Config.logs
L.discord = L.discord or {}
L.events = L.events or {}
Logs = {}

local COLOURS = { cash = 0x8F99A5, transfer = 0x5AA9FF, paycheck = 0x3DDC84, card = 0xB28DFF, security = 0xE5484D, bill = 0xF0A93B,
    society = 0x2DD4BF, account = 0x5AA9FF, prices = 0xF0A93B, government = 0x1F6FD0, big = 0xE5484D, admin = 0xFF7A3D, test = 0x8F99A5 }
local TITLES = { cash = 'Cash', transfer = 'Transfer', paycheck = 'Paycheck', card = 'Card', security = 'Card security', bill = 'Bill',
    society = 'Department', account = 'Account', prices = 'Price list', government = 'Government', big = 'Large amount', admin = 'Admin', test = 'Test' }

--- "Alex Rivera (ABC12345) [12]"
function Logs.who(src)
    if not src or src == 0 then return 'Console' end
    local P = GetPlayerObject(src)
    if not P then return ('%s [%s]'):format(GetPlayerName(src) or 'Unknown', src) end
    return ('%s (%s) [%s]'):format(GetCharacterName(P), GetIdentifier(P), src)
end

---------------------------------------------------------------------------
-- Discord: sent in batches so a busy server never hits Discord's rate limit
---------------------------------------------------------------------------
local webhook = GetConvar(L.discord.convar or 'blaze_banking_webhook', '')
local function discordOn() return webhook ~= '' and (L.discord.enabled == true or L.discord.enabled == 'auto') end
local queue, sending = {}, false
local function flush()
    if sending or #queue == 0 or webhook == '' then return end
    sending = true
    local batch = {}
    for i = 1, math.min(10, #queue) do batch[i] = table.remove(queue, 1) end -- Discord allows 10 embeds per message
    PerformHttpRequest(webhook, function(status)
        sending = false
        status = tonumber(status) or 0
        if status == 429 or status == 0 or status >= 500 then -- busy or unreachable: put them back and try again later
            for i = #batch, 1, -1 do table.insert(queue, 1, batch[i]) end
        elseif status < 200 or status >= 300 then
            print(('^3[%s]^7 Discord log failed (HTTP %s). Check blaze_banking_webhook in server.cfg.'):format(RES, status))
        end
    end, 'POST', json.encode({ username = L.discord.name or 'Blaze Banking', embeds = batch, allowed_mentions = { parse = {} } }), { ['Content-Type'] = 'application/json' })
end
CreateThread(function()
    while true do
        Wait((tonumber(L.discord.intervalSeconds) or 3) * 1000)
        flush()
        while #queue > 200 do table.remove(queue, 1) end -- a bad webhook must not fill the memory
    end
end)

---------------------------------------------------------------------------
--- Log one event.
--- @param event string   one of the keys in Config.logs.events
--- @param src number?    the player who did it (nil = the script)
--- @param message string what happened, in plain words
--- @param fields table?  extra details as a list: { { 'Amount', '$500' }, ... }
---------------------------------------------------------------------------
function Logs.log(event, src, message, fields)
    if L.enabled == false or L.events[event] == false then return end
    message = tostring(message or '')
    local list = {}
    if src then list[1] = { 'Player', Logs.who(src) } end
    for _, f in ipairs(fields or {}) do if f[2] ~= nil and f[2] ~= '' then list[#list + 1] = { f[1], tostring(f[2]) } end end

    if L.oxLogger ~= false and lib.logger then
        local tags = {}
        for i, f in ipairs(list) do tags[i] = ('%s:%s'):format(f[1]:lower():gsub('%s+', '_'), f[2]) end
        pcall(lib.logger, src or 0, 'blaze_banking:' .. event, message, table.unpack(tags))
    end
    if L.console then
        local extra = {}
        for i, f in ipairs(list) do extra[i] = f[1] .. '=' .. f[2] end
        print(('^5[blaze_banking:%s]^7 %s %s'):format(event, message, #extra > 0 and '(' .. table.concat(extra, ', ') .. ')' or ''))
    end
    if discordOn() then
        local embed = {}
        for i, f in ipairs(list) do embed[i] = { name = f[1], value = f[2]:sub(1, 1000), inline = true } end
        queue[#queue + 1] = { title = 'Blaze Banking · ' .. (TITLES[event] or event), description = message:sub(1, 2000), color = COLOURS[event] or 0x8F99A5,
            fields = embed, footer = { text = Config.bankName or 'Blaze Banking' }, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ') }
    end
end

---------------------------------------------------------------------------
-- The bank app and the ATM. Called once an action worked.
---------------------------------------------------------------------------
local function money(v) return Bank.money(math.floor(tonumber(v) or 0)) end
local function small(v) return (tonumber(v) or 0) < (tonumber(L.minAmount) or 0) end
--- "Los Santos EMS (ambulance)", or the owner's name for a personal account
local function account(id)
    if type(id) ~= 'string' then return nil end
    if Bank.accounts[id] then return ('%s (%s)'):format(Bank.accountName(id), id) end
    return ('%s (%s)'):format(GetNameByCid(id) or 'Personal checking', id)
end
local function accountAfter(id) local a = type(id) == 'string' and Bank.accounts[id] return a and money(a.amount) or nil end
local function atm(src) return (Sessions[src] or {}).atm and 'ATM' or 'Bank' end

-- [action] = function(src, data, msg, extra) -> event, message, fields (nothing = not logged)
local APP = {
    deposit = function(src, d) if not small(d.amount) then return 'cash', 'Deposited ' .. money(d.amount), { { 'Account', account(d.account) }, { 'Where', atm(src) }, { 'Balance after', accountAfter(d.account) } } end end,
    withdraw = function(src, d) if not small(d.amount) then return 'cash', 'Withdrew ' .. money(d.amount), { { 'Account', account(d.account) }, { 'Where', atm(src) }, { 'Balance after', accountAfter(d.account) } } end end,
    transfer = function(_, d, msg, x) if not small(d.amount) then return 'transfer', msg, { { 'From', account(d.from) }, { 'To', x and x.label }, { 'Fee', x and (x.fee or 0) > 0 and money(x.fee) or nil }, { 'Note', d.note } } end end,
    collectPay = function(_, _, msg) return 'paycheck', 'Collected a paycheck: ' .. (msg or '') end,
    orderCard = function(_, d, msg, x) return 'card', msg or 'Ordered a card', { { 'Card', x and x.id }, { 'Account', account(d.account) }, { 'Design', d.design } } end,
    freezeCard = function(_, d) return 'card', d.frozen and 'Froze a card' or 'Unfroze a card', { { 'Card', d.id } } end,
    setPin = function(_, d) return 'card', 'Changed a card PIN', { { 'Card', d.id } } end,
    setAtmLimit = function(_, d) return 'card', 'Changed a daily ATM limit to ' .. money(d.limit), { { 'Card', d.id } } end,
    reportLost = function(_, d) return 'security', 'Reported a card lost or stolen', { { 'Card', d.id } } end,
    createAccount = function(_, d, msg) return 'account', msg or 'Opened an account', { { 'Kind', d.kind }, { 'Name', d.name } } end,
    closeAccount = function(_, d, msg) return 'account', msg or 'Closed an account', { { 'Account', d.account } } end,
    addMember = function(_, d) return 'account', 'Added a member to an account', { { 'Account', account(d.account) }, { 'Member', d.target or d.cid } } end,
    removeMember = function(_, d) return 'account', 'Removed a member from an account', { { 'Account', account(d.account) }, { 'Member', d.cid } } end,
}
local SOCIETY = {
    payroll = function(_, msg) return msg end,
    bonus = function(d, msg) return msg, { { 'Note', d.note } } end,
    issueCard = function(d, msg) return msg, { { 'Weekly limit', money(d.weekLimit) }, { 'For', d.purpose } } end,
    updateCard = function(d) return d.frozen == true and 'Froze a department card' or d.frozen == false and 'Unfroze a department card' or 'Changed a department card', { { 'Card', d.id }, { 'Weekly limit', d.weekLimit and money(d.weekLimit) } } end,
    cancelCard = function(d) return 'Cancelled a department card', { { 'Card', d.id } } end,
    paycheckMode = function(d) return 'Paychecks: ' .. (d.mode == 'collect' and 'collect at the bank' or 'direct deposit') end,
    setAccess = function(d)
        local w = math.floor(tonumber(d.withdrawDaily) or 0)
        return 'Changed what a rank can do with the money', { { 'Rank', d.grade }, { 'See account', d.view ~= false and 'Yes' or 'No' }, { 'Deposit', d.deposit == true and 'Yes' or 'No' },
            { 'Withdraw', w < 0 and 'No limit' or w == 0 and 'Not allowed' or money(w) .. ' a day' } }
    end,
}

-- A log line that goes wrong must never break the bank, so both run in a pcall.
function Logs.app(src, name, data, msg, extra)
    local make = APP[name]
    if not make then return end
    local ok, err = pcall(function()
        local event, text, fields = make(src, data, msg, extra)
        if event then Logs.log(event, src, text, fields) end
    end)
    if not ok then print(('^3[%s]^7 Couldn\'t log %s: %s'):format(RES, name, err)) end
end
function Logs.society(src, job, name, data, msg)
    local make = SOCIETY[name]
    if not make then return end
    local ok, err = pcall(function()
        local text, fields = make(data, msg)
        fields = fields or {}
        table.insert(fields, 1, { 'Department', Bank.accountName(job) })
        fields[#fields + 1] = { 'Balance', accountAfter(job) }
        Logs.log('society', src, text, fields)
    end)
    if not ok then print(('^3[%s]^7 Couldn\'t log %s: %s'):format(RES, name, err)) end
end

-- Large amounts, whoever moves them (other scripts too). A transfer writes two lines with one id: it's logged once.
local seen
AddEventHandler('blaze_banking:server:transaction', function(id, t)
    local limit = tonumber(L.bigAmount) or 0
    if limit < 1 or type(t) ~= 'table' or (tonumber(t.amount) or 0) < limit or seen == t.trans_id then return end
    seen = t.trans_id
    Logs.log('big', nil, ('%s %s: %s'):format(money(t.amount), t.trans_type == 'deposit' and 'in' or 'out', t.title or ''),
        { { 'Account', account(id) }, { 'By', t.by }, { 'Script', t.source }, { 'Details', t.message } })
end)

--- /banklog: sends a test line (admins)
lib.addCommand('banklog', { help = 'Send a Blaze Banking test log', restricted = (Config.admin or {}).group or 'group.admin' }, function(src)
    local on = discordOn()
    Logs.log('test', src, 'Test log from /banklog.')
    local text = on and 'Test log sent to Discord.' or 'Discord is off: set blaze_banking_webhook in server.cfg.'
    if src == 0 then return print(('[%s] %s'):format(RES, text)) end
    Notify(src, { description = text, type = on and 'success' or 'inform' })
end)
