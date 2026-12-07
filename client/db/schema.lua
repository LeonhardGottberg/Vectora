local M = {}

M.VERSION = VX.Const.SCHEMA_VERSION

local KINDS = {}
for _, k in pairs(VX.Const.Kind) do KINDS[k] = true end

local PHYSICS = {}
for _, p in pairs(VX.Const.Physics) do PHYSICS[p] = true end

local function now()
    return (os and os.time) and os.time() or 0
end

function M.newDoc(name)
    local t = now()
    return {
        v = M.VERSION,
        name = name,
        created = t,
        updated = t,
        entities = {},
        deleted = {},
    }
end

function M.formatId(n) return ('e%04d'):format(n) end

local LEGACY_TOP <const> = { 'attach', 'lights', 'ped' }

local LEGACY_EXTRA <const> = { 'legacyAttachment', 'scenario', 'animation', 'pedConfigFlags',
    'outfit', 'walkStyle', 'scale' }

local function stripOne(e, dry)
    local n = 0
    for _, k in ipairs(LEGACY_TOP) do
        if e[k] ~= nil then n = n + 1; if not dry then e[k] = nil end end
    end
    if type(e.extra) == 'table' then
        for _, k in ipairs(LEGACY_EXTRA) do
            if e.extra[k] ~= nil then n = n + 1; if not dry then e.extra[k] = nil end end
        end
        if not dry and next(e.extra) == nil then e.extra = nil end
    end
    return n
end

function M.stripLegacy(x, dry)
    if type(x) == 'table' and type(x.entities) == 'table' then
        local n, kept = 0, {}
        for _, e in ipairs(x.entities) do
            if type(e) == 'table' then
                if e.kind ~= nil and not KINDS[e.kind] then
                    n = n + 1
                else
                    n = n + stripOne(e, dry)
                    if not dry then kept[#kept + 1] = e end
                end
            end
        end
        if not dry then x.entities = kept end
        return n
    end
    return type(x) == 'table' and stripOne(x, dry) or 0
end

local function isNum(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end

local function isVec(t, n)
    if type(t) ~= 'table' then return false end
    for i = 1, n do
        if not isNum(t[i]) then return false end
    end
    return true
end

function M.validate(doc)
    local errors = {}
    local function err(key, vars) errors[#errors + 1] = VX.L(key, vars) end

    if type(doc) ~= 'table' then return false, { VX.L('schema.err.notTable') } end
    if doc.v ~= M.VERSION then err('schema.err.version', { v = tostring(doc.v), want = M.VERSION }) end
    if type(doc.entities) ~= 'table' then err('schema.err.noEntities') end
    if doc.deleted ~= nil and type(doc.deleted) ~= 'table' then err('schema.err.deletedNotList') end
    if #errors > 0 then return false, errors end

    local ids = {}
    for i, e in ipairs(doc.entities) do
        local tag = ('entities[%d]'):format(i)
        if type(e.id) ~= 'string' or not e.id:match('^e%d+$') then
            err('schema.err.badId', { tag = tag, id = tostring(e.id) })
        elseif ids[e.id] then
            err('schema.err.dupId', { tag = tag, id = e.id })
        else
            ids[e.id] = true
        end
        if not KINDS[e.kind] then err('schema.err.kind', { tag = tag, kind = tostring(e.kind) }) end
        if not isNum(e.hash) and type(e.model) ~= 'string' then err('schema.err.noModel', { tag = tag }) end
        if not isVec(e.pos, 3) then err('schema.err.pos', { tag = tag }) end
        if not isVec(e.rot, 3) then err('schema.err.rot', { tag = tag }) end
        if not isVec(e.quat, 4) then
            err('schema.err.quat', { tag = tag })
        else
            local q = e.quat
            local l = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
            if math.abs(l - 1.0) > 1e-4 then err('schema.err.quatNorm', { tag = tag, len = ('%.6f'):format(l) }) end
        end
        if type(e.state) ~= 'table' or not PHYSICS[e.state.physics] then
            err('schema.err.physics', { tag = tag })
        end
    end

    for i, d in ipairs(doc.deleted or {}) do
        if not isNum(d.hash) or not isVec(d.pos, 3) then err('schema.err.deleted', { i = i }) end
    end

    return #errors == 0, errors
end

function M.encode(doc)
    return json.encode(doc)
end

function M.decode(text)
    if type(text) ~= 'string' or text == '' then return nil, VX.L('schema.err.empty') end
    local ok, res = pcall(json.decode, text)
    if not ok then return nil, tostring(res) end
    if type(res) ~= 'table' then return nil, VX.L('schema.err.notObject') end
    return res
end

VX.Schema = M
