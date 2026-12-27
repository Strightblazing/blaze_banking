-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- /bankreset [player id] (admins): a character is back to "never had a card". A copy goes to blaze_bank_reset_backup first.
local R = Config.reset or {}

local function removeCardItems(src, ids)
    if GetResourceState('ox_inventory') ~= 'started' then return end
    local C = Config.cards
    local function take(inventory, it)
        local id = it.metadata and it.metadata.cardId
        if id and ids[id] then exports.ox_inventory:RemoveItem(inventory, it.name, 1, nil, it.slot) end
    end
    for _, item in ipairs({ C.personalItem, C.deptItem }) do
        if ItemExists(item) then
            for _, s in pairs(exports.ox_inventory:Search(src, 'slots', item) or {}) do take(src, { name = item, slot = s.slot, metadata = s.metadata }) end
        end
    end
    for _, it in ipairs(Wallet.contents(src)) do
        if it.name == C.personalItem or it.name == C.deptItem then take(it.wallet, it) end
    end
end

local function reset(src, by)
    local cid, P = Bank.cidOf(src)
    if not cid then return false, 'That player has no character loaded.' end
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_reset_backup` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `citizenid` varchar(50) NOT NULL, `done_by` varchar(64) NULL, `data` longtext NOT NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`), INDEX `cid` (`citizenid`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    local cards = MySQL.query.await('SELECT * FROM blaze_bank_cards WHERE holder = ?', { cid }) or {}
    local ids = {}
    for _, c in ipairs(cards) do ids[c.id] = true end
    local copy = {
        cards = cards,
        spend = MySQL.query.await('SELECT s.* FROM blaze_bank_card_spend s JOIN blaze_bank_cards c ON c.id = s.card WHERE c.holder = ?', { cid }) or {},
        stubs = MySQL.query.await('SELECT * FROM blaze_bank_paystubs WHERE citizenid = ?', { cid }) or {},
        recurring = MySQL.query.await('SELECT * FROM blaze_bank_recurring WHERE citizenid = ?', { cid }) or {},
        history = Bank.ensurePlayer(cid).transactions,
    }
    local saved = MySQL.insert.await('INSERT INTO blaze_bank_reset_backup (citizenid, done_by, data, created_at) VALUES (?, ?, ?, ?)', { cid, by, json.encode(copy), os.time() })
    if not saved then return false, 'Couldn\'t save the copy, so nothing was cleared.' end
    local ok = MySQL.transaction.await({
        { query = 'DELETE s FROM blaze_bank_card_spend s JOIN blaze_bank_cards c ON c.id = s.card WHERE c.holder = ?', values = { cid } },
        { query = 'DELETE FROM blaze_bank_cards WHERE holder = ?', values = { cid } },
        { query = 'DELETE FROM blaze_bank_paystubs WHERE citizenid = ?', values = { cid } },
        { query = 'DELETE FROM blaze_bank_recurring WHERE citizenid = ?', values = { cid } },
        { query = "UPDATE player_transactions SET transactions = '[]' WHERE id = ?", values = { cid } },
    })
    if not ok then return false, 'The database refused, so nothing was cleared.' end
    for id in pairs(ids) do Cards.forget(id) end
    Bank.players[cid].transactions = {}
    removeCardItems(src, ids)
    return true, ('%s is new to the bank. Visit a branch to order a first card. (Copy #%d saved)'):format(GetCharacterName(P), saved)
end

Bank.resetPlayer = reset -- /bankadmin > Players

if R.enabled == false then return end
lib.addCommand(R.command or 'bankreset', { help = 'Reset a character\'s cards and bank history (first-card test)', restricted = R.group or 'group.admin',
    params = { { name = 'target', type = 'playerId', help = 'Player ID (empty = you)', optional = true } } }, function(src, args)
    if src == 0 then return print('[blaze_banking] Use /bankreset in game.') end
    local target = args.target or src
    local P = GetPlayerObject(target)
    if not P then return Notify(src, { description = 'That player has no character loaded.', type = 'error' }) end
    if not lib.callback.await('blaze_banking:client:confirmReset', src, GetCharacterName(P)) then return end
    local ok, msg = reset(target, GetPlayerName(src))
    if ok then Logs.log('admin', src, ('Cleared the cards and bank history of %s'):format(GetCharacterName(P))) end
    Notify(src, { description = msg, type = ok and 'success' or 'error', duration = 8000 })
end)
