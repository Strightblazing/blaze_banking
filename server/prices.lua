-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Price lists for /bill. Every job starts with the one in Config.bills.presets; a boss can change theirs in game
-- (/bill > Price list), and from then on the saved one is used.
Prices = {}
local BL = Config.bills or {}
local MAX_ITEMS = 60
local saved = {} -- [job] = { { label, price, group }, ... }

local function maxPrice() return BL.maxAmount or 100000 end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_prices` (
        `job` varchar(50) NOT NULL, `list` MEDIUMTEXT NOT NULL, `updated_by` varchar(64) NULL, `updated_at` int NOT NULL,
        PRIMARY KEY (`job`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    for _, r in ipairs(MySQL.query.await('SELECT job, list FROM blaze_bank_prices') or {}) do
        local ok, list = pcall(json.decode, r.list)
        if ok and type(list) == 'table' then saved[r.job] = list end
    end
end)

--- A job's price list ('personal' = bills as yourself), and whether a boss changed it
function Prices.get(job)
    if saved[job] then return saved[job], true end
    return (BL.presets or {})[job] or {}, false
end

--- Checks a list from a boss. Returns the clean list, or nil and why not
function Prices.clean(list)
    if type(list) ~= 'table' then return nil, 'No price list.' end
    if #list > MAX_ITEMS then return nil, ('A price list can have %d items.'):format(MAX_ITEMS) end
    local out, seen = {}, {}
    for _, x in ipairs(list) do
        if type(x) ~= 'table' then return nil, 'Something is wrong with that list.' end
        local label = Bank.clean(tostring(x.label or '')):sub(1, 48)
        local group = x.group and Bank.clean(tostring(x.group)):sub(1, 24) or nil
        local price = tonumber(x.price)
        if #label < 2 then return nil, 'Every item needs a name.' end
        if seen[label:lower()] then return nil, ('"%s" is on the list twice.'):format(label) end
        if not price or price ~= price or price < 0 or price > maxPrice() then return nil, ('A price is $0 to %s.'):format(Bank.money(maxPrice())) end
        seen[label:lower()] = true
        out[#out + 1] = { label = label, price = math.floor(price), group = group ~= '' and group or nil }
    end
    return out
end

--- Can this player change a job's list?
function Prices.canEdit(src, job)
    return BL.priceEditor ~= false and type(job) == 'string' and Bank.accounts[job] ~= nil and (not BL.jobs or BL.jobs[job] ~= nil and BL.jobs[job] ~= false)
        and IsBoss(src, job) == true
end

--- Jobs whose list this player can change
function Prices.jobsFor(src)
    local P, out = GetPlayerObject(src), {}
    if not P then return out end
    for _, j in ipairs(GetJobs(P)) do
        if Prices.canEdit(src, j.name) then out[#out + 1] = { job = j.name, label = Bank.accountName(j.name) } end
    end
    return out
end

--- Admins can change every list, and 'personal' (bills as yourself)
local function mayEdit(src, job)
    if Prices.canEdit(src, job) then return true end
    return Settings.isAdmin(src) and type(job) == 'string' and (job == 'personal' or Bank.accounts[job] ~= nil)
end
local function labelOf(job) return job == 'personal' and 'Bills as yourself' or Bank.accountName(job) end

lib.callback.register('blaze_banking:server:priceList', function(src, job)
    if not mayEdit(src, job) then return false end
    local list, custom = Prices.get(job)
    return { job = job, label = labelOf(job), list = list, custom = custom, max = maxPrice(), maxItems = MAX_ITEMS }
end)

--- list = nil goes back to the one in config.lua
lib.callback.register('blaze_banking:server:savePrices', function(src, job, list)
    if not mayEdit(src, job) then return false, 'Only a boss can change the price list.' end
    if list == nil then
        MySQL.query.await('DELETE FROM blaze_bank_prices WHERE job = ?', { job })
        saved[job] = nil
        Logs.log('prices', src, 'Price list put back to the starting one', { { 'List', labelOf(job) } })
        return true, 'Back to the starting price list.'
    end
    local clean, err = Prices.clean(list)
    if not clean then return false, err end
    MySQL.query.await([[INSERT INTO blaze_bank_prices (job, list, updated_by, updated_at) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE list = VALUES(list), updated_by = VALUES(updated_by), updated_at = VALUES(updated_at)]],
        { job, json.encode(clean), GetCharacterName(GetPlayerObject(src)), os.time() })
    saved[job] = clean
    Logs.log('prices', src, 'Changed a price list', { { 'List', labelOf(job) }, { 'Items', #clean } })
    return true, 'Price list saved.'
end)
