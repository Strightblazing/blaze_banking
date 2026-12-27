-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Governor's Office on the client: the office screen, the request pad placed with /bankadmin, the approval form item and
-- announcements. Rights are checked on the server (server/governor.lua).
local function say(msg, kind) lib.notify({ title = 'Governor\'s Office', description = msg, type = kind or 'error' }) end

--- Returns false when the office is off or this player doesn't work there
function OpenOffice()
    local d = lib.callback.await('blaze_banking:server:office', false)
    if not d then return false end
    BankFocus(true)
    BankSend('openOffice', d)
    return true
end
exports('OpenOffice', OpenOffice)

function OpenDesk()
    if BankIsOpen() then return end
    local d, why = lib.callback.await('blaze_banking:server:desk', false)
    if not d then return say(why or 'The pad doesn\'t answer.') end
    BankFocus(true)
    BankSend('openDesk', d)
end

RegisterNUICallback('office', function(_, cb) cb(lib.callback.await('blaze_banking:server:office', false) or false) end)
RegisterNUICallback('officeAction', function(d, cb) cb(lib.callback.await('blaze_banking:server:officeAction', false, d.name, d.data) or { ok = false }) end)
RegisterNUICallback('deskAction', function(d, cb) cb(lib.callback.await('blaze_banking:server:deskAction', false, d.name, d.data) or { ok = false }) end)
RegisterNUICallback('signature', function(d, cb) cb(lib.callback.await('blaze_banking:server:signature', false, d.sig) or false) end)
RegisterNUICallback('approval', function(d, cb) cb(lib.callback.await('blaze_banking:server:approval', false, d.no) or false) end)

--- ox_inventory item: client = { export = 'blaze_banking.useApproval' }
exports('useApproval', function(_, slot)
    local id = slot and slot.metadata and slot.metadata.approval
    if not id or BankIsOpen() then return end
    local d = lib.callback.await('blaze_banking:server:approval', false, id)
    if not d then return say('The ink is too faded to read.') end
    exports.ox_inventory:closeInventory()
    BankFocus(true)
    BankSend('openForm', d)
end)

RegisterNetEvent('blaze_banking:client:cityNews', function(d)
    lib.notify({ id = 'blaze_banking_news', title = d.title, description = d.text, position = 'top', duration = 12000, icon = 'landmark', iconColor = '#C9A24B', type = 'inform' })
    PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', false)
end)

--- What you can do at a placed pad (client/main.lua spawns it)
function DeskTargets(obj)
    exports.ox_target:addLocalEntity(obj, {
        { name = 'blaze_banking_desk', icon = 'fas fa-file-signature', label = 'Ask for state funding', distance = 2.0, onSelect = OpenDesk },
        { name = 'blaze_banking_office', icon = 'fas fa-landmark', label = 'Open the Governor\'s Office', distance = 2.0,
            canInteract = function()
                local p = GetResourceState('qbx_core') == 'started' and exports.qbx_core:GetPlayerData()
                return not p or not p.job or Config.government.jobs[p.job.name] ~= nil
            end,
            onSelect = function() TriggerEvent('blaze_banking:client:openCity') end },
    })
end
