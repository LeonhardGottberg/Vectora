local M = {}

local SPAWN_LISTS <const> = {
    object = 'objects', customObject = 'customObjects', propset = 'propsets', plantYFT = 'plantYFTs',
}

local lists, sets, byHash = {}, {}, {}
local plantsLower = {}
local loaded = false

local function readJson(file)
    local raw = LoadResourceFile(VX.Resource, 'data/' .. file .. '.json')
    if not raw then
        VX.Log.warn('Katalog data/%s.json fehlt', file)
        return nil
    end
    local ok, v = pcall(json.decode, raw)
    if not ok then
        VX.Log.error('Katalog data/%s.json defekt: %s', file, tostring(v))
        return nil
    end
    return v
end

function M.load()
    if loaded then return end
    for kind, file in pairs(SPAWN_LISTS) do
        local l = readJson(file) or {}
        lists[kind] = l
        local s = {}
        for _, name in ipairs(l) do
            s[name] = true
            local h = GetHashKey(name)
            byHash[h] = byHash[h] or name
        end
        sets[kind] = s
    end
    for _, name in ipairs(lists.customObject or {}) do
        sets.object[name] = true
    end
    plantsLower = {}
    for _, name in ipairs(lists.plantYFT or {}) do plantsLower[name:lower()] = true end
    loaded = true
    VX.Log.info('Kataloge geladen: %d Objekte, %d eigene Objekte, %d Pflanzen, %d Propsets',
        #lists.object, #lists.customObject, #lists.plantYFT, #lists.propset)
end

function M.remember(name)
    if type(name) == 'string' and name ~= '' then
        local h = GetHashKey(name)
        byHash[h] = byHash[h] or name
    end
end

function M.isPlant(name)
    return type(name) == 'string' and plantsLower[name:lower()] == true
end

function M.modelName(hash)
    return byHash[hash]
end

function M.isAllowed(kind, name)
    local s = sets[kind]
    return s ~= nil and s[name] == true
end

VX.Catalog = M
