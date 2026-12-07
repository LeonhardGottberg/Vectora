local M = {}

local ORDER <const> = VX.Const.ROT_ORDER

function M.read(entity)
    if not entity or not DoesEntityExist(entity) then return nil end
    local Mth = VX.Math
    local pos = GetEntityCoords(entity, false, true)
    local r = VX.Natives.GetEntityRotation(entity, ORDER)
    local pitch, roll, yaw = r.x + 0.0, r.y + 0.0, r.z + 0.0
    local q = Mth.quatCanonical(Mth.eulerToQuat(pitch, roll, yaw))
    return {
        pos = { x = pos.x, y = pos.y, z = pos.z },
        quat = q,
        rot = { pitch, roll, yaw },
        mat = Mth.quatToMat3(q),
    }
end

function M.writeNow(entity, pos, quat)
    local N = VX.Natives
    if pos then
        N.SetEntityCoordsNoOffset(entity, pos.x, pos.y, pos.z, false, false, false)
    end
    if quat then
        local pitch, roll, yaw = VX.Math.quatToEuler(quat)
        N.SetEntityRotation(entity, pitch, roll, yaw, ORDER, false)
    end
end

function M.write(entity, pos, quat)
    if not VX.Async.awaitControl(entity) then return false, VX.L('err.noControl') end
    M.writeNow(entity, pos, quat)
    return true
end

function M.setPosition(entity, pos) return M.write(entity, pos, nil) end

function M.setRotation(entity, rot)
    return M.write(entity, nil, VX.Math.eulerToQuat(rot[1] or rot.pitch, rot[2] or rot.roll, rot[3] or rot.yaw))
end

function M.placeOnGround(entity)
    local before = M.read(entity)
    if not before then return nil end
    local N = VX.Natives
    if not N.PlaceEntityOnGroundProperly(entity, false) then
        local ok, groundZ = N.GetGroundZAndNormalFor3dCoord(before.pos.x, before.pos.y, before.pos.z + 1.0)
        if ok then
            M.writeNow(entity, { x = before.pos.x, y = before.pos.y, z = groundZ }, nil)
        end
    end
    local after = M.read(entity)
    if not after then return nil end
    M.writeNow(entity, nil, VX.Math.eulerToQuat(after.rot[1], after.rot[2], before.rot[3]))
    return M.read(entity)
end

function M.raycast(origin, dir, maxDist, ignore)
    local N, Mth = VX.Natives, VX.Math
    local to = Mth.add(origin, Mth.scale(dir, maxDist or 1000.0))
    local handle = N.StartSyncLosProbe(origin.x, origin.y, origin.z, to.x, to.y, to.z, -1, ignore or 0, 1)
    local _, hit, endCoords, _, entityHit = N.GetShapeTestResult(handle)
    if hit ~= 1 and hit ~= true then return nil end
    local p = { x = endCoords.x, y = endCoords.y, z = endCoords.z }
    local ent = (entityHit and entityHit ~= 0 and GetEntityType(entityHit) == 3) and entityHit or nil
    return p, ent, Mth.dist(origin, p)
end

VX.Transform = M
