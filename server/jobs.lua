-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- /bankadmin > Department and business accounts > Add a job: give a job you already have everything the bank offers, or make a
-- brand new one (name, ranks, pay). New jobs are saved in our own table and handed to the framework at every start, so the
-- framework's job file is never rewritten. A job of the same name in that file always wins.
NewJobs = {} -- [name] = { label, grades }, only the ones made in the menu

local function build(r)
    local grades = {}
    for i, g in ipairs(r.grades) do grades[i - 1] = { name = g.name, payment = g.pay, isboss = i == #r.grades or nil, bankAuth = i == #r.grades or nil } end
    return { label = r.label, type = r.type, defaultDuty = true, offDutyPay = false, grades = grades }
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_bank_jobs` (
        `name` varchar(50) NOT NULL, `data` MEDIUMTEXT NOT NULL, `created_by` varchar(96) NULL, `created_at` int NOT NULL, PRIMARY KEY (`name`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    local jobs = GetFrameworkGroups()
    for _, r in ipairs(MySQL.query.await('SELECT name, data FROM blaze_bank_jobs') or {}) do
        local ok, d = pcall(json.decode, r.data)
        if ok and type(d) == 'table' and type(d.grades) == 'table' then
            NewJobs[r.name] = d
            if not jobs[r.name] and not AddFrameworkJob(r.name, build(d)) then print(('^3[blaze_banking]^7 The job "%s" could not be added.'):format(r.name)) end
        end
    end
end)

--- "Recruit = 50" per line, lowest rank first, the last one is the boss
local function readRanks(text)
    local out = {}
    for line in tostring(text or ''):gmatch('[^\r\n]+') do
        line = line:gsub('^%s+', ''):gsub('%s+$', '')
        if line ~= '' then
            local name, pay = line:match('^(.-)%s*[=:]%s*%$?(%d+)$')
            name = Bank.clean(name or line)
            pay = tonumber(pay) or 0
            if #name < 2 or #name > 40 then return nil, ('"%s": a rank name is 2 to 40 letters.'):format(line:sub(1, 30)) end
            if pay > 100000 then return nil, ('%s: at most $100,000 per paycheck.'):format(name) end
            out[#out + 1] = { name = name, pay = pay }
        end
    end
    if #out < 1 or #out > 20 then return nil, 'Write 1 to 20 ranks, one per line.' end
    return out
end

local function admin(name, fn)
    lib.callback.register('blaze_banking:server:' .. name, function(src, ...)
        if not Settings.isAdmin(src) then return false, 'Admins only.' end
        return fn(src, ...)
    end)
end

--- d: name, new = { label, ranks }, department, look, pay ('deposit' | 'collect' | nil), bills, start (dollars)
admin('adminJobAdd', function(src, d)
    if type(d) ~= 'table' or not Bank.ready then return false, 'The bank is still starting.' end
    local name = type(d.name) == 'string' and d.name:lower() or ''
    if not name:match('^[%w_%-]+$') or #name < 2 or #name > 40 then return false, 'The short name is 2 to 40 letters or numbers, no spaces.' end
    local jobs, gangs = GetFrameworkGroups()
    local start = math.floor(tonumber(d.start) or 0)
    if start < 0 or start > 100000000 then return false, 'Starting money is $0 to $100,000,000.' end
    if d.new then
        if jobs[name] or (gangs or {})[name] then return false, ('"%s" already exists. Pick it from the list instead.'):format(name) end
        if Bank.accounts[name] then return false, ('There is already an account called "%s".'):format(name) end
        local label = Bank.clean(tostring(d.new.label or '')):sub(1, 50)
        if #label < 2 then return false, 'Give the job a name people see.' end
        local ranks, err = readRanks(d.new.ranks)
        if not ranks then return false, err end
        local job = { label = label, grades = ranks }
        if not AddFrameworkJob(name, build(job)) then return false, 'Your framework didn\'t take the new job.' end
        MySQL.insert.await('INSERT INTO blaze_bank_jobs (name, data, created_by, created_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE data = VALUES(data)',
            { name, json.encode(job), GetPlayerName(src), os.time() })
        NewJobs[name] = job
        jobs = GetFrameworkGroups()
    end
    if not jobs[name] or name == 'unemployed' then return false, 'That job doesn\'t exist.' end
    local label = GetSocietyLabel(name)
    Bank.createJobAccount({ name = name, label = label })
    if d.new and Bank.accounts[name] then Bank.accounts[name].name = label end

    local list = {}
    local function change(path, fn) local v = Settings.get(path) or {} if fn(v) then list[#list + 1] = { path = path, value = v } end end
    local function has(t) for i, j in ipairs(t) do if j == name then return i end end end
    change('government.departments', function(t)
        local at = has(t)
        if d.department == true and not at then t[#t + 1] = name return true end
        if d.department == false and at then table.remove(t, at) return true end
    end)
    if d.look then change('cards.deptLooks', function(t) if t[name] ~= d.look then t[name] = d.look return true end end) end
    if d.pay then change('paychecks.jobs', function(t) if t[name] ~= d.pay then t[name] = d.pay return true end end) end
    if d.bills then change('bills.jobs', function(t) if #t > 0 and not has(t) then t[#t + 1] = name return true end end) end -- an empty list already means every job
    if #list > 0 then
        local ok, msg = Settings.save(src, list, ('Set up %s (%s) at the bank'):format(label, name))
        if not ok then return false, msg end
    end
    if start > 0 and AddAccountMoney(name, start) then
        Bank.transaction(name, 'Starting money', start, 'Set by an admin', Config.bankName, label, 'deposit', nil, 'transfer')
    end
    Settings.log(src, ('%s the job %s (%s)%s'):format(d.new and 'Made' or 'Added', label, name, start > 0 and ' with ' .. Bank.money(start) or ''))
    return true, d.new and ('%s is ready. Give it to someone with your /setjob command: job "%s", boss rank %d.'):format(label, name, #NewJobs[name].grades - 1)
        or ('%s is set up at the bank.'):format(label)
end)

--- Only jobs made here, and only when nobody works there and the account is empty
admin('adminJobRemove', function(src, name)
    if type(name) ~= 'string' or not NewJobs[name] then return false, 'Only jobs made in this menu can be removed here.' end
    if #GetAllMembers(name) > 0 then return false, 'Someone still has this job.' end
    if (GetAccountMoney(name) or 0) ~= 0 then return false, 'Take the money out of its account first.' end
    MySQL.query.await('DELETE FROM blaze_bank_jobs WHERE name = ?', { name })
    NewJobs[name] = nil
    RemoveFrameworkJob(name)
    MySQL.query.await('DELETE FROM bank_accounts_new WHERE id = ?', { name })
    Bank.accounts[name] = nil
    local t = Settings.get('government.departments') or {}
    for i, j in ipairs(t) do if j == name then table.remove(t, i) Settings.save(src, { { path = 'government.departments', value = t } }, 'Removed ' .. name .. ' from the departments') break end end
    Settings.log(src, ('Removed the job %s'):format(name))
    return true, 'Removed.'
end)
