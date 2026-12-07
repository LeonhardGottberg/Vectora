local M = {}

local DRAG_PX <const> = 6
local BOX_FILL_ALPHA <const> = 0.10
local EDGES <const> = {
    { 1, 2 }, { 2, 4 }, { 4, 3 }, { 3, 1 },
    { 1, 5 }, { 5, 6 }, { 6, 8 }, { 8, 7 }, { 7, 5 },
    { 2, 6 }, { 3, 7 }, { 4, 8 },
}

function M.box(entity, color, cachedT, cachedD)
    if not entity or (not cachedT and not DoesEntityExist(entity)) then return 0 end
    local d = cachedD or VX.Bounds.dimsOf(entity)
    local t = cachedT or VX.Transform.read(entity)
    if not d or not t then return 0 end
    color = color or Config.Gizmo.Colors.bbox
    return VX.Overlay.obb(d.min, d.max, t.pos, t.mat, EDGES, color, 1.0, 1.5)
end

function M.center(entity)
    local t = VX.Transform.read(entity)
    if not t then return nil end
    local d = VX.Bounds.dimsOf(entity)
    if not d then return t.pos end
    local Mth = VX.Math
    return Mth.add(t.pos, Mth.mat3MulVec(t.mat, Mth.scale(Mth.add(d.min, d.max), 0.5)))
end

function M.isYmapProp(entity)
    local e = entity and VX.Registry.entry(entity)
    return e ~= nil and e.ymap ~= nil and e.exists ~= false and DoesEntityExist(entity) and GetEntityType(entity) == 3
end

function M.candidates()
    local out = {}
    for _, e in ipairs(VX.Registry.entries()) do
        if e.ymap ~= nil and e.exists ~= false and DoesEntityExist(e.handle) and GetEntityType(e.handle) == 3 then
            out[#out + 1] = e.handle
        end
    end
    return out
end

function M.snapshot()
    local out = {}
    for _, handle in ipairs(M.candidates()) do
        local c = M.center(handle)
        if c then out[#out + 1] = { handle = handle, center = c } end
    end
    return out
end

function M.inRect(u1, v1, u2, v2, snap)
    local P = VX.GizmoPick
    local w, h = P.viewport()
    local x1, x2 = math.min(u1, u2) * w, math.max(u1, u2) * w
    local y1, y2 = math.min(v1, v2) * h, math.max(v1, v2) * h
    local out = {}
    for _, c in ipairs(snap or M.snapshot()) do
        local vis, px, py = P.project(c.center)
        if vis and px >= x1 and px <= x2 and py >= y1 and py <= y2 then out[#out + 1] = c.handle end
    end
    return out
end

function M.isDrag(u1, v1, u2, v2)
    local w, h = VX.GizmoPick.viewport()
    local dx, dy = (u2 - u1) * w, (v2 - v1) * h
    return math.sqrt(dx * dx + dy * dy) >= DRAG_PX * h / 1080.0
end

function M.drawRect(u1, v1, u2, v2)
    VX.Overlay.rect2d(u1, v1, u2, v2, Config.Selection.BoxColor, 1.0, 1.5, BOX_FILL_ALPHA)
end

function M.drawBoxes(list, color, cachedMap, cachedDims)
    local n = math.min(#list, Config.Selection.MaxBoxes)
    for i = 1, n do
        local e = list[i]
        M.box(e, color, cachedMap and cachedMap[e], cachedDims and cachedDims[e])
    end
    return n
end

VX.Select = M
