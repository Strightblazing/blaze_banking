-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking by uShifty / Renewed Scripts (see NOTICE.md)
-- Framework layer (Qbox, QBCore, ESX). Mostly Renewed-Banking's, plus helpers for offline players, grades and bosses.
local Framework = GetResourceState('es_extended') == 'started' and 'esx' or GetResourceState('qbx_core') == 'started' and 'qbx' or GetResourceState('qb-core') == 'started' and 'qb' or 'Unknown'
local QBCore, ESX, Jobs, Gangs = nil, nil, nil, nil
local deadPlayers = {}
FrameworkName = Framework

CreateThread(function()
    if Framework == 'Unknown' then
        StopResource(GetCurrentResourceName())
    end
    if Framework == 'qb' then
        QBCore = exports['qb-core']:GetCoreObject()
        Jobs = QBCore.Shared.Jobs
        Gangs = QBCore.Shared.Gangs
    elseif Framework == 'qbx' then
        Jobs = exports.qbx_core:GetJobs()
        Gangs = exports.qbx_core:GetGangs()
    elseif Framework == 'esx' then
        ESX = exports['es_extended']:getSharedObject()
        ESX.RefreshJobs()
        Jobs = ESX.GetJobs()
        Gangs = {}
    end
    if Framework == 'qb' or Framework == 'qbx' then
        -- Backwards compatibility (qb-management)
        ExportHandler('qb-management', 'GetAccount', GetAccountMoney)
        ExportHandler('qb-management', 'GetGangAccount', GetAccountMoney)
        ExportHandler('qb-management', 'AddMoney', AddAccountMoney)
        ExportHandler('qb-management', 'AddGangMoney', AddAccountMoney)
        ExportHandler('qb-management', 'RemoveMoney', RemoveAccountMoney)
        ExportHandler('qb-management', 'RemoveGangMoney', RemoveAccountMoney)
    elseif Framework == 'esx' then
        ExportHandler('esx_society', 'GetSociety', GetAccountMoney)
        RegisterServerEvent('esx_society:getSociety', GetAccountMoney)
        RegisterServerEvent('esx_society:depositMoney', AddAccountMoney)
        RegisterServerEvent('esx_society:withdrawMoney', RemoveAccountMoney)
    end
end)

-- Personal bank money moved by any script (shops, fines, paychecks, ...) goes into the history too. Changes our own code
-- makes are explained by the transaction it writes, so they don't show twice (see Bank.autoLog in main.lua).
if Framework == 'qb' or Framework == 'qbx' then
    AddEventHandler('QBCore:Server:OnMoneyChange', function(src, moneyType, amount, actionType, reason)
        if moneyType ~= 'bank' or (actionType ~= 'add' and actionType ~= 'remove') then return end
        local P = GetPlayerObject(src)
        local cid = P and GetIdentifier(P)
        amount = math.floor(tonumber(amount) or 0)
        if not cid or amount <= 0 then return end
        Bank.autoLog(cid, actionType == 'add' and amount or -amount, type(reason) == 'string' and reason or nil, actionType == 'add' and 'Incoming' or 'Payment')
    end)
end

if Framework == 'qbx' then
    -- job/gang edits at runtime (blaze_bossmenu rank editor)
    AddEventHandler('qbx_core:server:onJobUpdate', function() Jobs = exports.qbx_core:GetJobs() end)
    AddEventHandler('qbx_core:server:onGangUpdate', function() Gangs = exports.qbx_core:GetGangs() end)
end

