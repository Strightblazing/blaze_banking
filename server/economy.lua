-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE)
-- Taxes come from the Governor's Office (server/governor.lua). Blaze Economy is optional; when it runs, it sets them instead:
--   * transfer fee   : its 'transfer' tax rate on transfers to other people (capped), paid to the city account
--   * income tax     : on payroll runs and bonuses (automatic paychecks are taxed by Blaze Economy itself)
--   * fees           : card and ATM fees follow its anchor pay (GetPrice 'bank_card' / 'bank_atm_fee')
--   * hourly rate    : payroll uses its paycheck interval
--   * money log      : savings interest shows in its money log (player money changes it already sees)
-- Without it, prices come from config.lua.
Econ = {}
local E = Config.economy or {}

function Econ.on() return GetResourceState('blaze_economy') == 'started' and E.enabled ~= false end

local function call(fn, ...)
    if not Econ.on() then return end
    local args = { ... }
    local ok, a, b = pcall(function() return exports.blaze_economy[fn](exports.blaze_economy, table.unpack(args)) end)
    if ok then return a, b end
end

--- Tax rate in %: Blaze Economy's, else what the governor set
function Econ.rate(kind)
    if Econ.on() then return tonumber(call('GetTaxRate', kind)) or 0 end
    return Gov and Gov.rate(kind) or 0
end

--- Tax on an amount at a kind's rate
function Econ.tax(amount, kind)
    local r = Econ.rate(kind)
    if r <= 0 then return 0 end
    return math.floor(amount * r / 100 + 0.5)
end

--- Send collected tax to the state treasury
function Econ.collect(kind, base, tax, note)
    if (tax or 0) <= 0 then return end
    if not Econ.on() then return Gov and Gov.collect(kind, base, tax, note) end
    pcall(function() exports.blaze_economy:CollectTax(kind, base, tax, note) end)
end

--- Price from Blaze Economy's list, else the fallback
function Econ.price(id, fallback)
    local p = call('GetPrice', id, fallback)
    return tonumber(p) or fallback
end

--- Paycheck interval in minutes (Blaze Economy's anchor, else qbx_core's 10)
function Econ.interval()
    local a = call('GetAnchor')
    return a and tonumber(a.interval) or (60 / (Config.payroll.paychecksPerHour or 6))
end

--- Money entering / leaving player wallets from a script (Blaze Economy's money log)
function Econ.log(src, amount, dir, reason)
    if Econ.on() then pcall(function() exports.blaze_economy:LogMoney(src, amount, dir, reason) end) end
end

--- Transfer fee for sending money to another person
function Econ.transferFee(amount)
    if E.transferFee == false then return 0 end
    local fee = Econ.tax(amount, 'transfer')
    return math.min(fee, E.transferCap or 5000)
end

function Econ.cardFee() return Econ.price('bank_card', Config.cards.orderFee) end
function Econ.atmFee() return Econ.price('bank_atm_fee', Config.atm.fee) end

--- Summary for the app (shown before a transfer, on the card order button, ...)
function Econ.summary()
    return {
        on = Econ.on(), transferRate = E.transferFee ~= false and Econ.rate('transfer') or 0, transferCap = E.transferCap or 5000,
        incomeRate = Econ.rate('income'), cardFee = Econ.cardFee(), atmFee = Econ.atmFee(),
    }
end
