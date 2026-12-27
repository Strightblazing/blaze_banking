-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Settings changed in game: saved in blaze_bank_settings, sent to every player at once. The list and its rules are in shared/settings.lua.
local A = Config.admin or {}
local COMMAND = A.command or 'bankadmin'

--- Admins: the ace this command gets for Config.admin.group. Who is an admin can only be changed in config.lua.
function Settings.isAdmin(src)
    if A.enabled == false or type(src) ~= 'number' or src <= 0 then return false end
    return IsPlayerAceAllowed(src, 'command.' .. COMMAND) and true or false -- the game answers 1, not true
end

local function who(src)
    local P = GetPlayerObject(src)
    return P and ('%s (%s)'):format(GetCharacterName(P), GetPlayerName(src)) or GetPlayerName(src) or 'Console'
end

--- One line in the admin history (and the server console)
function Settings.log(src, what)
    local name = who(src)
    MySQL.insert('INSERT INTO blaze_bank_admin_log (name, what, created_at) VALUES (?, ?, ?)', { name:sub(1, 96), what:sub(1, 255), os.time() })
    print(('^6[blaze_banking]^7 Blaze Banking: %s · %s'):format(name, what))
    Logs.log('admin', src, what)
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_settings` (
        `path` varchar(64) NOT NULL, `value` MEDIUMTEXT NOT NULL, `updated_by` varchar(96) NULL, `updated_at` int NOT NULL,
        PRIMARY KEY (`path`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_admin_log` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `name` varchar(96) NULL, `what` varchar(255) NOT NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    for _, r in ipairs(MySQL.query.await('SELECT path, value FROM blaze_bank_settings') or {}) do
        local f = Settings.field(r.path)
        local ok, box = pcall(json.decode, r.value)
        local v = f and ok and type(box) == 'table' and Settings.check(f, box.v)
        if f and v ~= nil and ok and type(box) == 'table' then Settings.apply(r.path, v)
        else print(('^3[blaze_banking]^7 A saved setting was skipped: %s'):format(r.path)) end
    end
    Settings.ready = true
end)

