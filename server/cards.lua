-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Cards. A card is an ox_inventory item whose metadata names its card ID; the row in blaze_bank_cards is the truth
-- (frozen, PIN, limits), so whoever holds the item gets exactly what the row allows.
--   personal : debit card for an account you own or share. ATM needs it + its PIN.
--   dept     : issued by a boss, charges the society account, weekly limit + allowed categories, no cash.
Cards = {}
local C = Config.cards
local money = Bank.money
local cache = {}  -- [id] = row

local function inv() return GetResourceState('ox_inventory') == 'started' end

--- Cards need their item. Without it nobody could hold a card, so ATMs open the player's own account instead.
function Cards.on() return C.enabled ~= false and ItemExists(C.personalItem) end
function Cards.deptOn() return C.enabled ~= false and ItemExists(C.deptItem) end

CreateThread(function()
    if C.enabled == false then return end
    Wait(15000) -- ox_inventory may start after us
    if not Cards.on() then
        print(('^3[blaze_banking]^7 Bank cards are off: the item "%s" isn\'t in ox_inventory (README > Install). ATMs work without a card.'):format(C.personalItem))
    elseif not Cards.deptOn() then
        print(('^3[blaze_banking]^7 Department cards are off: the item "%s" isn\'t in ox_inventory (README > Install).'):format(C.deptItem))
    end
end)

if type(C.designs) ~= 'table' or #C.designs == 0 then C.designs = { { id = 'ember', label = 'Contour', price = 0 } } end
local DESIGNS = C.designs

local function designOf(id)
    for _, d in ipairs(DESIGNS) do if d.id == id then return d end end
end

--- Look of a job's department card: a look name or a '#rrggbb' colour (Config.cards.deptLooks)
local TYPE_LOOKS = { leo = 'police', ems = 'ems', mechanic = 'mechanic' }
function Cards.look(job)
    return (C.deptLooks or {})[job] or TYPE_LOOKS[GetJobType(job) or ''] or C.deptDefaultLook or '#5B3B73'
end

local function hashPin(id, pin)
    return tostring(joaat(('blz:%s:%s'):format(id, pin)))
end

local function load(id)
    if not id then return end
    if cache[id] then return cache[id] end
    local r = MySQL.single.await('SELECT * FROM blaze_bank_cards WHERE id = ?', { id })
    if r then
        r.allowed = r.allowed and json.decode(r.allowed) or {}
        cache[id] = r
    end
    return r
end
Cards.load = load

local function save(r)
    cache[r.id] = r
    MySQL.update('UPDATE blaze_bank_cards SET pin = ?, wrong_pins = ?, frozen = ?, status = ?, atm_limit = ?, week_limit = ?, allowed = ?, purpose = ?, note = ? WHERE id = ?',
        { r.pin, r.wrong_pins, r.frozen, r.status, r.atm_limit, r.week_limit, json.encode(r.allowed or {}), r.purpose, r.note, r.id })
end
Cards.save = save

local function newId(prefix)
    for _ = 1, 30 do
        local n = math.random(1000, 9999)
        local id = ('%s-%04d'):format(prefix, n)
        if not load(id) then return id, ('%04d'):format(n) end
    end
end

local function weekStart()
    local t = os.time()
    local wday = tonumber(os.date('%w', t)) -- 0 = Sunday
    return t - (t % 86400) - wday * 86400
end

--- Spent this week (dept) or today (ATM)
local function spentSince(id, since, kind)
    return MySQL.scalar.await('SELECT COALESCE(SUM(amount), 0) FROM blaze_bank_card_spend WHERE card = ? AND created_at >= ?' .. (kind and ' AND kind = ?' or ''),
        kind and { id, since, kind } or { id, since }) or 0
end

function Cards.recordSpend(id, amount, what, kind)
    MySQL.insert('INSERT INTO blaze_bank_card_spend (card, amount, what, kind, created_at) VALUES (?, ?, ?, ?, ?)',
        { id, math.floor(amount), what and tostring(what):sub(1, 96) or nil, kind or 'charge', os.time() })
end

local function expired(r) return r.expires_at and r.expires_at > 0 and r.expires_at < os.time() end

