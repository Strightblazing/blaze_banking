-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Wallet: an ox_inventory container item (Config.wallet). Only the items in Config.wallet.items fit in it.
-- Bank and department cards inside a wallet still work at ATMs, pumps and the pharmacy.
Wallet = {}
local W = Config.wallet or {}
local ITEM = W.item or 'blaze_wallet'

local function on() return W.enabled ~= false and ItemExists(ITEM) end

--- Size and allowed items (again whenever an admin changes them; wallets opened after that use it)
local function setup()
    exports.ox_inventory:setContainerProperties(ITEM, { slots = W.slots or 8, maxWeight = W.maxWeight or 1000, whitelist = W.items or {} })
end

CreateThread(function()
    Settings.wait()
    ITEM = W.item or 'blaze_wallet'
    while GetResourceState('ox_inventory') ~= 'started' do Wait(500) end
    setup()
    AddEventHandler('blaze_banking:server:settingsChanged', function(paths)
        for _, p in ipairs(paths) do if p:find('^wallet%.') then return setup() end end
    end)
    -- a new wallet gets its owner's name
    exports.ox_inventory:registerHook('createItem', function(payload)
        local md = payload.metadata or {}
        if md.owner then return md end
        local P = type(payload.inventoryId) == 'number' and GetPlayerObject(payload.inventoryId)
        if P then
            md.owner = GetCharacterName(P)
            md.description = ('%s\'s wallet'):format(md.owner)
        end
        return md
    end, { itemFilter = { [ITEM] = true } })
end)

--- Items inside every wallet the player carries: list of { name, metadata, slot, wallet = container id }
function Wallet.contents(src)
    local out = {}
    if not on() then return out end
    for _, w in pairs(exports.ox_inventory:Search(src, 'slots', ITEM) or {}) do
        local c = exports.ox_inventory:GetContainerFromSlot(src, w.slot)
        for _, it in pairs(c and c.items or {}) do
            if it and it.name then out[#out + 1] = { name = it.name, metadata = it.metadata or {}, slot = it.slot, wallet = c.id } end
        end
    end
    return out
end

--- A wallet the player carries that has a free slot and allows the item (container id), or nil
function Wallet.withRoom(src, item)
    if not on() or W.cardsGoToWallet == false then return end
    local allowed = false
    for _, name in ipairs(W.items or {}) do if name == item then allowed = true break end end
    if not allowed then return end
    for _, w in pairs(exports.ox_inventory:Search(src, 'slots', ITEM) or {}) do
        local c = exports.ox_inventory:GetContainerFromSlot(src, w.slot)
        if c and exports.ox_inventory:CanCarryItem(c.id, item, 1) then return c.id end
    end
end

--- Give an item, into the wallet when there is room, else the pockets. Returns ok, where ('wallet' | 'pockets')
function Wallet.give(src, item, count, metadata)
    local wallet = Wallet.withRoom(src, item)
    if wallet and exports.ox_inventory:AddItem(wallet, item, count or 1, metadata) then return true, 'wallet' end
    return exports.ox_inventory:AddItem(src, item, count or 1, metadata) and true or false, 'pockets'
end

exports('GetWalletItems', function(src) return Wallet.contents(src) end)

-- One free wallet the first time a character loads (Config.wallet.starter)
RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function()
    local src = source
    if not on() or not W.starter then return end
    SetTimeout(5000, function()
        local P = GetPlayerObject(src)
        if not P or (P.PlayerData.metadata or {}).blazeWallet then return end
        if exports.ox_inventory:Search(src, 'count', ITEM) == 0 then exports.ox_inventory:AddItem(src, ITEM, 1) end
        P.Functions.SetMetaData('blazeWallet', true)
    end)
end)
