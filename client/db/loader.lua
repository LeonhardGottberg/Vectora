local M = {}

local YIELD_EVERY <const> = 10

local function anchorOf(entities)
    local sx, sy, minZ, n = 0, 0, math.huge, 0
    for _, e in ipairs(entities) do
        sx, sy = sx + e.pos[1], sy + e.pos[2]
        if e.pos[3] < minZ then minZ = e.pos[3] end
        n = n + 1
    end
    if n == 0 then return nil end
    return { x = sx / n, y = sy / n, z = minZ }
end

local function defaultTarget()
    local Mth = VX.Math
    local c = VX.Natives.GetFinalRenderedCamCoord()
    local r = VX.Natives.GetFinalRenderedCamRot(2)
    local f = Mth.mat3Forward(Mth.eulerToMat3(r.x, r.y, r.z))
    local hit = VX.Transform.raycast(c, f, 100.0)
    return hit or Mth.add(c, Mth.scale(f, 10.0)), r.z
end

function M.load(doc, opts)
    opts = opts or {}
    local Mth = VX.Math
    local report = { spawned = 0, failed = {}, warnings = {}, idMap = {} }
    local failedDefs = {}
    local function fail(id, err, def)
        report.failed[#report.failed + 1] = { id = id, error = err }
        if def then failedDefs[id] = def end
    end

    local xform
    if opts.relative then
        local c = anchorOf(doc.entities)
        if c then
            local target, camYaw = opts.origin, opts.yaw
            if not target then
                local t, y = defaultTarget()
                target, camYaw = t, camYaw or y
            end
            local qz = Mth.eulerToQuat(0, 0, camYaw or 0)
            local Rz = Mth.quatToMat3(qz)
            xform = function(e)
                local p = Mth.add(target, Mth.mat3MulVec(Rz, Mth.sub(Mth.v3fromArray(e.pos), c)))
                local q = Mth.quatCanonical(Mth.quatNormalize(Mth.quatMul(qz, Mth.quatFromArray(e.quat))))
                return { p.x, p.y, p.z }, q
            end
        end
    end

    local N = VX.Natives
    local hashes, order = {}, {}
    for _, e in ipairs(doc.entities) do
        if e.kind == 'object' then
            local h = e.hash or (e.model and GetHashKey(e.model))
            if h and not hashes[h] then
                hashes[h] = N.IsModelInCdimage(h)
                order[#order + 1] = h
                if hashes[h] and not N.HasModelLoaded(h) then N.RequestModel(h, false) end
            end
        end
    end
    VX.Async.waitFor(function()
        for _, h in ipairs(order) do
            if hashes[h] and not N.HasModelLoaded(h) then return false end
        end
        return true
    end, Config.ModelLoadTimeoutMs)

    local function prepareDef(e)
        local d = VX.Util.deepCopy(e)
        VX.Schema.stripLegacy(d)
        if xform then
            local p, q = xform(e)
            d.pos, d.quat = p, { q.x, q.y, q.z, q.w }
            local pitch, roll, yaw = Mth.quatToEuler(q)
            d.rot = { pitch, roll, yaw }
        end
        return d
    end

    for i, e in ipairs(doc.entities) do
        if VX.Perms.isDatabaseFull() then
            fail(e.id, VX.L('err.entityLimitRest'), prepareDef(e))
            for j = i + 1, #doc.entities do
                local ej = doc.entities[j]
                fail(ej.id, VX.L('err.entityLimit'), prepareDef(ej))
            end
            break
        end
        local d = prepareDef(e)
        local h = e.hash or (e.model and GetHashKey(e.model))
        if h and hashes[h] == false then
            fail(e.id, VX.L('err.modelMissing', { model = e.model or tostring(h) }), d)
        else
            local spawnOpts = { ymap = opts.ymap, keepModel = true }
            local handle, err = VX.Spawn.fromDef(d, spawnOpts)
            if handle then
                report.idMap[e.id] = VX.Registry.idOf(handle)
                report.spawned = report.spawned + 1
                if xform and opts.placeOnGround == true then
                    VX.Transform.placeOnGround(handle)
                    VX.Registry.refreshOne(handle)
                end
            else
                fail(e.id, err, d)
            end
        end
        if i % YIELD_EVERY == 0 then Wait(0) end
    end

    for _, h in ipairs(order) do
        if hashes[h] then N.SetModelAsNoLongerNeeded(h) end
    end
    return report, failedDefs
end

VX.Loader = M
