local M = {}

local CONSUMED <const> = {
    name = true, type = true, model = true,
    x = true, y = true, z = true, pitch = true, roll = true, yaw = true, quaternion = true,
    health = true, isFrozen = true, isVisible = true, collisionDisabled = true,
    isInGroup = true, blockNonTemporaryEvents = true, weapons = true,
    outfit = true, walkStyle = true, scale = true, scenario = true, animation = true, pedConfigFlags = true,
    lightsIntensity = true, lightsColour = true, lightsType = true, attachment = true,
}

local RUNTIME_ONLY <const> = {
    handle = true, netId = true, exists = true, isSelf = true, playerName = true,
}

local function num(v, default)
    v = tonumber(v)
    if v == nil or v ~= v then return default end
    return v + 0.0
end

local function int(v)
    v = tonumber(v)
    if v == nil then return nil end
    return math.tointeger(v) or math.floor(v)
end

local function looksLikeProps(p)
    return type(p) == 'table' and type(p.x) == 'number' and type(p.y) == 'number' and type(p.z) == 'number'
end

local function detectSingle(t)
    if type(t) ~= 'table' then return nil end
    if t.v == VX.Const.SCHEMA_VERSION and type(t.entities) == 'table' then return 'v2' end
    if type(t.spawn) == 'table' and (t.delete == nil or type(t.delete) == 'table') then return 'v1b' end
    local n, props = 0, 0
    for _, v in pairs(t) do
        n = n + 1
        if looksLikeProps(v) then props = props + 1 end
    end
    if n == 0 or props == n then return 'v1a' end
    return nil
end

function M.detect(t)
    local direct = detectSingle(t)
    if direct then return direct end
    if type(t) ~= 'table' then return nil end
    local n, nested = 0, 0
    for _, v in pairs(t) do
        n = n + 1
        if detectSingle(v) ~= nil then nested = nested + 1 end
    end
    return (n > 0 and nested == n) and 'backup' or nil
end

local function validLegacyQuat(q)
    if type(q) ~= 'table' then return false end
    local x, y, z, w = tonumber(q.x), tonumber(q.y), tonumber(q.z), tonumber(q.w)
    return x and y and z and w and (x * x + y * y + z * z + w * w) > 1e-12
end

local function convertEntity(p, id, kind)
    local Mth = VX.Math
    local e = { id = id, kind = kind }

    if type(p.name) == 'string' and p.name ~= '' and not tonumber(p.name) then e.model = p.name end
    e.hash = int(p.model)
    if not e.hash and e.model and GetHashKey then e.hash = GetHashKey(e.model) end
    e.pos = { num(p.x, 0.0), num(p.y, 0.0), num(p.z, 0.0) }

    local q
    if validLegacyQuat(p.quaternion) then
        q = Mth.worldFromLegacyQuaternion(p.quaternion)
        local pitch, roll, yaw = Mth.quatToEuler(q)
        e.rot = { pitch, roll, yaw }
    else
        local pitch, roll, yaw = num(p.pitch, 0.0), num(p.roll, 0.0), num(p.yaw, 0.0)
        q = Mth.quatCanonical(Mth.quatNormalize(Mth.eulerToQuat(pitch, roll, yaw)))
        e.rot = { pitch, roll, yaw }
    end
    e.quat = { q.x, q.y, q.z, q.w }

    local frozenOnLoad = (kind == 'object' or kind == 'propset') or p.collisionDisabled == true or p.isFrozen == true
    e.state = {
        physics = frozenOnLoad and VX.Const.Physics.STATIC or VX.Const.Physics.DYNAMIC,
        collision = p.collisionDisabled ~= true,
        visible = p.isVisible ~= false,
        health = tonumber(p.health) and int(p.health) or nil,
    }

    for k, v in pairs(p) do
        if not CONSUMED[k] and not RUNTIME_ONLY[k] then
            e.extra = e.extra or {}
            e.extra[k] = VX.Util.deepCopy(v)
        end
    end
    return e
end

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local na, nb = tonumber(a), tonumber(b)
        if na and nb then return na < nb end
        if na then return true end
        if nb then return false end
        return tostring(a) < tostring(b)
    end)
    return keys
end

