local Nui = VX.Nui
local P <const> = VX.Const.Physics

local FOCUS_FACTOR <const> = 2.5
local FOCUS_MIN_DIST <const> = 3.0
local FOCUS_MAX_DIST <const> = 40.0

local function num(v, d) v = tonumber(v); return v and (v + 0.0) or d end

function VX.Nui.entityInfo(h)
    VX.Registry.refreshOne(h)
    local d = VX.Registry.get(h) or VX.Registry.liveDef(h)
    if not d then return nil end
    local ph = VX.Physics.read(h)
    local id = VX.Registry.idOf(h)
    local yid = VX.Registry.ymapOf(h)
    local ymap = yid and VX.Ymaps.get(yid)
    local isNet = NetworkGetEntityIsNetworked(h)
    return {
        handle = h,
        id = id,
        inDb = id ~= nil,
        ymap = ymap and ymap.name or nil,
        netId = isNet and NetworkGetNetworkIdFromEntity(h) or nil,
        hasControl = (not isNet) or VX.Natives.NetworkHasControlOfEntity(h),
        isMapObject = VX.Physics.isMapObject(h),
        def = d,
        ymapProps = (id and VX.Nui.ymapProps) and select(1, VX.Nui.ymapProps(h)) or nil,
        live = {
            frozen = ph.frozen, static = ph.static, collisionDisabled = ph.collisionDisabled,
            hasPhysics = ph.hasPhysics,
            visible = IsEntityVisible(h), health = GetEntityHealth(h),
        },
        canModify = VX.Perms.canModify(h), canDelete = VX.Perms.canDelete(h),
    }
end

Nui.on('getEntity', { exists = true }, function(data)
    return VX.Nui.entityInfo(Nui.handle(data))
end)

Nui.on('openProperties', { modify = true, noTouch = true }, function(data)
    local info = VX.Nui.entityInfo(Nui.handle(data))
    if info and type(data.tab) == 'string' then info.tab = data.tab end
    Nui.send('openPropertiesMenu', info)
    Nui.focus(true)
    return true
end)

Nui.on('setPosition', { history = 'hist.position', perm = 'properties.position', modify = true }, function(data)
    return VX.Transform.setPosition(Nui.handle(data), { x = num(data.x, 0.0), y = num(data.y, 0.0), z = num(data.z, 0.0) })
end)

Nui.on('setRotation', { history = 'hist.rotation', perm = 'properties.rotation', modify = true }, function(data)
    return VX.Transform.setRotation(Nui.handle(data), { num(data.pitch, 0.0), num(data.roll, 0.0), num(data.yaw, 0.0) })
end)

Nui.on('resetRotation', { history = 'hist.rotation', perm = 'properties.rotation', modify = true }, function(data)
    return VX.Transform.setRotation(Nui.handle(data), { 0.0, 0.0, 0.0 })
end)

Nui.on('placeOnGround', { history = 'hist.ground', perm = 'properties.position', modify = true }, function(data)
    local h = Nui.handle(data)
    if not VX.Async.awaitControl(h) then return false, VX.L('err.noControl') end
    local t = VX.Transform.placeOnGround(h)
    return { ok = t ~= nil, data = t and { pos = t.pos, rot = t.rot } }
end)

Nui.on('openGizmo', { modify = true, noTouch = true }, function(data)
    local h = Nui.handle(data)
    if not VX.Freecam.isActive() then
        if not VX.Perms.view() then return false, 'forbidden: view' end
        VX.Main.enable()
    end
    Nui.focus(false)
    return VX.Gizmo.open(h)
end)

Nui.on('setPhysics', { history = 'hist.physics', modify = true }, function(data)
    local mode = data.mode
    local perm = (mode == P.FLOATING) and 'properties.gravity' or 'properties.freeze'
    if not VX.Perms.has(perm) then return false, 'forbidden: ' .. perm end
    local ok, err = VX.Physics.apply(Nui.handle(data), mode)
    if not ok then return false, err end
    return VX.Physics.read(Nui.handle(data))
end)

Nui.on('setCollision', { history = 'hist.collision', perm = 'properties.collision', modify = true }, function(data)
    return VX.Physics.setCollision(Nui.handle(data), data.enabled == true)
end)

