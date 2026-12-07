local M = {}

local RADIUS_FACTOR <const> = 1.15
local MAX_ATTEMPTS <const> = 24
local ATTEMPT_FACTOR <const> = 0.2
local SEGMENTS <const> = 32
local RING_REFRESH_MS <const> = 50

local B = {
    active = false,
    radius = nil, densityIndex = nil,
    stroke = nil,
    lastPlaced = 0,
    center = nil,
    ring = nil,
    erasing = false,
}

local function init()
    if not B.radius then B.radius = Config.Brush.Radius end
    if not B.densityIndex then
        local list, want = Config.Brush.Densities, Config.Brush.Density
        local best, bestD = 1, math.huge
        for i, d in ipairs(list) do
            if math.abs(d - want) < bestD then best, bestD = i, math.abs(d - want) end
        end
        B.densityIndex = best
    end
end

function M.radius() init() return B.radius end
function M.density() init() return Config.Brush.Densities[B.densityIndex] end
function M.spacing() return 1.0 / math.sqrt(M.density()) end

function M.plantModel()
    local cur = VX.State.currentSpawn
    if cur and cur.kind == 'object' and type(cur.model) == 'string' and VX.Catalog.isPlant(cur.model) then return cur.model end
    return nil
end

function M.available() return M.plantModel() ~= nil end
function M.isActive() return B.active end
function M.isPainting() return B.stroke ~= nil end
function M.endStroke() if B.stroke then B.stroke.ending = true end end

function M.setActive(on)
    on = on == true
    if on and not M.available() then return false, VX.L('brush.err.noPlant') end
    if not on and B.stroke then B.stroke.ending = true end
    B.active = on
    B.ring = nil
    if on and VX.Gizmo and VX.Gizmo.isOpen() then VX.Gizmo.close() end
    return true
end

function M.toggle() return M.setActive(not B.active) end

