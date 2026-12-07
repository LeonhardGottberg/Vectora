local M = {}

local packs = {}
local order = {}
local current = nil
local merged = {}
local onChangeCb = nil

local function load(id)
    local raw = LoadResourceFile(VX.Resource, ('locales/%s.json'):format(id))
    if not raw then
        VX.Log.warn('Sprachdatei locales/%s.json fehlt', id)
        return nil
    end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' or type(data.strings) ~= 'table' then
        VX.Log.error('Sprachdatei locales/%s.json ist kein gültiges JSON (%s)', id, tostring(data))
        return nil
    end
    return {
        id = id,
        code = type(data.code) == 'string' and data.code ~= '' and data.code or id:upper(),
        name = type(data.name) == 'string' and data.name or id,
        strings = data.strings,
    }
end

local function rebuild()
    merged = {}
    local base = packs[Config.DefaultLanguage]
    if base then for k, v in pairs(base.strings) do merged[k] = v end end
    if packs[current] then for k, v in pairs(packs[current].strings) do merged[k] = v end end
end

function M.init()
    packs, order = {}, {}
    for _, id in ipairs(Config.Languages or { 'en' }) do
        local p = load(id)
        if p then packs[id] = p; order[#order + 1] = id end
    end
    local saved = VX.Storage and VX.Storage.settings().language
    if saved and packs[saved] then current = saved
    elseif packs[Config.DefaultLanguage] then current = Config.DefaultLanguage
    else current = order[1] end
    rebuild()
    VX.Log.info('Sprache: %s (%d verfügbar)', tostring(current), #order)
end

function M.t(key, params)
    local s = merged[key] or key
    if params then
        s = s:gsub('{([%w_]+)}', function(n)
            local v = params[n]
            if v == nil then return '{' .. n .. '}' end
            return tostring(v)
        end)
    end
    return s
end

function M.list()
    local out = {}
    for _, id in ipairs(order) do out[#out + 1] = { id = id, code = packs[id].code, name = packs[id].name } end
    return out
end

function M.payload()
    local p = packs[current] or { code = '??', name = '?' }
    return { id = current, code = p.code, name = p.name, strings = merged, languages = M.list() }
end

function M.onChange(fn) onChangeCb = fn end

function M.set(id)
    if id == nil then
        if #order == 0 then return false, M.t('err.noLanguages') end
        local idx = 1
        for i, v in ipairs(order) do if v == current then idx = i end end
        id = order[idx % #order + 1]
    end
    if not packs[id] then return false, M.t('err.unknownLanguage', { id = tostring(id) }) end
    current = id
    rebuild()
    if VX.Storage then
        local s = VX.Storage.settings()
        s.language = id
        VX.Storage.saveSettings(s)
    end
    if onChangeCb then
        local ok, err = pcall(onChangeCb, id)
        if not ok then VX.Log.error('Sprach-Listener: %s', tostring(err)) end
    end
    return true
end

VX.I18n = M
VX.L = M.t
