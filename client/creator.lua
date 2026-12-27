-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- /bankcreator (admins): place, move, edit and delete ATMs and bank branches with ox_lib menus.
-- Placing: aim where it goes. Scroll rotates (Shift = fine), PgUp / PgDn raise or lower, E places, Backspace cancels.
local CR = Config.creator or {}
local placing = false

local function street(x, y, z)
    local s1, s2 = GetStreetNameAtCoord(x, y, z)
    local a, b = GetStreetNameFromHashKey(s1), s2 ~= 0 and GetStreetNameFromHashKey(s2) or nil
    return b and b ~= '' and ('%s / %s'):format(a, b) or a
end

local function dist(x, y, z) return #(GetEntityCoords(cache.ped) - vector3(x, y, z)) end

local function notify(msg, kind) lib.notify({ title = 'Bank creator', description = msg, type = kind or 'inform' }) end

local function camDir()
    local r = GetGameplayCamRot(2)
    local z, x = math.rad(r.z), math.rad(r.x)
    local n = math.abs(math.cos(x))
    return vector3(-math.sin(z) * n, math.cos(z) * n, math.sin(x))
end

--- Where the camera looks (world and objects, not the player or the preview)
local function aim()
    local from = GetGameplayCamCoord()
    local to = from + camDir() * 30.0
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 | 16, cache.ped, 4)
    local _, hit, pos = GetShapeTestResult(ray)
    return hit == 1, pos
end

--- Place something. kind 'atm' (prop) or 'branch' (teller ped). Returns { x, y, z, h } or nil when cancelled.
local function place(kind, model, start)
    if placing then return end
    placing = true
    local hash = joaat(model)
    if not IsModelValid(hash) then placing = false notify('Unknown model: ' .. model, 'error') return end
    lib.requestModel(hash, 10000)
    local p = GetEntityCoords(cache.ped)
    local ghost
    if kind == 'atm' then
        ghost = CreateObjectNoOffset(hash, p.x, p.y, p.z, false, false, false)
    else
        ghost = CreatePed(0, hash, p.x, p.y, p.z, 0.0, false, false)
        SetEntityInvincible(ghost, true)
        SetBlockingOfNonTemporaryEvents(ghost, true)
    end
    SetModelAsNoLongerNeeded(hash)
    FreezeEntityPosition(ghost, true)
    SetEntityCollision(ghost, false, false)
    SetEntityAlpha(ghost, 170, false)

    local heading = start and start.h or ((GetEntityHeading(cache.ped) + 180.0) % 360.0) -- faces you
    local lift = 0.0
    local result
    lib.showTextUI('[E] Place  \n[Scroll] Rotate (Shift: fine)  \n[PgUp / PgDn] Height  \n[Backspace] Cancel', { position = 'left-center' })
    while true do
        Wait(0)
        for _, c in ipairs({ 14, 15, 16, 17, 24, 25, 37, 44, 140, 141, 142, 257, 263 }) do DisableControlAction(0, c, true) end
        local hit, pos = aim()
        if hit then
            if kind == 'atm' then
                SetEntityCoordsNoOffset(ghost, pos.x, pos.y, pos.z + lift, false, false, false)
                if lift == 0.0 then PlaceObjectOnGroundProperly(ghost) end
            else
                SetEntityCoordsNoOffset(ghost, pos.x, pos.y, pos.z + 1.0 + lift, false, false, false)
            end
            SetEntityHeading(ghost, heading)
        end
        local step = IsControlPressed(0, 21) and 1.0 or 7.5
        if IsDisabledControlJustPressed(0, 15) then heading = (heading + step) % 360.0 end
        if IsDisabledControlJustPressed(0, 14) then heading = (heading - step) % 360.0 end
        if IsControlJustPressed(0, 10) then lift = lift + 0.05 end
        if IsControlJustPressed(0, 11) then lift = lift - 0.05 end
        if IsControlJustPressed(0, 38) and hit then
            local c = GetEntityCoords(ghost)
            result = { x = c.x, y = c.y, z = c.z, h = heading }
            break
        end
        if IsControlJustPressed(0, 177) then break end
    end
    lib.hideTextUI()
    DeleteEntity(ghost)
    placing = false
    return result
end

local openCreator -- forward
local parent -- the menu to go back to when /bankadmin opened this

local function save(d)
    local ok, err = lib.callback.await('blaze_banking:server:creatorSave', false, d)
    if not ok then return notify(err or 'Could not save.', 'error') end
    notify('Saved. Everyone sees it now.', 'success')
    Wait(300) -- the server sends the new list to every client
end

