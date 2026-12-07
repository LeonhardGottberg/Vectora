local M = {}

function M.resolveArchetype(name)
    local hex = name:match('^hash_(%x+)$')
    if hex and #hex <= 8 then
        local h = tonumber(hex, 16)
        if h then
            if h >= 0x80000000 then h = h - 0x100000000 end
            return nil, h
        end
    end
    return name, GetHashKey(name)
end

local function readVec(node)
    local X = VX.Xml
    if not node then return nil end
    local x, y, z = X.attrNum(node, 'x'), X.attrNum(node, 'y'), X.attrNum(node, 'z')
    if not (x and y and z) then return nil end
    return { x = x, y = y, z = z }
end

function M.readEntityDef(item, id)
    local X, Mth = VX.Xml, VX.Math
    local archetype = X.text(X.find(item, 'archetypeName'))
    if not archetype or archetype == '' then return nil, VX.L('err.noArchetype') end

    local pos = readVec(X.find(item, 'position'))
    if not pos then return nil, VX.L('err.noPosition', { name = archetype }) end

    local rn = X.find(item, 'rotation')
    local fq = {
        x = X.attrNum(rn, 'x', 0.0), y = X.attrNum(rn, 'y', 0.0),
        z = X.attrNum(rn, 'z', 0.0), w = X.attrNum(rn, 'w', 1.0),
    }
    local q = Mth.worldFromYmap(fq)
    local pitch, roll, yaw = Mth.quatToEuler(q)

    local model, hash = M.resolveArchetype(archetype)
    local flags = math.tointeger(tonumber(X.value(X.find(item, 'flags'))))

    local e = {
        id = id,
        kind = VX.Const.Kind.OBJECT,
        model = model,
        hash = hash,
        pos = { pos.x, pos.y, pos.z },
        rot = { pitch, roll, yaw },
        quat = { q.x, q.y, q.z, q.w },
        state = { physics = VX.Const.Physics.STATIC, collision = true, visible = true },
        ymap = {
            flags = flags,
            lodDist = tonumber(X.value(X.find(item, 'lodDist'))),
            childLodDist = tonumber(X.value(X.find(item, 'childLodDist'))),
            lodLevel = X.text(X.find(item, 'lodLevel')),
            priorityLevel = X.text(X.find(item, 'priorityLevel')),
            powerGridId = math.tointeger(tonumber(X.value(X.find(item, 'powerGridId')))),
            tintValue = math.tointeger(tonumber(X.value(X.find(item, 'tintValue')))),
            blendAgeLayer = math.tointeger(tonumber(X.value(X.find(item, 'blendAgeLayer')))),
            blendAgeDirt = math.tointeger(tonumber(X.value(X.find(item, 'blendAgeDirt')))),
        },
    }

    local warning
    e.ymap = VX.YmapProps.compact(e.ymap, 'entity') or {}

    local ext = X.find(item, 'extensions')
    if ext and #ext.children > 0 then
        e.extra = { ymapExtensions = #ext.children }
        warning = (warning and (warning .. '; ') or '') ..
            VX.L('warn.extensions', { name = archetype, n = #ext.children })
    end

    if next(e.ymap) == nil then e.ymap = nil end
    if VX.Catalog and VX.Catalog.remember and model then VX.Catalog.remember(model) end
    return e, warning
end

function M.parse(xmlText, opts)
    opts = opts or {}
    local X = VX.Xml
    local result = { warnings = {}, errors = {}, counts = { entities = 0, instances = 0, skipped = 0 } }

    local root, err = X.parse(xmlText, opts.yield and { yield = opts.yield } or nil)
    if not root then
        result.errors[1] = err
        return nil, result
    end
    if root.name ~= 'CMapData' then
        result.errors[1] = VX.L('err.wrongRoot', { root = root.name })
        return nil, result
    end

    local doc = VX.Schema.newDoc(opts.name or X.text(X.find(root, 'name')) or 'ymap_import')
    local n = 0
    local function nextId() n = n + 1; return VX.Schema.formatId(n) end

    for _, item in ipairs(X.findAll(X.find(root, 'entities'), 'Item')) do
        local t = X.attr(item, 'type')
        if t == nil or t == 'CEntityDef' then
            local e, warning = M.readEntityDef(item, nextId())
            if e then
                doc.entities[#doc.entities + 1] = e
                result.counts.entities = result.counts.entities + 1
            else
                n = n - 1
                result.counts.skipped = result.counts.skipped + 1
            end
            if warning then result.warnings[#result.warnings + 1] = warning end
        else
            result.counts.skipped = result.counts.skipped + 1
            result.warnings[#result.warnings + 1] = VX.L('warn.entityType', { type = t })
        end
    end

    local pil = X.path(root, 'instancedData', 'PropInstanceList')
    if pil and #pil.children > 0 then
        local ents, warnings = VX.Plants.readInstances(pil, nextId)
        for _, e in ipairs(ents) do doc.entities[#doc.entities + 1] = e end
        for _, w in ipairs(warnings) do result.warnings[#result.warnings + 1] = w end
        result.counts.instances = #ents
    end

    local ok, errors = VX.Schema.validate(doc)
    if not ok then
        result.errors = errors
        return nil, result
    end
    return doc, result
end

VX.YmapImport = M