--- Why a card can't be used right now (nil = it can)
local function blocked(r)
    if not r then return 'Card not recognised.' end
    if r.status == 'cancelled' then return 'This card was cancelled.' end
    if r.status == 'lost' then return 'This card was reported lost or stolen.' end
    if expired(r) then return 'This card has expired.' end
    if r.frozen == 1 then return 'This card is frozen.' end
    if r.wrong_pins >= C.maxWrongPin then return 'This card is locked after too many wrong PINs.' end
end
Cards.blocked = blocked

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
local function metadataFor(r, accountLabel)
    local exp = r.expires_at and r.expires_at > 0 and os.date('%m/%y', r.expires_at) or 'never'
    if r.kind == 'dept' then
        return {
            cardId = r.id, kind = 'dept', label = ('%s card ·· %s'):format(accountLabel, r.id:sub(-4)),
            holder = r.holder_name, department = accountLabel, issuedBy = r.issued_by_name, purpose = r.purpose,
            description = ('Department issue · %s\nHolder: %s\nPurpose: %s\nIssued by: %s\nExpires: %s'):format(accountLabel, r.holder_name or '?', r.purpose or 'General', r.issued_by_name or '?', exp),
        }
    end
    return {
        cardId = r.id, kind = 'personal', label = ('%s Debit ·· %s'):format(Config.bankName, r.id:sub(-4)),
        holder = r.holder_name, account = accountLabel,
        description = ('Holder: %s\nAccount: %s\nCard: %s\nExpires: %s'):format(r.holder_name or '?', accountLabel, r.id, exp),
    }
end

local function giveItem(src, r, accountLabel)
    if not inv() then return false end
    local item = r.kind == 'dept' and C.deptItem or C.personalItem
    if Wallet then return (Wallet.give(src, item, 1, metadataFor(r, accountLabel))) end
    local ok = exports.ox_inventory:AddItem(src, item, 1, metadataFor(r, accountLabel))
    return ok and true or false
end

--- Card items a player carries: { [cardId] = slot }
local function carried(src)
    local out = {}
    if not inv() then return out end
    for _, item in ipairs({ C.personalItem, C.deptItem }) do
        local slots = ItemExists(item) and exports.ox_inventory:Search(src, 'slots', item) or {}
        for _, s in pairs(slots) do
            if s.metadata and s.metadata.cardId then out[s.metadata.cardId] = s.slot end
        end
    end
    if Wallet then -- cards in a wallet work too
        for _, it in ipairs(Wallet.contents(src)) do
            if (it.name == C.personalItem or it.name == C.deptItem) and it.metadata.cardId then out[it.metadata.cardId] = it.slot end
        end
    end
    return out
end
Cards.carried = carried

local function accountLabel(account)
    if GetJobType(account) or (C.deptLooks or {})[account] then return Bank.accountName(account) end -- always the job's own label
    if Bank.accounts[account] then return Bank.accounts[account].name end
    return 'Personal checking'
end

---------------------------------------------------------------------------
-- Issue
---------------------------------------------------------------------------
--- Issue a card and give the item. opts: kind, account, holder (cid), holderSrc, holderName, pin, issuedBy, issuedByName,
--- weekLimit, allowed, purpose, expiresDays
function Cards.issue(opts)
    local dept = opts.kind == 'dept'
    local prefix = dept and (tostring(opts.account):upper():gsub('[^%w]', ''):sub(1, 4) .. '-D') or 'BLZ-C'
    local id = newId(prefix)
    if not id then return false, 'Try again.' end
    local days = opts.expiresDays or (dept and 0 or C.expiresDays)
    local r = {
        id = id, kind = dept and 'dept' or 'personal', account = opts.account, holder = opts.holder, holder_name = opts.holderName,
        pin = opts.pin and hashPin(id, opts.pin) or nil, wrong_pins = 0, frozen = 0, status = 'active',
        atm_limit = not dept and C.atmDailyLimit or nil, week_limit = dept and opts.weekLimit or nil, allowed = opts.allowed or {},
        purpose = opts.purpose, issued_by = opts.issuedBy, issued_by_name = opts.issuedByName,
        expires_at = days and days > 0 and os.time() + days * 86400 or nil, created_at = os.time(), design = not dept and opts.design or nil,
    }
    if not dept and opts.atmLimit then r.atm_limit = opts.atmLimit end
    MySQL.insert.await([[INSERT INTO blaze_bank_cards (id, kind, account, holder, holder_name, pin, wrong_pins, frozen, status, atm_limit, week_limit, allowed,
        purpose, issued_by, issued_by_name, expires_at, created_at, design) VALUES (?, ?, ?, ?, ?, ?, 0, 0, 'active', ?, ?, ?, ?, ?, ?, ?, ?, ?)]],
        { id, r.kind, r.account, r.holder, r.holder_name, r.pin, r.atm_limit, r.week_limit, json.encode(r.allowed), r.purpose, r.issued_by, r.issued_by_name, r.expires_at, r.created_at, r.design })
    cache[id] = r
    if opts.holderSrc and not giveItem(opts.holderSrc, r, accountLabel(r.account)) then
        return true, ('Card %s made, but it didn\'t fit in the inventory. Order a replacement at a branch.'):format(id), r
    end
    return true, nil, r
