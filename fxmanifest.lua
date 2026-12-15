shared_script '@esxlogs90bad830/init.lua'
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Lama224'
description 'Kompletní RP systém technických kontrol (STK) pro ESX + ox_lib + ox_target + ox_inventory'
version '1.0.0'

dependencies {
    'es_extended',
    'ox_lib',
    'ox_target',
    'ox_inventory',
    'oxmysql'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}

shared_scripts {
    '@es_extended/imports.lua',
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua',
    'client/mechanic.lua',
    'client/office.lua',
    'client/police_blackmarket.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/webhooks.lua',
    'server/main.lua'
}
