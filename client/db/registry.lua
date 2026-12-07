local M = {}

local entries = {}
local byHandle, byId = {}, {}
local seq = 0

local function resolve(x)
    if type(x) == 'string' then return byId[x] end
    return byHandle[x]
end

local function nextId()
    local id
    repeat
        seq = seq + 1
        id = VX.Schema.formatId(seq)
    until not byId[id]
    return id
end

local function targetYmap(ymap)
    if ymap ~= nil then return ymap end
    return VX.Ymaps and VX.Ymaps.active() or nil
end

local function notifyDirty(ymap)
    if VX.Ymaps and ymap then VX.Ymaps.markDirty(ymap) end
end

local function notifyWillChange(id)
    if VX.History then VX.History.onWillChange(id) end
end

function M.add(handle, def, ymap, opts)
    local existing = byHandle[handle]
    if existing then
        notifyWillChange(existing.id)
        existing.def = def
        def.id = existing.id
        notifyDirty(existing.ymap)
        return existing.id
    end
    local id = (opts and type(opts.id) == 'string' and not byId[opts.id]) and opts.id or nextId()
    local idNum = tonumber(id:match('^e(%d+)$') or '')
    if idNum and idNum > seq then seq = idNum end
    def.id = id
    local entry = { id = id, handle = handle, def = def, exists = true, ymap = targetYmap(ymap) }
    local at = opts and tonumber(opts.index)
    if at then
        table.insert(entries, math.max(1, math.min(#entries + 1, math.floor(at))), entry)
    else
        entries[#entries + 1] = entry
    end
    byHandle[handle], byId[id] = entry, entry
    if VX.History then VX.History.onAdd(id) end
    notifyDirty(entry.ymap)
    return id
end

function M.liveDef(handle)
    if not DoesEntityExist(handle) or GetEntityType(handle) ~= 3 then return nil end
    local t = VX.Transform.read(handle)
    if not t then return nil end
    local hash = GetEntityModel(handle)
    local N = VX.Natives
    return {
        kind = VX.Const.Kind.OBJECT, hash = hash, model = VX.Catalog.modelName(hash),
        pos = { t.pos.x, t.pos.y, t.pos.z }, rot = t.rot, quat = { t.quat.x, t.quat.y, t.quat.z, t.quat.w },
        state = {
            physics = N.IsEntityFrozen(handle) and VX.Const.Physics.STATIC or VX.Const.Physics.DYNAMIC,
            collision = not N.GetEntityCollisionDisabled(handle),
            visible = IsEntityVisible(handle),
        },
    }
end

function M.adopt(handle)
    if byHandle[handle] then return byHandle[handle].id end
    if not DoesEntityExist(handle) then return nil, VX.L('err.entityMissing') end
    if GetEntityType(handle) ~= 3 then return nil, VX.L('err.onlyObjects') end
    local d = M.liveDef(handle)
    if not d then return nil, VX.L('err.entityMissing') end
    return M.add(handle, d)
end

function M.remove(x, opts)
    local entry = resolve(x)
    if not entry then return false end
    notifyWillChange(entry.id)
    if opts and opts.despawn and entry.exists ~= false then VX.Spawn.despawn(entry.handle, entry.def.kind) end

    for i, e in ipairs(entries) do
        if e == entry then table.remove(entries, i) break end
    end
    if byHandle[entry.handle] == entry then byHandle[entry.handle] = nil end
    byId[entry.id] = nil
    notifyDirty(entry.ymap)
    return true
end

function M.clear(despawn, immediate)
    for i = #entries, 1, -1 do
        local e = entries[i]
        if despawn and e.exists ~= false then VX.Spawn.despawn(e.handle, e.def.kind, immediate) end
    end
    entries, byHandle, byId = {}, {}, {}
    seq = 0
    if VX.Ymaps then VX.Ymaps.onClear() end
    if VX.History then VX.History.clear() end
end

function M.get(x) local e = resolve(x); return e and e.def or nil end
function M.entry(x) return resolve(x) end
function M.ymapOf(x) local e = resolve(x); return e and e.ymap or nil end
function M.handleOf(id) local e = byId[id]; return e and e.handle or nil end
function M.idOf(handle) local e = byHandle[handle]; return e and e.id or nil end
function M.count() return #entries end

function M.indexOf(x)
    local entry = resolve(x)
    if not entry then return nil end
    for i, e in ipairs(entries) do if e == entry then return i end end
end

function M.entries() return entries end

function M.entriesOf(ymap)
    local out = {}
    for _, e in ipairs(entries) do if e.ymap == ymap then out[#out + 1] = e end end
    return out
end

function M.countOf(ymap)
    local n = 0
    for _, e in ipairs(entries) do if e.ymap == ymap then n = n + 1 end end
    return n
end

function M.setYmap(x, ymap)
    local e = resolve(x)
    if not e or e.ymap == ymap then return false end
    notifyWillChange(e.id)
    local from = e.ymap
    e.ymap = ymap
    notifyDirty(from)
    notifyDirty(ymap)
    return true
end

function M.setDef(x, def)
    local e = resolve(x)
    if not e or type(def) ~= 'table' then return false end
    notifyWillChange(e.id)
    def.id = e.id
    e.def = def
    notifyDirty(e.ymap)
    return true
end

function M.touch(x)
    local e = resolve(x)
    if not e then return end
    M.refreshOne(e.id)
    if VX.Gizmo and VX.Gizmo.invalidate and e.handle and VX.Gizmo.contains(e.handle) then
        VX.Gizmo.invalidate()
    end
    notifyDirty(e.ymap)
end

function M.rebind(x, handle)
    local e = resolve(x)
    if not e or not handle or (byHandle[handle] and byHandle[handle] ~= e) then return false end
    if byHandle[e.handle] == e then byHandle[e.handle] = nil end
    e.handle, e.exists = handle, true
    byHandle[handle] = e
    notifyDirty(e.ymap)
    return true
end

local function unbind(e)
    e.exists = false
    if byHandle[e.handle] == e then byHandle[e.handle] = nil end
end

local function refreshEntry(e)
    if e.exists == false then return false end
    if not DoesEntityExist(e.handle) then
        unbind(e)
        return false
    end
    e.exists = true
    local t = VX.Transform.read(e.handle)
    if not t then return false end
    e.def.pos = { t.pos.x, t.pos.y, t.pos.z }
    e.def.rot = { t.rot[1], t.rot[2], t.rot[3] }
    e.def.quat = { t.quat.x, t.quat.y, t.quat.z, t.quat.w }
    return true
end

function M.refreshOne(x)
    local e = resolve(x)
    if not e then return false end
    return refreshEntry(e)
end

function M.canDrift(e)
    local d = e.def
    return (d.state and d.state.physics or 'static') ~= 'static'
end

function M.refreshMoving()
    for _, e in ipairs(entries) do
        if e.exists ~= false then
            if M.canDrift(e) or not DoesEntityExist(e.handle) then refreshEntry(e) end
        end
    end
end

function M.refresh(ymap)
    for _, e in ipairs(entries) do
        if ymap == nil or e.ymap == ymap then refreshEntry(e) end
    end
end

VX.Registry = M
