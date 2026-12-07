local M = {}

local function hashOf(def)
    if def.hash then return def.hash end
    if def.model then return GetHashKey(def.model) end
end

local function headingOf(def)
    local q = def.quat and VX.Math.quatFromArray(def.quat) or nil
    if q then
        local _, _, yaw = VX.Math.quatToEuler(q)
        return yaw
    end
    return def.rot and def.rot[3] or 0.0
end

local function finish(handle, def, opts)
    local Mth = VX.Math
    SetEntityAsMissionEntity(handle, true, true)

    local q = def.quat and Mth.quatFromArray(def.quat)
        or Mth.eulerToQuat(def.rot and def.rot[1] or 0, def.rot and def.rot[2] or 0, def.rot and def.rot[3] or 0)
    VX.Transform.writeNow(handle, Mth.v3fromArray(def.pos), q)

    local st = def.state or {}
    local mode = st.physics or VX.Physics.default(def.kind)
    VX.Physics.applyUnchecked(handle, mode)
    if st.collision == false and mode ~= VX.Const.Physics.DYNAMIC then
        VX.Natives.SetEntityCollision(handle, false, true)
    end
    if st.visible == false then SetEntityVisible(handle, false) end
    if st.invincible then SetEntityInvincible(handle, true) end

    if opts.register ~= false then
        local copy = VX.Util.deepCopy(def)
        copy.id = nil
        VX.Schema.stripLegacy(copy)
        copy.hash = copy.hash or hashOf(def)
        copy.state = copy.state or {}
        copy.state.physics = mode
        if mode == VX.Const.Physics.DYNAMIC then copy.state.collision = true end
        VX.Registry.add(handle, copy, opts.ymap, { id = opts.id, index = opts.index })
    end
    return handle
end

local function allowed(def, opts)
    if opts.register ~= false and VX.Ymaps and not (opts.ymap or VX.Ymaps.active()) then
        return false, VX.L('ymap.err.noActive')
    end
    if opts.skipChecks then return true end
    if opts.register ~= false and VX.Perms.isDatabaseFull() then return false, VX.L('err.entityLimit') end
    if not opts.permChecked then
        local ok, perm = VX.Perms.canSpawn(def)
        if not ok then return false, VX.L('err.noPermission', { perm = perm }) end
    end
    return true
end

function M.fromDef(def, opts)
    VX.Log.debug('fromDef %s', tostring(def and def.model))
    opts = opts or {}
    local kind = def.kind or 'object'
    local ok, err = allowed(def, opts)
    if not ok then return nil, err end

    if kind == 'propset' then
        local list, perr = M.propset(def, opts)
        if not list or #list == 0 then return nil, perr or VX.L('err.propsetFailed') end
        if perr then VX.Nui.send('notify', { level = 'warn', text = perr }) end
        return list[1]
    end
    if kind ~= 'object' then
        return nil, VX.L('err.unknownKind', { kind = tostring(kind) })
    end

    local hash = hashOf(def)
    if not hash then return nil, VX.L('err.noModelOrHash') end
    if not VX.Async.loadModel(hash) then return nil, VX.L('err.modelNotLoadableNamed', { model = def.model or tostring(hash) }) end

    local p = def.pos
    local net = not (def.state and def.state.network == false)
    local h = VX.Natives.CreateObjectNoOffset(hash, p[1], p[2], p[3], net, false, true, false)
    if not opts.keepModel then VX.Async.releaseModel(hash) end

    if not h or h == 0 then return nil, VX.L('err.createFailed') end
    return finish(h, def, opts)
end

function M.propset(def, opts)
    local N = VX.Natives
    local hash = hashOf(def)
    if not hash then return nil, VX.L('err.noModelOrHash') end
    N.RequestPropSet(hash)
    if not VX.Async.waitFor(function() return N.HasPropSetLoaded(hash) end, Config.ModelLoadTimeoutMs) then
        N.ReleasePropSet(hash)
        return nil, VX.L('err.propsetNotLoadable')
    end
    local p = def.pos
    local ps = N.CreatePropSet(hash, p[1], p[2], p[3], 0, headingOf(def), 0.0, false, false)
    N.ReleasePropSet(hash)
    if not ps or ps == 0 then return nil, VX.L('err.propsetFailed') end
    VX.Async.waitFor(function() return N.IsPropSetFullyLoaded(ps) end, 500, 100)

    local itemset = N.CreateItemset(true)
    local n = N.IsItemsetValid(itemset) and (N.GetEntitiesFromPropSet(ps, itemset, 0, false, false) or 0) or 0
    local handles, firstErr = {}, nil
    local child = VX.Util.deepCopy(opts or {})
    child.permChecked = true
    child.id, child.index = nil, nil
    for i = 0, n - 1 do
        local obj = N.GetIndexedItemInItemset(i, itemset)
        local t = VX.Transform.read(obj)
        if t then
            local objHash = GetEntityModel(obj)
            local h, err = M.fromDef({
                kind = 'object', hash = objHash, model = VX.Catalog.modelName(objHash),
                pos = { t.pos.x, t.pos.y, t.pos.z }, rot = t.rot, quat = { t.quat.x, t.quat.y, t.quat.z, t.quat.w },
                state = { physics = 'static', collision = true, visible = true },
            }, child)
            if h then handles[#handles + 1] = h else firstErr = firstErr or err end
        end
    end
    if N.IsItemsetValid(itemset) then N.DestroyItemset(itemset) end
    N.DeletePropSet(ps, false, false)
    if #handles == 0 then return nil, firstErr or VX.L('err.propsetEmpty') end
    if #handles < n then
        return handles, VX.L('err.propsetPartial', { n = #handles, total = n, err = tostring(firstErr or '') })
    end
    return handles
end

function M.despawn(handle, _kind, immediate)
    if not DoesEntityExist(handle) then return true end
    if GetEntityType(handle) ~= 3 then return false end
    if immediate then
        if NetworkGetEntityIsNetworked(handle) and not VX.Natives.NetworkHasControlOfEntity(handle) then
            VX.Natives.NetworkRequestControlOfEntity(handle)
        end
    elseif not VX.Async.awaitControl(handle) then
        return false
    end
    SetEntityAsMissionEntity(handle, true, true)
    DeleteEntity(handle)
    if DoesEntityExist(handle) then DeleteObject(handle) end
    return not DoesEntityExist(handle)
end

function M.remove(handle)
    VX.Log.debug('remove %s', tostring(handle))
    local entry = VX.Registry.entry(handle)
    local d = entry and entry.def
    if entry and entry.exists == false then
        VX.Registry.remove(entry.id, { despawn = false })
        return true
    end
    if not DoesEntityExist(handle) then
        if d then VX.Registry.remove(handle, { despawn = false }) end
        return true
    end
    if GetEntityType(handle) ~= 3 then return false, VX.L('err.onlyObjects') end
    if not VX.Perms.canDelete(handle) then return false, VX.L('err.noDeletePermission') end

    if not M.despawn(handle) then return false, VX.L('err.deleteFailed') end
    if d then VX.Registry.remove(handle, { despawn = false }) end
    return true
end

function M.clone(handle)
    VX.Log.debug('clone %s', tostring(handle))
    local d = VX.Registry.get(handle) or VX.Registry.liveDef(handle)
    if not d then return nil, VX.L('err.entityUnknown') end
    VX.Registry.refreshOne(handle)
    local copy = VX.Util.deepCopy(VX.Registry.get(handle) or d)
    return M.fromDef(copy)
end

VX.Spawn = M
