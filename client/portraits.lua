-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- The faces on the banknotes: the game photographs its own characters (a ped headshot), and web/atm.js prints them in the
-- note's ink. Nothing is downloaded or stored. If a photo can't be taken, the note keeps its drawn stand-in.

local started = false
local answer -- promise for the photo the app is reading

RegisterNUICallback('portraitDone', function(_, cb)
    cb({ ok = true })
    if answer then answer:resolve(true) end
end)

local function photograph(value, who)
    local model = joaat(who.model)
    if not IsModelInCdimage(model) or not IsModelAPed(model) then return end
    if not pcall(lib.requestModel, model, 5000) then return end

    -- a local ped nobody sees: under the floor, frozen, gone again in a moment
    local pos = GetEntityCoords(cache.ped)
    local ped = CreatePed(4, model, pos.x, pos.y, pos.z - 12.0, 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if not DoesEntityExist(ped) then return end
    FreezeEntityPosition(ped, true)
    SetEntityCollision(ped, false, false)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedDefaultComponentVariation(ped)
    Wait(150)

    local shot = RegisterPedheadshotTransparent(ped)
    local till = GetGameTimer() + 5000
    while GetGameTimer() < till and not (IsPedheadshotReady(shot) and IsPedheadshotValid(shot)) do Wait(50) end
    if IsPedheadshotReady(shot) and IsPedheadshotValid(shot) then
        local p = promise.new()
        answer = p
        SendNUIMessage({ action = 'portrait', data = { value = value, name = who.name, txd = GetPedheadshotTxdString(shot) } })
        SetTimeout(4000, function() p:resolve(false) end) -- resolving twice is harmless
        Citizen.Await(p)
        answer = nil
    end
    UnregisterPedheadshot(shot)
    DeleteEntity(ped)
end

--- An admin picked other faces: photograph them the next time an ATM opens
function ResetPortraits() started = false end

--- Called when an ATM opens. Runs once per session, one character at a time.
function TakePortraits()
    local list = Config.atm.portraits
    if started or not list then return end
    started = true
    CreateThread(function()
        for _, value in ipairs({ 100, 20, 50, 10, 5, 1 }) do
            if list[value] then photograph(value, list[value]) end
        end
    end)
end