local function packed()
    local out = {}
    for path in pairs(Settings.changed) do out[#out + 1] = { path = path, value = Settings.get(path) } end
    return out
end

lib.callback.register('blaze_banking:server:settings', function()
    Settings.wait()
    return packed()
end)

local function show(f, v)
    if v == false and f.type ~= 'bool' then return 'empty' end
    if type(v) == 'boolean' then return v and 'on' or 'off' end
    if type(v) == 'table' then return 'changed' end
    return (f.unit == '$' and '$' or '') .. tostring(v)
end

--- changes: list of { path, value } or { path, reset = true }. All of them are checked before any is saved.
function Settings.save(src, changes, note)
    if not Settings.ready then return false, 'The bank is still starting. Try again in a moment.' end
    if type(changes) ~= 'table' or #changes < 1 or #changes > 200 then return false, 'Nothing to save.' end
    local new, order = {}, {}
    for _, c in ipairs(changes) do
        local f = type(c) == 'table' and Settings.field(c.path)
        if not f then return false, 'Unknown setting.' end
        local v, err
        if c.reset == true then v = Settings.fileValue(c.path) else v, err = Settings.check(f, c.value) end
        if v == nil then return false, ('%s: %s'):format(f.label, err or 'not right.') end
        if not new[c.path] then order[#order + 1] = c.path end
        new[c.path] = { value = v, reset = c.reset == true, f = f }
    end
    local function value(path) if new[path] then return new[path].value end return Settings.get(path) end
    for _, path in ipairs(order) do
        local f, v = new[path].f, new[path].value
        if f.atMost and v > value(f.atMost) then return false, ('%s can\'t be more than "%s" (%s).'):format(f.label, Settings.field(f.atMost).label, value(f.atMost)) end
        if f.atLeast and v < value(f.atLeast) then return false, ('%s can\'t be less than "%s" (%s).'):format(f.label, Settings.field(f.atLeast).label, value(f.atLeast)) end
    end
    local used = {}
    for _, path in ipairs({ 'bills.command', 'bills.payCommand', 'society.command', 'government.office.command', 'notify.command' }) do
        local cmd = value(path)
        if cmd and used[cmd] then return false, 'Two commands can\'t have the same name.' end
        if cmd then used[cmd] = true end
    end

    local name, now, queries = who(src):sub(1, 96), os.time(), {}
    for _, path in ipairs(order) do
        if new[path].reset then queries[#queries + 1] = { query = 'DELETE FROM blaze_bank_settings WHERE path = ?', values = { path } }
        else
            queries[#queries + 1] = { query = [[INSERT INTO blaze_bank_settings (path, value, updated_by, updated_at) VALUES (?, ?, ?, ?)
                ON DUPLICATE KEY UPDATE value = VALUES(value), updated_by = VALUES(updated_by), updated_at = VALUES(updated_at)]],
                values = { path, json.encode({ v = new[path].value }), name, now } }
        end
    end
    if not MySQL.transaction.await(queries) then return false, 'The database refused, so nothing was changed.' end
    local send, restart = {}, false
    for _, path in ipairs(order) do
        local n = new[path]
        if n.reset then Settings.apply(path, nil) else Settings.apply(path, n.value) end
        local line = { path = path, reset = n.reset }
        if not n.reset then line.value = Settings.get(path) end -- "off" is false, so no and/or here
        send[#send + 1] = line
        restart = restart or n.f.restart == true
        if not note then Settings.log(src, ('%s: %s'):format(n.f.label, n.reset and 'back to config.lua' or show(n.f, n.value))) end
    end
    if note then Settings.log(src, note) end
    TriggerClientEvent('blaze_banking:client:settings', -1, send)
    TriggerEvent('blaze_banking:server:settingsChanged', order)
    return true, restart and 'Saved. This one works after blaze_banking restarts.' or 'Saved. It works right away.'
end

lib.callback.register('blaze_banking:server:adminSave', function(src, changes)
    if not Settings.isAdmin(src) then return false, 'Admins only.' end
    return Settings.save(src, changes)
end)

--- Everything (section = nil) or one page back to config.lua
lib.callback.register('blaze_banking:server:adminReset', function(src, section)
    if not Settings.isAdmin(src) then return false, 'Admins only.' end
    local list = {}
    for path in pairs(Settings.changed) do
        local f = Settings.field(path)
        if (section and f.section == section) or (not section and f.section ~= 'hidden') then list[#list + 1] = { path = path, reset = true } end
    end
    if #list == 0 then return false, 'Nothing was changed here.' end
    return Settings.save(src, list, section and ('Put a settings page back to config.lua: %s'):format(section) or 'Put every setting back to config.lua')
end)

--- Copy the changed settings to another server
lib.callback.register('blaze_banking:server:adminExport', function(src)
    if not Settings.isAdmin(src) then return false end
    return json.encode({ blaze_banking = 1, settings = packed() })
end)

lib.callback.register('blaze_banking:server:adminImport', function(src, str)
    if not Settings.isAdmin(src) then return false, 'Admins only.' end
    if type(str) ~= 'string' or #str > 200000 then return false, 'That is not a settings copy.' end
    local ok, d = pcall(json.decode, str)
    if not ok or type(d) ~= 'table' or type(d.settings) ~= 'table' then return false, 'That is not a settings copy.' end
    local list = {}
    for _, c in ipairs(d.settings) do if type(c) == 'table' then list[#list + 1] = { path = c.path, value = c.value } end end
    return Settings.save(src, list, ('Pasted %d settings'):format(#list))
end)

if A.enabled ~= false then
    lib.addCommand(COMMAND, { help = 'Set up the bank (admins)', restricted = A.group or 'group.admin' }, function(src)
        if src == 0 then return print('[blaze_banking] Use this command in game.') end
        TriggerClientEvent('blaze_banking:client:admin', src)
    end)
end