local function stateSetter(name, perm, apply, key, label)
    Nui.on(name, { perm = perm, modify = true, history = label }, function(data)
        local h = Nui.handle(data)
        if not VX.Async.awaitControl(h) then return false, VX.L('err.noControl') end
        local value = apply(h, data)
        local d = VX.Registry.get(h)
        if d then d.state = d.state or {}; d.state[key] = value end
        return true
    end)
end

stateSetter('setVisible', 'properties.visible', function(h, data)
    local v = data.visible ~= false
    SetEntityVisible(h, v)
    return v
end, 'visible', 'hist.visible')

stateSetter('setInvincible', 'properties.invincible', function(h, data)
    local v = data.invincible == true
    SetEntityInvincible(h, v)
    return v
end, 'invincible', 'hist.invincible')

stateSetter('setHealth', 'properties.health', function(h, data)
    local v = math.max(0, math.floor(tonumber(data.health) or 100))
    SetEntityHealth(h, v, 0)
    return v
end, 'health', 'hist.health')

Nui.on('delete', { history = 'hist.delete' }, function(data)
    local h = Nui.handle(data) or data.id
    if not h then return false, VX.L('err.entityMissing') end
    local ok, err = VX.Spawn.remove(h)
    if not ok then return false, err end
    return VX.Nui.databaseList()
end)

local function adoptAllowed(h)
    if VX.Perms.maxEntities() ~= nil then return false end
    if h and DoesEntityExist(h) then
        local node = NetworkGetEntityIsNetworked(h) and 'modify.other.networked' or 'modify.other.nonNetworked'
        return VX.Perms.has(node)
    end
    return VX.Perms.has('modify.other.networked') or VX.Perms.has('modify.other.nonNetworked')
end

Nui.on('addToDatabase', { history = 'hist.adopt', historyKeep = true, exists = true }, function(data)
    local h = Nui.handle(data)
    if not adoptAllowed(h) then return false, 'forbidden: noEntityLimit + modify.other' end
    if not VX.Ymaps.active() then return false, VX.L('ymap.err.noActive') end
    local id, err = VX.Registry.adopt(h)
    if not id then return false, err end
    return VX.Nui.databaseList()
end)

Nui.on('deleteGroup', nil, function(data)
    local n, errs = VX.Main.deletePending(data.confirm == true)
    Nui.focus(false)
    return { deleted = n, errors = errs }
end)

Nui.on('removeFromDatabase', {
    history = 'hist.unadopt', historyKeep = true,
    historyTargets = function(data) return { Nui.handle(data) or data.id } end,
}, function(data)
    local h = Nui.handle(data) or (data.id and VX.Registry.handleOf(data.id))
    if not adoptAllowed(h) then return false, 'forbidden: noEntityLimit + modify.other' end
    VX.Registry.remove(h or data.id, { despawn = false })
    return VX.Nui.databaseList()
end)

Nui.on('goTo', { perm = 'properties.goTo', exists = true }, function(data)
    local h = Nui.handle(data)
    if not VX.Freecam.isActive() then return false, VX.L('err.editorOff') end
    local target = VX.Select.center(h)
    if not target then
        local c = GetEntityCoords(h, false, true)
        target = { x = c.x, y = c.y, z = c.z }
    end
    local radius = 1.0
    local d = VX.Bounds.dimsOf(h)
    if d then
        local sx, sy, sz = d.max.x - d.min.x, d.max.y - d.min.y, d.max.z - d.min.z
        radius = 0.5 * math.sqrt(sx * sx + sy * sy + sz * sz)
    end
    local dist = math.max(FOCUS_MIN_DIST, math.min(FOCUS_MAX_DIST, radius * FOCUS_FACTOR))
    VX.Log.debug('goTo: Kamera zu %s', tostring(h))
    VX.Freecam.focusOn(target, dist)
    Nui.focus(false)
    return true
end)

Nui.on('registerAsNetworked', { perm = 'properties.registerAsNetworked', modify = true }, function(data)
    NetworkRegisterEntityAsNetworked(Nui.handle(data))
    return true
end)

Nui.on('requestControl', { modify = true, noTouch = true }, function(data)
    return { ok = true, data = { hasControl = VX.Async.awaitControl(Nui.handle(data)) } }
end)