function M.adjust(dir, density)
    init()
    if density then
        B.densityIndex = math.max(1, math.min(#Config.Brush.Densities, B.densityIndex + (dir > 0 and 1 or -1)))
    else
        local r = dir > 0 and B.radius * RADIUS_FACTOR or B.radius / RADIUS_FACTOR
        B.radius = math.max(Config.Brush.MinRadius, math.min(Config.Brush.MaxRadius, r))
        B.ring = nil
    end
end

local function groundZ(x, y, zRef)
    local N = VX.Natives
    local ok, z = N.GetGroundZFor3dCoord(x, y, zRef + 5.0, false)
    if ok and z then return z end
    ok, z = N.GetGroundZFor3dCoord(x, y, zRef + 100.0, false)
    if ok and z then return z end
    return nil
end

local function groundAt(u, v)
    local origin, dir = VX.GizmoPick.ray(u, v)
    return VX.Transform.raycast(origin, dir, Config.Brush.MaxDistance, PlayerPedId())
end

local function newGrid(cell) return { cell = math.max(0.25, cell), cells = {} } end

local function gridAdd(g, x, y)
    local k = math.floor(x / g.cell) .. ':' .. math.floor(y / g.cell)
    local c = g.cells[k]
    if not c then c = {}; g.cells[k] = c end
    c[#c + 1] = x
    c[#c + 1] = y
end

local function gridFree(g, x, y, minD)
    local r = math.ceil(minD / g.cell)
    local cx, cy = math.floor(x / g.cell), math.floor(y / g.cell)
    local d2 = minD * minD
    for i = cx - r, cx + r do
        for j = cy - r, cy + r do
            local c = g.cells[i .. ':' .. j]
            if c then
                for n = 1, #c, 2 do
                    local dx, dy = c[n] - x, c[n + 1] - y
                    if dx * dx + dy * dy < d2 then return false end
                end
            end
        end
    end
    return true
end

local function spawnPlant(model, hash, x, y, z)
    local yaw = math.random() * 360.0
    local q = VX.Math.eulerToQuat(0.0, 0.0, yaw)
    return VX.Spawn.fromDef({
        kind = 'object', model = model, hash = hash,
        pos = { x, y, z }, rot = { 0.0, 0.0, yaw }, quat = { q.x, q.y, q.z, q.w },
        state = { physics = VX.Const.Physics.STATIC, collision = true, visible = true, network = false },
    }, { keepModel = true })
end

local function runStroke(stroke)
    local token = VX.History.begin('hist.brush', {})
    local hash = GetHashKey(stroke.model)
    if not VX.Async.loadModel(hash) then
        VX.History.abort(token)
        VX.Nui.send('notify', { level = 'error', text = VX.L('err.modelNotLoadableNamed', { model = stroke.model }) })
        return
    end
    local ok, err = pcall(function()
        local grid = newGrid(M.spacing())
        local want = stroke.model:lower()
        for _, e in ipairs(VX.Registry.entries()) do
            local d = e.def
            if d.pos and type(d.model) == 'string' and d.model:lower() == want then gridAdd(grid, d.pos[1], d.pos[2]) end
        end
        local maxPer = Config.Brush.MaxPerFrame
        local stop = false
        while not stop do
            local list = stroke.centers
            stroke.centers = {}
            local placedNow = 0
            for _, c in ipairs(list) do
                VX.Natives.RequestCollisionAtCoord(c.x, c.y, c.z)
                local r, dens = M.radius(), M.density()
                local minD = 1.0 / math.sqrt(dens)
                local attempts = math.min(MAX_ATTEMPTS,
                    math.max(2, math.ceil(math.pi * r * r * dens * ATTEMPT_FACTOR)))
                for _ = 1, attempts do
                    if placedNow >= maxPer then break end
                    local a = math.random() * 2.0 * math.pi
                    local d = r * math.sqrt(math.random())
                    local x, y = c.x + math.cos(a) * d, c.y + math.sin(a) * d
                    if gridFree(grid, x, y, minD) then
                        local z = groundZ(x, y, c.z)
                        if z then
                            local h, serr = spawnPlant(stroke.model, hash, x, y, z)
                            if not h then stroke.error = serr; stop = true; break end
                            gridAdd(grid, x, y)
                            stroke.placed = stroke.placed + 1
                            placedNow = placedNow + 1
                        end
                    end
                end
                if stop then break end
            end
            if stroke.ending and #stroke.centers == 0 then stop = true end
            if not stop then Wait(0) end
        end
    end)
    VX.Async.releaseModel(hash)
    if not ok then
        VX.History.abort(token)
        error(err, 0)
    end
    if stroke.error then VX.Nui.send('notify', { level = 'warn', text = stroke.error }) end
    if stroke.placed > 0 then VX.History.commit(token) else VX.History.abort(token) end
    B.lastPlaced = stroke.placed
end

local function startStroke(model)
    local stroke = { model = model, centers = {}, last = nil, ending = false, placed = 0 }
    B.stroke = stroke
    CreateThread(function()
        local ok, err = pcall(runStroke, stroke)
        if not ok then VX.Log.error('Pinsel: %s', tostring(err)) end
        if B.stroke == stroke then B.stroke = nil end
    end)
end

local function pushCenter(st, p)
    local last = st.last
    if last then
        local dx, dy, dz = p.x - last.x, p.y - last.y, p.z - last.z
        local dist = math.sqrt(dx * dx + dy * dy)
        local step = math.max(0.1, M.radius() * 0.5)
        local n = math.min(12, math.floor(dist / step))
        for i = 1, n do
            local t = i / (n + 1)
            st.centers[#st.centers + 1] = { x = last.x + dx * t, y = last.y + dy * t, z = last.z + dz * t }
        end
    end
    st.centers[#st.centers + 1] = { x = p.x, y = p.y, z = p.z }
    st.last = { x = p.x, y = p.y, z = p.z }
    while #st.centers > 64 do table.remove(st.centers, 1) end
end

local function ringPoints(c, r)
    local ring = B.ring
    local now = GetGameTimer and GetGameTimer() or 0
    if ring and ring.r == r then
        if (math.abs(ring.x - c.x) < 0.05 and math.abs(ring.y - c.y) < 0.05 and math.abs(ring.z - c.z) < 0.05)
            or (now - (ring.at or 0) < RING_REFRESH_MS) then
            return ring.pts
        end
    end
    local pts = {}
    for i = 0, SEGMENTS - 1 do
        local a = i / SEGMENTS * 2.0 * math.pi
        local x, y = c.x + math.cos(a) * r, c.y + math.sin(a) * r
        local z = groundZ(x, y, c.z) or c.z
        pts[#pts + 1] = { x = x, y = y, z = z + 0.05 }
    end
    B.ring = { x = c.x, y = c.y, z = c.z, r = r, at = now, pts = pts }
    return pts
end

local function drawRing(c)
    local O = VX.Overlay
    local col = Config.Brush.Color
    local painting = B.stroke ~= nil
    local alpha, width = painting and 1.0 or 0.85, painting and 2.5 or 1.5
    local pts = ringPoints(c, M.radius())
    for i = 1, #pts do O.line(pts[i], pts[i % #pts + 1], col, alpha, width) end
    local k = math.min(0.3, M.radius() * 0.15)
    local z = c.z + 0.05
    O.line({ x = c.x - k, y = c.y, z = z }, { x = c.x + k, y = c.y, z = z }, col, alpha, 1.5)
    O.line({ x = c.x, y = c.y - k, z = z }, { x = c.x, y = c.y + k, z = z }, col, alpha, 1.5)
end

function M.frame(I, looking)
    if B.active and not M.available() then M.setActive(false) end
    if not B.active then return end
    local st = B.stroke
    if st and not st.ending and not I.held('Grab') then st.ending = true end
    if looking then return end

    local u, v = I.cursor()
    local hit = groundAt(u, v)
    B.center = hit
    if hit then drawRing(hit) end

    if I.pressed('Grab') and not st and hit then
        if not VX.Ymaps.active() then
            VX.Ymaps.require(function() end, 'spawn')
            return
        end
        startStroke(M.plantModel())
        st = B.stroke
    end
    if st and not st.ending and hit and I.held('Grab') then pushCenter(st, hit) end
end

function M.propsInCircle(c, r)
    local onlyPlants = Config.Brush.EraseOnlyPlants
    local out, r2 = {}, r * r
    for _, e in ipairs(VX.Registry.entries()) do
        local d = e.def
        local isPlant = (VX.Plants and VX.Plants.isPlantEntity and VX.Plants.isPlantEntity(d))
            or (type(d.model) == 'string' and VX.Catalog.isPlant(d.model))
        if e.ymap and e.exists ~= false and DoesEntityExist(e.handle)
            and (not onlyPlants or isPlant) then
            local p = GetEntityCoords(e.handle, false, true)
            if (p.x - c.x) ^ 2 + (p.y - c.y) ^ 2 <= r2 then out[#out + 1] = e.handle end
        end
    end
    return out
end

function M.eraseAt(u, v)
    if not B.active or B.stroke or B.erasing then return false end
    local c = groundAt(u, v)
    if not c then return false end
    local list = M.propsInCircle(c, M.radius())
    if #list == 0 then return false end
    B.erasing = true
    CreateThread(function()
        local n, firstErr = 0, nil
        local ok, err = pcall(VX.History.run, 'hist.brushErase', list, function()
            for i = #list, 1, -1 do
                if DoesEntityExist(list[i]) then
                    local done, e = VX.Spawn.remove(list[i])
                    if done then n = n + 1 else firstErr = firstErr or e end
                end
            end
        end)
        if not ok then VX.Log.error('Pinsel löschen: %s', tostring(err)) end
        B.erasing = false
        VX.Nui.send('notify', { level = firstErr and 'warn' or 'info',
            text = VX.L('brush.erased', { n = n }) .. (firstErr and (' ' .. tostring(firstErr)) or '') })
    end)
    return true
end

function M.hud()
    init()
    return {
        available = M.available(), active = B.active, painting = B.stroke ~= nil,
        radius = B.radius, density = M.density(),
        placed = B.stroke and B.stroke.placed or B.lastPlaced,
    }
end

function M.reset()
    M.endStroke()
    B.active, B.ring, B.center = false, nil, nil
end

VX.Brush = M
