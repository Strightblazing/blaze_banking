-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Collect paychecks at the bank. Per job, the boss picks:
--   deposit : automatic paychecks go straight into the bank (the normal way)
--   collect : they wait at any bank branch until the player collects them, as cash or into checking
-- Bosses set it in Blaze Boss Menu (Funds) or on the society screen. Payroll runs and bonuses always go to the bank.
Collect = {}
local C = Config.paychecks or {}
local money = Bank.money
local modes = {} -- [job] = 'deposit' | 'collect' (what the boss picked)

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_held_pay` (
        `id` int unsigned NOT NULL AUTO_INCREMENT, `citizenid` varchar(50) NOT NULL, `job` varchar(50) NULL, `job_label` varchar(64) NULL,
        `amount` int NOT NULL, `created_at` int NOT NULL,
        PRIMARY KEY (`id`), INDEX `cid` (`citizenid`), INDEX `job` (`job`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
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
    if Collect.mode(job) == 'collect' then
        local cid = GetIdentifier(player)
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
    if w.count > 0 then d.heldPay = w end
end)

Actions.collectPay = function(src, data)
    local s = Sessions[src]
    if not s or s.atm then return false, 'Collect paychecks at a bank branch.' end
    local cid, Player = Bank.cidOf(src)
    if not cid or not Player then return false, 'No character.' end
    local to = data.to == 'cash' and 'cash' or 'bank'
    local row = MySQL.single.await('SELECT MAX(id) AS last, COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total FROM blaze_bank_held_pay WHERE citizenid = ?', { cid }) or {}
    local last, total = tonumber(row.last), tonumber(row.total) or 0
    if not last or total <= 0 then return false, 'No paychecks are waiting for you.' end
    -- take exactly the rows we summed: a paycheck arriving now has a higher id and waits for next time
    local n = tonumber(MySQL.update.await('DELETE FROM blaze_bank_held_pay WHERE citizenid = ? AND id <= ?', { cid, last })) or 0
    if n == 0 then return false, 'No paychecks are waiting for you.' end
    AddMoney(Player, total, to, 'paycheck')
    local what = n == 1 and '1 paycheck' or ('%d paychecks'):format(n)
    if to == 'bank' then
        Bank.transaction(cid, 'Paychecks collected', total, ('%s collected at %s'):format(what, s.branchLabel or 'the bank'),
            'Paychecks', GetCharacterName(Player), 'deposit', nil, 'paycheck')
    end
    return true, to == 'cash' and ('%s in cash (%s).'):format(money(total), what) or ('%s deposited into checking (%s).'):format(money(total), what)
end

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
