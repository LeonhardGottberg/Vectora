local M = {}

local DRIFT2 <const> = 0.0001

local ymaps = {}
local byId = {}
local seq = 0
local activeId = nil
local pending = nil
local lastCheck = 0

local function now() return GetGameTimer and GetGameTimer() or 0 end
local trim = VX.Util.trim

function M.validName(name)
    return type(name) == 'string' and name:match('%S') ~= nil and #name <= 64 and not name:find('[%c]')
end

function M.findByName(name)
    for _, y in ipairs(ymaps) do if y.name == name then return y end end
end

local function stored(name)
    return VX.Storage.exists(VX.Storage.dbKey(name))
end

function M.nameFree(name, exceptId)
    if not M.validName(name) then return false, VX.L('ymap.err.invalidName') end
    local open = M.findByName(name)
    if open and open.id ~= exceptId then return false, VX.L('ymap.err.alreadyOpen', { name = name }) end
    if not open and stored(name) then return false, VX.L('ymap.err.nameTaken', { name = name }) end
    return true
end

function M.active() return activeId end
function M.get(id) return byId[id] end
function M.all() return ymaps end
function M.count() return #ymaps end

function M.activeName()
    local y = activeId and byId[activeId]
    return y and y.name or nil
end

function M.isOpen(name) return M.findByName(name) ~= nil end

