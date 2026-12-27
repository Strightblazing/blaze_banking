-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking (see NOTICE.md)
local isOpen = false
local function progressBar(o) return (Config.progressbar == 'circle' and lib.progressCircle or lib.progressBar)(o) end

-- Blaze HUD, when it runs: hide it (false) or let it come back (true)
local function showHud(on)
    if GetResourceState('blaze_hud') == 'started' then pcall(function() exports.blaze_hud:setHudVisible(on) end) end
end

local function focus(on)
    isOpen = on
    SetNuiFocus(on, on)
    showHud(not on)
    if on then SendNotePlace() end -- client/notify.lua
end

local function send(action, data)
    SendNUIMessage({ action = action, data = data, brand = Config.brand })
end

function BankIsOpen() return isOpen end
BankFocus, BankSend = focus, send -- client/governor.lua

--- Open the app. kind: 'bank' (branch index) or 'atm'
local function openApp(kind, index)
    if kind == 'atm' then TakePortraits() end -- client/portraits.lua
    local res = lib.callback.await('blaze_banking:server:open', false, kind, index)
    if not res then
        return BankNotify({ title = Config.bankName, description = locale('loading_failed'), type = 'error' })
    end
    focus(true)
    if res.needCard then
        send('openAtm', lib.callback.await('blaze_banking:server:atmCards', false))
    else
        send('open', res.data)
    end
end

