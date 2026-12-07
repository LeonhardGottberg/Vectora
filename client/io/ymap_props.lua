local M = {}

local U32 <const> = 4294967295

local LOD_ENTITY <const> = {
    'LODTYPES_DEPTH_HD', 'LODTYPES_DEPTH_LOD', 'LODTYPES_DEPTH_SLOD1',
    'LODTYPES_DEPTH_SLOD2', 'LODTYPES_DEPTH_SLOD3', 'LODTYPES_DEPTH_ORPHANHD',
    'LODTYPES_DEPTH_SLOD4',
}
local LOD_PLANT <const> = {
    '-1', 'LODTYPES_DEPTH_HD', 'LODTYPES_DEPTH_LOD', 'LODTYPES_DEPTH_SLOD1',
    'LODTYPES_DEPTH_SLOD2', 'LODTYPES_DEPTH_SLOD3', 'LODTYPES_DEPTH_ORPHANHD',
    'LODTYPES_DEPTH_SLOD4',
}
local PRI_ENTITY <const> = {
    'PRI_REQUIRED', 'PRI_OPTIONAL_HIGH', 'PRI_OPTIONAL_MEDIUM', 'PRI_OPTIONAL_LOW',
}
local PRI_PLANT <const> = {
    '-1', 'PRI_REQUIRED', 'PRI_OPTIONAL_HIGH', 'PRI_OPTIONAL_MEDIUM', 'PRI_OPTIONAL_LOW',
}

local FIELDS = {
    entity = {
        { key = 'flags',         kind = 'int',   group = 'flags', min = 0, max = U32 },
        { key = 'lodDist',       kind = 'float', group = 'lod',   min = -1 },
        { key = 'childLodDist',  kind = 'float', group = 'lod',   min = 0 },
        { key = 'lodLevel',      kind = 'enum',  group = 'lod',   options = LOD_ENTITY },
        { key = 'priorityLevel', kind = 'enum',  group = 'lod',   options = PRI_ENTITY },
        { key = 'tintValue',     kind = 'int',   group = 'look',  min = 0, max = 255 },
        { key = 'blendAgeLayer', kind = 'int',   group = 'look',  min = 0, max = 255 },
        { key = 'blendAgeDirt',  kind = 'int',   group = 'look',  min = 0, max = 255 },
        { key = 'powerGridId',   kind = 'int',   group = 'misc',  min = 0, max = U32 },
    },
    plant = {
        { key = 'flags',                 kind = 'int',   group = 'flags', min = 0, max = U32 },
        { key = 'lodDist',               kind = 'float', group = 'lod',   min = -1 },
        { key = 'instanceLodDist',       kind = 'float', group = 'lod',   min = -1 },
        { key = 'childLodDist',          kind = 'float', group = 'lod',   min = 0 },
        { key = 'lodLevel',              kind = 'enum',  group = 'lod',   options = LOD_PLANT },
        { key = 'priorityLevel',         kind = 'enum',  group = 'lod',   options = PRI_PLANT },
        { key = 'tint',                  kind = 'int',   group = 'look',  min = 0, max = U32 },
        { key = 'powerGridId',           kind = 'int',   group = 'misc',  min = 0, max = U32 },
        { key = 'enableEntityPromotion', kind = 'bool',  group = 'misc' },
        { key = 'preBakeCollision',      kind = 'bool',  group = 'misc' },
    },
}

M.PLANT_GROUP_KEYS = { 'flags', 'lodDist', 'instanceLodDist', 'childLodDist', 'lodLevel', 'priorityLevel',
    'powerGridId', 'enableEntityPromotion', 'preBakeCollision' }

local BY_KEY = {}
for t, list in pairs(FIELDS) do
    BY_KEY[t] = {}
    for _, f in ipairs(list) do
        if f.options then
            f.allowed = {}
            for _, opt in ipairs(f.options) do f.allowed[opt] = true end
        end
        BY_KEY[t][f.key] = f
    end
end

function M.defaults(t)
    return (t == 'plant') and Config.Ymap.Plant or Config.Ymap.Entity