local function newContainer(name)
    seq = seq + 1
    local y = { id = ('y%d'):format(seq), name = name, expanded = true, dirty = false, carry = {},
        loading = false, error = nil, savedAt = nil }
    ymaps[#ymaps + 1] = y
    byId[y.id] = y
    return y
end

local function drop(y)
    for i, x in ipairs(ymaps) do if x == y then table.remove(ymaps, i) break end end
    byId[y.id] = nil
    if activeId == y.id then
        activeId = ymaps[1] and ymaps[1].id or nil
    end
end

function M.onClear()
    ymaps, byId, activeId, pending = {}, {}, nil, nil
end

function M.toDoc(id)
    local y = byId[id]
    if not y then return nil end
    VX.Registry.refresh(id)
    local doc = VX.Schema.newDoc(y.name)
    local used = {}
    for _, e in ipairs(VX.Registry.entriesOf(id)) do
        local d = VX.Util.deepCopy(e.def)
        doc.entities[#doc.entities + 1] = d
        used[d.id] = true
    end
    if #y.carry > 0 then
        local maxN = 0
        for i in pairs(used) do
            local n = tonumber(i:match('^e(%d+)$') or '')
            if n and n > maxN then maxN = n end
        end
        for _, c in ipairs(y.carry) do
            local d = VX.Util.deepCopy(c)
            maxN = maxN + 1
            d.id = VX.Schema.formatId(maxN)
            doc.entities[#doc.entities + 1] = d
        end
    end
    VX.Schema.stripLegacy(doc)
    doc.deleted = {}
    return doc
end

function M.save(id, force)
    local y = byId[id]
    if not y then return false, VX.L('ymap.err.unknown') end
    if y.loading then return false, VX.L('ymap.err.loading', { name = y.name }) end
    if not force and not y.dirty then return true end
    local doc = M.toDoc(id)
    VX.Log.debug('ymap save %s (%d)', y.name, #doc.entities)
    local ok, err = VX.Storage.write(y.name, doc)
    if not ok then
        if y.error ~= err then
            VX.Log.error('YMAP %s konnte nicht gespeichert werden: %s', y.name, tostring(err))
            VX.Nui.send('notify', { level = 'error', text = VX.L('ymap.err.saveFailed', { name = y.name, err = tostring(err) }) })
        end
        y.error = err
        y.dirty = true
        return false, err
    end
    y.dirty, y.error, y.savedAt = false, nil, now()
    return true
end

function M.flushAll()
    for _, y in ipairs(ymaps) do M.save(y.id) end
end

function M.markDirty(id)
    local y = id and byId[id]
    if y and not y.loading then y.dirty = true end
end

local function drifted(y)
    local R = VX.Registry
    for _, e in ipairs(R.entriesOf(y.id)) do
        if e.exists ~= false and R.canDrift(e) then
            local p = e.def.pos
            if not DoesEntityExist(e.handle) then return true end
            local c = GetEntityCoords(e.handle, false, true)
            if not p or (c.x - p[1]) ^ 2 + (c.y - p[2]) ^ 2 + (c.z - p[3]) ^ 2 > DRIFT2 then return true end
        end
    end
    return false
end

function M.maintain()
    if VX.Brush and VX.Brush.isPainting() then return end
    local t = now()
    local check = t - lastCheck >= Config.Ymaps.CheckIntervalMs
    if check then lastCheck = t end
    for _, y in ipairs(ymaps) do
        if not y.loading then
            if not y.dirty and check and drifted(y) then y.dirty = true end
            if y.dirty then M.save(y.id) end
        end
    end
end

function M.create(name)
    name = trim(name)
    local free, why = M.nameFree(name)
    if not free then return nil, why end
    local y = newContainer(name)
    local ok, err = M.save(y.id, true)
    if not ok then drop(y); return nil, err end
    activeId = y.id
    VX.Log.info('YMAP angelegt: %s', name)
    return y
end

function M.setActive(id)
    if not byId[id] then return false, VX.L('ymap.err.unknown') end
    activeId = id
    return true
end

function M.setExpanded(id, on)
    local y = byId[id]
    if not y then return false, VX.L('ymap.err.unknown') end
    y.expanded = on == true
    return true
end

function M.rename(id, name)
    local y = byId[id]
    if not y then return false, VX.L('ymap.err.unknown') end
    name = trim(name)
    if name == y.name then return true end
    local free, why = M.nameFree(name, id)
    if not free then return false, why end
    local old = y.name
    y.name = name
    local ok, err = M.save(id, true)
    if not ok then y.name = old; return false, err end
    VX.Storage.delete(old)
    VX.Log.info('YMAP umbenannt: %s -> %s', old, name)
    return true
end

function M.close(id)
    local y = byId[id]
    if not y then return false, VX.L('ymap.err.unknown') end
    if y.loading then return false, VX.L('ymap.err.loading', { name = y.name }) end
    local ok, err = M.save(id)
    if not ok then return false, VX.L('ymap.err.closeUnsaved', { name = y.name, err = tostring(err) }) end
    VX.Log.debug('ymap close %s', y.name)
    local R, N = VX.Registry, VX.Natives
    local list = R.entriesOf(id)
    local need = {}
    for _, e in ipairs(list) do
        if e.exists ~= false and e.def.kind ~= 'pickup'
            and DoesEntityExist(e.handle) and NetworkGetEntityIsNetworked(e.handle)
            and not N.NetworkHasControlOfEntity(e.handle) then
            need[#need + 1] = e.handle
        end
    end
    if #need > 0 then
        VX.Async.waitFor(function()
            local left = 0
            for _, h in ipairs(need) do
                if DoesEntityExist(h) and not N.NetworkHasControlOfEntity(h) then
                    N.NetworkRequestControlOfEntity(h)
                    left = left + 1
                end
            end
            return left == 0
        end, Config.Physics.ControlTimeoutMs)
    end
    local stuck = 0
    for _, h in ipairs(need) do
        if DoesEntityExist(h) and not N.NetworkHasControlOfEntity(h) then stuck = stuck + 1 end
    end
    if stuck > 0 then return false, VX.L('ymap.err.closeNoControl', { name = y.name, n = stuck }) end
    if VX.Gizmo and VX.Gizmo.isOpen() then
        for _, h in ipairs(VX.Gizmo.entities()) do
            if R.ymapOf(h) == id then VX.Gizmo.close() break end
        end
    end
    local left = 0
    for i = #list, 1, -1 do
        local e = list[i]
        if e.exists ~= false and not VX.Spawn.despawn(e.handle, e.def.kind) then left = left + 1 end
        R.remove(e.id, { despawn = false })
    end
    if left > 0 then VX.Log.warn('YMAP %s: %d Props ließen sich nicht entfernen', y.name, left) end
    drop(y)
    if VX.History then VX.History.dropYmap(id) end
    VX.Log.info('YMAP geschlossen: %s', y.name)
    return true
end

function M.closeAll()
    local ids = {}
    for i = #ymaps, 1, -1 do ids[#ids + 1] = ymaps[i].id end
    local failed = {}
    for _, id in ipairs(ids) do
        if byId[id] then
            local ok, err = M.close(id)
            if not ok then failed[#failed + 1] = err end
        end
    end
    return #failed == 0, failed
end

function M.copyName(name)
    local suffix = Config.Ymaps.CopySuffix
    for n = 1, 999 do
        local tail = suffix .. (n > 1 and tostring(n) or '')
        local candidate = name:sub(1, 64 - #tail) .. tail
        if M.nameFree(candidate) then return candidate end
    end
    return nil
end

function M.open(name, opts)
    opts = opts or {}
    if not M.validName(name) then return nil, VX.L('ymap.err.invalidName') end
    local source = name
    local asCopy = opts.relative == true and opts.asCopy ~= false
    if asCopy then
        name = M.copyName(source)
        if not name then return nil, VX.L('ymap.err.noCopyName', { name = source }) end
    elseif M.isOpen(name) then
        return nil, VX.L('ymap.err.alreadyOpen', { name = name })
    end
    local doc, err = opts.doc, nil
    if not doc then doc, err = VX.Storage.read(source) end
    if not doc then return nil, err end

    local y = newContainer(name)
    activeId = y.id
    VX.Log.debug('ymap open %s (%d)', name, #doc.entities)
    y.loading = true
    local okLoad, report, failedDefs = pcall(VX.Loader.load, doc, {
        relative = opts.relative == true, origin = opts.origin, yaw = opts.yaw, ymap = y.id,
    })
    y.loading = false
    if not okLoad then
        VX.Log.error('YMAP %s laden: %s', name, tostring(report))
        for _, e in ipairs(VX.Registry.entriesOf(y.id)) do VX.Registry.remove(e.id, { despawn = true }) end
        drop(y)
        return nil, VX.L('err.internal', { err = tostring(report) })
    end
    local failedIds = {}
    for _, f in ipairs(report.failed or {}) do failedIds[f.id] = true end
    for _, e in ipairs(doc.entities) do
        if failedIds[e.id] then
            y.carry[#y.carry + 1] = VX.Util.deepCopy((failedDefs and failedDefs[e.id]) or e)
        end
    end
    if opts.relative then
        M.save(y.id, true)
    else
        y.dirty = false
        for _, e in ipairs(doc.entities) do
            if VX.Schema.stripLegacy(e, true) > 0 then y.dirty = true; break end
        end
    end
    report.ymapId = y.id
    report.name = name
    report.copyOf = asCopy and source or nil
    report.carried = #y.carry
    return report
end

function M.moveProps(ids, target)
    if not byId[target] then return nil, VX.L('ymap.err.unknown') end
    local R = VX.Registry
    local order, seen = {}, {}
    for _, id in ipairs(type(ids) == 'table' and ids or {}) do
        if type(id) == 'string' and R.entry(id) and not seen[id] then
            seen[id] = true
            order[#order + 1] = id
        end
    end
    if #order == 0 then return nil, VX.L('ymap.err.nothingToMove') end
    local moved = 0
    for _, id in ipairs(order) do
        if R.setYmap(id, target) then moved = moved + 1 end
    end
    M.flushAll()
    return { moved = moved }
end

function M.require(fn, reason)
    if activeId then fn(); return true end
    pending = { fn = fn, reason = reason }
    VX.Nui.send('requestYmap', { reason = reason })
    VX.Nui.focus(true)
    return false
end

function M.takePending()
    local p = pending
    pending = nil
    return p and p.fn or nil
end

function M.listForNui()
    local out = {}
    for _, y in ipairs(ymaps) do
        out[#out + 1] = {
            id = y.id, name = y.name, expanded = y.expanded, active = (y.id == activeId),
            count = VX.Registry.countOf(y.id) + #y.carry, carried = #y.carry,
            state = y.error and 'error' or (y.dirty and 'pending' or 'saved'), error = y.error,
        }
    end
    return out
end

function M.carriedForNui()
    local out = {}
    for _, y in ipairs(ymaps) do
        for _, c in ipairs(y.carry) do
            out[#out + 1] = {
                id = c.id, ymapId = y.id, carried = true, exists = false, kind = c.kind,
                model = c.model or (VX.Catalog and VX.Catalog.modelName(c.hash)) or tostring(c.hash),
                pos = c.pos, rot = c.rot, physics = c.state and c.state.physics,
            }
        end
    end
    return out
end

VX.Ymaps = M
