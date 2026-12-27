-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Collect paychecks at the bank. Per job, the boss picks:
--   deposit : automatic paychecks go straight into the bank (the normal way)
--   collect : they wait at any bank branch until the player collects them, as cash or into checking
-- Bosses set it in Blaze Boss Menu (Funds) or on the society screen. Payroll runs and bonuses always go to the bank.
Collect = {}
local C = Config.paychecks or {}
local money = Bank.money
local modes = {} -- [job] = 'deposit' | 'collect' (what the boss picked)
local prefs = {} -- [citizenid] = { mode = 'deposit' | 'collect' | nil, signature = strokes | 'type' | nil }, read when first needed
local SHOWN = 6  -- checks shown one by one in the app

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_held_pay` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `citizenid` varchar(50) NOT NULL, `job` varchar(50) NULL, `job_label` varchar(64) NULL,
        `amount` int NOT NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`), INDEX `cid` (`citizenid`), INDEX `job` (`job`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_prefs` (
        `citizenid` varchar(50) NOT NULL, `paycheck` varchar(10) NULL, `signature` TEXT NULL,
        PRIMARY KEY (`citizenid`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    while not Bank.ready do Wait(100) end -- main.lua creates blaze_bank_society (first start on a new database)
    local has = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'blaze_bank_society' AND COLUMN_NAME = 'paycheck_mode']])
    if (tonumber(has) or 0) == 0 then MySQL.query.await('ALTER TABLE `blaze_bank_society` ADD COLUMN `paycheck_mode` varchar(10) NULL') end
    for _, r in ipairs(MySQL.query.await('SELECT job, paycheck_mode FROM blaze_bank_society WHERE paycheck_mode IS NOT NULL') or {}) do
        modes[r.job] = r.paycheck_mode
    end
end)

function Collect.enabled() return C.collect ~= false end

--- 'deposit' or 'collect' for a job
function Collect.mode(job)
    if not Collect.enabled() or not job then return 'deposit' end
    local m = modes[job] or (C.jobs or {})[job] or C.default
    return m == 'collect' and 'collect' or 'deposit'
end

local function prefOf(cid)
    if not prefs[cid] then
        local r = MySQL.single.await('SELECT paycheck, signature FROM blaze_bank_prefs WHERE citizenid = ?', { cid }) or {}
        local ok, sig = pcall(json.decode, r.signature or 'null')
        prefs[cid] = { mode = r.paycheck, signature = ok and sig or nil }
    end
    return prefs[cid]
end

--- How this player gets paid: their own pick (Config.paychecks.playerChoice), else the job's
function Collect.modeFor(cid, job)
    if not Collect.enabled() then return 'deposit' end
    local m = C.playerChoice ~= false and cid and prefOf(cid).mode
    if m == 'deposit' or m == 'collect' then return m end
    return Collect.mode(job)
end

--- What a paycheck is for ("Operational payroll")
function Collect.memo(job)
    return (C.memos or {})[job or ''] or C.memo or 'Operational payroll'
end

--- Boss picks the mode for their job. src: the boss (logged); checked by the callers.
function Collect.setMode(job, mode, src)
    if not Collect.enabled() then return false, 'Collecting paychecks at the bank is turned off on this server.' end
    if mode ~= 'deposit' and mode ~= 'collect' then return false, 'Pick direct deposit or collect at the bank.' end
    MySQL.insert.await('INSERT INTO blaze_bank_society (job, paycheck_mode) VALUES (?, ?) ON DUPLICATE KEY UPDATE paycheck_mode = VALUES(paycheck_mode)', { job, mode })
    modes[job] = mode
    local cid, P = Bank.cidOf(src)
    Bank.societyLog(job, cid, P and GetCharacterName(P), 'setting', 0, mode == 'collect' and 'Paychecks: collect at the bank' or 'Paychecks: direct deposit')
    return true, mode == 'collect' and 'Paychecks now wait at the bank until staff collect them.' or 'Paychecks now go straight into the bank.'
end

--- Pay a paycheck the job's way. Returns true when it was held at the bank (not deposited).
--- player: the framework player object; net: after tax
function Collect.pay(player, net, job, jobLabel)
    net = math.floor(tonumber(net) or 0)
    if net <= 0 or not player then return false end
    local cid = GetIdentifier(player)
    if Collect.modeFor(cid, job) == 'collect' then
        local id = MySQL.insert.await('INSERT INTO blaze_bank_held_pay (citizenid, job, job_label, amount, created_at) VALUES (?, ?, ?, ?, ?)',
            { cid, job, jobLabel, net, os.time() })
        if id then return true end
    end
    AddMoney(player, net, 'bank', 'paycheck')
    return false
end

--- Waiting paychecks for a citizen: total, count, oldest
function Collect.waiting(cid)
    local r = MySQL.single.await('SELECT COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total, MIN(created_at) AS oldest FROM blaze_bank_held_pay WHERE citizenid = ?', { cid }) or {}
    return { count = tonumber(r.n) or 0, total = tonumber(r.total) or 0, oldest = r.oldest }
end

--- The oldest waiting checks, for the envelope in the app
local function waitingList(cid)
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT id, job, job_label, amount, created_at FROM blaze_bank_held_pay WHERE citizenid = ? ORDER BY id ASC LIMIT ' .. SHOWN, { cid }) or {}) do
        out[#out + 1] = { id = r.id, no = r.id, job = r.job_label or r.job, amount = r.amount, time = r.created_at, memo = Collect.memo(r.job) }
    end
    return out
end

---------------------------------------------------------------------------
-- Exports (server)
---------------------------------------------------------------------------
--- For Blaze Economy's PayPaycheck (and any paycheck script): deposit or hold. Returns true when held.
exports('DepositPaycheck', function(player, net)
    local job = player and player.PlayerData and player.PlayerData.job or {}
    return Collect.pay(player, net, job.name, job.label)
end)
exports('GetPaycheckMode', function(job) return Collect.mode(job) end)
--- For other boss menus: checks that src is a boss of job
exports('SetPaycheckMode', function(src, job, mode)
    if type(job) ~= 'string' or not IsBoss(src, job) then return false, 'You are not a boss here.' end
    return Collect.setMode(job, mode, src)
end)
exports('GetWaitingPay', function(cid) return Collect.waiting(cid) end)

---------------------------------------------------------------------------
-- The app: show waiting paychecks, collect them at a branch
---------------------------------------------------------------------------
table.insert(DataHooks, function(_, d, ctx)
    d.features.collect = Collect.enabled()
    local w = Collect.waiting(ctx.cid)
    if ctx.session.atm then
        if w.count > 0 then d.heldPay = w end
        return
    end
    if w.count > 0 then
        w.list = waitingList(ctx.cid)
        d.heldPay = w
    end
    local job = GetJobInfo(ctx.Player)
    d.payOptions = { sign = C.sign ~= false, signature = C.sign ~= false and prefOf(ctx.cid).signature or nil,
        choice = Collect.enabled() and C.playerChoice ~= false, mode = Collect.modeFor(ctx.cid, job and job.name) }
end)

Actions.collectPay = function(src, data)
    local s = Sessions[src]
    if not s or s.atm then return false, 'Collect paychecks at a bank branch.' end
    local cid, Player = Bank.cidOf(src)
    if not cid or not Player then return false, 'No character.' end
    local to = data.to == 'cash' and 'cash' or 'bank'
    if data.id ~= nil then -- one check
        local id = math.floor(tonumber(data.id) or 0)
        local r = MySQL.single.await('SELECT job, job_label, amount FROM blaze_bank_held_pay WHERE id = ? AND citizenid = ?', { id, cid })
        if not r or (tonumber(MySQL.update.await('DELETE FROM blaze_bank_held_pay WHERE id = ? AND citizenid = ?', { id, cid })) or 0) ~= 1 then
            return false, 'That paycheck was already collected.'
        end
        AddMoney(Player, r.amount, to, 'paycheck')
        if to == 'bank' then
            Bank.transaction(cid, 'Paycheck collected', r.amount, ('%s · %s'):format(Collect.memo(r.job), r.job_label or r.job or 'Employer'),
                r.job_label or r.job or 'Employer', GetCharacterName(Player), 'deposit', nil, 'paycheck')
        end
        return true, to == 'cash' and ('%s in cash.'):format(money(r.amount)) or ('%s deposited into checking.'):format(money(r.amount))
    end
    local row = MySQL.single.await('SELECT MAX(id) AS last, COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total FROM blaze_bank_held_pay WHERE citizenid = ?', { cid }) or {}
    local last, total = tonumber(row.last), tonumber(row.total) or 0
    if not last or total <= 0 then return false, 'No paychecks are waiting for you.' end
    -- take exactly the rows we summed: a paycheck arriving now has a higher id and waits for next time
    local n = tonumber(MySQL.update.await('DELETE FROM blaze_bank_held_pay WHERE citizenid = ? AND id <= ?', { cid, last })) or 0
    if n == 0 then return false, 'No paychecks are waiting for you.' end
    AddMoney(Player, total, to, 'paycheck')
    local what = n == 1 and '1 paycheck' or ('%d paychecks'):format(n)
    if to == 'bank' then
        Bank.transaction(cid, 'Paychecks collected', total, ('%s · %s collected at %s'):format(C.memo or 'Operational payroll', what, s.branchLabel or 'the bank'),
            'Paychecks', GetCharacterName(Player), 'deposit', nil, 'paycheck')
    end
    return true, to == 'cash' and ('%s in cash (%s).'):format(money(total), what) or ('%s deposited into checking (%s).'):format(money(total), what)
end

--- A player's own pick: direct deposit or collect at the bank
Actions.payMode = function(src, data)
    if not Collect.enabled() or C.playerChoice == false then return false, 'Your job decides how you get paid.' end
    if data.mode ~= 'deposit' and data.mode ~= 'collect' then return false, 'Pick direct deposit or collect at the bank.' end
    local cid = Bank.cidOf(src)
    if not cid then return false, 'No character.' end
    local p = prefOf(cid)
    MySQL.insert.await('INSERT INTO blaze_bank_prefs (citizenid, paycheck) VALUES (?, ?) ON DUPLICATE KEY UPDATE paycheck = VALUES(paycheck)', { cid, data.mode })
    p.mode = data.mode
    return true, data.mode == 'collect' and 'Your paychecks now wait at the bank for you.' or 'Your paychecks now go straight into your account.'
end

--- A character's saved signature: strokes, 'type' (the name in handwriting) or nil
function Collect.signature(cid) return cid and prefOf(cid).signature or nil end

--- Checks a drawn signature: up to 40 lines and 1300 points on the 560 x 190 pad
function Collect.cleanSignature(v)
    if v == 'type' then return v end
    if type(v) ~= 'table' or #v < 1 or #v > 40 then return nil end
    local out, n = {}, 0
    for i = 1, #v do
        local line = v[i]
        if type(line) ~= 'table' or #line < 1 then return nil end
        out[i] = {}
        for k = 1, #line do
            local p = line[k]
            local x, y = type(p) == 'table' and tonumber(p[1]), type(p) == 'table' and tonumber(p[2])
            n = n + 1
            if not x or not y or n > 1300 or not (x >= 0 and x <= 560 and y >= 0 and y <= 190) then return nil end
            out[i][k] = { math.floor(x), math.floor(y) }
        end
    end
    return out
end

local function saveSignature(src, data)
    local cid = Bank.cidOf(src)
    local sig = type(data) == 'table' and Collect.cleanSignature(data.sig)
    if not cid or not sig then return false, 'That signature could not be saved.' end
    local p = prefOf(cid)
    MySQL.insert.await('INSERT INTO blaze_bank_prefs (citizenid, signature) VALUES (?, ?) ON DUPLICATE KEY UPDATE signature = VALUES(signature)', { cid, json.encode(sig) })
    p.signature = sig
    return true
end
Actions.saveSignature = function(src, data)
    if C.sign == false then return false, 'That signature could not be saved.' end
    return saveSignature(src, data)
end
lib.callback.register('blaze_banking:server:signature', function(src, sig) return saveSignature(src, { sig = sig }) == true end) -- the governor's office and its pad

---------------------------------------------------------------------------
-- Society screen + Blaze Boss Menu
---------------------------------------------------------------------------
function Collect.jobWaiting(job)
    local r = MySQL.single.await('SELECT COUNT(DISTINCT citizenid) AS people, COALESCE(SUM(amount), 0) AS total FROM blaze_bank_held_pay WHERE job = ?', { job }) or {}
    return { people = tonumber(r.people) or 0, total = tonumber(r.total) or 0 }
end

Society.actions.paycheckMode = function(src, job, d) return Collect.setMode(job, d.mode, src) end

--- Boss menu reads the current pick (bosses only)
lib.callback.register('blaze_banking:server:paycheckMode', function(src, job)
    if type(job) ~= 'string' or not IsBoss(src, job) then return nil end
    return { on = Collect.enabled(), mode = Collect.mode(job), waiting = Collect.jobWaiting(job) }
end)
