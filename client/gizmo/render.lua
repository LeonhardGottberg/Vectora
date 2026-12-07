local M = {}

local RING_SEGMENTS <const> = 32
local AXIS_LOCK_DOT <const> = 0.98
local PLANE_LOCK_DOT <const> = 0.10
local RING_EDGE_DOT <const> = 0.15
local LINE_WIDTH <const> = 4
local RING_WIDTH <const> = 4
local HOVER_EXTRA_WIDTH <const> = 1
local CONE_SIDES <const> = 10
local GRID_MIN_CELLS <const> = 1
local GRID_MAX_CELLS <const> = 10
local GRID_MAJOR_EVERY <const> = 5
local GRID_ALPHA <const> = 0.60
local GRID_FADE <const> = 0.45
local GRID_WIDTH <const> = 1.5
local GRID_CENTER_WIDTH <const> = 2.5
local GRID_MAX_TICKS <const> = 120

local CONE_COS, CONE_SIN = {}, {}
for i = 0, CONE_SIDES - 1 do
    local t = i / CONE_SIDES * 2 * math.pi
    CONE_COS[i], CONE_SIN[i] = math.cos(t), math.sin(t)
end

local RING_COS, RING_SIN = {}, {}
for i = 0, RING_SEGMENTS do
    local t = i / RING_SEGMENTS * 2 * math.pi
    RING_COS[i], RING_SIN[i] = math.cos(t), math.sin(t)
end

local AXES <const> = { 'x', 'y', 'z' }
local PLANES <const> = {
    { id = 'pxy', a = 'x', b = 'y', n = 'z', color = 'xy' },
    { id = 'pxz', a = 'x', b = 'z', n = 'y', color = 'xz' },
    { id = 'pyz', a = 'y', b = 'z', n = 'x', color = 'yz' },
}
local RINGS <const> = {
    { id = 'rx', axis = 'x', b = 'y', c = 'z' },
    { id = 'ry', axis = 'y', b = 'z', c = 'x' },
    { id = 'rz', axis = 'z', b = 'x', c = 'y' },
}

M.lastLineCount = 0

function M.scaleFor(origin)
    local P = VX.GizmoPick
    local depth = math.max(P.depth(origin), 0.5)
    return depth * P.camera().tanV * Config.Gizmo.ScreenSize
end

local function perpendicular(a)
    local Mth = VX.Math
    local ref = math.abs(a.z) < 0.9 and { x = 0, y = 0, z = 1 } or { x = 1, y = 0, z = 0 }
    local p1 = Mth.normalize(Mth.cross(a, ref))
    return p1, Mth.cross(a, p1)
end