end

function Cards.cancel(id, why)
    local r = load(id)
    if not r then return end
    r.status, r.frozen, r.note = 'cancelled', 1, why
    save(r)
end

function Cards.cancelForAccount(account)
    for _, row in ipairs(MySQL.query.await("SELECT id FROM blaze_bank_cards WHERE account = ? AND status = 'active'", { account }) or {}) do
        Cards.cancel(row.id, 'Account closed')
    end
end

---------------------------------------------------------------------------
-- ATM
---------------------------------------------------------------------------
--- Cards the player carries, for the ATM's "insert a card" list
lib.callback.register('blaze_banking:server:atmCards', function(src)
    local list = {}
    for id in pairs(carried(src)) do
        local r = load(id)
        if r then
            local why = r.kind == 'dept' and 'Department cards can\'t take cash.' or blocked(r)
            list[#list + 1] = { id = id, kind = r.kind, name = r.kind == 'dept' and ('%s ·· %s'):format(accountLabel(r.account), id:sub(-4)) or ('%s Debit ·· %s'):format(Config.bankName, id:sub(-4)),
                holder = r.holder_name, account = accountLabel(r.account), blocked = why, last4 = id:sub(-4),
                design = r.design or DESIGNS[1].id, look = r.kind == 'dept' and Cards.look(r.account) or nil }
        end
    end
    return { cards = list, requireCard = Cards.on() and C.requireCardAtAtm, sounds = Config.atm.sounds ~= false, bankName = Config.bankName }
end)

--- A blocked card was put in an ATM (the screen refuses it before the PIN): only matters when it was reported stolen
lib.callback.register('blaze_banking:server:atmTried', function(src, id)
    local s = Sessions[src]
    if not s or not s.atm or type(id) ~= 'string' or not carried(src)[id] then return false end
    Stolen.tried(src, load(id), 'an ATM')
    return true
end)

--- Enter the PIN. Opens the ATM session on the card's account.
lib.callback.register('blaze_banking:server:atmPin', function(src, id, pin)
    if not carried(src)[id] then return { ok = false, msg = 'Insert a card you\'re carrying.' } end
    local r = load(id)
    if r and r.kind == 'dept' then return { ok = false, msg = 'Department cards can\'t take cash.' } end
    local why = blocked(r)
    if why then
        Stolen.tried(src, r, 'an ATM')
        return { ok = false, msg = why }
    end
    if not r.pin then return { ok = false, msg = 'This card has no PIN yet. Set one in the bank app.' } end
    if hashPin(id, tostring(pin)) ~= r.pin then
        r.wrong_pins = r.wrong_pins + 1
        save(r)
        local left = C.maxWrongPin - r.wrong_pins
        if left <= 0 then
            Logs.log('security', src, 'A card was locked after too many wrong PINs', { { 'Card', id }, { 'Belongs to', r.holder_name } })
            local owner = GetPlayerObjectFromID(r.holder)
            if owner then Notify(GetSource(owner), { kind = 'cards', description = ('Your card ·· %s was locked after %d wrong PINs.'):format(id:sub(-4), C.maxWrongPin), type = 'error' }) end
            return { ok = false, locked = true, msg = 'Card locked. The owner can unlock it in the bank app.' }
        end
        return { ok = false, msg = ('Wrong PIN. %d %s left.'):format(left, left == 1 and 'try' or 'tries') }
    end
    if r.wrong_pins > 0 then r.wrong_pins = 0 save(r) end
    local s = Sessions[src] or {}
    if not s.atm then return { ok = false, msg = 'Use an ATM.' } end
    s.card, s.account = id, r.kind == 'personal' and r.account or nil
    Sessions[src] = s
    return { ok = true, data = Bank.getData(src) }
end)

