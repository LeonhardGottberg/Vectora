local M = {}

local undo, redo = {}, {}
local activeTx = nil
local applying = false
local onAppliedCb = nil

function M.onApplied(fn) onAppliedCb = fn end

local function depth()
    local d = tonumber(Config.History and Config.History.Depth)
    if not d or d <= 0 then return nil end
    return math.floor(d)
end

local function copy(t) return VX.Util.deepCopy(t) end

local function snap(id)
    local R = VX.Registry
    local e = R.entry(id)
    if not e then return nil end
    R.refreshOne(id)
    return { def = copy(e.def), ymap = e.ymap, index = R.indexOf(id), handle = e.handle }
end

local function snapWorld(handle)
    local t = DoesEntityExist(handle) and VX.Transform.read(handle) or nil
    if not t then return nil end
    return { pos = { x = t.pos.x, y = t.pos.y, z = t.pos.z }, quat = { x = t.quat.x, y = t.quat.y, z = t.quat.z, w = t.quat.w } }
end

local function sameWorld(handle, hash)
    return DoesEntityExist(handle) and (hash == nil or GetEntityModel(handle) == hash)
end

local function sig(v)
    local tv = type(v)
    if tv == 'number' then
        local s = ('%.4f'):format(v)
        return s == '-0.0000' and '0.0000' or s
    elseif tv == 'table' then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. '=' .. sig(v[k]) end
        return '{' .. table.concat(parts, ',') .. '}'
    end
    return tostring(v)
end

local function sameSnap(a, b)
    if a == nil or b == nil then return a == b end
    return a.ymap == b.ymap and sig(a.def) == sig(b.def)
end

