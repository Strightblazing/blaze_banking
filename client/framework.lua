-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking (see NOTICE.md)
local Framework = GetResourceState('es_extended') == 'started' and 'esx' or GetResourceState('qbx_core') == 'started' and 'qbx' or GetResourceState('qb-core') == 'started' and 'qb' or 'Unknown'
FullyLoaded = false
if Framework == 'qb' or Framework == 'qbx' then
    FullyLoaded = LocalPlayer.state.isLoggedIn
elseif Framework == 'esx' then
    ESX = exports['es_extended']:getSharedObject()
    FullyLoaded = ESX.PlayerLoaded or false
else
    print('^6[^3blaze_banking^6]^0 Unsupported framework')
end

AddStateBagChangeHandler('isLoggedIn', nil, function(_, _, value)
    FullyLoaded = value
end)

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    Wait(100)
    InitBanking()
end)

RegisterNetEvent('esx:playerLoaded', function()
    Wait(100)
    FullyLoaded = true
    InitBanking()
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Wait(100)
    if FullyLoaded then InitBanking() end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() DeletePeds() end)
AddEventHandler('esx:onPlayerLogout', function() DeletePeds() end)
