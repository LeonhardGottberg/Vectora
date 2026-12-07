VX.Const = {}

VX.Const.Kind = {
    OBJECT  = 'object',
    PROPSET = 'propset',
}

VX.Const.LegacyTypeToKind = {
    [3] = 'object', [4] = 'propset',
}

VX.Const.Physics = {
    STATIC   = 'static',
    FLOATING = 'floating',
    DYNAMIC  = 'dynamic',
}

VX.Const.ROT_ORDER = 2

VX.Const.SCHEMA_VERSION = 2

VX.Const.Kvp = {
    DB_PREFIX       = 'DB_',
    BACKUP_PREFIX   = 'VXBAK_',
    LEGACY_IMPORTED = 'VX_LEGACY_IMPORTED',
    SETTINGS        = 'VX_SETTINGS',
    FAVOURITES      = 'favourites',
}

VX.Const.PermissionNodes = {
    'spawn.object', 'spawn.propset',
    'spawn.byName', 'spawn.plantYFT',

    'delete.own.networked', 'delete.own.nonNetworked',
    'delete.other.networked', 'delete.other.nonNetworked',

    'modify.own.networked', 'modify.own.nonNetworked',
    'modify.other.networked', 'modify.other.nonNetworked',

    'properties.freeze', 'properties.position', 'properties.rotation', 'properties.goTo',
    'properties.health', 'properties.invincible', 'properties.visible', 'properties.gravity',
    'properties.collision', 'properties.clone',
    'properties.registerAsNetworked',
}

VX.Const.ACE_ROOT    = 'vectora'
VX.Const.ACE_VIEW    = 'vectora.view'
VX.Const.ACE_NOLIMIT = 'vectora.noEntityLimit'

VX.Const.Events = {
    SV_REQUEST_PERMISSIONS = 'vectora:sv:requestPermissions',
    SV_REQUEST_TOGGLE      = 'vectora:sv:requestToggle',
    SV_REQUEST_MENU        = 'vectora:sv:requestMenu',

    CL_PERMISSIONS         = 'vectora:cl:permissions',
    CL_TOGGLE              = 'vectora:cl:toggle',
    CL_OPEN_MENU           = 'vectora:cl:openMenu',
    CL_REFRESH_PERMISSIONS = 'vectora:cl:refreshPermissions',
}

VX.Const.Ymap = {
    FLAG_FULL_ROTATION = 1,
    FLAG_STATIC        = 32,
    CONTENT_ENTITIES   = 65,
    CONTENT_INSTANCES  = 1088,
}
