VX = VX or {}

VX.Version  = '2.0.0'
VX.Resource = GetCurrentResourceName()
VX.IsServer = IsDuplicityVersion()

local LEVELS <const> = { debug = 1, info = 2, warn = 3, error = 4 }
local PREFIX <const> = {
    debug = '^5[vectora:debug]^7',
    info  = '^2[vectora]^7',
    warn  = '^3[vectora:warn]^7',
    error = '^1[vectora:error]^7',
}

VX.Log = {}

local function emit(level, fmt, ...)
    local cfg = Config and Config.LogLevel or 'info'
    if LEVELS[level] < (LEVELS[cfg] or 2) then return end
    local ok, msg = pcall(string.format, fmt, ...)
    print(('%s %s'):format(PREFIX[level], ok and msg or tostring(fmt)))
end

function VX.Log.debug(fmt, ...) emit('debug', fmt, ...) end
function VX.Log.info(fmt, ...)  emit('info',  fmt, ...) end
function VX.Log.warn(fmt, ...)  emit('warn',  fmt, ...) end
function VX.Log.error(fmt, ...) emit('error', fmt, ...) end

VX.Util = {}

function VX.Util.deepCopy(t)
    if type(t) ~= 'table' then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = VX.Util.deepCopy(v) end
    return r
end

function VX.Util.getPath(t, path)
    if type(t) ~= 'table' or type(path) ~= 'string' or path == '' then return nil end
    local node = t
    for part in path:gmatch('[^%.]+') do
        if type(node) ~= 'table' then return nil end
        node = node[part]
    end
    return node
end

function VX.Util.setPath(t, path, value)
    if type(t) ~= 'table' or type(path) ~= 'string' or path == '' then return end
    local node, last = t, nil
    for part in path:gmatch('[^%.]+') do
        if last then
            node[last] = node[last] or {}
            node = node[last]
        end
        last = part
    end
    if last ~= nil then node[last] = value end
end

function VX.Util.trim(s)
    return (type(s) == 'string') and s:match('^%s*(.-)%s*$') or s
end
