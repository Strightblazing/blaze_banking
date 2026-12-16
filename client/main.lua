-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking (see NOTICE.md)
local isOpen = false
local progressBar = Config.progressbar == 'circle' and lib.progressCircle or lib.progressBar

local function focus(on)
    isOpen = on
    SetNuiFocus(on, on)
end

local function send(action, data)
    SendNUIMessage({ action = action, data = data })
end

--- Open the app. kind: 'bank' (branch index) or 'atm'
local function openApp(kind, index)
    local res = lib.callback.await('blaze_banking:server:open', false, kind, index)
    if not res then
        return lib.notify({ title = Config.bankName, description = locale('loading_failed'), type = 'error' })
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
    TaskStartScenarioInPlace(cache.ped, 'PROP_HUMAN_ATM', 0, true)
    local ok = progressBar({
        label = kind == 'atm' and locale('open_atm') or locale('open_bank'),
        duration = math.random(1500, 2500), position = 'bottom', useWhileDead = false, allowCuffed = false, canCancel = true,
        disable = { car = true, move = true, combat = true },
    })
    if ok then openApp(kind, index) else lib.notify({ title = Config.bankName, description = locale('canceled'), type = 'error' }) end
    Wait(300)
    ClearPedTasks(cache.ped)
end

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
    if not d then return lib.notify({ title = Config.bankName, description = 'Only bosses can open the society account.', type = 'error' }) end
    d.openTab = tab
    focus(true)
    send('openSociety', d)
end
RegisterNetEvent('blaze_banking:client:openSociety', openSociety)
exports('OpenSociety', openSociety)

local function openCity()
    if isOpen then return end
    local d = lib.callback.await('blaze_banking:server:city', false)
    if not d then return lib.notify({ title = Config.bankName, description = 'Only the mayor\'s office can see the city books.', type = 'error' }) end
    focus(true)
    send('openCity', d)
end
RegisterNetEvent('blaze_banking:client:openCity', openCity)
exports('OpenCity', openCity)
RegisterCommand('citybooks', openCity, false)

exports('IsOpen', function() return isOpen end)

RegisterNetEvent('blaze_banking:client:payStub', function(s)
    local title = ({ paycheck = 'Paycheck', payroll = 'Payroll', bonus = 'Bonus' })[s.kind] or 'Pay'
    lib.notify({
        title = ('%s · %s'):format(title, s.job or Config.bankName),
        description = s.tax > 0 and ('$%s paid in ($%s gross, $%s tax). Pay stub in the bank app.'):format(lib.math.groupdigits(s.net), lib.math.groupdigits(s.gross), lib.math.groupdigits(s.tax))
            or ('$%s paid in. Pay stub in the bank app.'):format(lib.math.groupdigits(s.net)),
        type = 'success', duration = 7000,
    })
end)

---------------------------------------------------------------------------
-- Branches and ATMs
---------------------------------------------------------------------------
local pedSpawned = false
local blips, points = {}, {}

function InitBanking()
    CreatePeds()
    SendNUIMessage({ action = 'locale', data = { currency = Config.currency, bankName = Config.bankName } })
end

function CreatePeds()
    if pedSpawned then return end
    for k, cfg in ipairs(Config.peds) do
        local coords = cfg.coords
        local point = lib.points.new({ coords = coords.xyz, distance = 60, model = joaat(cfg.model), heading = coords.w })
        function point:onEnter()
            lib.requestModel(self.model, 10000)
            self.ped = CreatePed(0, self.model, coords.x, coords.y, coords.z - 1, self.heading, false, false)
            SetModelAsNoLongerNeeded(self.model)
            TaskStartScenarioInPlace(self.ped, 'PROP_HUMAN_STAND_IMPATIENT', 0, true)
            FreezeEntityPosition(self.ped, true)
            SetEntityInvincible(self.ped, true)
            SetBlockingOfNonTemporaryEvents(self.ped, true)
            exports.ox_target:addLocalEntity(self.ped, { {
                name = 'blaze_banking_open', icon = 'fas fa-building-columns', label = cfg.createAccounts and 'Bank: accounts, cards, transfers' or locale('view_bank'),
                distance = 3.0, onSelect = function() startOpen('bank', k) end,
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
        local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(blip, 108)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, 0.8)
        SetBlipColour(blip, 2)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(cfg.label or 'Bank')
        EndTextCommandSetBlipName(blip)
        blips[#blips + 1] = blip
    end
    pedSpawned = true
end

function DeletePeds()
    if not pedSpawned then return end
    for _, p in ipairs(points) do
        if p.ped and DoesEntityExist(p.ped) then DeletePed(p.ped) end
        p:remove()
    end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    points, blips, pedSpawned = {}, {}, false
end

CreateThread(function()
    exports.ox_target:addModel(Config.atm.models, { {
        name = 'blaze_banking_atm', icon = 'fas fa-credit-card', label = 'Use ATM', distance = 1.5,
        onSelect = function() startOpen('atm') end,
    } })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    exports.ox_target:removeModel(Config.atm.models, 'blaze_banking_atm')
    DeletePeds()
    if isOpen then SetNuiFocus(false, false) end
end)
