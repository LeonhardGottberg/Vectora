local M = {}

local C <const> = Config.Controls
local PITCH_LIMIT <const> = 89.9

local cam = nil
local pos = { x = 0, y = 0, z = 0 }
local pitch, yaw = 0.0, 0.0

local function held(controls)
    if type(controls) ~= 'table' then return IsDisabledControlPressed(0, controls) end
    for _, c in ipairs(controls) do
        if IsDisabledControlPressed(0, c) then return true end
    end
    return false
end

function M.isActive() return cam ~= nil end
function M.position() return { x = pos.x, y = pos.y, z = pos.z } end
function M.rotation() return pitch, 0.0, yaw end

function M.enable()
    VX.Log.debug('freecam an')
    if cam then return end
    local c = GetGameplayCamCoord()
    local r = GetGameplayCamRot(2)
    pos = { x = c.x, y = c.y, z = c.z }
    pitch, yaw = r.x, r.z
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, pitch, 0.0, yaw, 2)
    SetCamFov(cam, GetGameplayCamFov())
    VX.Natives.RenderScriptCams(true, true, Config.Camera.EaseTimeMs, true, true, 0)
    VX.Natives.SetFocusPosAndVel(pos.x, pos.y, pos.z, 0.0, 0.0, 0.0)
end

function M.disable()
    VX.Log.debug('freecam aus')
    if not cam then return end
    VX.Natives.RenderScriptCams(false, true, Config.Camera.EaseTimeMs, true, true, 0)
    SetCamActive(cam, false)
    DestroyCam(cam, true)
    cam = nil
    VX.Natives.ClearFocus()
end

local wasHeld = { up = false, down = false }
local function updateSpeed(scale)
    local CC = Config.Camera
    local speed = VX.State.speed
    local up, down = held(C.IncreaseSpeed), held(C.DecreaseSpeed)
    if up then speed = speed + CC.SpeedIncrement * (wasHeld.up and scale or 1.0) end
    if down then speed = speed - CC.SpeedIncrement * (wasHeld.down and scale or 1.0) end
    wasHeld.up, wasHeld.down = up, down
    VX.State.speed = math.max(CC.MinSpeed, math.min(CC.MaxSpeed, speed))
end

function M.update(allowMove, allowLook, allowSpeed)
    if not cam then return end
    local CC = Config.Camera
    local scale = math.min(GetFrameTime() * 60.0, 5.0)

    if allowMove then
        if allowSpeed ~= false then updateSpeed(scale) else wasHeld.up, wasHeld.down = false, false end
        local step = VX.State.speed * scale
        local ry = math.rad(yaw)
        local fx, fy = -math.sin(ry), math.cos(ry)
        local rx, ryy = math.cos(ry), math.sin(ry)
        if held(C.Forward)  then pos.x, pos.y = pos.x + fx * step, pos.y + fy * step end
        if held(C.Backward) then pos.x, pos.y = pos.x - fx * step, pos.y - fy * step end
        if held(C.Right)    then pos.x, pos.y = pos.x + rx * step, pos.y + ryy * step end
        if held(C.Left)     then pos.x, pos.y = pos.x - rx * step, pos.y - ryy * step end
        if held(C.Up)       then pos.z = pos.z + step end
        if held(C.Down)     then pos.z = pos.z - step end
    end

    if allowLook then
        local ax = GetDisabledControlNormal(0, C.LookLr)
        local ay = GetDisabledControlNormal(0, C.LookUd)
        if ax ~= 0.0 or ay ~= 0.0 then
            yaw = VX.Math.wrapDeg(yaw - ax * CC.YawSpeed)
            pitch = math.max(-PITCH_LIMIT, math.min(PITCH_LIMIT, pitch - ay * CC.PitchSpeed))
        end
    end

    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, pitch, 0.0, yaw, 2)
    VX.Natives.SetFocusPosAndVel(pos.x, pos.y, pos.z, 0.0, 0.0, 0.0)
end

function M.focusOn(target, dist)
    if not cam or type(target) ~= 'table' then return false end
    local dx, dy, dz = target.x - pos.x, target.y - pos.y, target.z - pos.z
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 1e-3 then
        local f = VX.Math.mat3Forward(VX.Math.eulerToMat3(pitch, 0.0, yaw))
        dx, dy, dz, len = f.x, f.y, f.z, 1.0
    end
    dx, dy, dz = dx / len, dy / len, dz / len
    yaw = VX.Math.wrapDeg(math.deg(math.atan(-dx, dy)))
    pitch = math.max(-PITCH_LIMIT, math.min(PITCH_LIMIT, math.deg(math.asin(math.max(-1.0, math.min(1.0, dz))))))
    pos = { x = target.x - dx * dist, y = target.y - dy * dist, z = target.z - dz * dist }
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, pitch, 0.0, yaw, 2)
    VX.Natives.SetFocusPosAndVel(pos.x, pos.y, pos.z, 0.0, 0.0, 0.0)
    return true
end

function M.basis()
    local m = VX.Math.eulerToMat3(pitch, 0.0, yaw)
    return M.position(), VX.Math.mat3Right(m), VX.Math.mat3Forward(m), VX.Math.mat3Up(m),
        cam and VX.Natives.GetFinalRenderedCamFov() or GetGameplayCamFov()
end

VX.Freecam = M