function M.build(o, axes, L, mode)
    local Mth, G = VX.Math, Config.Gizmo
    local camPos = VX.GizmoPick.camera().pos
    local ox, oy, oz = o.x, o.y, o.z
    local dx, dy, dz = ox - camPos.x, oy - camPos.y, oz - camPos.z
    local dl = math.sqrt(dx * dx + dy * dy + dz * dz)
    if dl > 1e-9 then dx, dy, dz = dx / dl, dy / dl, dz / dl else dx, dy, dz = 0, 0, 0 end
    local handles = {}

    if mode == 'translate' then
        local baseLen = L * 0.78
        local r = L * 0.07
        for _, k in ipairs(AXES) do
            local a = axes[k]
            local ax, ay, az = a.x, a.y, a.z
            local tip = { x = ox + ax * L, y = oy + ay * L, z = oz + az * L }
            local bx, by, bz = ox + ax * baseLen, oy + ay * baseLen, oz + az * baseLen
            local base = { x = bx, y = by, z = bz }
            local p1, p2 = perpendicular(a)
            local p1x, p1y, p1z = p1.x, p1.y, p1.z
            local p2x, p2y, p2z = p2.x, p2.y, p2.z
            local rim = {}
            local cone = { tip }
            for i = 0, CONE_SIDES - 1 do
                local cr, sr = CONE_COS[i] * r, CONE_SIN[i] * r
                local pt = {
                    x = bx + p1x * cr + p2x * sr,
                    y = by + p1y * cr + p2y * sr,
                    z = bz + p1z * cr + p2z * sr,
                }
                rim[i] = pt
                cone[i + 2] = pt
            end
            handles[#handles + 1] = {
                id = 't' .. k, kind = 'axis', axisKey = k, axis = a, color = G.Colors[k], priority = 0,
                locked = math.abs(ax * dx + ay * dy + az * dz) > AXIS_LOCK_DOT,
                segments = { { o, base, w = LINE_WIDTH } },
                pickSegments = {
                    { o, tip },
                    { tip, rim[0] }, { tip, rim[3] }, { tip, rim[5] }, { tip, rim[8] },
                    { rim[0], rim[5] }, { rim[3], rim[8] },
                },
                fills = { cone },
            }
        end
        local s1, s2 = L * 0.25, L * 0.5
        local w = LINE_WIDTH - 1
        for _, pl in ipairs(PLANES) do
            local a, b, n = axes[pl.a], axes[pl.b], axes[pl.n]
            local q1 = { x = ox + a.x * s1 + b.x * s1, y = oy + a.y * s1 + b.y * s1, z = oz + a.z * s1 + b.z * s1 }
            local q2 = { x = ox + a.x * s2 + b.x * s1, y = oy + a.y * s2 + b.y * s1, z = oz + a.z * s2 + b.z * s1 }
            local q3 = { x = ox + a.x * s2 + b.x * s2, y = oy + a.y * s2 + b.y * s2, z = oz + a.z * s2 + b.z * s2 }
            local q4 = { x = ox + a.x * s1 + b.x * s2, y = oy + a.y * s1 + b.y * s2, z = oz + a.z * s1 + b.z * s2 }
            handles[#handles + 1] = {
                id = pl.id, kind = 'plane', axisKeys = { pl.a, pl.b }, normal = n, color = G.Colors[pl.color],
                priority = 0, locked = math.abs(n.x * dx + n.y * dy + n.z * dz) < PLANE_LOCK_DOT,
                quad = { q1, q2, q3, q4 },
                segments = { { q1, q2, w = w }, { q2, q3, w = w }, { q3, q4, w = w }, { q4, q1, w = w } },
                fills = { { q1, q2, q3, q4 } }, fillAlpha = 0.35,
            }
        end
    else
        for _, rg in ipairs(RINGS) do
            local k, b, c = axes[rg.axis], axes[rg.b], axes[rg.c]
            local bx, by, bz = b.x * L, b.y * L, b.z * L
            local cx, cy, cz = c.x * L, c.y * L, c.z * L
            local pts = {}
            for i = 0, RING_SEGMENTS do
                local cs, sn = RING_COS[i], RING_SIN[i]
                pts[i] = { x = ox + bx * cs + cx * sn, y = oy + by * cs + cy * sn, z = oz + bz * cs + cz * sn }
            end
            local segs = {}
            for i = 1, RING_SEGMENTS do
                local a1, a2 = pts[i - 1], pts[i]
                local mx = (a1.x + a2.x) * 0.5 - ox
                local my = (a1.y + a2.y) * 0.5 - oy
                local mz = (a1.z + a2.z) * 0.5 - oz
                local back = (mx * dx + my * dy + mz * dz) > 0
                segs[i] = { a1, a2, back = back, w = back and 1 or RING_WIDTH }
            end
            handles[#handles + 1] = {
                id = rg.id, kind = 'ring', axisKey = rg.axis, axis = k, color = G.Colors[rg.axis],
                priority = 1, locked = false, edgeOn = math.abs(k.x * dx + k.y * dy + k.z * dz) < RING_EDGE_DOT,
                segments = segs, ringPts = pts,
            }
        end
    end
    return handles
end

local count = 0

local function line(a, b, c, alphaScale, widthPx)
    if VX.Overlay.line(a, b, c, alphaScale, widthPx) then count = count + 1 end
end
M.line = line

local function colorFor(h, hoverId, activeId)
    local C = Config.Gizmo.Colors
    if h.locked then return C.locked end
    if h.id == activeId then return C.active end
    if h.id == hoverId then return C.hover end
    return h.color
end

