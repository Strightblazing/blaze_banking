-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- A card reported lost or stolen is tried by someone who isn't its holder: a chance the police get a call.
-- Config.cards.stolenAlert
Stolen = {}
local A = Config.cards.stolenAlert or { enabled = false }
local last = {} -- [card id] = os.time() of the last try that counted

local function use(name)
    return (A.provider == nil or A.provider == 'auto' or A.provider == name) and GetResourceState(name) == 'started'
end

local function send(coords, message)
    local title, code, jobs = A.title or 'Stolen bank card used', A.code or '10-90', A.jobs or { 'police' }
    if use('cd_dispatch') then
        TriggerClientEvent('cd_dispatch:AddNotification', -1, {
            job_table = jobs, coords = coords, title = ('%s - %s'):format(code, title), message = message,
            flash = 0, unique_id = tostring(math.random(1000000, 9999999)), sound = 1,
            blip = { sprite = 161, scale = 1.0, colour = 1, flashes = false, text = title, time = 5, radius = 0 },
        })
        return
    end
    if use('sd-alerts') then
        local ok, id = pcall(function()
            return exports['sd-alerts']:QueueDispatchCall({ code = code, title = title, message = message, coords = coords, jobs = jobs,
                by = Config.bankName, priority = 2, source = GetCurrentResourceName() })
        end)
        if ok and id then return end
    end
    if use('ps-dispatch') then
        TriggerEvent('ps-dispatch:server:notify', { message = title, codeName = 'blaze_stolen_card', code = code, icon = 'fas fa-credit-card',
            priority = 2, coords = coords, information = message, jobs = jobs,
            alert = { radius = 0, sprite = 161, color = 1, scale = 1.0, length = 3, flash = false } })
        return
    end
    local want = {}
    for _, j in ipairs(jobs) do want[j] = true end
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local P = GetPlayerObject(id)
        local job = P and GetJobInfo(P)
        if job and job.onduty and want[job.name] then
            Notify(id, { title = title, description = message, type = 'warning', duration = 10000 })
            TriggerClientEvent('blaze_banking:client:stolenBlip', id, coords, title)
        end
    end
end

--- src tried card row r at `where` ('an ATM', a shop name)
function Stolen.tried(src, r, where)
    if not r or r.status ~= 'lost' then return end
    if r.holder == Bank.cidOf(src) then return end -- their own card, found again
    local now = os.time()
    if last[r.id] and now - last[r.id] < (tonumber(A.cooldown) or 5) * 60 then return end
    last[r.id] = now
    Logs.log('security', src, ('Tried a card reported lost or stolen at %s'):format(where), { { 'Card', r.id }, { 'Belongs to', r.holder_name } })
    if not A.enabled or A.provider == 'none' then return end
    if math.random(1, 100) > (tonumber(A.chance) or 100) then return end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    send(GetEntityCoords(ped), ('A bank card reported stolen was tried at %s. Card ending %s, belongs to %s.'):format(where, r.id:sub(-4), r.holder_name or 'unknown'))
end
