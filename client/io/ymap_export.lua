local M = {}

local ROT_EPS <const> = 1e-4

function M.archetypeName(e, warn)
    if type(e.model) == 'string' and e.model ~= '' then return e.model end
    local n = VX.Catalog and VX.Catalog.modelName(e.hash)
    if n then return n end
    warn(VX.L('warn.noModelName', { id = e.id or '?', hash = ('hash_%08X'):format(e.hash & 0xFFFFFFFF) }))
    return ('hash_%08X'):format(e.hash & 0xFFFFFFFF)
end

function M.lodDistOf(e)
    return VX.YmapProps.get(e, 'lodDist', 'entity')
end

function M.flagsOf(e)
    local f = VX.YmapProps.get(e, 'flags', 'entity')
    if e.state and e.state.physics == VX.Const.Physics.STATIC then
        f = f | VX.Const.Ymap.FLAG_STATIC
    end
    if math.abs(e.rot[1]) > ROT_EPS or math.abs(e.rot[2]) > ROT_EPS then
        f = f | VX.Const.Ymap.FLAG_FULL_ROTATION
    end
    return f
end

local function v3attrs(v)
    return { { 'x', v.x }, { 'y', v.y }, { 'z', v.z } }
end

function M.split(doc, opts, warn)
    local isPlant = opts.isPlant or VX.Plants.isPlantEntity
    local ents, plants, skipped = {}, {}, 0
    for _, e in ipairs(doc.entities) do
        if e.kind == VX.Const.Kind.OBJECT then
            if not e.hash and type(e.model) == 'string' and e.model ~= '' then e.hash = GetHashKey(e.model) end
            if type(e.hash) ~= 'number' then
                skipped = skipped + 1
                if warn then warn(VX.L('warn.noModelSkipped', { id = tostring(e.id or '?') })) end
            elseif isPlant(e) then plants[#plants + 1] = e else ents[#ents + 1] = e end
        end
    end
    return ents, plants, skipped
end

function M.build(doc, opts)
    opts = opts or {}
    local Mth, X = VX.Math, VX.Xml
    local result = { warnings = {}, errors = {}, groups = {} }
    local function warn(msg) result.warnings[#result.warnings + 1] = msg end

    local list, plants, skipped = M.split(doc, opts, warn)
    result.skipped = skipped
    if #list == 0 and #plants == 0 then
        result.errors[1] = VX.L('err.nothingToExport')
        return nil, result
    end

    local ent, str = Mth.aabbEmpty(), Mth.aabbEmpty()
    local boxes = {}
    if #list > 0 then
        local ext, errs = VX.Bounds.mapExtents(list, function(e) return VX.YmapProps.extentsLod(M.lodDistOf(e)) end)
        if not ext then
            result.errors = errs
            return nil, result
        end
        Mth.aabbUnion(ent, ext.entities)
        Mth.aabbUnion(str, ext.streaming)
        boxes = ext.boxes
    end
    local groups = {}
    if #plants > 0 then
        local errs
        groups, errs = VX.Plants.collect(plants, warn)
        if #errs > 0 then
            result.errors = errs
            return nil, result
        end
        for _, g in ipairs(groups) do
            Mth.aabbUnion(ent, g.box)
            local P = VX.YmapProps
            Mth.aabbUnion(str, Mth.aabbExpand(g.box, math.max(P.extentsLod(g.lodDist), P.extentsLod(g.instLod))))
            result.groups[#result.groups + 1] = { name = g.name, count = #g.items, box = g.box, values = g.values }
        end
    end
    result.extents = { entities = ent, streaming = str, boxes = boxes }
    result.entities, result.plants = #list, #plants
    result.count = #list + #plants

    local contentFlags = (#list > 0 and VX.Const.Ymap.CONTENT_ENTITIES or 0)
        | (#plants > 0 and VX.Const.Ymap.CONTENT_INSTANCES or 0)

    local w = X.newWriter():declaration()
    w:open('CMapData')
    if opts.name then w:text('name', opts.name) else w:leaf('name') end
    w:leaf('parent')
    w:value('flags', #list > 0 and 2 or 0)
    w:value('contentFlags', contentFlags)
    w:leaf('streamingExtentsMin', v3attrs(str.min))
    w:leaf('streamingExtentsMax', v3attrs(str.max))
    w:leaf('entitiesExtentsMin', v3attrs(ent.min))
    w:leaf('entitiesExtentsMax', v3attrs(ent.max))

    w:open('entities')
    for _, e in ipairs(list) do
        local q = Mth.ymapFromWorld(Mth.quatNormalize(Mth.quatFromArray(e.quat)))
        local function v(key) return VX.YmapProps.get(e, key, 'entity') end
        w:open('Item', { { 'type', 'CEntityDef' } })
        w:text('archetypeName', M.archetypeName(e, warn))
        w:value('flags', M.flagsOf(e))
        w:value('id', '0x0000000000000000')
        w:leaf('position', { { 'x', e.pos[1] }, { 'y', e.pos[2] }, { 'z', e.pos[3] } })
        w:leaf('rotation', { { 'x', q.x, 7 }, { 'y', q.y, 7 }, { 'z', q.z, 7 }, { 'w', q.w, 7 } })
        w:value('scaleXY', 1)
        w:value('scaleZ', 1)
        w:value('parentIndex', -1)
        w:value('lodDist', v('lodDist'))
        w:value('childLodDist', v('childLodDist'))
        w:text('lodLevel', v('lodLevel'))
        w:value('numChildren', 0)
        w:text('priorityLevel', v('priorityLevel'))
        w:leaf('extensions')
        w:value('powerGridId', v('powerGridId'))
        w:value('tintValue', v('tintValue'))
        w:value('blendAgeLayer', v('blendAgeLayer'))
        w:value('blendAgeDirt', v('blendAgeDirt'))
        w:close()
    end
    w:close()

    w:leaf('containerLods')
    w:leaf('boxOccluders')
    w:leaf('occludeModels')
    w:leaf('physicsDictionaries')
    w:open('instancedData', { { 'type', 'rage__fwInstancedMapData' } })
    w:leaf('ImapLink')
    if #groups > 0 then VX.Plants.write(w, groups) else w:leaf('PropInstanceList') end
    w:leaf('GrassInstanceList')
    w:close()
    w:leaf('timeCycleModifiers')
    w:leaf('awOyxCA_0x8471928B')
    w:leaf('reflectionProbeData')
    w:leaf('carGenerators')
    w:open('LODLightsSOA', { { 'type', 'CLODLight' } })
    for _, t in ipairs({ 'direction', 'falloff', 'falloffExponent', 'timeAndStateFlags', 'hash',
                         'coneInnerAngle', 'coneOuterAngleOrCapExt', 'coronaIntensity', 'XVPnEEA_0xFFD167D6' }) do
        w:leaf(t)
    end
    w:close()
    w:open('DistantLODLightsSOA', { { 'type', 'CDistantLODLight' } })
    w:leaf('position'):leaf('RGB'):leaf('intensity')
    w:value('numStreetLights', 0):value('category', 0)
    w:leaf('powerGridId'):leaf('hash')
    w:close()
    w:open('block', { { 'type', 'CBlockDesc' } })
    w:value('version', 0):value('flags', 0)
    w:leaf('name'):leaf('exportedBy'):leaf('owner'):leaf('time')
    w:close()
    w:close()

    return w:finish(), result
end

VX.YmapExport = M
