-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- A card reported lost or stolen is tried by someone who isn't its holder: a chance the police get a call.
-- Config.cards.stolenAlert. Below it: too much cash at an ATM, Config.atm.bigDeposit
Stolen = {}
local A = Config.cards.stolenAlert or { enabled = false }
local last = {} -- [card id] = os.time() of the last try that counted

local function use(name)
    return (A.provider == nil or A.provider == 'auto' or A.provider == name) and GetResourceState(name) == 'started'
end

--- Tell the police, with whatever dispatch script runs. Who gets it and what sends it are the same for every alert from the bank
function Stolen.dispatch(coords, message, title, code, codeName)
    local jobs = A.jobs or { 'police' }
    local icon = codeName == 'blaze_big_deposit' and 108 or 500 -- map icon: a dollar sign for a big deposit, bills for a stolen card
    if use('cd_dispatch') then
        TriggerClientEvent('cd_dispatch:AddNotification', -1, {
            job_table = jobs, coords = coords, title = ('%s - %s'):format(code, title), message = message,
            flash = 0, unique_id = tostring(math.random(1000000, 9999999)), sound = 1,
            blip = { sprite = icon, scale = 0.9, colour = 5, flashes = false, text = title, time = 5, radius = 0 },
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
        TriggerEvent('ps-dispatch:server:notify', { message = title, codeName = codeName, code = code, icon = 'fas fa-credit-card',
            priority = 2, coords = coords, information = message, jobs = jobs,
            alert = { radius = 0, sprite = icon, color = 5, scale = 0.9, length = 3, flash = false } })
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
    Stolen.dispatch(GetEntityCoords(ped), ('A bank card reported stolen was tried at %s. Card ending %s, belongs to %s.'):format(where, r.id:sub(-4), r.holder_name or 'unknown'), A.title or 'Stolen bank card used', A.code or '10-90', 'blaze_stolen_card')
end

---------------------------------------------------------------------------
-- Too much cash for an ATM: refused with a warning, and the police hear about someone who keeps trying. Config.atm.bigDeposit
---------------------------------------------------------------------------
local tries = {}   -- [cid] = { n, at }
local alerted = {} -- [cid] = os.time() of the last call

--- Is this too much? Returns nil when it's fine, else the message for the screen and { big = true, try, reported }
function Stolen.bigDeposit(src, amount)
    local C = Config.atm.bigDeposit or {}
    local max = tonumber(C.max) or 0
    if not C.enabled or max <= 0 or amount <= max then return end
    local cid, now = Bank.cidOf(src), os.time()
    local t = tries[cid]
    if not t or now - t.at > (tonumber(C.forget) or 10) * 60 then t = { n = 0 } end
    t.n, t.at = t.n + 1, now
    tries[cid] = t
    local limit = Bank.money(max)
    local need = math.max(1, tonumber(C.tries) or 3)
    if t.n < need then
        local last = C.alert ~= false and t.n == need - 1
        return ('This ATM takes up to %s at a time. Go to a bank for more.%s'):format(limit, last and ' Try again and it gets reported.' or ''), { big = true, try = t.n }
    end
    tries[cid] = nil
    Logs.log('security', src, 'Kept trying to deposit a lot of cash at an ATM', { { 'Amount', Bank.money(amount) }, { 'Tries', need } })
    local ped = GetPlayerPed(src)
    local quiet = alerted[cid] and now - alerted[cid] < (tonumber(C.cooldown) or 10) * 60
    if C.alert == false or A.provider == 'none' or quiet or not ped or ped == 0 then
        return ('This ATM takes up to %s at a time. Go to a bank for more.'):format(limit), { big = true, try = need }
    end
    alerted[cid] = now
    Stolen.dispatch(GetEntityCoords(ped), ('Someone keeps trying to deposit a large amount of cash at an ATM: %s.'):format(Bank.money(amount)), C.title or 'Large cash deposit at an ATM', C.code or '10-66', 'blaze_big_deposit')
    return ('This ATM takes up to %s at a time. The police were told.'):format(limit), { big = true, try = need, reported = true }
end