local function teleport(x, y, z, h)
    local r = math.rad(h or 0.0)
    -- stand a little in front of it
    SetEntityCoords(cache.ped, x - math.sin(r) * 1.2, y + math.cos(r) * 1.2, z + 0.2, false, false, false, false)
    SetEntityHeading(cache.ped, ((h or 0.0) + 180.0) % 360.0)
end

local function remove(l, what)
    local yes = lib.alertDialog({ header = 'Delete ' .. what .. '?', content = ('%s at %s. This can\'t be undone.'):format(l.label or what, street(l.x, l.y, l.z)), centered = true, cancel = true })
    if yes ~= 'confirm' then return end
    local ok, err = lib.callback.await('blaze_banking:server:creatorDelete', false, l.id)
    if not ok then return notify(err or 'Could not delete.', 'error') end
    notify(what:gsub('^%l', string.upper) .. ' deleted.', 'success')
    Wait(300)
end

---------------------------------------------------------------------------
-- ATMs
---------------------------------------------------------------------------
local function atmOptions() local o = {} for _, m in ipairs(Settings.atmProps()) do o[#o + 1] = { value = m, label = m } end return o end

local function newAtm()
    local v = lib.inputDialog('Place an ATM', { { type = 'select', label = 'Model', options = atmOptions(), default = Settings.atmProps()[1], required = true } })
    if not v then return openCreator() end
    local at = place('atm', v[1])
    if at then save({ kind = 'atm', model = v[1], x = at.x, y = at.y, z = at.z, h = at.h, label = street(at.x, at.y, at.z) }) end
    openCreator('atms')
end

local function atmMenu(a)
    lib.registerContext({
        id = 'bb_creator_atm', title = 'ATM · ' .. (a.label or a.id), menu = 'bb_creator_atms',
        options = {
            { title = 'Teleport here', icon = 'location-arrow', onSelect = function() teleport(a.x, a.y, a.z, a.h) end },
            { title = 'Move', description = 'Pick a new spot', icon = 'up-down-left-right', onSelect = function()
                local at = place('atm', a.model, a)
                if at then save({ id = a.id, kind = 'atm', model = a.model, x = at.x, y = at.y, z = at.z, h = at.h, label = street(at.x, at.y, at.z) }) end
                openCreator('atms')
            end },
            { title = 'Change model', description = a.model, icon = 'shuffle', onSelect = function()
                local v = lib.inputDialog('ATM model', { { type = 'select', label = 'Model', options = atmOptions(), default = a.model, required = true } })
                if v then save({ id = a.id, kind = 'atm', model = v[1], x = a.x, y = a.y, z = a.z, h = a.h, label = a.label }) end
                openCreator('atms')
            end },
            { title = 'Delete', icon = 'trash', iconColor = '#E5534B', onSelect = function() remove(a, 'ATM') openCreator('atms') end },
        },
    })
    lib.showContext('bb_creator_atm')
end

---------------------------------------------------------------------------
-- Branches
---------------------------------------------------------------------------
local function branchForm(b)
    return lib.inputDialog(b and 'Edit branch' or 'Place a bank branch', {
        { type = 'input', label = 'Name (blip and app)', default = b and b.label or 'Fleeca', required = true, max = 64 },
        { type = 'input', label = 'Teller ped model', default = b and b.model or CR.tellerModel or 'u_m_m_bankman', required = true },
        { type = 'checkbox', label = 'Opens shared and savings accounts', checked = b and b.createAccounts or false },
        { type = 'checkbox', label = 'Map blip', checked = not b or b.blip ~= false },
    })
end

--- A branch from config.lua can't be deleted here, only turned off
local function switch(b, off)
    local ok, msg = lib.callback.await('blaze_banking:server:creatorHide', false, b.id, off)
    notify(ok and (off and 'Turned off.' or 'Turned on.') or msg or 'Could not save.', ok and 'success' or 'error')
    Wait(300)
    openCreator('branches')
end

local function newBranch()
    local v = branchForm()
    if not v then return openCreator() end
    local at = place('branch', v[2])
    if at then save({ kind = 'branch', label = v[1], model = v[2], createAccounts = v[3], blip = v[4], x = at.x, y = at.y, z = at.z, h = at.h }) end
    openCreator('branches')
end

local function branchMenu(b)
    if b.hidden then
        lib.registerContext({ id = 'bb_creator_branch', title = b.label or b.id, menu = 'bb_creator_branches', options = {
            { title = 'Turn on again', icon = 'toggle-on', onSelect = function() switch(b, false) end },
            { title = 'Teleport here', icon = 'location-arrow', onSelect = function() teleport(b.x, b.y, b.z - 1.0, b.h) end },
        } })
        return lib.showContext('bb_creator_branch')
    end
    lib.registerContext({
        id = 'bb_creator_branch', title = b.label or b.id, menu = 'bb_creator_branches',
        options = {
            { title = 'Teleport here', icon = 'location-arrow', onSelect = function() teleport(b.x, b.y, b.z - 1.0, b.h) end },
            { title = 'Edit', description = ('%s · %s · %s'):format(b.model, b.createAccounts and 'opens accounts' or 'no new accounts', b.blip ~= false and 'blip' or 'no blip'),
              icon = 'pen', onSelect = function()
                local v = branchForm(b)
                if v then save({ id = b.id, kind = 'branch', label = v[1], model = v[2], createAccounts = v[3], blip = v[4], x = b.x, y = b.y, z = b.z, h = b.h }) end
                openCreator('branches')
            end },
            { title = 'Move', description = 'Pick a new spot for the teller', icon = 'up-down-left-right', onSelect = function()
                local at = place('branch', b.model, b)
                if at then save({ id = b.id, kind = 'branch', label = b.label, model = b.model, createAccounts = b.createAccounts, blip = b.blip, x = at.x, y = at.y, z = at.z, h = at.h }) end
                openCreator('branches')
            end },
            b.file and { title = 'Turn off', description = 'It comes from config.lua. You can turn it on again', icon = 'toggle-off', onSelect = function() switch(b, true) end }
                or { title = 'Delete', icon = 'trash', iconColor = '#E5534B', onSelect = function() remove(b, 'branch') openCreator('branches') end },
        },
    })
    lib.showContext('bb_creator_branch')
end

---------------------------------------------------------------------------
-- Main menu
---------------------------------------------------------------------------
local function byDistance(list)
    local out = {}
    for _, l in ipairs(list or {}) do out[#out + 1] = l end
    table.sort(out, function(a, b) return dist(a.x, a.y, a.z) < dist(b.x, b.y, b.z) end)
    return out
end

openCreator = function(sub)
    local all = {}
    for _, b in ipairs(BankPlaced.branches or {}) do all[#all + 1] = b end
    for k, p in ipairs(Config.peds) do
        all[#all + 1] = { id = 'cfg:' .. k, file = true, hidden = (BankPlaced.hidden or {})[Settings.branchKey(p)] == true, model = p.model, label = p.label,
            createAccounts = p.createAccounts == true, blip = p.blip, x = p.coords.x, y = p.coords.y, z = p.coords.z, h = p.coords.w }
    end
    local atms, branches = byDistance(BankPlaced.atms), byDistance(all)

    local atmOpts = { { title = 'Place an ATM', description = 'Aim where it goes', icon = 'plus', iconColor = '#FF7A3D', onSelect = newAtm } }
    for _, a in ipairs(atms) do
        atmOpts[#atmOpts + 1] = { title = a.label or 'ATM', description = ('%.0f m away · %s'):format(dist(a.x, a.y, a.z), a.model), icon = 'credit-card', arrow = true, onSelect = function() atmMenu(a) end }
    end
    lib.registerContext({ id = 'bb_creator_atms', title = ('Placed ATMs (%d)'):format(#atms), menu = 'bb_creator', options = atmOpts })

    local brOpts = { { title = 'Place a bank branch', description = 'A teller you talk to; blip optional', icon = 'plus', iconColor = '#FF7A3D', onSelect = newBranch } }
    for _, b in ipairs(branches) do
        brOpts[#brOpts + 1] = { title = b.label or 'Bank', description = ('%.0f m away · %s'):format(dist(b.x, b.y, b.z), b.hidden and 'turned off' or b.createAccounts and 'opens accounts' or 'no new accounts'),
            icon = 'building-columns', arrow = true, onSelect = function() branchMenu(b) end }
    end
    lib.registerContext({ id = 'bb_creator_branches', title = ('Bank branches (%d)'):format(#branches), menu = 'bb_creator', options = brOpts })

    lib.registerContext({
        id = 'bb_creator', title = 'ATMs and branches', menu = parent,
        options = {
            { title = 'ATMs', description = ('%d placed · map ATMs work too'):format(#atms), icon = 'credit-card', menu = 'bb_creator_atms', arrow = true },
            { title = 'Bank branches', description = ('%d, move or change any of them'):format(#branches), icon = 'building-columns', menu = 'bb_creator_branches', arrow = true },
            { title = 'How placing works', description = 'Aim · Scroll rotates (Shift fine) · PgUp/PgDn height · E places · Backspace cancels', icon = 'circle-info', readOnly = true },
        },
    })
    lib.showContext(sub == 'atms' and 'bb_creator_atms' or sub == 'branches' and 'bb_creator_branches' or 'bb_creator')
end

RegisterNetEvent('blaze_banking:client:creator', function()
    if placing then return end
    parent = nil
    openCreator()
end)

--- From /bankadmin
function OpenBankCreator(back)
    if placing then return end
    parent = back
    openCreator()
end