--- Is this item registered in ox_inventory? (false when ox_inventory isn't running or the item was never added)
--- Cards, the wallet and printed stubs are optional: each turns itself off when its item is missing.
function ItemExists(name)
    if not name or GetResourceState('ox_inventory') ~= 'started' then return false end
    local ok, item = pcall(function() return exports.ox_inventory:Items(name) end)
    return ok and item ~= nil and item ~= false
end

--- A job made in /bankadmin (server/jobs.lua). Lives in the framework's memory; its job file isn't touched
function AddFrameworkJob(name, job)
    local ok, res
    if Framework == 'qbx' then
        ok, res = pcall(function() return exports.qbx_core:CreateJob(name, job, false) end)
        if ok and res then Jobs = exports.qbx_core:GetJobs() end
    elseif Framework == 'qb' then
        local grades = {}
        for k, g in pairs(job.grades) do grades[tostring(k)] = g end
        job.grades = grades
        ok, res = pcall(function() return exports['qb-core']:AddJob(name, job) end)
        if ok and res then Jobs[name] = job end
    elseif Framework == 'esx' then
        local grades = {}
        for k, g in pairs(job.grades) do grades[#grades + 1] = { grade = k, name = g.isboss and 'boss' or 'rank' .. k, label = g.name, salary = g.payment, skin_male = {}, skin_female = {} } end
        ok = pcall(function() ESX.CreateJob(name, job.label, grades) end)
        if ok then ESX.RefreshJobs() Jobs = ESX.GetJobs() res = Jobs[name] ~= nil end
    end
    return ok and res and Jobs[name] ~= nil or false
end

function RemoveFrameworkJob(name)
    if Framework == 'qbx' then pcall(function() exports.qbx_core:RemoveJob(name, false) end) Jobs = exports.qbx_core:GetJobs()
    elseif Framework == 'qb' then pcall(function() exports['qb-core']:RemoveJob(name) end) Jobs[name] = nil end
end

--- 'leo', 'ems', 'mechanic', ... (Qbox / QBCore)
function GetJobType(job)
    local j = Jobs and Jobs[job]
    return type(j) == 'table' and j.type or nil
end

function GetSocietyLabel(society)
    if Framework == 'qb' then
        return Jobs[society] and Jobs[society].label or QBCore.Shared.Gangs[society] and QBCore.Shared.Gangs[society].label or society
    elseif Framework == 'qbx' then
        return Jobs[society] and Jobs[society].label or Gangs[society] and Gangs[society].label or society
    elseif Framework == 'esx' then
        return Jobs[society] and Jobs[society].label or society
    end
end

function GetPlayerObject(source)
    if Framework == 'qb' then
        return QBCore.Functions.GetPlayer(source)
    elseif Framework == 'qbx' then
        return exports.qbx_core:GetPlayer(source)
    elseif Framework == 'esx' then
        return ESX.GetPlayerFromId(source)
    end
end

function GetPlayerObjectFromID(identifier)
    if not identifier then return end
    if Framework == 'qb' then
        return QBCore.Functions.GetPlayerByCitizenId(identifier:upper())
    elseif Framework == 'qbx' then
        return exports.qbx_core:GetPlayerByCitizenId(identifier:upper())
    elseif Framework == 'esx' then
        return ESX.GetPlayerFromIdentifier(identifier)
    end
end

function GetCharacterName(Player)
    if Framework == 'qb' or Framework == 'qbx' then
        return ('%s %s'):format(Player.PlayerData.charinfo.firstname, Player.PlayerData.charinfo.lastname)
    elseif Framework == 'esx' then
        return Player.name
    end
end

function GetIdentifier(Player)
    if Framework == 'qb' or Framework == 'qbx' then
        return Player.PlayerData.citizenid
    elseif Framework == 'esx' then
        return Player.identifier
    end
end

function GetSource(Player)
    if Framework == 'qb' or Framework == 'qbx' then return Player.PlayerData.source end
    return Player.source
end

function GetFunds(Player)
    if Framework == 'qb' or Framework == 'qbx' then
        return { cash = Player.PlayerData.money.cash, bank = Player.PlayerData.money.bank }
    elseif Framework == 'esx' then
        return { cash = Player.getAccount('money').money, bank = Player.getAccount('bank').money }
    end
end

function AddMoney(Player, Amount, Type, comment)
    if Framework == 'qb' or Framework == 'qbx' then
        Player.Functions.AddMoney(Type, Amount, comment)
    elseif Framework == 'esx' then
        Player.addAccountMoney(Type == 'cash' and 'money' or 'bank', Amount, comment)
    end
end

function RemoveMoney(Player, Amount, Type, comment)
    if Framework == 'qb' or Framework == 'qbx' then
        if Player.Functions.GetMoney(Type) >= Amount then
            Player.Functions.RemoveMoney(Type, Amount, comment)
            return true
        end
    elseif Framework == 'esx' then
        local acc = Type == 'cash' and 'money' or 'bank'
        if Player.getAccount(acc).money >= Amount then
            Player.removeAccountMoney(acc, Amount, comment)
            return true
        end
    end
    return false
end

--- Bank money for a citizen ID, online or offline (Qbox only for offline). Returns true when paid.
function AddBankByCid(cid, amount, reason)
    local Player = GetPlayerObjectFromID(cid)
    if Player then AddMoney(Player, amount, 'bank', reason) return true end
    if Framework == 'qbx' then
        local ok, res = pcall(function() return exports.qbx_core:AddMoney(cid, 'bank', amount, reason) end)
        return ok and res ~= false
    end
    return false
end

function RemoveBankByCid(cid, amount, reason)
    local Player = GetPlayerObjectFromID(cid)
    if Player then return RemoveMoney(Player, amount, 'bank', reason) end
    if Framework == 'qbx' then
        local ok, have = pcall(function() return exports.qbx_core:GetMoney(cid, 'bank') end)
        if not ok or not have or have < amount then return false end
        local ok2, res = pcall(function() return exports.qbx_core:RemoveMoney(cid, 'bank', amount, reason) end)
        return ok2 and res ~= false
    end
    return false
end

--- Bank balance for a citizen ID, online or offline (nil if unknown)
function GetBankByCid(cid)
    local Player = GetPlayerObjectFromID(cid)
    if Player then return GetFunds(Player).bank end
    if Framework == 'qbx' then
        local ok, v = pcall(function() return exports.qbx_core:GetMoney(cid, 'bank') end)
        if ok then return tonumber(v) end
    elseif Framework == 'qb' then
        local row = MySQL.scalar.await('SELECT money FROM players WHERE citizenid = ?', { cid })
        local m = row and json.decode(row)
        return m and tonumber(m.bank)
    end
end

--- Name for a citizen ID, online or offline
function GetNameByCid(cid)
    local Player = GetPlayerObjectFromID(cid)
    if Player then return GetCharacterName(Player) end
    if Framework == 'qb' or Framework == 'qbx' then
        local row = MySQL.scalar.await('SELECT charinfo FROM players WHERE citizenid = ?', { cid })
        local ci = row and json.decode(row)
        if ci and ci.firstname then return ('%s %s'):format(ci.firstname, ci.lastname) end
    elseif Framework == 'esx' then
        local r = MySQL.single.await('SELECT firstname, lastname FROM users WHERE identifier = ?', { cid })
        if r then return ('%s %s'):format(r.firstname, r.lastname) end
    end
    return cid
end

function GetJobs(Player)
    if Framework == 'qb' or Framework == 'qbx' then
        if Config.renewedMultiJob then
            local jobs = exports['qb-phone']:getJobs(Player.PlayerData.citizenid)
            local temp = {}
            for k, v in pairs(jobs) do
                temp[#temp + 1] = { name = k, grade = tostring(v.grade) }
            end
            return temp
        end
        return { { name = Player.PlayerData.job.name, grade = tostring(Player.PlayerData.job.grade.level) } }
    elseif Framework == 'esx' then
        return { { name = Player.job.name, grade = tostring(Player.job.grade) } }
    end
    return {}
end

--- Current job: name, grade level, grade label, on duty
function GetJobInfo(Player)
    if Framework == 'qb' or Framework == 'qbx' then
        local j = Player.PlayerData.job
        return { name = j.name, label = j.label, grade = j.grade.level, gradeLabel = j.grade.name, onduty = j.onduty, payment = j.payment }
    elseif Framework == 'esx' then
        local j = Player.job
        return { name = j.name, label = j.label, grade = j.grade, gradeLabel = j.grade_label, onduty = true, payment = j.grade_salary }
    end
end

function GetGang(Player)
    if Framework == 'qb' or Framework == 'qbx' then
        return Player.PlayerData.gang.name
    end
    return false
end

local function gradeRow(group, grade)
    if not group or not group.grades then return end
    return group.grades[tostring(grade)] or group.grades[tonumber(grade)]
end

--- Grades of a job: { level, name, payment, isboss }
function GetGrades(job)
    local j = Jobs and Jobs[job]
    local out = {}
    if not j or not j.grades then return out end
    for k, g in pairs(j.grades) do
        out[#out + 1] = { level = tonumber(k), name = g.name or g.label or tostring(k), payment = tonumber(g.payment or g.salary) or 0, isboss = g.isboss or g.bankAuth or g.name == 'boss' }
    end
    table.sort(out, function(a, b) return a.level < b.level end)
    return out
end

function IsJobAuth(job, grade)
    if not Jobs or not Jobs[job] then return false end
    local g = gradeRow(Jobs[job], grade)
    if Framework == 'esx' then return g and g.name == 'boss' end
    return g and (g.bankAuth or g.isboss) or false
end

function IsGangAuth(Player, gang)
    if Framework == 'qb' or Framework == 'qbx' then
        local g = gradeRow(Gangs[gang], Player.PlayerData.gang.grade.level)
        return g and (g.bankAuth or g.isboss) or false
    end
    return false
end

--- Boss of a job: blaze_bossmenu's manager check when it runs, else isboss / bankAuth on the grade
function IsBoss(src, job)
    if GetResourceState('blaze_bossmenu') == 'started' then
        local ok, res = pcall(function() return exports.blaze_bossmenu:isManager(src, job, 'job') end)
        if ok then return res == true end
    end
    local Player = GetPlayerObject(src)
    if not Player then return false end
    for _, j in ipairs(GetJobs(Player)) do
        if j.name == job and IsJobAuth(j.name, j.grade) then return true end
    end
    return false
end

--- Online members of a job: { src, cid, name, grade, gradeLabel, onduty }
function GetOnlineMembers(job)
    local out = {}
    for _, id in ipairs(GetPlayers()) do
        local P = GetPlayerObject(tonumber(id))
        if P then
            local info = GetJobInfo(P)
            if info and info.name == job then
                out[#out + 1] = { src = tonumber(id), cid = GetIdentifier(P), name = GetCharacterName(P), grade = info.grade, gradeLabel = info.gradeLabel, onduty = info.onduty }
            end
        end
    end
    return out
end

--- Everyone in a job, online and offline (Qbox / QBCore): { cid, name, grade }
function GetAllMembers(job)
    local out, seen = {}, {}
    for _, m in ipairs(GetOnlineMembers(job)) do out[#out + 1] = m seen[m.cid] = true end
    if Framework == 'qbx' then
        local ok, rows = pcall(function() return exports.qbx_core:GetGroupMembers(job, 'job') end)
        if ok and rows then
            for _, r in ipairs(rows) do
                if not seen[r.citizenid] then
                    seen[r.citizenid] = true
                    out[#out + 1] = { cid = r.citizenid, name = GetNameByCid(r.citizenid), grade = r.grade }
                end
            end
        end
    elseif Framework == 'qb' then
        local rows = MySQL.query.await("SELECT citizenid, charinfo, job FROM players WHERE JSON_EXTRACT(job, '$.name') = ?", { job }) or {}
        for _, r in ipairs(rows) do
            if not seen[r.citizenid] then
                local ci, jb = json.decode(r.charinfo or '{}') or {}, json.decode(r.job or '{}') or {}
                out[#out + 1] = { cid = r.citizenid, name = ('%s %s'):format(ci.firstname or '?', ci.lastname or ''), grade = jb.grade and jb.grade.level or 0 }
            end
        end
    end
    local grades = {}
    for _, g in ipairs(GetGrades(job)) do grades[g.level] = g end
    for _, m in ipairs(out) do
        local g = grades[tonumber(m.grade)]
        m.gradeLabel = m.gradeLabel or (g and g.name) or tostring(m.grade)
        m.payment = g and g.payment or 0
    end
    return out
end

function Notify(src, settings)
    settings.title = settings.title or Config.bankName
    TriggerClientEvent('ox_lib:notify', src, settings)
end

function IsDead(Player)
    if Framework == 'qb' or Framework == 'qbx' then
        return Player.PlayerData.metadata.isdead
    elseif Framework == 'esx' then
        return deadPlayers[Player.source]
    end
end

function GetFrameworkGroups()
    while not Jobs do Wait(50) end
    return Jobs, Gangs
end

-- Misc framework events
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    UpdatePlayerAccount(Player.PlayerData.citizenid)
end)

RegisterNetEvent('esx:onPlayerDeath', function()
    deadPlayers[source] = true
end)

RegisterNetEvent('esx:onPlayerSpawn', function()
    local Player = GetPlayerObject(source)
    deadPlayers[source] = nil
    UpdatePlayerAccount(GetIdentifier(Player))
end)

AddEventHandler('esx:playerDropped', function(playerId)
    deadPlayers[playerId] = nil
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Wait(250)
    for _, v in ipairs(GetPlayers()) do
        local Player = GetPlayerObject(tonumber(v))
        if Player then UpdatePlayerAccount(GetIdentifier(Player)) end
    end
end)
