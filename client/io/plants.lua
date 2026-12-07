local M = {}

function M.encodeInstMat(m, pos)
    local A = VX.Math.mat3Transpose(m)
    return {
        A[1], A[2], A[3], pos.x,
        A[4], A[5], A[6], pos.y,
        A[7], A[8], A[9], pos.z,
    }
end

function M.decodeInstMat(v)
    if #v ~= 12 then return nil, nil, VX.L('warn.instMatCount', { n = #v }) end
    local A = { v[1], v[2], v[3], v[5], v[6], v[7], v[9], v[10], v[11] }
    local m = VX.Math.mat3Transpose(A)
    return m, { x = v[4], y = v[8], z = v[12] }
end

function M.isRotation(m, eps)
    local Mth = VX.Math
    local I = Mth.mat3Mul(m, Mth.mat3Transpose(m))
    local err = Mth.mat3MaxDiff(I, { 1, 0, 0, 0, 1, 0, 0, 0, 1 })
    local det = m[1] * (m[5] * m[9] - m[6] * m[8]) - m[2] * (m[4] * m[9] - m[6] * m[7]) + m[3] * (m[4] * m[8] - m[5] * m[7])
    err = math.max(err, math.abs(det - 1.0))
    return err <= (eps or 1e-3), err
end

local function parseNumbers(text)
    local out = {}
    for tok in (text or ''):gmatch('[^%s,]+') do
        local n = tonumber(tok)
        if n then out[#out + 1] = n end
    end
    return out
end

local function worldCorners2d(mn, mx, pos, m)
    local xs, ys, zs = { mn.x, mx.x }, { mn.y, mx.y }, { mn.z, mx.z }
    local out, n = {}, 0
    for i = 1, 2 do
        local lx = xs[i]
        for j = 1, 2 do
            local ly = ys[j]
            for k = 1, 2 do
                local lz = zs[k]
                n = n + 1
                out[n] = {
                    pos.x + m[1] * lx + m[2] * ly + m[3] * lz,
                    pos.y + m[4] * lx + m[5] * ly + m[6] * lz,
                }
            end
        end
    end
    return out
end

local function cross2d(o, a, b)
    return (a[1] - o[1]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[1] - o[1])
end

local function convexHull2d(pts)
    local sorted = {}
    for i = 1, #pts do sorted[i] = pts[i] end
    table.sort(sorted, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return a[2] < b[2]
    end)
    local uniq = {}
    for i = 1, #sorted do
        local p = sorted[i]
        local prev = uniq[#uniq]
        if not prev or math.abs(p[1] - prev[1]) > 1e-9 or math.abs(p[2] - prev[2]) > 1e-9 then
            uniq[#uniq + 1] = p
        end
    end
    if #uniq <= 2 then return uniq end
    local lower, upper = {}, {}
    for i = 1, #uniq do
        local p = uniq[i]
        while #lower >= 2 and cross2d(lower[#lower - 1], lower[#lower], p) <= 0 do
            lower[#lower] = nil
        end
        lower[#lower + 1] = p
    end
    for i = #uniq, 1, -1 do
        local p = uniq[i]
        while #upper >= 2 and cross2d(upper[#upper - 1], upper[#upper], p) <= 0 do
            upper[#upper] = nil
        end
        upper[#upper + 1] = p
    end
    local hull = {}
    for i = 1, #lower - 1 do hull[#hull + 1] = lower[i] end
    for i = 1, #upper - 1 do hull[#hull + 1] = upper[i] end
    return #hull > 0 and hull or { uniq[1] }
end

local function hullTouchesAabb(hull, x0, y0, x1, y1)
    local n = #hull
    if n == 0 then return false end
    if n == 1 then
        local p = hull[1]
        return p[1] >= x0 and p[1] <= x1 and p[2] >= y0 and p[2] <= y1
    end
    for i = 1, n do
        local p1, p2 = hull[i], hull[i % n + 1]
        local nx, ny = -(p2[2] - p1[2]), p2[1] - p1[1]
        if nx ~= 0 or ny ~= 0 then
            local pMin, pMax = math.huge, -math.huge
            for j = 1, n do
                local d = hull[j][1] * nx + hull[j][2] * ny
                if d < pMin then pMin = d end
                if d > pMax then pMax = d end
            end
            local bMin = (nx >= 0 and x0 or x1) * nx + (ny >= 0 and y0 or y1) * ny
            local bMax = (nx >= 0 and x1 or x0) * nx + (ny >= 0 and y1 or y0) * ny
            if pMax < bMin or bMax < pMin then return false end
        end
    end
    return true
end

local function gridShape(dx, dy)
    local span = math.max(dx, dy)
    if span <= 1e-6 then
        return { cellSize = 1.0, sizeX = 1, sizeY = 1, rowSpan = 32 }
    end
    local cell = span / 32.0
    local sx = math.max(1, math.min(32, math.ceil(dx / cell)))
    local sy = math.max(1, math.min(32, math.ceil(dy / cell)))
    return { cellSize = cell, sizeX = sx, sizeY = sy, rowSpan = 32 }
end

local function setCell(bitset, rowSpan, cx, cy)
    local idx = cy * rowSpan + cx
    local word = (idx >> 6) + 1
    if word >= 1 and word <= 16 then
        bitset[word] = bitset[word] | (1 << (idx & 63))
    end
end

function M.buildPopulationGrid(box, cornerSets)
    local mn, mx = box.min, box.max
    local shape = gridShape(mx.x - mn.x, mx.y - mn.y)
    local bitset = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    local cell = shape.cellSize
    local maxX, maxY = shape.sizeX - 1, shape.sizeY - 1

    for _, corners in ipairs(cornerSets or {}) do
        local hull = convexHull2d(corners)
        local fx, fy, tx, ty = math.huge, math.huge, -math.huge, -math.huge
        for i = 1, #hull do
            local p = hull[i]
            if p[1] < fx then fx = p[1] end
            if p[1] > tx then tx = p[1] end
            if p[2] < fy then fy = p[2] end
            if p[2] > ty then ty = p[2] end
        end
        local cx0 = math.max(0, math.min(maxX, math.floor((fx - mn.x) / cell)))
        local cx1 = math.max(0, math.min(maxX, math.floor((tx - mn.x) / cell)))
        local cy0 = math.max(0, math.min(maxY, math.floor((fy - mn.y) / cell)))
        local cy1 = math.max(0, math.min(maxY, math.floor((ty - mn.y) / cell)))
        for cy = cy0, cy1 do
            local y0 = mn.y + cy * cell
            local y1 = y0 + cell
            for cx = cx0, cx1 do
                local x0 = mn.x + cx * cell
                if hullTouchesAabb(hull, x0, y0, x0 + cell, y1) then
                    setCell(bitset, shape.rowSpan, cx, cy)
                end
            end
        end
    end

    return {
        bitset = bitset,
        cellSize = shape.cellSize,
        gridSizeX = shape.sizeX,
        gridSizeY = shape.sizeY,
        rowSpan = shape.rowSpan,
    }
end

function M.isPlantEntity(e)
    if e.ymap and e.ymap.instanced then return true end
    local name = e.model or (VX.Catalog and VX.Catalog.modelName(e.hash))
    return VX.Catalog ~= nil and VX.Catalog.isPlant ~= nil and VX.Catalog.isPlant(name)
end

function M.collect(list, warn)
    local Mth, P = VX.Math, VX.YmapProps
    local groups, byKey, errors = {}, {}, {}
    for _, e in ipairs(list) do
        local name = VX.YmapExport.archetypeName(e, warn)
        local values, sig = {}, { name:lower() }
        for _, k in ipairs(P.PLANT_GROUP_KEYS) do
            values[k] = P.get(e, k, 'plant')
            sig[#sig + 1] = tostring(values[k])
        end
        local key = table.concat(sig, '|')
        local g = byKey[key]
        if not g then
            g = { name = name, items = {}, corners = {}, box = Mth.aabbEmpty(), values = values,
                  lodDist = values.lodDist, instLod = values.instanceLodDist }
            byKey[key] = g
            groups[#groups + 1] = g
        end
        local dims, err = VX.Bounds.modelDims(e.hash)
        if not dims then
            errors[#errors + 1] = ('%s (%s): %s'):format(e.id, name, err)
        else
            local pos = Mth.v3fromArray(e.pos)
            local m = Mth.quatToMat3(Mth.quatFromArray(e.quat))
            local box = Mth.aabbFromModel(dims.min, dims.max, pos, m)
            Mth.aabbUnion(g.box, box)
            g.corners[#g.corners + 1] = worldCorners2d(dims.min, dims.max, pos, m)
            g.items[#g.items + 1] = {
                mat = M.encodeInstMat(m, pos),
                tint = P.get(e, 'tint', 'plant'),
            }
        end
    end
    for _, g in ipairs(groups) do
        g.pop = M.buildPopulationGrid(g.box, g.corners)
        g.corners = nil
        if g.instLod <= 0 then
            warn(VX.L('warn.instLod', { inst = ('%.1f'):format(g.instLod), name = g.name }))
        end
    end
    return groups, errors
end

function M.write(w, groups)
    local X = VX.Xml
    w:open('PropInstanceList', { { 'itemType', 'rage__fwPropInstanceListDef' } })
    for _, g in ipairs(groups) do
        w:open('Item')
        local gv = g.values
        w:text('archetypeName', g.name)
        w:value('flags', gv.flags)
        w:value('id', '0x0000000000000000')
        w:leaf('position', { { 'x', 0 }, { 'y', 0 }, { 'z', 0 } })
        w:leaf('rotation', { { 'x', 0 }, { 'y', 0 }, { 'z', 0 }, { 'w', 0 } })
        w:value('scaleXY', 0)
        w:value('scaleZ', 0)
        w:value('parentIndex', 0)
        w:value('lodDist', gv.lodDist)
        w:value('childLodDist', gv.childLodDist)
        w:text('lodLevel', gv.lodLevel)
        w:value('numChildren', 0)
        w:text('priorityLevel', gv.priorityLevel)
        w:leaf('extensions')
        w:value('powerGridId', gv.powerGridId)

        w:open('InstanceList', { { 'itemType', 'rage__fwPropInstanceListDef__InstanceData' } })
        for _, it in ipairs(g.items) do
            local v = it.mat
            w:open('Item')
            w:open('InstMat')
            for r = 0, 2 do
                w:raw(('%s, %s, %s, %s'):format(X.num(v[r * 4 + 1], 7), X.num(v[r * 4 + 2], 7),
                    X.num(v[r * 4 + 3], 7), X.num(v[r * 4 + 4], 6)))
            end
            w:close()
            w:value('RcpScaleXY', 1)
            w:value('Tint', it.tint)
            w:value('RcpScaleZ', 1)
            w:close()
        end
        w:close()

        w:open('BatchAABB', { { 'type', 'rage__spdAABB' } })
        w:leaf('min', { { 'x', g.box.min.x }, { 'y', g.box.min.y }, { 'z', g.box.min.z }, { 'w', 0 } })
        w:leaf('max', { { 'x', g.box.max.x }, { 'y', g.box.max.y }, { 'z', g.box.max.z }, { 'w', 0 } })
        w:close()
        w:value('InstanceLodDist', gv.instanceLodDist)
        w:leaf('ScaleRange', { { 'x', 1 }, { 'y', 1 }, { 'z', 1 }, { 'w', 1 } })
        local pop = g.pop or M.buildPopulationGrid(g.box, {})
        w:open('PopulationGridData', { { 'type', 'rage__fwEntityBatchPopulationData' } })
        w:open('Bitset')
        for i = 1, 16 do w:raw(('0x%016X'):format(pop.bitset[i])) end
        w:close()
        w:value('CellSize', pop.cellSize)
        w:value('GridSizeX', pop.gridSizeX):value('GridSizeY', pop.gridSizeY):value('RowSpan', pop.rowSpan)
        w:close()
        w:value('EnableEntityPromotion', gv.enableEntityPromotion and 'True' or 'False')
        w:value('PreBakeCollision', gv.preBakeCollision and 'True' or 'False')
        w:value('DeviceResources', '0x0000000000000000')
        w:close()
    end
    w:close()
end

function M.readInstances(pil, nextId)
    local X, Mth = VX.Xml, VX.Math
    local entities, warnings = {}, {}

    for _, group in ipairs(X.findAll(pil, 'Item')) do
        local archetype = X.text(X.find(group, 'archetypeName'))
        local function num(tag) return tonumber(X.value(X.find(group, tag))) end
        local function bool(tag)
            local v = X.value(X.find(group, tag))
            if v == nil then return nil end
            return tostring(v):lower() == 'true'
        end
        local groupValues = {
            flags = math.tointeger(num('flags')), lodDist = num('lodDist'), instanceLodDist = num('InstanceLodDist'),
            childLodDist = num('childLodDist'), lodLevel = X.text(X.find(group, 'lodLevel')),
            priorityLevel = X.text(X.find(group, 'priorityLevel')), powerGridId = math.tointeger(num('powerGridId')),
            enableEntityPromotion = bool('EnableEntityPromotion'), preBakeCollision = bool('PreBakeCollision'),
        }
        if not archetype then
            warnings[#warnings + 1] = VX.L('warn.instNoArchetype')
        else
            local model, hash = VX.YmapImport.resolveArchetype(archetype)
            if VX.Catalog and VX.Catalog.remember and model then VX.Catalog.remember(model) end
            local normCount, maxRotErr = 0, 0.0
            for i, inst in ipairs(X.findAll(X.find(group, 'InstanceList'), 'Item')) do
                local matNode = X.find(inst, 'InstMat')
                local m, pos, err = M.decodeInstMat(parseNumbers(matNode and matNode.text))
                if not m then
                    warnings[#warnings + 1] = ('%s[%d]: %s'):format(archetype, i, err)
                else
                    local okRot, rotErr = M.isRotation(m)
                    if not okRot then
                        normCount = normCount + 1
                        if rotErr > maxRotErr then maxRotErr = rotErr end
                        m = Mth.mat3FromBasis(Mth.mat3Right(m), Mth.mat3Forward(m), Mth.mat3Up(m))
                    end
                    local q = Mth.mat3ToQuat(m)
                    local pitch, roll, yaw = Mth.quatToEuler(q)
                    entities[#entities + 1] = {
                        id = nextId(),
                        kind = VX.Const.Kind.OBJECT,
                        model = model,
                        hash = hash,
                        pos = { pos.x, pos.y, pos.z },
                        rot = { pitch, roll, yaw },
                        quat = { q.x, q.y, q.z, q.w },
                        state = { physics = VX.Const.Physics.STATIC, collision = true, visible = true },
                        ymap = (function()
                            local y = { instanced = true, tint = math.tointeger(tonumber(X.value(X.find(inst, 'Tint')))) }
                            for k, v in pairs(groupValues) do y[k] = v end
                            return VX.YmapProps.compact(y, 'plant')
                        end)(),
                    }
                end
            end
            if normCount > 0 then
                warnings[#warnings + 1] = VX.L('warn.instMatNotOrtho', { name = archetype, n = normCount, dev = ('%.4f'):format(maxRotErr) })
            end
        end
    end
    return entities, warnings
end

VX.Plants = M
