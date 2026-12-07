local M = {}

local focus = { has = false, cursor = false }
M.handlers = {}

function M.send(type, payload)
    SendNUIMessage({ type = type, payload = payload })
end

function M.focus(has, cursor)
    focus.has, focus.cursor = has == true, (cursor ~= false) and has == true
    SetNuiFocus(focus.has, focus.cursor)
end

function M.hasFocus() return focus.has end

local function normalize(r1, r2)
    if r1 == false or (r1 == nil and r2 ~= nil) then return { ok = false, error = tostring(r2 or VX.L('err.unknown')) } end
    if type(r1) == 'table' and r1.ok ~= nil then return r1 end
    if r1 == true or r1 == nil then return { ok = true } end
    return { ok = true, data = r1 }
end

function M.handle(data, key)
    local h = tonumber(data and data[key or 'handle'])
    if h and h ~= 0 then return math.floor(h) end
    return nil
end

function M.on(name, opts, handler)
    if type(opts) == 'function' then handler, opts = opts, {} end
    opts = opts or {}
    local wrapped = function(data)
        data = type(data) == 'table' and data or {}
        local nodes = {}
        for _, p in ipairs(type(opts.perm) == 'table' and opts.perm or (opts.perm and { opts.perm } or {})) do
            nodes[#nodes + 1] = p
        end
        local touched
        if opts.modify or opts.exists then
            local key = type(opts.modify) == 'string' and opts.modify or 'handle'
            local h = M.handle(data, key)
            if not h or not DoesEntityExist(h) then return { ok = false, error = VX.L('err.entityMissing') } end
            if GetEntityType(h) ~= 3 then return { ok = false, error = VX.L('err.onlyObjects') } end
            if opts.modify then
                nodes[#nodes + 1] = VX.Perms.scopeNode(h, 'modify')
                touched = h
            end
        end
        for i, n in ipairs(nodes) do
            if not VX.Perms.has(n) then
                return { ok = false, error = 'forbidden: ' .. ((touched and i == #nodes) and 'modify' or n) }
            end
        end
        local res
        if opts.history and VX.History then
            local targets
            if opts.historyTargets then targets = opts.historyTargets(data) or {}
            else local h = M.handle(data); targets = h and { h } or {} end
            local run = opts.historyKeep and VX.History.runKeep or VX.History.run
            res = normalize(run(opts.history, targets, handler, data))
        else
            res = normalize(handler(data))
        end
        if touched and not opts.noTouch and res.ok and VX.Registry then VX.Registry.touch(touched) end
        return res
    end
    M.handlers[name] = wrapped
    RegisterNUICallback(name, function(data, cb)
        VX.Log.debug('nui %s %s', name, tostring(data and data.handle or ''))
        local ok, res = pcall(wrapped, data)
        if not ok then
            VX.Log.error('NUI-Callback %s: %s', name, tostring(res))
            res = { ok = false, error = VX.L('err.internal', { err = tostring(res) }) }
        end
        cb(res)
    end)
end

VX.Nui = M
