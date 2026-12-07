local M = {}

local GC <const> = Config.GizmoControls
local GHOST_CLICK_MS <const> = 250
local CLICK_COOLDOWN_MS <const> = 200
local TAP_MS <const> = 220
local TAP_LOOK <const> = 0.05

local cursor = { u = 0.5, v = 0.5 }
local latch = {}
local LATCHED <const> = { Grab = true, Look = true }
local look = { since = nil, u = 0.5, v = 0.5, travel = 0.0, tap = false, tapU = 0.5, tapV = 0.5 }
local ui = { rects = {}, hover = nil, down = nil, clicked = nil, swallow = false, ghost = false, blockUntil = 0 }
local grab = { wasDown = false, edge = false, ghost = false, lastSet = {}, releasedAt = nil }

local function justSet(controls)
    local out = {}
    for _, c in ipairs(type(controls) == 'table' and controls or { controls }) do
        if IsDisabledControlJustPressed(0, c) then out[c] = true end
    end
    return out
end

local ECHO <const> = { [`INPUT_CURSOR_ACCEPT`] = true }

local function echoOnly(set, last)
    for c in pairs(set) do
        if not ECHO[c] or last[c] then return false end
    end
    return true
end

local function updateGrabEdge()
    local down, now = latch.Grab.down, GetGameTimer()
    local set = justSet(GC.Grab)
    grab.edge = false
    if next(set) ~= nil then
        local echo = echoOnly(set, grab.lastSet)
        if not grab.wasDown then
            if echo and grab.releasedAt and now - grab.releasedAt <= GHOST_CLICK_MS then
                grab.ghost = true
            else
                grab.ghost, grab.edge, grab.lastSet = false, true, set
            end
        elseif not echo then
            grab.ghost, grab.edge, grab.lastSet = false, true, set
        end
    elseif not down and grab.wasDown then
        if grab.ghost then grab.ghost = false else grab.releasedAt = now end
    end
    grab.wasDown = down
end

local function uiAt(u, v)
    for _, r in ipairs(ui.rects) do
        if u >= r.x1 and u <= r.x2 and v >= r.y1 and v <= r.y2 then return r.name end
    end
    return nil
end

local function check(fn, controls)
    if type(controls) ~= 'table' then return fn(0, controls) end
    for _, c in ipairs(controls) do
        if fn(0, c) then return true end
    end
    return false
end

function M.begin(showCursor)
    DisableAllControlActions(0)
    EnableControlAction(0, `INPUT_FRONTEND_PAUSE_ALTERNATE`, true)
    EnableControlAction(0, `INPUT_MP_TEXT_CHAT_ALL`, true)
    if showCursor ~= false then VX.Natives.SetMouseCursorThisFrame() end

    cursor.u = GetDisabledControlNormal(0, GC.CursorX)
    cursor.v = GetDisabledControlNormal(0, GC.CursorY)

    local wasLook = latch.Look ~= nil and latch.Look.down
    for name in pairs(LATCHED) do
        local l = latch[name] or { down = false, sawHeld = false, missing = 0 }
        latch[name] = l
        local raw = check(IsDisabledControlPressed, GC[name])
        if check(IsDisabledControlJustPressed, GC[name]) then
            l.down, l.sawHeld, l.missing = true, raw, 0
        elseif l.down then
            if check(IsDisabledControlJustReleased, GC[name]) then
                l.down = false
            elseif raw then
                l.sawHeld, l.missing = true, 0
            elseif l.sawHeld then
                l.missing = l.missing + 1
                if l.missing >= 2 then l.down = false end
            end
        end
    end

    updateGrabEdge()

    ui.hover = (showCursor ~= false) and uiAt(cursor.u, cursor.v) or nil
    ui.swallow = false
    if ui.down then
        ui.swallow = true
        if not latch.Grab.down then
            if ui.hover == ui.down then
                ui.clicked = ui.down
                ui.blockUntil = GetGameTimer() + CLICK_COOLDOWN_MS
            end
            ui.down = nil
        end
    elseif ui.ghost then
        ui.swallow = true
        if not latch.Grab.down then ui.ghost = false end
    elseif ui.hover and check(IsDisabledControlJustPressed, GC.Grab) then
        ui.swallow = true
        if GetGameTimer() < ui.blockUntil then
            ui.ghost = latch.Grab.down
        else
            ui.down = ui.hover
        end
    end

    local nowLook = latch.Look.down
    look.tap = false
    if nowLook and not wasLook then
        look.since, look.u, look.v, look.travel = GetGameTimer(), cursor.u, cursor.v, 0.0
    elseif nowLook then
        local C = Config.Controls
        look.travel = look.travel + math.abs(GetDisabledControlNormal(0, C.LookLr)) + math.abs(GetDisabledControlNormal(0, C.LookUd))
    elseif wasLook and look.since then
        local dt = GetGameTimer() - look.since
        if dt <= TAP_MS and look.travel <= TAP_LOOK then
            look.tap, look.tapU, look.tapV = true, look.u, look.v
        end
        look.since = nil
    end
end

function M.cursor() return cursor.u, cursor.v end

function M.reset()
    latch = {}
    look.since, look.travel, look.tap = nil, 0.0, false
    grab.wasDown, grab.edge, grab.ghost, grab.lastSet = false, false, false, {}
    ui.hover, ui.down, ui.clicked, ui.swallow, ui.ghost = nil, nil, nil, false, false
end

function M.pressed(name)
    if name == 'Grab' then return grab.edge and not ui.swallow end
    return check(IsDisabledControlJustPressed, GC[name])
end

function M.held(name)
    if name == 'Grab' and (ui.swallow or grab.ghost) then return false end
    if LATCHED[name] then return latch[name] ~= nil and latch[name].down end
    return check(IsDisabledControlPressed, GC[name])
end

function M.setUiRects(list)
    local out = {}
    for _, r in ipairs(type(list) == 'table' and list or {}) do
        local x1, y1, x2, y2 = tonumber(r.x1), tonumber(r.y1), tonumber(r.x2), tonumber(r.y2)
        if type(r.name) == 'string' and x1 and y1 and x2 and y2 and x2 > x1 and y2 > y1 then
            out[#out + 1] = { name = r.name, x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
        end
    end
    ui.rects = out
    if #out == 0 then ui.hover, ui.down, ui.ghost = nil, nil, false end
end

function M.uiHover() return ui.hover end
function M.uiAt(u, v) return uiAt(u, v) end
function M.uiDown() return ui.down end

function M.uiClicked()
    local c = ui.clicked
    ui.clicked = nil
    return c
end

function M.lookTap() return look.tap, look.tapU, look.tapV end
function M.ctrl()  return M.held('Modifier') end
function M.shift() return M.held('Shift') end

function M.snapStep(kind, state)
    local G = Config.Gizmo
    local ctrl, shift = M.ctrl(), M.shift()
    if ctrl and shift then return G.SnapCoarsest[kind], 'gizmo.snap.coarsest' end
    if ctrl then return G.SnapCoarse[kind], 'gizmo.snap.coarse' end
    if shift then return G.SnapFine[kind], 'gizmo.snap.fine' end
    if state.snapEnabled then
        local list = kind == 'rotate' and G.SnapAngle or G.SnapGrid
        return list[math.min(state.snapIndex, #list)], 'gizmo.snap.grid'
    end
    return nil, 'gizmo.snap.free'
end

VX.GizmoInput = M
