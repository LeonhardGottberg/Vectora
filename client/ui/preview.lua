local M = {}

M.SUPPORTED = { object = true, plantYFT = true }

local SCREEN_X <const> = 0.30
local FILL <const> = 0.55
local MIN_DISTANCE <const> = 1.5
local MAX_DISTANCE <const> = 400.0

local st = {
    token = 0,
    kind = nil, model = nil,
    handle = nil, hash = nil,
    mins = nil, maxs = nil,
    baseYaw = 0.0, started = 0,
}

local function despawn()
    local h = st.handle
    st.handle = nil
    if h and DoesEntityExist(h) then
        VX.Log.debug('preview delete %s', tostring(h))
        SetEntityAsMissionEntity(h, true, true)
        DeleteEntity(h)
    end
end

function M.clear()
    st.token = st.token + 1
    despawn()
    st.kind, st.model, st.hash = nil, nil, nil
end

function M.placement(cam, mins, maxs, yaw)
    local c = { x = (mins.x + maxs.x) * 0.5, y = (mins.y + maxs.y) * 0.5, z = (mins.z + maxs.z) * 0.5 }
    local sx, sy, sz = maxs.x - mins.x, maxs.y - mins.y, maxs.z - mins.z
    local r = math.max(0.15, 0.5 * math.sqrt(sx * sx + sy * sy + sz * sz))

    local tanV = math.tan(math.rad((cam.fov or 50.0) * 0.5))
    local tanH = tanV * ((cam.w or 1920) / (cam.h or 1080))
    local freeH = math.max(0.2, 1.0 - math.abs(SCREEN_X))
    local d = r / (FILL * math.min(tanV, tanH * freeH))
    d = math.max(MIN_DISTANCE, r + 0.3, math.min(MAX_DISTANCE, d))

    local off = SCREEN_X * d * tanH
    local target = {
        x = cam.pos.x + cam.fwd.x * d + cam.right.x * off,
        y = cam.pos.y + cam.fwd.y * d + cam.right.y * off,
        z = cam.pos.z + cam.fwd.z * d + cam.right.z * off,
    }
    local ry = math.rad(yaw)
    local cs, sn = math.cos(ry), math.sin(ry)
    return {
        x = target.x - (c.x * cs - c.y * sn),
        y = target.y - (c.x * sn + c.y * cs),
        z = target.z - c.z,
    }, d
end

local function cameraNow()
    local pos, right, fwd, _, fov = VX.Freecam.basis()
    local w, h = VX.GizmoPick.viewport()
    return { pos = pos, right = right, fwd = fwd, fov = fov, w = w, h = h }
end

local function yawNow()
    return st.baseYaw + (GetGameTimer() - st.started) * 0.001 * Config.Preview.SpinDegPerSec
end

function M.place()
    local h = st.handle
    if not h or not DoesEntityExist(h) then return false end
    local yaw = yawNow() % 360.0
    local o = M.placement(cameraNow(), st.mins, st.maxs, yaw)
    VX.Natives.SetEntityCoordsNoOffset(h, o.x, o.y, o.z, false, false, false)
    VX.Natives.SetEntityRotation(h, 0.0, 0.0, yaw, 2, false)
    return true
end

local function create(hash, o)
    return VX.Natives.CreateObjectNoOffset(hash, o.x, o.y, o.z, false, false, false, false)
end

local function setup(h)
    local N = VX.Natives
    N.FreezeEntityPosition(h, true)
    N.SetEntityCollision(h, false, false)
    SetEntityInvincible(h, true)
    N.SetEntityAlpha(h, Config.Preview.Alpha, false)
end

local function loadAndSpin(token, kind, model)
    local N = VX.Natives
    local hash = GetHashKey(model)
    local loaded = VX.Async.loadModel(hash, Config.Preview.LoadTimeoutMs)
    if token ~= st.token then
        if loaded then VX.Async.releaseModel(hash) end
        return
    end
    if not loaded then
        VX.Async.releaseModel(hash)
        st.kind, st.model = nil, nil
        return
    end

    local mins, maxs = N.GetModelDimensions(hash)
    st.mins = mins or { x = -0.5, y = -0.5, z = 0.0 }
    st.maxs = maxs or { x = 0.5, y = 0.5, z = 1.0 }
    local _, _, camYaw = VX.Freecam.rotation()
    st.baseYaw, st.started = (camYaw or 0.0) + 180.0, GetGameTimer()
    local o = M.placement(cameraNow(), st.mins, st.maxs, st.baseYaw)

    VX.Log.debug('preview create %s %s', kind, model)
    local h = create(hash, o)
    VX.Async.releaseModel(hash)
    if not h or h == 0 then
        st.kind, st.model = nil, nil
        return
    end
    st.handle, st.hash = h, hash
    setup(h)
    M.place()

    while token == st.token and st.handle == h and DoesEntityExist(h) do
        Wait(0)
        if token == st.token then M.place() end
    end
end

function M.show(kind, model)
    if not Config.Preview.Enabled or type(model) ~= 'string' or model == '' or not M.SUPPORTED[kind] then
        M.clear()
        return false
    end
    if st.kind == kind and st.model == model then return true end
    M.clear()
    st.kind, st.model = kind, model
    local token = st.token
    CreateThread(function()
        local ok, err = pcall(loadAndSpin, token, kind, model)
        if not ok then VX.Log.error('Vorschau %s: %s', tostring(model), tostring(err)) end
    end)
    return true
end

VX.Preview = M
