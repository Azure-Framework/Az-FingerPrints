fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'az_fingerprint_evidence'
author 'Azure'
description 'Taillight fingerprint marking and dusting with ox_target, KVP persistence, and NUI dusting minigame.'
version '1.0.1'

ui_page 'html/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client.lua'
}

server_scripts {
    'server.lua'
}

files {
    'html/index.html',
    'html/style.css',
    'html/config.js',
    'html/app.js',
    'html/fingerprint_realistic.png'
}

dependencies {
    'ox_target',
    'ox_lib'
}
