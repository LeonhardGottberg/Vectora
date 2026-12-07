Config = {}

Config.LogLevel = 'info'

Config.Languages = { 'en', 'de', 'pl', 'fr', 'es', 'pt' }
Config.DefaultLanguage = 'en'

Config.Controls = {
    IncreaseSpeed   = { `INPUT_CREATOR_LT`, `INPUT_PREV_WEAPON` },
    DecreaseSpeed   = { `INPUT_CREATOR_RT`, `INPUT_NEXT_WEAPON` },
    Up              = `INPUT_JUMP`,
    Down            = `INPUT_SPRINT`,
    Forward         = `INPUT_MOVE_UP_ONLY`,
    Backward        = `INPUT_MOVE_DOWN_ONLY`,
    Left            = `INPUT_MOVE_LEFT_ONLY`,
    Right           = `INPUT_MOVE_RIGHT_ONLY`,
    LookLr          = `INPUT_LOOK_LR`,
    LookUd          = `INPUT_LOOK_UD`,

    Toggle          = `INPUT_FRONTEND_DELETE`,
    Spawn           = `INPUT_DYNAMIC_SCENARIO`,
    SpawnMenu       = `INPUT_CONTEXT_B`,
    DbMenu          = `INPUT_SWITCH_SHOULDER`,
    PropMenu        = `INPUT_CREATOR_MENU_TOGGLE`,
    SaveLoadDbMenu  = `INPUT_OPEN_JOURNAL`,
    HelpMenu        = { `INPUT_WHISTLE_HORSEBACK`, `INPUT_WHISTLE` },
    ToggleControls  = `INPUT_SELECT_QUICKSELECT_SIDEARMS_LEFT`,
    EntityHandles   = `INPUT_MAP`,
    CycleLanguage   = `INPUT_SELECT_QUICKSELECT_DUALWIELD`,
    Brush           = `INPUT_COVER`,
}

Config.Selection = {
    BoxColor      = { 255, 210, 40, 255 },
    SelectedColor = { 255, 210, 40, 255 },
    PreviewColor  = { 255, 255, 255, 200 },
    MaxBoxes      = 40,
}

Config.GizmoControls = {
    Grab        = { `INPUT_CURSOR_ACCEPT`, `INPUT_ATTACK` },
    Look        = { `INPUT_CONTEXT_LT`, `INPUT_AIM` },
    CursorX     = `INPUT_CURSOR_X`,
    CursorY     = `INPUT_CURSOR_Y`,
    ToggleMode  = `INPUT_RELOAD`,
    ToggleSpace = `INPUT_OPEN_SATCHEL_MENU`,
    ToggleSnap  = `INPUT_INTERACT_ANIMAL`,
    CycleSnap   = `INPUT_QUICK_USE_ITEM`,
    Ground      = `INPUT_AIM_IN_AIR`,
    Modifier    = { `INPUT_DUCK`, `INPUT_HORSE_STOP` },
    Shift       = `INPUT_SPRINT`,
    Clone       = `INPUT_CREATOR_RS`,
}

Config.Camera = {
    MaxSpeed       = 1.00,
    MinSpeed       = 0.01,
    SpeedIncrement = 0.01,
    Speed          = 0.10,
    YawSpeed       = 8.0,
    PitchSpeed     = 8.0,
    EaseTimeMs     = 500,
}

Config.Gizmo = {
    ScreenSize   = 0.25,
    DefaultSpace = 'world',

    SnapGrid     = { 0.01, 0.1, 0.5, 1.0 },
    SnapAngle    = { 1, 5, 15, 45 },
    SnapEnabled  = false,
    SnapFine     = { translate = 0.1, rotate = 5 },
    SnapCoarse   = { translate = 1.0, rotate = 15 },
    SnapCoarsest = { translate = 5.0, rotate = 45 },

    Grid = {
        Enabled = true,
        Color   = { 40, 220, 255, 255 },
    },

    Colors = {
        x         = { 230, 60, 60, 255 },
        y         = { 70, 200, 90, 255 },
        z         = { 70, 120, 240, 255 },
        xy        = { 230, 200, 60, 200 },
        xz        = { 210, 90, 220, 200 },
        yz        = { 60, 210, 220, 200 },
        hover     = { 255, 210, 40, 255 },
        active    = { 255, 255, 255, 255 },
        locked    = { 120, 120, 120, 140 },
        guide     = { 255, 255, 255, 110 },
        bbox      = { 0, 255, 194, 255 },
        backAlpha = 0.35,
    },
}

Config.Physics = {
    ControlTimeoutMs = 1000,
    DefaultObject    = 'static',
    PreventBreaking  = true,
}

Config.ModelLoadTimeoutMs = 5000

Config.Preview = {
    Enabled       = true,
    DebounceMs    = 150,
    Alpha         = 200,
    SpinDegPerSec = 30,
    LoadTimeoutMs = 3000,
}

Config.History = {
    Depth = 0,
}

Config.Brush = {
    Radius          = 3.0,
    MinRadius       = 0.5,
    MaxRadius       = 30.0,
    Density         = 0.5,
    Densities       = { 0.05, 0.1, 0.2, 0.3, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 4.0 },
    MaxPerFrame     = 6,
    MaxDistance     = 300.0,
    Color           = { 255, 210, 40, 255 },
    EraseOnlyPlants = true,
}

Config.Ymaps = {
    CheckIntervalMs = 2000,
    CopySuffix      = '_copy',
}

Config.Ymap = {
    Entity = {
        flags         = 1572865,
        lodDist       = -1,
        childLodDist  = 0,
        lodLevel      = 'LODTYPES_DEPTH_ORPHANHD',
        priorityLevel = 'PRI_REQUIRED',
        powerGridId   = 0,
        tintValue     = 0,
        blendAgeLayer = 255,
        blendAgeDirt  = 255,
    },
    Plant = {
        flags                 = 1572864,
        lodDist               = -1,
        childLodDist          = 0,
        lodLevel              = '-1',
        priorityLevel         = '-1',
        powerGridId           = 0,
        instanceLodDist       = 150,
        tint                  = 4294967295,
        enableEntityPromotion = true,
        preBakeCollision      = true,
    },
    ExtentsLodFallback = 150.0,
}

Config.MaxEntities              = 10
Config.LegacyResources          = { 'spooner' }
Config.CleanUpOnStop            = true
Config.EntityHandleDrawDistance = 20.0
Config.HudRateHz                = 10
Config.IdleTickMs               = 500