local function capture(x)
    local tx = activeTx
    if not tx then return end
    local R = VX.Registry
    local id = type(x) == 'string' and x or (type(x) == 'number' and R.idOf(x)) or nil
    if id then
        if tx.before[id] ~= nil then return end
        tx.before[id] = snap(id) or false
        tx.order[#tx.order + 1] = id
    elseif type(x) == 'number' and x ~= 0 and DoesEntityExist(x) then
        local wkey = 'w' .. x
        if tx.before[wkey] ~= nil then return end
        tx.before[wkey] = { world = true, handle = x, hash = GetEntityModel(x), t = snapWorld(x) }
        tx.order[#tx.order + 1] = wkey
    end
end

function M.onWillChange(id)
    if not applying then capture(id) end
end

function M.onAdd(id)
    local tx = activeTx
    if tx and not applying and tx.before[id] == nil then
        tx.before[id] = false
        tx.order[#tx.order + 1] = id
    end
end

function M.begin(label, targets, opts)
    if applying then return nil end
    if activeTx then
        activeTx.depth = activeTx.depth + 1
    else
        activeTx = { label = label, before = {}, order = {}, depth = 1, keep = opts and opts.keep == true }
    end
    for _, x in ipairs(targets or {}) do capture(x) end
    return activeTx
end

local function push(step)
    undo[#undo + 1] = step
    local max = depth()
    if max then
        while #undo > max do table.remove(undo, 1) end
    end
    redo = {}
end

function M.commit(token)
    if not token or activeTx ~= token then return false end
    token.depth = token.depth - 1
    if token.depth > 0 then return false end
    activeTx = nil
    local R = VX.Registry
    local changes, ymaps = {}, {}
    for _, k in ipairs(token.order) do
        local b = token.before[k]
        if type(b) == 'table' and b.world then
            local after = sameWorld(b.handle, b.hash) and snapWorld(b.handle) or nil
            if b.t and after and sig(b.t) ~= sig(after) then
                changes[#changes + 1] = { world = true, handle = b.handle, hash = b.hash, before = b.t, after = after }
            end
        else
            local before = b or nil
            local after = R.entry(k) and snap(k) or nil
            if not sameSnap(before, after) then
                changes[#changes + 1] = { id = k, before = before, after = after, keep = token.keep }
                if before then ymaps[before.ymap or ''] = true end
                if after then ymaps[after.ymap or ''] = true end
            end
        end
    end
    if #changes == 0 then return false end
    push({ label = token.label, changes = changes, ymaps = ymaps })
    return true
end

function M.abort(token)
    if not token or activeTx ~= token then return end
    token.depth = token.depth - 1
    if token.depth <= 0 then activeTx = nil end
end

local function runWith(opts, label, targets, fn, ...)
    local token = M.begin(label, targets, opts)
    local res = table.pack(pcall(fn, ...))
    if token then
        if res[1] then M.commit(token) else M.abort(token) end
    end
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end

function M.run(label, targets, fn, ...) return runWith(nil, label, targets, fn, ...) end
function M.runKeep(label, targets, fn, ...) return runWith({ keep = true }, label, targets, fn, ...) end

local function v3(a) return { x = a[1] or a.x or 0.0, y = a[2] or a.y or 0.0, z = a[3] or a.z or 0.0 } end
local function quatOf(def)
    if def.quat then return VX.Math.quatFromArray(def.quat) end
    local r = def.rot or { 0, 0, 0 }
    return VX.Math.eulerToQuat(r[1] or 0, r[2] or 0, r[3] or 0)
end

local function needsRespawn(entry, td)
    local cd = entry.def
    if not entry.exists then return true end
    if cd.kind ~= td.kind or (cd.hash and td.hash and cd.hash ~= td.hash) or (cd.model ~= td.model and td.model) then return true end
    return false
end

local function applyState(h, cd, td)
    local cs, ts = cd.state or {}, td.state or {}
    local P = VX.Const.Physics
    if ts.physics and ts.physics ~= cs.physics then VX.Physics.applyUnchecked(h, ts.physics) end
    local col = ts.collision ~= false
    if col ~= (cs.collision ~= false) or (ts.physics and ts.physics ~= cs.physics) then
        if not (col == false and ts.physics == P.DYNAMIC) then VX.Natives.SetEntityCollision(h, col, true) end
    end
    if (ts.visible ~= false) ~= (cs.visible ~= false) then SetEntityVisible(h, ts.visible ~= false) end
    if (ts.invincible == true) ~= (cs.invincible == true) then SetEntityInvincible(h, ts.invincible == true) end
end

local function create(c, target, map, errors)
    local R = VX.Registry
    if VX.Ymaps and target.ymap and not VX.Ymaps.get(target.ymap) then return nil end
    if c.keep and target.handle and DoesEntityExist(target.handle) and not R.idOf(target.handle) then
        R.add(target.handle, copy(target.def), target.ymap, { id = c.id, index = target.index })
        return target.handle
    end
    local h, err = VX.Spawn.fromDef(copy(target.def), { ymap = target.ymap, id = c.id, index = target.index, skipChecks = true })
    if not h then errors[#errors + 1] = tostring(err); return nil end
    R.setDef(c.id, copy(target.def))
    if target.handle and target.handle ~= h then map[target.handle] = h end
    target.handle = h
    return h
end

local function respawn(entry, target, map, errors)
    local R = VX.Registry
    local old = entry.handle
    local h, err = VX.Spawn.fromDef(copy(target.def), { register = false, skipChecks = true })
    if not h then errors[#errors + 1] = tostring(err); return nil end
    if old and old ~= h then VX.Spawn.despawn(old, entry.def.kind) end
    R.rebind(entry.id, h)
    if target.ymap and entry.ymap ~= target.ymap then R.setYmap(entry.id, target.ymap) end
    R.setDef(entry.id, copy(target.def))
    if old and old ~= h then map[old] = h end
    target.handle = h
    return h
end

local function modify(entry, target, map, errors)
    local R = VX.Registry
    if needsRespawn(entry, target.def) then return respawn(entry, target, map, errors) end
    local h, cd, td = entry.handle, entry.def, target.def
    if DoesEntityExist(h) then
        if not VX.Async.awaitControl(h) then
            errors[#errors + 1] = VX.L('err.noControl')
            return nil
        end
        if target.ymap and entry.ymap ~= target.ymap then R.setYmap(entry.id, target.ymap) end
        applyState(h, cd, td)
        VX.Transform.writeNow(h, v3(td.pos), quatOf(td))
    elseif target.ymap and entry.ymap ~= target.ymap then
        R.setYmap(entry.id, target.ymap)
    end
    R.setDef(entry.id, copy(td))
    return h
end

local function applyStep(step, side)
    local R = VX.Registry
    local creates, mods, removes, worlds = {}, {}, {}, {}
    for _, c in ipairs(step.changes) do
        if c.world then
            worlds[#worlds + 1] = c
        else
            local target, entry = c[side], R.entry(c.id)
            if target and not entry then creates[#creates + 1] = c
            elseif target and entry then mods[#mods + 1] = c
            elseif entry then removes[#removes + 1] = c end
        end
    end
    local map, errors = {}, {}
    table.sort(creates, function(a, b) return (a[side].index or 0) < (b[side].index or 0) end)
    for _, c in ipairs(creates) do create(c, c[side], map, errors) end
    for _, c in ipairs(mods) do modify(R.entry(c.id), c[side], map, errors) end
    table.sort(removes, function(a, b) return (R.indexOf(a.id) or 0) > (R.indexOf(b.id) or 0) end)
    for _, c in ipairs(removes) do
        local e = R.entry(c.id)
        if e then R.remove(c.id, { despawn = not c.keep }) end
    end
    for _, c in ipairs(worlds) do
        local t = c[side]
        if t and sameWorld(c.handle, c.hash) then
            if VX.Async.awaitControl(c.handle) then
                VX.Transform.writeNow(c.handle, t.pos, t.quat)
            else
                errors[#errors + 1] = VX.L('err.noControl')
            end
        elseif t then
            errors[#errors + 1] = VX.L('hist.err.worldGone', { handle = tostring(c.handle) })
        end
    end
    return map, errors
end

local function entryAlive(entry)
    return entry ~= nil and entry.exists ~= false and DoesEntityExist(entry.handle)
end

local function checkStepPerms(step, side)
    local R, P = VX.Registry, VX.Perms
    local netCreated = 0
    for _, c in ipairs(step.changes) do
        local node
        if c.world then
            if DoesEntityExist(c.handle) then node = P.scopeNode(c.handle, 'modify') end
        else
            local target, entry = c[side], R.entry(c.id)
            if target and not entry then
                netCreated = netCreated + 1
                if not c.keep then
                    local ok, perm = P.canSpawn(target.def)
                    if not ok then return false, VX.L('err.noPermission', { perm = perm }) end
                end
            elseif not target and entry then
                netCreated = netCreated - 1
                if entryAlive(entry) then
                    node = P.scopeNode(entry.handle, c.keep and 'modify' or 'delete')
                end
            elseif entryAlive(entry) then
                node = P.scopeNode(entry.handle, 'modify')
            end
        end
        if node and not P.has(node) then
            return false, VX.L('err.noPermission', { perm = node })
        end
    end
    local max = P.maxEntities()
    if max ~= nil and netCreated > 0 and R.count() + netCreated > max then
        return false, VX.L('err.entityLimit')
    end
    return true
end

local function blocked()
    if applying or activeTx ~= nil then return true end
    if VX.Gizmo and VX.Gizmo.isDragging and VX.Gizmo.isDragging() then return true end
    return false
end

local function notifyApplied(info)
    if onAppliedCb then
        local ok, err = pcall(onAppliedCb, info)
        if not ok then VX.Log.error('Verlauf-Callback: %s', tostring(err)) end
    end
end

local function run(dir)
    local from, to = dir == 'undo' and undo or redo, dir == 'undo' and redo or undo
    if #from == 0 then return false, VX.L(dir == 'undo' and 'hist.err.noUndo' or 'hist.err.noRedo') end
    if blocked() then return false, VX.L('hist.err.busy') end
    local side = dir == 'undo' and 'before' or 'after'
    local step = from[#from]
    local okPerm, errPerm = checkStepPerms(step, side)
    if not okPerm then return false, errPerm end
    applying = true
    CreateThread(function()
        local ok, map, errors = pcall(applyStep, step, side)
        if ok then
            table.remove(from)
            to[#to + 1] = step
        else
            VX.Log.error('Verlauf %s: %s', dir, tostring(map))
            errors, map = { tostring(map) }, {}
        end
        applying = false
        notifyApplied({ dir = dir, label = step.label, map = map or {}, errors = errors or {} })
    end)
    return true
end

function M.undo() return run('undo') end
function M.redo() return run('redo') end

function M.dropYmap(ymapId)
    local function filter(list)
        local out = {}
        for _, s in ipairs(list) do if not s.ymaps[ymapId] then out[#out + 1] = s end end
        return out
    end
    undo, redo = filter(undo), filter(redo)
end

function M.clear()
    undo, redo, activeTx = {}, {}, nil
end

function M.hud()
    local u, r = undo[#undo], redo[#redo]
    return {
        undo = #undo, redo = #redo, busy = applying,
        undoText = u and VX.L(u.label) or nil, redoText = r and VX.L(r.label) or nil,
    }
end

VX.History = M
