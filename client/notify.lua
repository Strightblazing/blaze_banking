-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Every message from the bank ends up here. The bank (or ATM) is open: its own notifications, which each player can move and
-- resize (/banknotify). It's closed: ox_lib.
local KEY = 'note_place'

function BankNotify(d)
    local N = Config.notify or {}
    if d.kind and (N.enabled == false or (N.events or {})[d.kind] == false) then return end
    if BankIsOpen() then
        return SendNUIMessage({ action = 'notify', data = { title = d.title or Config.bankName, description = d.description, type = d.type, duration = d.duration } })
    end
    lib.notify({ id = d.id, title = d.title or Config.bankName, description = d.description, type = d.type or 'inform', duration = d.duration, icon = d.icon, iconColor = d.iconColor,
        position = d.position or (N.position and N.position ~= 'default' and N.position) or nil })
end
RegisterNetEvent('blaze_banking:client:notify', BankNotify)

--- Where this player put them. Sent each time the bank opens
function SendNotePlace()
    local ok, place = pcall(json.decode, GetResourceKvpString(KEY) or 'null')
    SendNUIMessage({ action = 'notePlace', data = ok and place or false })
end

RegisterNUICallback('notePlace', function(d, cb)
    if type(d.place) == 'table' then SetResourceKvp(KEY, json.encode(d.place)) else DeleteResourceKvp(KEY) end
    cb(true)
end)

CreateThread(function()
    Settings.wait() -- the command name can be changed in /bankadmin
    local command = (Config.notify or {}).command
    if not command then return end
    RegisterCommand(command, function()
        if BankIsOpen() then return end
        local d = lib.callback.await('blaze_banking:server:look', false) -- your bank behind it, only to look at
        if BankIsOpen() then return end
        BankFocus(true)
        if d then BankSend('open', d) end
        SendNUIMessage({ action = 'noteEdit', only = true })
    end, false)
end)
