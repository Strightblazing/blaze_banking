-- blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | fork of Renewed-Banking by uShifty / Renewed Scripts (see NOTICE.md)
fx_version 'cerulean'
game 'gta5'
lua54 'yes'
ox_lib 'locale'

name 'blaze_banking'
author 'Blaze Scriptworks (fork of Renewed-Banking by uShifty)'
description 'Blaze Banking: Renewed-Banking with a new app, cards and department cards, pay stubs, payroll, savings, bills and a city view'
version '1.5.1'
license 'CC-BY-NC-SA-4.0'
repository 'Strightblazing/blaze_banking'

-- Drop-in replacement: other scripts that look for Renewed-Banking (or qb-management / esx_society) find this one.
provide 'Renewed-Banking'
provide 'qb-management'
provide 'esx_society'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/settings.lua', -- every setting /bankadmin can change
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/framework.lua',
    'server/notify.lua',   -- tells players when their money moves
    'server/logs.lua',     -- ox_lib logger, Discord and console
    'server/settings.lua', -- settings changed in game (/bankadmin)
    'server/main.lua',     -- accounts, transactions, Renewed-Banking exports
    'server/economy.lua',  -- Blaze Economy (optional)
    'server/app.lua',      -- app data + deposit / withdraw / transfer / shared accounts
    'server/stolen.lua',   -- police alert when a stolen card is tried
    'server/cards.lua',    -- cards, ATM, department cards
    'server/paystubs.lua',
    'server/society.lua',  -- boss screen, payroll, bonuses, city view
    'server/governor.lua', -- Governor's Office: taxes, budgets, fund requests
    'server/extras.lua',   -- savings, repeating transfers
    'server/collect.lua',  -- collect paychecks at the bank (per job)
    'server/prices.lua',   -- price lists for /bill (bosses change theirs in game)
    'server/bills.lua',    -- our own bills (/bill, /bills) + bs_billing
    'server/locations.lua', -- ATMs, branches and request pads placed with /bankadmin
    'server/wallet.lua',   -- wallet item (Config.wallet)
    'server/jobs.lua',     -- jobs added with /bankadmin
    'server/reset.lua',    -- /bankreset (admins)
    'server/admin.lua',    -- /bankadmin: players, department accounts, checks
    'server/version.lua',  -- startup banner + version check
}

client_scripts {
    'client/framework.lua',
    'client/notify.lua',   -- the bank's own notifications, or ox_lib when it's closed
    'client/portraits.lua', -- faces on the banknotes
    'client/main.lua',
    'client/governor.lua', -- Governor's Office and its request pad
    'client/bills.lua',
    'client/creator.lua',
    'client/admin.lua',    -- /bankadmin menus
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/brand.js',
    'web/mark.png',
    'web/app.js',
    'web/cards.js',
    'web/paychecks.js',
    'web/faces.js',
    'web/atm.js',
    'web/governor.js',
    'web/notes.js',
    'locales/*.json',
}

dependencies {
    'ox_lib',
    'oxmysql',
    'ox_target',
}
