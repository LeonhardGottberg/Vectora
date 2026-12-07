local M = {}

local P <const> = VX.Const.Physics
local MODES <const> = { [P.STATIC] = true, [P.FLOATING] = true, [P.DYNAMIC] = true }

local TYPE_OBJECT <const> = 3

function M.default()
    return Config.Physics.DefaultObject
end

function M.applyUnchecked(entity, mode)
    VX.Log.debug('physics %s -> %s', tostring(entity), tostring(mode))
    local N = VX.Natives
    local isObject = GetEntityType(entity) == TYPE_OBJECT

    if mode == P.STATIC then
        N.SetEntityVelocity(entity, 0.0, 0.0, 0.0)
        N.FreezeEntityPosition(entity, true)

    elseif mode == P.FLOATING then
        if isObject then N.SetEntityDynamic(entity, true) end
        if isObject and Config.Physics.PreventBreaking then
            N.SetDisableBreaking(entity, true)
            N.SetDisableFragDamage(entity, true)
        end
        N.FreezeEntityPosition(entity, false)
        N.SetEntityHasGravity(entity, false)
        N.SetEntityVelocity(entity, 0.0, 0.0, 0.0)

    elseif mode == P.DYNAMIC then
        N.SetEntityCollision(entity, true, true)
        if isObject then
            N.SetEntityDynamic(entity, true)
            N.SetActivateObjectPhysicsAsSoonAsItIsUnfrozen(entity, true)
            if Config.Physics.PreventBreaking then
                N.SetDisableBreaking(entity, true)
                N.SetDisableFragDamage(entity, true)
            end
        end
        N.FreezeEntityPosition(entity, false)
        N.SetEntityHasGravity(entity, true)
        N.ActivatePhysics(entity)
    end
end

function M.isMapObject(entity)
    if GetEntityType(entity) ~= TYPE_OBJECT then return false end
    return not VX.Natives.IsEntityAMissionEntity(entity)
end

function M.apply(entity, mode)
    if not MODES[mode] then return false, VX.L('err.unknownMode', { mode = tostring(mode) }) end
    if not entity or not DoesEntityExist(entity) then return false, VX.L('err.entityMissing') end
    if mode ~= P.STATIC and M.isMapObject(entity) then
        return false, VX.L('err.mapObjectPhysics')
    end
    if not VX.Async.awaitControl(entity) then return false, VX.L('err.noControlTimeout') end

    M.applyUnchecked(entity, mode)

    local frozen = VX.Natives.IsEntityFrozen(entity)
    if frozen ~= (mode == P.STATIC) then
        return false, VX.L('err.freezeReadback', { frozen = tostring(frozen), mode = mode })
    end

    local def = VX.Registry and VX.Registry.get(entity)
    if def then
        def.state = def.state or {}
        def.state.physics = mode
        if mode == P.DYNAMIC then def.state.collision = true end
    end
    return true
end

function M.setCollision(entity, enabled)
    if not entity or not DoesEntityExist(entity) then return false, VX.L('err.entityMissing') end
    local def = VX.Registry and VX.Registry.get(entity)
    local mode = def and def.state and def.state.physics
    if not enabled and mode == P.DYNAMIC then
        return false, VX.L('err.dynamicNeedsCollision')
    end
    if not VX.Async.awaitControl(entity) then return false, VX.L('err.noControlTimeout') end
    VX.Natives.SetEntityCollision(entity, enabled == true, true)
    if def then
        def.state = def.state or {}
        def.state.collision = enabled == true
    end
    return true
end

function M.read(entity)
    local N = VX.Natives
    local def = VX.Registry and VX.Registry.get(entity)
    return {
        mode = def and def.state and def.state.physics or nil,
        frozen = N.IsEntityFrozen(entity),
        static = N.IsEntityStatic(entity),
        collisionDisabled = N.GetEntityCollisionDisabled(entity),
        hasPhysics = N.DoesEntityHavePhysics(entity),
    }
end

VX.Physics = M
