-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Tells players when their money moves. Every transaction comes through here, also the ones other scripts make. With the bank
-- open they see it in the bank, else as an ox_lib notification (client/notify.lua). Switches: Config.notify, or /bankadmin > Settings.
Alerts = {}
local function cfg() return Config.notify or {} end
function Alerts.on(kind) return cfg().enabled ~= false and (cfg().events or {})[kind] ~= false end

--- Send a message about something. kind = a key of Config.notify.events, or nil for an answer to what the player just did
function Notify(src, settings)
    if settings.kind and not Alerts.on(settings.kind) then return end
    settings.title = settings.title or Config.bankName
    TriggerClientEvent('blaze_banking:client:notify', src, settings)
end

--- The same for a character, when they're online. by = who did it: they already got an answer
function Alerts.cid(cid, by, settings)
    local P = cid and GetPlayerObjectFromID(cid)
    local src = P and GetSource(P)
    if src and src ~= by then Notify(src, settings) end
end

local KIND = { transfer = 'transfers', card = 'cards', spending = 'cards', fee = 'taxes', interest = 'interest', paycheck = 'paychecks', bonus = 'paychecks', payroll = 'paychecks', bill = 'bills' }

local function sentence(t, account)
    local amount, isIn, cat = Bank.money(t.amount), t.trans_type == 'deposit', t.category
    local into, from = account and (' into ' .. account) or ' into your account', account and (' from ' .. account) or ' from your account'
    local note = t.message ~= '' and not t.message:find(' sent $', 1, true) and t.message or nil
    if cat == 'interest' then return ('%s interest was added%s.'):format(amount, account and (' to ' .. account) or '') end
    if t.title == 'Bank correction' then return ('%s was %s by the bank. %s'):format(amount, isIn and ('put' .. into) or ('taken' .. from), note or '') end
    if cat == 'transfer' and isIn then return ('%s sent %s%s%s'):format(t.issuer, account and '' or 'you ', amount, account and into or '') .. (note and (' · ' .. note) or '') end
    if cat == 'transfer' then return ('%s was sent to %s%s.'):format(amount, t.receiver, account and from or '') end
    if cat == 'card' and not isIn then return ('Paid %s · %s'):format(amount, t.receiver) end
    if cat == 'fee' and not isIn then return ('%s · %s%s'):format(amount, t.title, note and note ~= t.title and (' · ' .. note) or '') end
    return ('%s %s%s'):format(amount, isIn and ('came' .. into) or ('was taken' .. from), note and (' · ' .. note) or '')
end

--- Called for every line written to an account's history. by = the player who did it, when it was one
function Alerts.transaction(account, t, by)
    if (tonumber(t.amount) or 0) < (tonumber(cfg().minAmount) or 0) then return end
    local kind = KIND[t.category] or 'other'
    local settings = { type = t.trans_type == 'deposit' and 'success' or 'inform', duration = 7000 }
    local acc = Bank.accounts[account]
    if not acc then
        if t.message:find('stub #', 1, true) then return end   -- the paycheck message says it better
        if t.category == 'bill' and not t.source then return end -- bills send their own
        settings.kind, settings.description = kind, sentence(t)
        return Alerts.cid(account, t.category ~= 'card' and by or nil, settings) -- shops charge a card as the player, who still wants to know
    end
    local jobs, gangs = GetFrameworkGroups()
    settings.title, settings.description = acc.name, sentence(t, acc.name)
    if jobs[account] or (gangs or {})[account] then
        settings.kind = 'society'
        if not Alerts.on('society') then return end
        for _, m in ipairs(GetOnlineMembers(account)) do if m.src ~= by and IsBoss(m.src, account) then Notify(m.src, settings) end end
    elseif acc.creator then
        settings.kind = t.category == 'interest' and 'interest' or 'shared'
        Alerts.cid(acc.creator, by, settings)
        for cid in pairs(acc.auth or {}) do if cid ~= acc.creator then Alerts.cid(cid, by, settings) end end
    end
end