end

function M.typeOf(def)
    if type(def) ~= 'table' or def.kind ~= VX.Const.Kind.OBJECT then return nil end
    return VX.Plants.isPlantEntity(def) and 'plant' or 'entity'
end

local function same(f, a, b)
    if a == nil or b == nil then return a == b end
    if f and f.kind == 'float' then return math.abs((tonumber(a) or 0) - (tonumber(b) or 0)) < 1e-6 end
    if f and f.kind == 'int' then return tonumber(a) == tonumber(b) end
    if f and f.kind == 'bool' then return (a == true) == (b == true) end
    return tostring(a) == tostring(b)
end

local function coerce(f, v)
    if f.kind == 'bool' then
        if type(v) == 'boolean' then return v end
        if v == 'true' or v == 'True' or v == 1 then return true end
        if v == 'false' or v == 'False' or v == 0 then return false end
        return nil, 'bool'
    end
    if f.kind == 'enum' then
        local s = tostring(v)
        if not f.allowed[s] then return nil, 'enum' end
        return s
    end
    local n = tonumber(v)
    if not n or n ~= n or n == math.huge or n == -math.huge then return nil, 'number' end
    if f.kind == 'int' then
        n = math.tointeger(n)
        if not n then return nil, 'int' end
    else
        n = n + 0.0
    end
    if f.min and n < f.min then return nil, 'min' end
    if f.max and n > f.max then return nil, 'max' end
    return n
end

function M.get(def, key, t)
    t = t or M.typeOf(def) or 'entity'
    local own = def and def.ymap and def.ymap[key]
    if own ~= nil then
        local f = BY_KEY[t][key]
        if not f then return own end
        local v = coerce(f, own)
        if v ~= nil then return v end
    end
    return M.defaults(t)[key]
end

function M.isCustom(def, t)
    t = t or M.typeOf(def)
    if not t or not def.ymap then return false end
    local d = M.defaults(t)
    for _, f in ipairs(FIELDS[t]) do
        local own = def.ymap[f.key]
        if own ~= nil and not same(f, own, d[f.key]) then return true end
    end
    return false
end

function M.describe(def)
    local t = M.typeOf(def)
    if not t then return nil end
    local d = M.defaults(t)
    local out = { type = t, fields = {} }
    for _, f in ipairs(FIELDS[t]) do
        local value = M.get(def, f.key, t)
        local item = {
            key = f.key, kind = f.kind, group = f.group,
            value = value, default = d[f.key],
            custom = not same(f, value, d[f.key]),
            min = f.min, max = f.max,
        }
        if f.options then
            item.options = {}
            for i, opt in ipairs(f.options) do item.options[i] = opt end
        end
        out.fields[#out.fields + 1] = item
    end
    return out
end

function M.compact(ymap, t)
    if type(ymap) ~= 'table' then return nil end
    local d = M.defaults(t)
    local out = {}
    for k, v in pairs(ymap) do
        local f = BY_KEY[t][k]
        if d[k] == nil then out[k] = v
        elseif v ~= nil and not same(f, v, d[k]) then out[k] = v end
    end
    return next(out) and out or nil
end

function M.withChanges(def, changes, reset)
    local t = M.typeOf(def)
    if not t then return nil, 'type' end
    local cur = def.ymap or {}
    local out = {}
    for k, v in pairs(cur) do
        if not (reset and BY_KEY[t][k]) then out[k] = v end
    end
    if not reset then
        for k, v in pairs(changes or {}) do
            local f = BY_KEY[t][k]
            if not f then return nil, tostring(k) .. ': unknown' end
            local val, why = coerce(f, v)
            if val == nil then return nil, k .. ': ' .. why end
            out[k] = val
        end
    end
    return M.compact(out, t), nil
end

function M.extentsLod(lod)
    lod = tonumber(lod) or -1
    if lod > 0 then return lod end
    return tonumber(Config.Ymap.ExtentsLodFallback) or 150.0
end

VX.YmapProps = M
