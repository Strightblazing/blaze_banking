-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- /bankadmin pages that are not settings: setup check, overview, players, department accounts, history.
-- Every call checks for an admin again, and everything that changes something is written to blaze_bank_admin_log.
local money = Bank.money
local MAX = 100000000

local function admin(name, fn)
    lib.callback.register('blaze_banking:server:' .. name, function(src, ...)
        if not Settings.isAdmin(src) then return false, 'Admins only.' end
        return fn(src, ...)
    end)
end

local function running(res) return GetResourceState(res) == 'started' end

---------------------------------------------------------------------------
-- Main menu: jobs for the pick lists, and what needs attention
---------------------------------------------------------------------------
local function checks()
    local out = {}
    local function add(state, title, text) out[#out + 1] = { state = state, title = title, text = text } end
    local C, W = Config.cards, Config.wallet or {}
    if not running('ox_inventory') then add('bad', 'ox_inventory isn\'t running', 'Cards, wallets and printed pay stubs need it.')
    else
        for _, x in ipairs({ { C.enabled, C.personalItem, 'Bank card item', 'ATMs work without a card until it\'s there.' }, { C.enabled, C.deptItem, 'Department card item', 'Bosses can\'t give out cards until it\'s there.' },
            { Config.paystubs.enabled and Config.paystubs.printItem, Config.paystubs.printItem, 'Pay stub item', 'The print button is hidden until it\'s there.' }, { W.enabled ~= false, W.item or 'blaze_wallet', 'Wallet item', 'Nobody can carry a wallet until it\'s there.' } }) do
            if x[1] then
                if ItemExists(x[2]) then add('ok', x[3], x[2])
                else add('bad', x[3] .. ' is missing', ('Add "%s" to ox_inventory/data/items.lua (README > Items). %s'):format(x[2], x[4])) end
            end
        end
    end
    add(running('ox_target') and 'ok' or 'bad', running('ox_target') and 'ox_target' or 'ox_target isn\'t running', 'Used at tellers and ATMs')
    if running('blaze_economy') and (Config.economy or {}).enabled ~= false then
        add('info', 'Blaze Economy is running', 'It sets the card price, the ATM fee and the tax rates. The prices here are used when it\'s off.')
    end
    local S = C.stolenAlert or {}
    if S.enabled and S.provider ~= 'none' then
        local found
        for _, r in ipairs({ 'cd_dispatch', 'sd-alerts', 'ps-dispatch' }) do if not found and running(r) and (S.provider == 'auto' or S.provider == r) then found = r end end
        add((found or S.provider == 'auto') and 'ok' or 'bad', 'Stolen card alerts', found and ('Sent with ' .. found) or S.provider == 'auto' and 'No dispatch script runs, so police get a notification and a blip' or (S.provider .. ' isn\'t running, so police get a notification and a blip'))
    end
    if Config.government.enabled ~= false and Gov.on('requests') then
        add(#Locations.desks > 0 and 'ok' or 'info', 'Governor\'s request pad', #Locations.desks > 0 and ('%d placed'):format(#Locations.desks) or 'None placed yet, so department bosses can\'t ask for state money. Banking creator > Request pads')
        local form = Config.government.office.formItem or 'blaze_approval'
        if Gov.on('approvalForm') then add(ItemExists(form) and 'ok' or 'bad', ItemExists(form) and 'Approval form item' or 'Approval form item is missing', ItemExists(form) and form or ('Add "%s" to ox_inventory/data/items.lua (README > Items). Requests work without it, there\'s just no paper copy.'):format(form)) end
    end
    if running('bs_billing') then add('info', 'bs_billing is running', 'Its invoices show next to ours.') end
    local jobs = GetFrameworkGroups()
    local lost, seen = {}, {}
    local function need(j) if j and not jobs[j] and not seen[j] then seen[j] = true lost[#lost + 1] = j end end
    if Config.government.enabled then for j in pairs(Config.government.jobs) do need(j) end for _, j in ipairs(Config.government.departments or {}) do need(j) end end
    for j in pairs(Config.paychecks.jobs or {}) do need(j) end
    for _, j in ipairs(S.jobs or {}) do need(j) end
    if #lost > 0 then
        table.sort(lost)
        add('info', 'Jobs that don\'t exist here', table.concat(lost, ', '))
    end
    return out
end

admin('adminInfo', function()
    local jobs, list = GetFrameworkGroups(), {}
    for name, j in pairs(jobs) do list[#list + 1] = { value = name, label = ('%s (%s)'):format(j.label or name, name) } end
    table.sort(list, function(a, b) return a.label < b.label end)
    return { jobs = list, checks = checks(), economy = Econ.on() }
end)

---------------------------------------------------------------------------
-- Overview
---------------------------------------------------------------------------
local function scalar(q, p)
    local ok, v = pcall(function() return MySQL.scalar.await(q, p or {}) end)
    return ok and tonumber(v) or 0
end

admin('adminStats', function()
    local society, shared, savings, frozen = 0, 0, 0, 0
    for id, acc in pairs(Bank.accounts) do
        local kind = (Bank.meta[id] or {}).kind
        if kind == 'savings' then savings = savings + acc.amount elseif acc.creator then shared = shared + acc.amount else society = society + acc.amount end
        if acc.frozen then frozen = frozen + 1 end
    end
    local day = os.time() - 86400
    return {
        people = running('es_extended') and scalar("SELECT SUM(JSON_EXTRACT(accounts, '$.bank')) FROM users") or scalar("SELECT SUM(JSON_EXTRACT(money, '$.bank')) FROM players"),
        society = society, shared = shared, savings = savings, frozen = frozen + scalar('SELECT COUNT(*) FROM player_transactions WHERE isFrozen = 1'),
        cards = scalar("SELECT COUNT(*) FROM blaze_bank_cards WHERE status = 'active'"), lost = scalar("SELECT COUNT(*) FROM blaze_bank_cards WHERE status = 'lost'"),
        cash = scalar("SELECT SUM(amount) FROM blaze_bank_card_spend WHERE kind = 'atm' AND created_at >= ?", { day }),
        bills = scalar("SELECT COUNT(*) FROM blaze_bank_bills WHERE status = 'open'"), billsSum = scalar("SELECT SUM(amount) FROM blaze_bank_bills WHERE status = 'open'"),
        held = scalar('SELECT SUM(amount) FROM blaze_bank_held_pay'), pay = scalar('SELECT SUM(net) FROM blaze_bank_paystubs WHERE created_at >= ?', { day }),
    }
end)

---------------------------------------------------------------------------
-- Players
---------------------------------------------------------------------------
admin('adminPlayers', function(_, search)
    local out, seen = {}, {}
    search = type(search) == 'string' and Bank.clean(search):lower():sub(1, 40) or ''
    for _, id in ipairs(GetPlayers()) do
        local P = GetPlayerObject(tonumber(id))
        if P then
            local cid, name = GetIdentifier(P), GetCharacterName(P)
            seen[cid] = true
            if search == '' or name:lower():find(search, 1, true) or cid:lower():find(search, 1, true) or id == search then
                out[#out + 1] = { cid = cid, name = name, src = tonumber(id) }
            end
        end
    end
    table.sort(out, function(a, b) return a.src < b.src end)
    if #search >= 2 then
        local like = '%' .. search:gsub('[%%_\\]', '\\%0') .. '%'
        local ok, rows = pcall(function()
            if running('es_extended') then
                return MySQL.query.await("SELECT identifier AS cid, CONCAT(firstname, ' ', lastname) AS name FROM users WHERE LOWER(identifier) LIKE ? OR LOWER(CONCAT(firstname, ' ', lastname)) LIKE ? LIMIT 25", { like, like })
            end
            return MySQL.query.await([[SELECT citizenid AS cid, CONCAT(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')), ' ', JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname'))) AS name FROM players
                WHERE LOWER(citizenid) LIKE ? OR LOWER(CONCAT(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')), ' ', JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname')))) LIKE ? LIMIT 25]], { like, like })
        end)
        for _, r in ipairs(ok and rows or {}) do if not seen[r.cid] then out[#out + 1] = { cid = r.cid, name = r.name } end end
    end
    return out
end)

local function lastLines(list)
    local out = {}
    for i = 1, math.min(#(list or {}), 15) do
        local t = list[i]
        out[i] = { title = t.title, amount = t.amount, type = t.trans_type, message = t.message, when = t.time and os.date('%b %d, %H:%M', t.time) or '' }
    end
    return out
end

admin('adminPlayer', function(_, cid)
    if type(cid) ~= 'string' or #cid > 60 then return false end
    local bank = GetBankByCid(cid)
    if not bank then return false, 'Nobody found with that ID.' end
    local P = GetPlayerObjectFromID(cid)
    local cards = {}
    for _, r in ipairs(MySQL.query.await('SELECT id FROM blaze_bank_cards WHERE holder = ? ORDER BY created_at DESC LIMIT 20', { cid }) or {}) do
        local c = Cards.load(r.id)
        if c then cards[#cards + 1] = { id = c.id, dept = c.kind == 'dept' and Bank.accountName(c.account) or nil, why = Cards.blocked(c), frozen = c.frozen == 1, wrong = c.wrong_pins, cancelled = c.status == 'cancelled' } end
    end
    local accounts = {}
    for id, acc in pairs(Bank.accounts) do
        if acc.creator == cid then accounts[#accounts + 1] = { id = id, name = acc.name, amount = acc.amount, frozen = acc.frozen == true, kind = (Bank.meta[id] or {}).kind or 'shared' } end
    end
    local p = Bank.ensurePlayer(cid)
    return { cid = cid, name = GetNameByCid(cid), src = P and GetSource(P) or nil, bank = bank, cash = P and GetFunds(P).cash or nil, frozen = p.isFrozen == true,
        cards = cards, accounts = accounts, held = Collect.waiting(cid), bills = scalar("SELECT SUM(amount) FROM blaze_bank_bills WHERE payer = ? AND status = 'open'", { cid }), history = lastLines(p.transactions) }
end)

--- Put money in or take it out of any account, with a reason
admin('adminMoney', function(src, account, way, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    reason = type(reason) == 'string' and Bank.clean(reason):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 100) or ''
    if type(account) ~= 'string' or (way ~= 'add' and way ~= 'take') then return false, 'Something is missing.' end
    if amount < 1 or amount > MAX then return false, ('Enter $1 to %s.'):format(money(MAX)) end
    if #reason < 3 then return false, 'Write a reason. It shows in their history.' end
    local acc = Bank.accounts[account]
    local ok
    if way == 'add' then ok = Bank.putInto(src, account, amount, 'bank admin')
    elseif acc then ok = RemoveAccountMoney(account, amount)
    else ok = RemoveBankByCid(account, amount, 'bank admin') end
    if not ok then return false, way == 'take' and 'The account doesn\'t have that much, or that player has to be online.' or 'That player has to be online for this.' end
    local label = acc and acc.name or GetNameByCid(account)
    local isIn = way == 'add'
    Bank.transaction(account, 'Bank correction', amount, reason, isIn and Config.bankName or label, isIn and label or Config.bankName, isIn and 'deposit' or 'withdraw', nil, 'transfer')
    Settings.log(src, ('%s %s %s %s · %s'):format(isIn and 'Put' or 'Took', money(amount), isIn and 'into' or 'from', label, reason))
    return true, ('%s %s %s.'):format(money(amount), isIn and 'added to' or 'taken from', label)
end)

--- A frozen account can get money, but nobody can take any out at the bank
admin('adminFreeze', function(src, account, freeze)
    if type(account) ~= 'string' then return false, 'Something is missing.' end
    freeze = freeze == true
    local acc = Bank.accounts[account]
    if acc then
        acc.frozen = freeze
        MySQL.update.await('UPDATE bank_accounts_new SET isFrozen = ? WHERE id = ?', { freeze and 1 or 0, account })
    else
        if not GetBankByCid(account) then return false, 'Nobody found with that ID.' end
        Bank.ensurePlayer(account).isFrozen = freeze
        MySQL.query.await("INSERT INTO player_transactions (id, isFrozen, transactions) VALUES (?, ?, '[]') ON DUPLICATE KEY UPDATE isFrozen = VALUES(isFrozen)", { account, freeze and 1 or 0 })
    end
    local label = acc and acc.name or GetNameByCid(account)
    Alerts.cid(acc and acc.creator or not acc and account or nil, src, { kind = 'other', type = freeze and 'warning' or 'success', duration = 9000,
        description = freeze and ('The bank froze %s. You can\'t take money out for now.'):format(acc and acc.name or 'your account') or ('%s works again.'):format(acc and acc.name or 'Your account') })
    Settings.log(src, ('%s the account of %s'):format(freeze and 'Froze' or 'Unfroze', label))
    return true, freeze and ('%s is frozen. Nobody can take money out at the bank.'):format(label) or ('%s works again.'):format(label)
end)

admin('adminCard', function(src, id, what)
    local r = type(id) == 'string' and Cards.load(id)
    if not r then return false, 'That card doesn\'t exist.' end
    if r.status == 'cancelled' then return false, 'That card was cancelled.' end
    local done
    if what == 'freeze' then r.frozen, done = 1, 'Froze'
    elseif what == 'unfreeze' then r.frozen, r.status, r.note, done = 0, 'active', nil, 'Unfroze'
    elseif what == 'unlock' then r.wrong_pins, done = 0, 'Unlocked'
    elseif what == 'cancel' then done = 'Cancelled' Cards.cancel(id, 'Cancelled by the bank')
    else return false, 'Unknown action.' end
    if what ~= 'cancel' then Cards.save(r) end
    Alerts.cid(r.holder, src, { kind = 'cards', type = (what == 'freeze' or what == 'cancel') and 'warning' or 'success',
        description = ('Your card ·· %s was %s by the bank.'):format(id:sub(-4), done:lower():gsub('^froze$', 'frozen'):gsub('^unfroze$', 'unfrozen')) })
    Settings.log(src, ('%s card %s of %s'):format(done, id, r.holder_name or '?'))
    return true, ('%s card %s.'):format(done, id)
end)

--- Like /bankreset: never had a card
admin('adminStartOver', function(src, cid)
    local P = type(cid) == 'string' and GetPlayerObjectFromID(cid)
    if not P then return false, 'That player has to be online.' end
    local ok, msg = Bank.resetPlayer(GetSource(P), GetPlayerName(src))
    if ok then Settings.log(src, ('Cleared the cards and bank history of %s'):format(GetCharacterName(P))) end
    return ok, msg
end)

---------------------------------------------------------------------------
-- Department and business accounts
---------------------------------------------------------------------------
admin('adminSocieties', function()
    local jobs, gangs = GetFrameworkGroups()
    local out = {}
    for id, acc in pairs(Bank.accounts) do
        if (jobs[id] or (gangs or {})[id]) and id ~= 'unemployed' and id ~= 'none' then
            out[#out + 1] = { id = id, name = Bank.accountName(id) or id, amount = acc.amount, frozen = acc.frozen == true, job = jobs[id] ~= nil }
        end
    end
    local city = Config.government.cityAccount
    if city and Bank.accounts[city] and not jobs[city] then out[#out + 1] = { id = city, name = Bank.accounts[city].name or 'City', amount = Bank.accounts[city].amount, frozen = Bank.accounts[city].frozen == true } end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end)

admin('adminSociety', function(_, id)
    local acc = type(id) == 'string' and Bank.accounts[id]
    if not acc then return false, 'That account doesn\'t exist.' end
    local jobs = GetFrameworkGroups()
    return { id = id, name = Bank.accountName(id) or id, amount = acc.amount, frozen = acc.frozen == true, job = jobs[id] ~= nil, made = NewJobs[id] ~= nil, mode = Collect.mode(id), collectOn = Collect.enabled(),
        cards = scalar("SELECT COUNT(*) FROM blaze_bank_cards WHERE account = ? AND kind = 'dept' AND status = 'active'", { id }), staff = jobs[id] and #GetOnlineMembers(id) or nil, history = lastLines(acc.transactions) }
end)

admin('adminPayMode', function(src, job, mode)
    if type(job) ~= 'string' or not (GetFrameworkGroups())[job] then return false, 'That job doesn\'t exist.' end
    local ok, msg = Collect.setMode(job, mode, src)
    if ok then Settings.log(src, ('%s · paychecks: %s'):format(Bank.accountName(job), mode == 'collect' and 'collect at the bank' or 'direct deposit')) end
    return ok, msg
end)

admin('adminLog', function()
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT name, what, created_at FROM blaze_bank_admin_log ORDER BY id DESC LIMIT 60') or {}) do
        out[#out + 1] = { name = r.name, what = r.what, when = os.date('%b %d, %H:%M', r.created_at) }
    end
    return out
end)