local function startOpen(kind, index)
    if isOpen then return end
    -- ATMs that need a card: say so straight away when you carry no bank card (department cards can't take cash)
    if kind == 'atm' then
        local atm = lib.callback.await('blaze_banking:server:atmCards', false) or {}
        if atm.requireCard then
            local usable = false
            for _, c in ipairs(atm.cards or {}) do if c.kind ~= 'dept' then usable = true break end end
            if not usable then
                return BankNotify({ title = Config.bankName, description = 'You don\'t have a bank card, so you can\'t use the ATM. Get one at a bank branch.', type = 'error' })
            end
        end
    end
    TaskStartScenarioInPlace(cache.ped, 'PROP_HUMAN_ATM', 0, true)
    local ok = progressBar({
        label = kind == 'atm' and locale('open_atm') or locale('open_bank'),
        duration = math.random(1500, 2500), position = 'bottom', useWhileDead = false, allowCuffed = false, canCancel = true,
        disable = { car = true, move = true, combat = true },
    })
    if ok then openApp(kind, index) else BankNotify({ title = Config.bankName, description = locale('canceled'), type = 'error' }) end
    Wait(300)
    ClearPedTasks(cache.ped)
end

StartBankOpen = startOpen -- used by the creator's test button

-- Renewed-Banking's event, kept for scripts that trigger it
RegisterNetEvent('Renewed-Banking:client:openBankUI', function(data)
    startOpen(data and data.atm and 'atm' or 'bank', data and data.index)
end)

---------------------------------------------------------------------------
-- Screen bridge
---------------------------------------------------------------------------
RegisterNUICallback('close', function(_, cb)
    focus(false)
    TriggerServerEvent('blaze_banking:server:close')
    cb('ok')
end)

RegisterNUICallback('action', function(d, cb)
    cb(lib.callback.await('blaze_banking:server:action', false, d.name, d.data) or { ok = false })
end)

RegisterNUICallback('atmTried', function(d, cb)
    cb(lib.callback.await('blaze_banking:server:atmTried', false, d.id) or false)
end)

RegisterNUICallback('atmPin', function(d, cb)
    cb(lib.callback.await('blaze_banking:server:atmPin', false, d.id, d.pin) or { ok = false })
end)

RegisterNUICallback('atmCards', function(_, cb)
    cb(lib.callback.await('blaze_banking:server:atmCards', false) or {})
end)

RegisterNUICallback('society', function(d, cb)
    cb(lib.callback.await('blaze_banking:server:society', false, d.job) or false)
end)

RegisterNUICallback('societyAction', function(d, cb)
    cb(lib.callback.await('blaze_banking:server:societyAction', false, d.job, d.name, d.data) or { ok = false })
end)

RegisterNUICallback('city', function(_, cb)
    cb(lib.callback.await('blaze_banking:server:city', false) or false)
end)

--- Nearby players for "pay a bonus" / "issue a card" pickers is done server-side; this only lists server IDs close by.
RegisterNUICallback('nearby', function(_, cb)
    local list = {}
    for _, p in ipairs(lib.getNearbyPlayers(GetEntityCoords(cache.ped), 5.0, false)) do
        list[#list + 1] = GetPlayerServerId(p.id)
    end
    cb(list)
end)

---------------------------------------------------------------------------
-- Society (bosses) and City (government). Open from anywhere: boss menu, command, export.
---------------------------------------------------------------------------
--- tab (optional): 'funds' (default), 'payroll' or 'cards'
local function openSociety(job, tab)
    if isOpen then return end
    local d = lib.callback.await('blaze_banking:server:society', false, job)
    if not d then return BankNotify({ title = Config.bankName, description = 'Only bosses can open the society account.', type = 'error' }) end
    d.openTab = tab
    focus(true)
    send('openSociety', d)
end
RegisterNetEvent('blaze_banking:client:openSociety', openSociety)
exports('OpenSociety', openSociety)

--- The Governor's Office; the read-only City books when the office is turned off
local function openCity()
    if isOpen or OpenOffice() then return end
    local d = lib.callback.await('blaze_banking:server:city', false)
    if not d then return BankNotify({ title = Config.bankName, description = 'Only the governor\'s and mayor\'s offices can open this.', type = 'error' }) end
    focus(true)
    send('openCity', d)
end
RegisterNetEvent('blaze_banking:client:openCity', openCity)
exports('OpenCity', openCity)
RegisterCommand('citybooks', openCity, false)

exports('IsOpen', BankIsOpen)

RegisterNetEvent('blaze_banking:client:payStub', function(s)
    local title = ({ paycheck = 'Paycheck', payroll = 'Payroll', bonus = 'Bonus' })[s.kind] or 'Pay'
    if s.held then
        BankNotify({ kind = 'paychecks', title = ('%s · %s'):format(title, s.job or Config.bankName), type = 'inform', duration = 7000,
            description = ('You\'ve received your paycheck: $%s. Go to a bank to collect it.'):format(lib.math.groupdigits(s.net)) })
        return
    end
    local tail = s.noStub and '' or ' Pay stub in the bank app.'
    BankNotify({
        kind = 'paychecks', title = ('%s · %s'):format(title, s.job or Config.bankName),
        description = s.tax > 0 and ('$%s was deposited into your account ($%s gross, $%s tax).%s'):format(lib.math.groupdigits(s.net), lib.math.groupdigits(s.gross), lib.math.groupdigits(s.tax), tail)
            or ('$%s was deposited into your account.%s'):format(lib.math.groupdigits(s.net), tail),
        type = 'success', duration = 7000,
    })
end)

---------------------------------------------------------------------------
-- Branches and ATMs
---------------------------------------------------------------------------
local pedSpawned = false
local blips, points = {}, {}
BankPlaced = { atms = {}, branches = {}, desks = {} } -- from /bankadmin (server/locations.lua)

local function addBlip(coords, label)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 108)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 0.8)
    SetBlipColour(blip, 2)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(label or 'Bank')
    EndTextCommandSetBlipName(blip)
    blips[#blips + 1] = blip
end

--- A teller ped that opens the bank. id: 'cfg:1' (config.lua) or 'db:7' (placed)
local function spawnBranch(id, b)
    local coords = b.coords
    local point = lib.points.new({ coords = coords.xyz, distance = 60, model = joaat(b.model or 'u_m_m_bankman'), heading = coords.w })
    function point:onEnter()
        lib.requestModel(self.model, 10000)
        self.ped = CreatePed(0, self.model, coords.x, coords.y, coords.z - 1, self.heading, false, false)
        SetModelAsNoLongerNeeded(self.model)
        TaskStartScenarioInPlace(self.ped, 'PROP_HUMAN_STAND_IMPATIENT', 0, true)
        FreezeEntityPosition(self.ped, true)
        SetEntityInvincible(self.ped, true)
        SetBlockingOfNonTemporaryEvents(self.ped, true)
        exports.ox_target:addLocalEntity(self.ped, { {
            name = 'blaze_banking_open', icon = 'fas fa-building-columns', label = b.createAccounts and 'Bank: accounts, cards, transfers' or locale('view_bank'),
            distance = 3.0, onSelect = function() startOpen('bank', id) end,
        } })
    end
    function point:onExit()
        if self.ped and DoesEntityExist(self.ped) then
            exports.ox_target:removeLocalEntity(self.ped, 'blaze_banking_open')
            DeletePed(self.ped)
        end
        self.ped = nil
    end
    points[#points + 1] = point
    if b.blip ~= false then addBlip(coords, b.label) end
end

--- A placed prop: an ATM (its model is in Config.atm.models, so "Use ATM" works on it like any map ATM) or a request pad
local function spawnAtm(a)
    local coords = vector3(a.x, a.y, a.z)
    local point = lib.points.new({ coords = coords, distance = 80, model = joaat(a.model) })
    function point:onEnter()
        lib.requestModel(self.model, 10000)
        self.obj = CreateObjectNoOffset(self.model, a.x, a.y, a.z, false, false, false)
        SetEntityHeading(self.obj, a.h + 0.0)
        FreezeEntityPosition(self.obj, true)
        SetModelAsNoLongerNeeded(self.model)
        if a.kind == 'desk' then DeskTargets(self.obj) end
    end
    function point:onExit()
        if a.kind == 'desk' and self.obj then exports.ox_target:removeLocalEntity(self.obj, { 'blaze_banking_desk', 'blaze_banking_office' }) end
        if self.obj and DoesEntityExist(self.obj) then DeleteEntity(self.obj) end
        self.obj = nil
    end
    points[#points + 1] = point
end

function InitBanking()
    Settings.wait() -- client/admin.lua fetches what admins changed
    BankPlaced = lib.callback.await('blaze_banking:server:locations', false) or BankPlaced
    CreatePeds()
    SendBankLook()
end

function SendBankLook()
    SendNUIMessage({ action = 'locale', data = { currency = Config.currency, bankName = Config.bankName }, brand = Config.brand })
end

function CreatePeds()
    if pedSpawned then return end
    for k, cfg in ipairs(Config.peds) do
        if not Config.hiddenBranches[Settings.branchKey(cfg)] then spawnBranch('cfg:' .. k, cfg) end
    end
    for _, b in ipairs(BankPlaced.branches or {}) do
        spawnBranch(b.id, { model = b.model, coords = vector4(b.x, b.y, b.z, b.h), label = b.label, createAccounts = b.createAccounts, blip = b.blip })
    end
    for _, a in ipairs(BankPlaced.atms or {}) do spawnAtm(a) end
    if Config.government.enabled ~= false and Config.government.office.enabled ~= false then for _, a in ipairs(BankPlaced.desks or {}) do spawnAtm(a) end end
    pedSpawned = true
end

function DeletePeds()
    if not pedSpawned then return end
    for _, p in ipairs(points) do
        if p.ped and DoesEntityExist(p.ped) then DeletePed(p.ped) end
        if p.obj and DoesEntityExist(p.obj) then DeleteEntity(p.obj) end
        p:remove()
    end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    points, blips, pedSpawned = {}, {}, false
end

-- placed locations changed (creator saved or deleted something)
RegisterNetEvent('blaze_banking:client:locations', function(d)
    BankPlaced = d or { atms = {}, branches = {}, desks = {} }
    RefreshBranches()
end)

function RefreshBranches()
    if pedSpawned then
        DeletePeds()
        CreatePeds()
    end
end

local atmModels = {}
--- "Use ATM" on every ATM prop (again when an admin adds props)
function SetAtmTargets()
    if #atmModels > 0 then exports.ox_target:removeModel(atmModels, 'blaze_banking_atm') end
    atmModels = Settings.atmModels()
    exports.ox_target:addModel(atmModels, { {
        name = 'blaze_banking_atm', icon = 'fas fa-credit-card', label = 'Use ATM', distance = 1.5,
        onSelect = function() startOpen('atm') end,
    } })
end
CreateThread(function()
    Settings.wait()
    SetAtmTargets()
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    exports.ox_target:removeModel(atmModels, 'blaze_banking_atm')
    DeletePeds()
    if isOpen then SetNuiFocus(false, false) end
end)

-- /bankreset asks here before anything is cleared
lib.callback.register('blaze_banking:client:confirmReset', function(name)
    return lib.alertDialog({ header = 'Reset banking for ' .. name .. '?', centered = true, cancel = true,
        content = 'Clears their cards, bank history, pay stubs and repeating transfers, so the bank treats them as new.  \nMoney, bills, savings, shared accounts and waiting paychecks stay.',
        labels = { confirm = 'Reset', cancel = 'Keep everything' } }) == 'confirm'
end)

-- Stolen card alert without a dispatch script: a blip for on-duty police
RegisterNetEvent('blaze_banking:client:stolenBlip', function(coords, title)
    local b = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(b, 161) SetBlipColour(b, 1) SetBlipScale(b, 1.0)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(title) EndTextCommandSetBlipName(b)
    SetTimeout(120000, function() RemoveBlip(b) end)
end)
