local M = {}

local K <const> = VX.Const.Kvp

function M.keys(prefix)
    local out = {}
    local handle = StartFindKvp(prefix or '')
    if handle == -1 or handle == nil then return out end
    while true do
        local key = FindKvp(handle)
        if not key then break end
        out[#out + 1] = key
    end
    EndFindKvp(handle)
    table.sort(out)
    return out
end

function M.getRaw(key)
    return GetResourceKvpString(key)
end

function M.setRaw(key, value)
    SetResourceKvp(key, value)
    return true
end

function M.deleteRaw(key)
    DeleteResourceKvp(key)
    return true
end

function M.exists(key)
    return GetResourceKvpString(key) ~= nil
end

function M.dbKey(name) return K.DB_PREFIX .. name end
function M.backupKey(dbKey) return K.BACKUP_PREFIX .. dbKey end

function M.list()
    local names = {}
    for _, key in ipairs(M.keys(K.DB_PREFIX)) do
        names[#names + 1] = key:sub(#K.DB_PREFIX + 1)
    end
    return names
end

function M.read(name)
    local raw = M.getRaw(M.dbKey(name))
    if raw == nil then return nil, VX.L('err.mapMissing', { name = tostring(name) }) end
    local doc, err = VX.Schema.decode(raw)
    if not doc then return nil, VX.L('err.mapCorrupt', { name = tostring(name), err = tostring(err) }) end
    if doc.v ~= VX.Schema.VERSION then
        return VX.Migration.convertOnDemand(name, raw, doc)
    end
    VX.Schema.stripLegacy(doc)
    return doc
end

function M.write(name, doc)
    if type(name) ~= 'string' or name == '' or name:find('[%c]') then
        return false, VX.L('err.invalidName')
    end
    doc.name = name
    doc.updated = (os and os.time) and os.time() or doc.updated
    local ok, errors = VX.Schema.validate(doc)
    if not ok then return false, VX.L('err.validation', { details = table.concat(errors, '; ') }) end
    M.setRaw(M.dbKey(name), VX.Schema.encode(doc))
    return true
end

function M.delete(name)
    return M.deleteRaw(M.dbKey(name))
end

function M.backupAll()
    local all = {}
    for _, name in ipairs(M.list()) do
        local raw = M.getRaw(M.dbKey(name))
        local doc = raw and VX.Schema.decode(raw)
        if doc then all[name] = doc end
    end
    if next(all) == nil then return '{}' end
    return json.encode(all)
end

local function readJson(key, default)
    local raw = M.getRaw(key)
    if not raw then return default end
    local ok, v = pcall(json.decode, raw)
    if ok and v ~= nil then return v end
    return default
end

function M.favourites() return readJson(K.FAVOURITES, nil) end
function M.saveFavourites(t) return M.setRaw(K.FAVOURITES, json.encode(t or {})) end

function M.settings() return readJson(K.SETTINGS, {}) end
function M.saveSettings(t) return M.setRaw(K.SETTINGS, json.encode(t or {})) end

VX.Storage = M