--- Account shown while a card is in the ATM
function Cards.sessionAccountView(src, s)
    local r = load(s.card)
    local acc = Bank.accounts[s.account]
    local today = spentSince(s.card, os.time() - (os.time() % 86400), 'atm')
    local limit = r and r.atm_limit or C.atmDailyLimit
    return {
        id = s.account, number = s.account, name = acc and acc.name or 'Personal checking', kind = acc and ((Bank.meta[s.account] or {}).kind or 'shared') or 'personal',
        role = 'card', balance = Bank.balanceOf(src, s.account), canDeposit = true, canWithdraw = true,
        card = { id = s.card, last4 = s.card:sub(-4), holder = r and r.holder_name, limit = limit, left = math.max(0, limit - today) },
        transactions = {},
    }
end

--- Can this card take this much cash today?
function Cards.atmAllowance(id, amount)
    if not id then return true end
    local r = load(id)
    local why = blocked(r)
    if why then return false, why end
    local limit = r.atm_limit or C.atmDailyLimit
    local today = spentSince(id, os.time() - (os.time() % 86400), 'atm')
    if today + amount > limit then return false, ('This card can take %s more today.'):format(money(math.max(0, limit - today))) end
    return true
end

---------------------------------------------------------------------------
-- Department cards: charge from scripts
---------------------------------------------------------------------------
local function deptUsable(src, r, amount, category)
    if r.kind ~= 'dept' then return false end
    if blocked(r) then return false, blocked(r) end
    local P = GetPlayerObject(src)
    local job = P and GetJobInfo(P)
    if not job or job.name ~= r.account then return false, 'You no longer work there.' end
    local allowed = r.allowed or {}
    if not (allowed.any or allowed[category]) then return false, ('This card isn\'t allowed for %s.'):format((C.categories[category] or category or 'this')) end
    local spent = spentSince(r.id, weekStart())
    if r.week_limit and spent + amount > r.week_limit then return false, ('Weekly limit reached (%s left).'):format(money(math.max(0, r.week_limit - spent))) end
    if Bank.isFrozen(r.account) then return false, 'The department account is frozen.' end
    if (GetAccountMoney(r.account) or 0) < amount then return false, 'The department account is short.' end
    return true
end

--- Charge a department card the player carries. Returns ok, cardId|reason
--- category: one of Config.cards.categories (fuel, pharmacy, hardware, food, mechanic); merchant: shown in history
function Cards.chargeDept(src, amount, category, merchant)
    amount = math.floor((tonumber(amount) or 0) + 0.5)
    if amount <= 0 then return false, 'Bad amount.' end
    local lastWhy
    for id in pairs(carried(src)) do
        local r = load(id)
        if r and r.kind == 'dept' then
            local ok, why = deptUsable(src, r, amount, category)
            if r.status == 'lost' then Stolen.tried(src, r, merchant and Bank.clean(merchant) or C.categories[category] or 'a shop') end
            if ok and RemoveAccountMoney(r.account, amount) then
                local P = GetPlayerObject(src)
                local who = P and GetCharacterName(P) or r.holder_name
                merchant = merchant and Bank.clean(merchant) or (C.categories[category] or 'Purchase')
                Cards.recordSpend(id, amount, merchant, 'charge')
                Bank.transaction(r.account, ('Dept card ·· %s'):format(id:sub(-4)), amount, ('%s · %s'):format(merchant, who), Bank.accounts[r.account].name, merchant, 'withdraw', nil, 'card')
                Bank.societyLog(r.account, r.holder, who, 'card', amount, ('%s · card %s'):format(merchant, id))
                local left = r.week_limit and (' · %s left this week'):format(money(math.max(0, r.week_limit - spentSince(id, weekStart())))) or ''
                Notify(src, { kind = 'cards', type = 'inform', title = Bank.accountName(r.account), description = ('Paid %s with your department card · %s%s'):format(money(amount), merchant, left) })
                return true, id
            end
            lastWhy = why or lastWhy
        end
    end
    return false, lastWhy or 'No department card.'