function M.draw(handles, hoverId, activeId)
    count = 0
    local backAlpha = Config.Gizmo.Colors.backAlpha
    local dim = activeId and 0.25 or 1.0

    for pass = 1, 3 do
        for _, h in ipairs(handles) do
            local hot = h.id == hoverId or h.id == activeId
            if (pass == 3) == hot then
                local c = colorFor(h, hoverId, activeId)
                local a = (hot or not activeId) and 1.0 or dim
                local extra = hot and HOVER_EXTRA_WIDTH or 0
                for _, s in ipairs(h.segments) do
                    local w = (s.w or 1) + (s.back and 0 or extra)
                    if pass == 1 and s.back then
                        line(s[1], s[2], c, a * backAlpha, w)
                    elseif pass ~= 1 and not s.back then
                        line(s[1], s[2], c, a, w)
                    elseif pass == 3 and s.back then
                        line(s[1], s[2], c, backAlpha, w)
                    end
                end
                if pass ~= 1 and h.fills then
                    for _, poly in ipairs(h.fills) do
                        if VX.Overlay.fill(poly, c, a * (h.fillAlpha or 1.0)) then count = count + 1 end
                    end
                end
            end
        end
    end
    M.lastLineCount = count
    return count
end

function M.drawTranslateGuide(startPos, curPos, axes, L)
    local Mth, C = VX.Math, Config.Gizmo.Colors
    count = 0
    for _, a in ipairs(axes) do
        line(Mth.sub(startPos, Mth.scale(a, L * 25)), Mth.add(startPos, Mth.scale(a, L * 25)), C.guide)
    end
    line(startPos, curPos, C.active, 1.0, 2)
    return count
end

function M.drawRotateGuide(o, k, r0, angleRad, L)
    local Mth, C = VX.Math, Config.Gizmo.Colors
    count = 0
    local R = L * 1.12
    local function dirAt(t) return Mth.quatRotate(Mth.quatFromAxisAngle(k, t), r0) end
    line(o, Mth.add(o, Mth.scale(r0, R)), C.guide)
    line(o, Mth.add(o, Mth.scale(dirAt(angleRad), R)), C.active, 1.0, 2)
    local steps = math.max(1, math.ceil(math.abs(angleRad) / (2 * math.pi) * RING_SEGMENTS))
    local prev = Mth.add(o, Mth.scale(r0, R))
    for i = 1, steps do
        local p = Mth.add(o, Mth.scale(dirAt(angleRad * i / steps), R))
        line(prev, p, C.active, 1.0, 2)
        prev = p
    end
    return count
end

function M.drawGrid(anchor, a, b, step, extent)
    local Mth = VX.Math
    count = 0
    if not step or step <= 0 then return 0 end
    extent = math.max(extent or 1.0, 1e-3)
    local ratio = extent / step
    local mult = math.max(1, math.ceil(ratio / GRID_MAX_CELLS - 1e-9))
    local cell = step * mult
    local n = math.max(GRID_MIN_CELLS, math.floor(extent / cell + 0.5))
    local half = n * cell
    local c = Config.Gizmo.Grid.Color
    local function P(i, j) return Mth.add(anchor, Mth.add(Mth.scale(a, i), Mth.scale(b, j))) end
    for i = -n, n do
        local off = i * cell
        local fade = 1.0 - GRID_FADE * math.abs(i) / n
        local strong = (i == 0) or (i % GRID_MAJOR_EVERY == 0) or (math.abs(i) == n)
        local al = math.min(1.0, GRID_ALPHA * fade * (strong and 1.5 or 1.0))
        local w = (i == 0) and GRID_CENTER_WIDTH or GRID_WIDTH
        line(P(off, -half), P(off, half), c, al, w)
        line(P(-half, off), P(half, off), c, al, w)
    end
    return count, cell, n
end

function M.drawAngleTicks(o, k, r0, stepDeg, L)
    local Mth = VX.Math
    count = 0
    if not stepDeg or stepDeg <= 0 then return 0 end
    local total = math.floor(360 / stepDeg + 0.5)
    local every = math.max(1, math.ceil(total / GRID_MAX_TICKS))
    local c = Config.Gizmo.Grid.Color
    for i = 0, total - 1, every do
        local deg = i * stepDeg
        local d = Mth.quatRotate(Mth.quatFromAxisAngle(k, math.rad(deg)), r0)
        local long = (i == 0) or (deg % 90 == 0)
        local r1, r2 = L * 1.02, L * (long and 1.16 or 1.08)
        line(Mth.add(o, Mth.scale(d, r1)), Mth.add(o, Mth.scale(d, r2)), c, GRID_ALPHA * (long and 2.0 or 1.4), long and 2 or 1)
    end
    return count
end

VX.GizmoRender = M
