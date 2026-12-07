fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'vectora'
author 'Leonhard Gottberg'
description 'Standalone RedM map editor: native gizmo, YMAP import/export, KVP databases'
version '2.0.0'

shared_scripts {
    'shared/init.lua',
    'shared/constants.lua',
    'shared/config.lua',
}

server_scripts {
    'server/main.lua',
}

client_scripts {
    'client/lib/natives.lua',
    'client/lib/math.lua',
    'client/lib/xml.lua',
    'client/lib/async.lua',

    'client/core/permissions.lua',
    'client/core/catalog.lua',
    'client/core/i18n.lua',

    'client/entity/transform.lua',
    'client/entity/physics.lua',
    'client/entity/spawn.lua',

    'client/db/schema.lua',
    'client/db/registry.lua',
    'client/db/storage.lua',
    'client/db/migration.lua',
    'client/db/loader.lua',
    'client/db/ymaps.lua',
    'client/db/history.lua',

    'client/io/bounds.lua',
    'client/io/ymap_props.lua',
    'client/io/ymap_export.lua',
    'client/io/ymap_import.lua',
    'client/io/plants.lua',
    'client/io/formats.lua',

    'client/camera/freecam.lua',
    'client/gizmo/input.lua',
    'client/gizmo/pick.lua',
    'client/gizmo/render.lua',
    'client/gizmo/gizmo.lua',

    'client/ui/overlay.lua',
    'client/ui/handles.lua',
    'client/ui/preview.lua',
    'client/ui/select.lua',
    'client/ui/brush.lua',

    'client/nui/bridge.lua',
    'client/nui/cb_menu.lua',
    'client/nui/cb_entity.lua',
    'client/nui/cb_db.lua',
    'client/nui/cb_io.lua',

    'client/main.lua',
}

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/css/*.css',
    'ui/js/*.js',
    'ui/js/views/*.js',
    'ui/fonts/*.ttf',
    'ui/fonts/*.txt',

    'locales/*.json',

    'data/objects.json',
    'data/customObjects.json',
    'data/plantYFTs.json',
    'data/propsets.json',
}