end
exports('ChargeDeptCard', function(src, ...) return Bank.as(src, Cards.chargeDept, src, ...) end)

--- The most a carried department card can pay for a category right now (weekly limit left, capped by the department's balance).
--- Returns left, cardId, accountLabel, account (0 when no card works)
exports('DeptCardLeft', function(src, category)
    local best, bestId, label, acct = 0, nil, nil, nil
    for id in pairs(carried(src)) do
        local r = load(id)
        if r and r.kind == 'dept' and deptUsable(src, r, 0, category) then
            local left = math.max(0, GetAccountMoney(r.account) or 0)
            if r.week_limit then left = math.min(left, math.max(0, r.week_limit - spentSince(r.id, weekStart()))) end
            if left > best then best, bestId, label, acct = left, id, Bank.accountName(r.account), r.account end
        end
    end
    return best, bestId, label, acct
end)

--- Pay for something: a department card that allows the category first, else the player's bank.
--- Returns ok, 'dept'|'bank', cardId|nil
local payWithCard
exports('PayWithCard', function(src, ...) return Bank.as(src, payWithCard, src, ...) end)
payWithCard = function(src, amount, category, merchant)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false end
    if C.enabled then
        local ok, id = Cards.chargeDept(src, amount, category, merchant)
        if ok then return true, 'dept', id end
    end
    local P = GetPlayerObject(src)
    if P and RemoveMoney(P, amount, 'bank', merchant or 'card payment') then
        local cid = GetIdentifier(P)
        Bank.transaction(cid, merchant or 'Card payment', amount, merchant or 'Card payment', GetCharacterName(P), merchant or 'Shop', 'withdraw', nil, 'card')
        return true, 'bank'
    end
    return false
end

--- Does the player carry a department card that would pay this? (for scripts that want to show the option)
exports('HasDeptCard', function(src, category, amount)
    for id in pairs(carried(src)) do
        local r = load(id)
        if r and r.kind == 'dept' and deptUsable(src, r, math.floor(tonumber(amount) or 0), category) then return true, id end
    end
    return false
end)

---------------------------------------------------------------------------
-- App: cards you hold or own
---------------------------------------------------------------------------
local function view(src, r, cid)
    local isOwner = r.holder == cid or Bank.ownerOf(src, r.account)
    local acts = {}
    local spent, limit
    if r.kind == 'dept' then
        spent, limit = spentSince(r.id, weekStart()), r.week_limit
    else
        spent, limit = spentSince(r.id, os.time() - (os.time() % 86400), 'atm'), r.atm_limit
    end
    for _, a in ipairs(MySQL.query.await('SELECT amount, what, created_at FROM blaze_bank_card_spend WHERE card = ? ORDER BY id DESC LIMIT 8', { r.id }) or {}) do
        acts[#acts + 1] = { amount = a.amount, what = a.what, time = a.created_at }
    end
    local state = r.status ~= 'active' and r.status or expired(r) and 'expired' or r.frozen == 1 and 'frozen' or r.wrong_pins >= C.maxWrongPin and 'locked' or 'active'
    return {
        id = r.id, last4 = r.id:sub(-4), kind = r.kind, account = r.account, accountName = accountLabel(r.account), holder = r.holder_name,
        holderIsMe = r.holder == cid, canManage = isOwner, state = state, hasPin = r.pin ~= nil, wrongPins = r.wrong_pins, maxWrong = C.maxWrongPin,
        issuedBy = r.issued_by_name, purpose = r.purpose, allowed = r.allowed, created = r.created_at, expires = r.expires_at,
        design = r.design or DESIGNS[1].id, look = r.kind == 'dept' and Cards.look(r.account) or nil,
        spent = spent, limit = limit, activity = acts, carried = carried(src)[r.id] ~= nil,
    }
end

table.insert(DataHooks, function(src, d, ctx)
    if not Cards.on() or ctx.session.atm then return end
    local mine = {}
    local ids = {}
    for _, a in ipairs(d.accounts) do
        if a.role == 'owner' and a.kind ~= 'personal' then ids[#ids + 1] = a.id end
    end
    local rows = MySQL.query.await(('SELECT * FROM blaze_bank_cards WHERE (holder = ? OR account = ?%s) AND status <> \'cancelled\' ORDER BY created_at DESC LIMIT 30')
        :format(#ids > 0 and (' OR account IN (' .. ('?,'):rep(#ids):sub(1, -2) .. ')') or ''), { ctx.cid, ctx.cid, table.unpack(ids) }) or {}
    for _, r in ipairs(rows) do
        r.allowed = r.allowed and json.decode(r.allowed) or {}
        cache[r.id] = cache[r.id] or r
        mine[#mine + 1] = view(src, cache[r.id], ctx.cid)
    end
    d.cards = mine
    d.cardFee = Econ.cardFee()
    -- what the order screen needs: designs, limits, and which accounts already had a card (their next one costs the fee)
    local had, any = {}, false
    for _, r in ipairs(MySQL.query.await("SELECT account FROM blaze_bank_cards WHERE holder = ? AND kind = 'personal' GROUP BY account", { ctx.cid }) or {}) do
        had[r.account], any = true, true
    end
    d.cardOrder = { designs = DESIGNS, maxLimit = C.atmDailyLimit, had = had, first = not any, firstFree = C.firstCardFree == true,
        deposit = not any and C.openingDeposit ~= false }
    Cards.refreshNames(src)
end)

local function manageable(src, id)
    local r = load(id)
    if not r then return end
    local cid = Bank.cidOf(src)
    if r.holder == cid or Bank.ownerOf(src, r.account) then return r, cid end
end

--- Department card items keep the job's name; when the job was renamed, carried cards get the new one
function Cards.refreshNames(src)
    if not Cards.deptOn() then return end
    pcall(function()
        local function fix(inventory, it)
            local md = it.metadata
            if not md or not md.cardId then return end
            local r = load(md.cardId)
            local label = r and accountLabel(r.account)
            if label and md.department ~= label then exports.ox_inventory:SetMetadata(inventory, it.slot, metadataFor(r, label)) end
        end
        for _, s in pairs(exports.ox_inventory:Search(src, 'slots', C.deptItem) or {}) do fix(src, s) end
        if Wallet then for _, it in ipairs(Wallet.contents(src)) do if it.name == C.deptItem then fix(it.wallet, it) end end end
    end)
end

--- data: account, pin, design (Config.cards.designs), limit (daily ATM limit), deposit (cash put in, first card only)
Actions.orderCard = function(src, data)
    if not Cards.on() then return false, 'Cards are turned off.' end
    local s = Sessions[src] or {}
    if s.atm then return false, 'Order cards at a bank branch.' end
    local cid, P = Bank.cidOf(src)
    local account = data.account or cid
    local a = Bank.access(src, account)
    if not a or a.kind == 'society' or a.kind == 'gang' then return false, 'Order a card for your own or a shared account.' end
    local pin = tostring(data.pin or '')
    if not pin:match('^%d%d%d%d$') then return false, 'Pick a 4-digit PIN.' end
    local design = designOf(data.design or DESIGNS[1].id)
    if not design then return false, 'That design isn\'t offered.' end
    local limit = C.atmDailyLimit
    if data.limit ~= nil then
        limit = math.floor(tonumber(data.limit) or -1)
        if limit < 0 or limit > C.atmDailyLimit then return false, ('Pick a daily limit from 0 to %s.'):format(money(C.atmDailyLimit)) end
    end
    local had = MySQL.scalar.await("SELECT COUNT(*) FROM blaze_bank_cards WHERE account = ? AND holder = ? AND kind = 'personal'", { account, cid }) or 0
    local first = (MySQL.scalar.await("SELECT COUNT(*) FROM blaze_bank_cards WHERE holder = ? AND kind = 'personal'", { cid }) or 0) == 0
    local deposit = 0
    if first and C.openingDeposit ~= false and data.deposit and tonumber(data.deposit) ~= 0 then
        deposit = Bank.amountOf(data.deposit)
        if not deposit then return false, 'Enter a whole amount to put in.' end
        if not a.deposit then return false, 'You can\'t deposit into this account.' end
    end
    local fee = ((had == 0 and C.firstCardFree) and 0 or Econ.cardFee()) + math.max(0, math.floor(tonumber(design.price) or 0))
    -- paid in cash when there is enough next to the deposit, else from the bank
    local cash = tonumber(GetFunds(P).cash) or 0
    if deposit > cash then return false, ('You only have %s in cash.'):format(money(cash)) end
    local from = cash >= fee + deposit and 'cash' or 'bank'
    if fee > 0 and not RemoveMoney(P, fee, from, 'card fee') then return false, ('The card costs %s.'):format(money(fee)) end
    local ok, msg, r = Cards.issue({ kind = 'personal', account = account, holder = cid, holderSrc = src, holderName = GetCharacterName(P), pin = pin,
        design = design.id, atmLimit = limit })
    if not ok then
        if fee > 0 then AddMoney(P, fee, from, 'card fee refund') end
        return false, msg
    end
    if fee > 0 and from == 'bank' then
        Bank.transaction(cid, 'Card fee', fee, ('New debit card · %s'):format(design.label or design.id), GetCharacterName(P), Config.bankName, 'withdraw', nil, 'fee')
    end
    -- the old card for this account stops working once the new one exists
    for _, row in ipairs(MySQL.query.await("SELECT id FROM blaze_bank_cards WHERE account = ? AND holder = ? AND kind = 'personal' AND status IN ('active','lost') AND id <> ?", { account, cid, r.id }) or {}) do
        Cards.cancel(row.id, 'Replaced')
    end
    local put = 0
    if deposit > 0 then
        local done, why = Actions.deposit(src, { account = account, amount = deposit, note = 'Opening deposit' })
        if done then put = deposit else msg = msg or ('Card made, but the deposit didn\'t go through: %s'):format(why or '?') end
    end
    return true, msg or (fee > 0 and ('Card issued for %s.'):format(money(fee)) or 'Card issued.'),
        { id = r.id, last4 = r.id:sub(-4), design = r.design, expires = r.expires_at, limit = r.atm_limit, first = first, deposit = put, account = account }
end

Actions.freezeCard = function(src, data)
    local r = manageable(src, data.id)
    if not r then return false, 'Not your card.' end
    if r.status == 'cancelled' then return false, 'This card was cancelled.' end
    local freeze = data.frozen == true
    if not freeze and r.kind == 'dept' and r.note == 'boss' then return false, 'Your boss froze this card.' end
    r.frozen = freeze and 1 or 0
    if not freeze and r.status == 'lost' then r.status = 'active' end
    save(r)
    return true, freeze and 'Card frozen.' or 'Card unfrozen.'
end

Actions.reportLost = function(src, data)
    local r = manageable(src, data.id)
    if not r then return false, 'Not your card.' end
    r.status, r.frozen = 'lost', 1
    save(r)
    return true, 'Reported. The card no longer works. Order a replacement at a branch.'
end

Actions.setPin = function(src, data)
    local r = manageable(src, data.id)
    if not r then return false, 'Not your card.' end
    local pin = tostring(data.pin or '')
    if not pin:match('^%d%d%d%d$') then return false, 'A PIN is 4 digits.' end
    r.pin, r.wrong_pins = hashPin(r.id, pin), 0
    save(r)
    return true, 'PIN changed. The card is unlocked.'
end

Actions.setAtmLimit = function(src, data)
    local r = manageable(src, data.id)
    if not r or r.kind ~= 'personal' then return false, 'Not your card.' end
    local n = math.floor(tonumber(data.limit) or -1)
    if n < 0 or n > C.atmDailyLimit then return false, ('Pick 0 to %s.'):format(money(C.atmDailyLimit)) end
    r.atm_limit = n
    save(r)
    return true, ('Daily ATM limit: %s'):format(money(n))
end

--- Drop a row from memory (server/reset.lua)
function Cards.forget(id) cache[id] = nil end

-- Leaving a job cancels its department cards
local function onJob(src, job)
    local P = GetPlayerObject(src)
    if not P then return end
    local cid = GetIdentifier(P)
    for _, row in ipairs(MySQL.query.await("SELECT id, account FROM blaze_bank_cards WHERE holder = ? AND kind = 'dept' AND status = 'active'", { cid }) or {}) do
        if row.account ~= (job and job.name) then Cards.cancel(row.id, 'Left the department') end
    end
end
AddEventHandler('QBCore:Server:OnJobUpdate', function(src, job) onJob(src, job) end)
