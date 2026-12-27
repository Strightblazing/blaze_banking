-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- ATMs and bank branches placed in game with /bankcreator (admins). Saved in blaze_bank_locations and sent to every client.
-- Branches from config.lua (Config.peds) still work; their ids are 'cfg:1', 'cfg:2', ... Placed ones are 'db:<id>'.
Locations = { atms = {}, branches = {} }
local CR = Config.creator or {}

local function row(r)
    local opts = r.opts and json.decode(r.opts) or {}
    return { id = 'db:' .. r.id, dbId = r.id, kind = r.kind, model = r.model, coords = vector4(r.x, r.y, r.z, r.h), label = r.label,
        createAccounts = opts.createAccounts == true, blip = opts.blip ~= false, by = r.created_by }
end

local function load()
    local atms, branches = {}, {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM blaze_bank_locations ORDER BY id') or {}) do
        local l = row(r)
        if l.kind == 'atm' then atms[#atms + 1] = l else branches[#branches + 1] = l end
    end
    Locations.atms, Locations.branches = atms, branches
end

--- What clients need (vector4 is sent as a table)
local function packed()
    local function pack(list)
        local out = {}
        for _, l in ipairs(list) do
            out[#out + 1] = { id = l.id, kind = l.kind, model = l.model, x = l.coords.x, y = l.coords.y, z = l.coords.z, h = l.coords.w,
                label = l.label, createAccounts = l.createAccounts, blip = l.blip }
        end
        return out
    end
    return { atms = pack(Locations.atms), branches = pack(Locations.branches), hidden = Config.hiddenBranches }
end

local function broadcast() TriggerClientEvent('blaze_banking:client:locations', -1, packed()) end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_locations` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `kind` varchar(10) NOT NULL, `model` varchar(64) NOT NULL,
        `x` double NOT NULL, `y` double NOT NULL, `z` double NOT NULL, `h` double NOT NULL DEFAULT 0,
        `label` varchar(64) NULL, `opts` longtext NULL, `created_by` varchar(64) NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    load()
    broadcast()
end)

lib.callback.register('blaze_banking:server:locations', function() return packed() end)

--- A branch by id ('cfg:3' or 'db:12'; a bare number is a config index, as Renewed-Banking used)
function Locations.branch(id)
    if type(id) == 'number' or tonumber(id) then id = 'cfg:' .. tostring(id) end
    local n = type(id) == 'string' and tonumber(id:match('^cfg:(%d+)$'))
    if n then
        local p = Config.peds[n]
        return p and not Config.hiddenBranches[Settings.branchKey(p)] and { label = p.label, coords = p.coords, createAccounts = p.createAccounts == true } or nil
    end
    for _, b in ipairs(Locations.branches) do if b.id == id then return b end end
end

---------------------------------------------------------------------------
-- Creator (admins). The command is restricted to CR.group (ace: command.<name>); every save is checked again here.
---------------------------------------------------------------------------
local function isAdmin(src)
    return Settings.isAdmin(src) or (CR.enabled ~= false and IsPlayerAceAllowed(src, 'command.' .. (CR.command or 'bankcreator')))
end

local function who(src)
    local P = GetPlayerObject(src)
    return P and ('%s (%s)'):format(GetCharacterName(P), GetPlayerName(src)) or GetPlayerName(src)
end

local function modelOk(kind, model)
    if type(model) ~= 'string' or #model > 64 or not model:match('^[%w_]+$') then return false end
    if kind ~= 'atm' then return true end
    for _, m in ipairs(Settings.atmProps()) do if m == model then return true end end
    return false
end

--- Turn a branch from config.lua off (or on again)
local function hide(src, n, off)
    local flags = Settings.get('hiddenBranches') or {}
    local key = Settings.branchKey(Config.peds[n])
    if (flags[key] == true) == off then return true end
    flags[key] = off or nil
    return Settings.save(src, { { path = 'hiddenBranches', value = flags } }, ('%s the branch %s'):format(off and 'Turned off' or 'Turned on', Config.peds[n].label or n))
end

lib.callback.register('blaze_banking:server:creatorHide', function(src, id, off)
    if not isAdmin(src) then return false, 'Admins only.' end
    local n = tonumber(tostring(id or ''):match('^cfg:(%d+)$'))
    if not n or not Config.peds[n] then return false, 'That branch is gone.' end
    local ok, msg = hide(src, n, off == true)
    broadcast()
    return ok, msg
end)

local function cleanLabel(v) return v and Bank.clean(tostring(v)):sub(1, 64) or nil end

lib.callback.register('blaze_banking:server:creatorSave', function(src, d)
    if not isAdmin(src) or type(d) ~= 'table' then return false, 'Admins only.' end
    local kind = d.kind == 'atm' and 'atm' or 'branch'
    local model = d.model or (kind == 'branch' and (CR.tellerModel or 'u_m_m_bankman'))
    if not modelOk(kind, model) then return false, 'That model is not allowed.' end
    local x, y, z, h = tonumber(d.x), tonumber(d.y), tonumber(d.z), tonumber(d.h) or 0.0
    if not (x and y and z) then return false, 'No position.' end
    if #(GetEntityCoords(GetPlayerPed(src)) - vector3(x, y, z)) > 60.0 then return false, 'Too far from you.' end
    local label = cleanLabel(d.label) or (kind == 'atm' and 'ATM' or 'Bank')
    local fileNo = d.id and tonumber(tostring(d.id):match('^cfg:(%d+)$')) -- a branch from config.lua: the changed copy takes its place
    if fileNo then
        if kind ~= 'branch' or not Config.peds[fileNo] then return false, 'That branch is gone.' end
        d.id = nil
    end
    local opts = json.encode({ createAccounts = d.createAccounts == true, blip = d.blip ~= false })
    if d.id then
        local dbId = tonumber(tostring(d.id):match('^db:(%d+)$'))
        if not dbId then return false, 'Only placed locations can be changed here.' end
        MySQL.update.await('UPDATE blaze_bank_locations SET model = ?, x = ?, y = ?, z = ?, h = ?, label = ?, opts = ? WHERE id = ?', { model, x, y, z, h, label, opts, dbId })
    else
        MySQL.insert.await('INSERT INTO blaze_bank_locations (kind, model, x, y, z, h, label, opts, created_by, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { kind, model, x, y, z, h, label, opts, who(src), os.time() })
        if fileNo then hide(src, fileNo, true) end
    end
    print(('^6[blaze_banking]^7 Blaze Banking: %s %s %s "%s" at %.1f, %.1f, %.1f'):format(who(src), d.id and 'moved/edited' or 'placed', kind, label, x, y, z))
    load()
    broadcast()
    return true
end)

lib.callback.register('blaze_banking:server:creatorDelete', function(src, id)
    if not isAdmin(src) then return false, 'Admins only.' end
    local dbId = tonumber(tostring(id or ''):match('^db:(%d+)$'))
    if not dbId then return false, 'Only placed locations can be deleted here.' end
    MySQL.query.await('DELETE FROM blaze_bank_locations WHERE id = ?', { dbId })
    print(('^6[blaze_banking]^7 Blaze Banking: %s deleted location %s'):format(who(src), id))
    load()
    broadcast()
    return true
end)

if CR.enabled ~= false then
    lib.addCommand(CR.command or 'bankcreator', { help = 'Place ATMs and bank branches', restricted = CR.group or 'group.admin' }, function(src)
        TriggerClientEvent('blaze_banking:client:creator', src)
    end)
end