function M.convert(decoded, name, kind)
    kind = kind or M.detect(decoded)
    local warnings = {}
    local spawn = (kind == 'v1b') and (decoded.spawn or {}) or decoded
    local doc = VX.Schema.newDoc(name)

    local n = 0
    for _, key in ipairs(sortedKeys(spawn)) do
        local p = spawn[key]
        if type(p) == 'table' and p.isSelf ~= true and looksLikeProps(p) then
            local rawType = int(p.type)
            local kindStr
            if rawType == nil then
                kindStr = VX.Const.Kind.OBJECT
            else
                kindStr = VX.Const.LegacyTypeToKind[rawType]
            end
            if kindStr then
                n = n + 1
                local id = VX.Schema.formatId(n)
                doc.entities[#doc.entities + 1] = convertEntity(p, id, kindStr)
            else
                warnings[#warnings + 1] = VX.L('warn.entityType', { type = tostring(rawType) })
            end
        end
    end
    return doc, warnings
end

function M.convertOnDemand(name, raw, decoded)
    local kind = M.detect(decoded)
    if kind ~= 'v1a' and kind ~= 'v1b' then
        return nil, VX.L('mig.err.unknownFormat')
    end
    local S = VX.Storage
    local bkey = S.backupKey(S.dbKey(name))
    if not S.exists(bkey) then S.setRaw(bkey, raw) end
    local okConv, doc = pcall(M.convert, decoded, name, kind)
    if not okConv then return nil, VX.L('mig.err.convert', { err = tostring(doc) }) end
    local okWrite, err = S.write(name, doc)
    if not okWrite then return nil, err end
    VX.Log.info('Legacy-Karte "%s" (%s) automatisch auf v2 konvertiert', name, kind)
    return doc
end

function M.importLegacy(decoded, defaultName)
    local kind = M.detect(decoded)
    if kind == 'backup' then
        local docs, warnings = {}, {}
        for name, db in pairs(decoded) do
            local k = detectSingle(db)
            if k == 'v2' then
                docs[name] = db
            elseif k == 'v1a' or k == 'v1b' then
                local doc, w = M.convert(db, name, k)
                docs[name] = doc
                for _, msg in ipairs(w) do warnings[#warnings + 1] = name .. ': ' .. msg end
            else
                warnings[#warnings + 1] = VX.L('mig.warn.unknownFormatSkipped', { name = tostring(name) })
            end
        end
        return docs, warnings
    elseif kind == 'v1a' or kind == 'v1b' then
        local doc, warnings = M.convert(decoded, defaultName, kind)
        return { [defaultName] = doc }, warnings
    elseif kind == 'v2' then
        return { [defaultName] = decoded }, {}
    end
    return {}, { VX.L('mig.err.unknownFormat') }
end

function M.importExternalOnce()
    local S, K = VX.Storage, VX.Const.Kvp
    if S.exists(K.LEGACY_IMPORTED) then return 0 end
    if type(StartFindExternalKvp) ~= 'function' or type(GetExternalKvpString) ~= 'function' then
        return 0
    end
    local imported = 0
    for _, res in ipairs(Config.LegacyResources or {}) do
        if type(res) == 'string' and res ~= '' and res ~= VX.Resource then
            local handle = StartFindExternalKvp(res, K.DB_PREFIX)
            if handle and handle ~= -1 then
                local keys = {}
                while true do
                    local key = FindKvp(handle)
                    if not key then break end
                    keys[#keys + 1] = key
                end
                EndFindKvp(handle)
                for _, key in ipairs(keys) do
                    local name = key:sub(#K.DB_PREFIX + 1)
                    if name ~= '' and not S.exists(key) then
                        local raw = GetExternalKvpString(res, key)
                        if type(raw) == 'string' and raw ~= '' then
                            local decoded, derr = VX.Schema.decode(raw)
                            if decoded then
                                local ok
                                if decoded.v == VX.Schema.VERSION then
                                    ok = S.write(name, decoded)
                                else
                                    ok = M.convertOnDemand(name, raw, decoded) ~= nil
                                end
                                if ok then imported = imported + 1 end
                            else
                                VX.Log.warn('Erststart-Import %s/%s übersprungen: %s', res, name, tostring(derr))
                            end
                        end
                    end
                end
            end
            if not S.exists(K.FAVOURITES) then
                local fav = GetExternalKvpString(res, K.FAVOURITES)
                if type(fav) == 'string' and fav ~= '' then S.setRaw(K.FAVOURITES, fav) end
            end
        end
    end
    S.setRaw(K.LEGACY_IMPORTED, '1')
    if imported > 0 then VX.Log.info('%d Karte(n) beim Erststart aus Alt-Ressourcen übernommen', imported) end
    return imported
end

VX.Migration = M
