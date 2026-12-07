local M = {}

local PICK_RADIUS_PX <const> = 10
local BACK_PENALTY_PX <const> = 4
local NEAR_CLIP <const> = 0.05
M.NEAR_CLIP = NEAR_CLIP

local cam = {
    pos = { x = 0, y = 0, z = 0 },
    right = { x = 1, y = 0, z = 0 }, forward = { x = 0, y = 1, z = 0 }, up = { x = 0, y = 0, z = 1 },
    fov = 50.0, tanV = math.tan(math.rad(25.0)), tanH = math.tan(math.rad(25.0)) * 16 / 9,
}
local viewport = { w = 1920, h = 1080 }
local calib = { w = nil, h = nil, scaleV = 1.0, scaleH = 1.0, ok = false }
local lastRotX, lastRotY, lastRotZ = nil, nil, nil
local camRev = 0

function M.setViewport(w, h)
    if w and h and w > 0 and h > 0 then
        if viewport.w ~= w or viewport.h ~= h then
            viewport.w, viewport.h = w, h
            calib.w = nil
            camRev = camRev + 1
        end
    end
end

function M.viewport() return viewport.w, viewport.h end
function M.pickRadius() return PICK_RADIUS_PX * viewport.h / 1080.0 end
function M.revision() return camRev end

function M.update()
    local Mth, N = VX.Math, VX.Natives
    local c = N.GetFinalRenderedCamCoord()
    local r = N.GetFinalRenderedCamRot(2)
    local fov = N.GetFinalRenderedCamFov()
    local needCalib = fov ~= cam.fov or calib.w ~= viewport.w or calib.h ~= viewport.h
    local moved = needCalib
        or c.x ~= cam.pos.x or c.y ~= cam.pos.y or c.z ~= cam.pos.z
        or r.x ~= lastRotX or r.y ~= lastRotY or r.z ~= lastRotZ
    if not moved then return false end

    camRev = camRev + 1
    lastRotX, lastRotY, lastRotZ = r.x, r.y, r.z
    local m = Mth.eulerToMat3(r.x, r.y, r.z)
    cam.pos = { x = c.x, y = c.y, z = c.z }
    cam.right, cam.forward, cam.up = Mth.mat3Right(m), Mth.mat3Forward(m), Mth.mat3Up(m)
    if needCalib then
        cam.fov = fov
        M.calibrate()
    end
    local base = math.tan(math.rad(cam.fov) * 0.5)
    cam.tanV = base * calib.scaleV
    cam.tanH = base * (viewport.w / viewport.h) * calib.scaleH
    return true
end

function M.camera() return cam end

function M.calibrate()
    local Mth, N = VX.Math, VX.Natives
    calib.w, calib.h = viewport.w, viewport.h
    calib.scaleV, calib.scaleH, calib.ok = 1.0, 1.0, false

    local base = math.tan(math.rad(cam.fov) * 0.5)
    local aspect = viewport.w / viewport.h
    local ahead = Mth.add(cam.pos, Mth.scale(cam.forward, 10.0))
    local dy, dx = 10.0 * base * 0.4, 10.0 * base * aspect * 0.4
    local okU, _, sy = N.GetScreenCoordFromWorldCoord(ahead.x + cam.up.x * dy, ahead.y + cam.up.y * dy, ahead.z + cam.up.z * dy)
    local okR, sx = N.GetScreenCoordFromWorldCoord(ahead.x + cam.right.x * dx, ahead.y + cam.right.y * dx, ahead.z + cam.right.z * dx)
    if not (okU and okR) then return false end

    local ndcY, ndcX = 1.0 - 2.0 * sy, 2.0 * sx - 1.0
    if ndcY <= 1e-4 or ndcX <= 1e-4 then return false end
    local tanV = dy / (10.0 * ndcY)
    local tanH = dx / (10.0 * ndcX)
    local sV, sH = tanV / base, tanH / (base * aspect)
    if sV < 0.5 or sV > 1.5 or sH < 0.5 or sH > 1.5 then
        VX.Log.warn('Gizmo-Kalibrierung unplausibel (%.3f / %.3f), nutze FOV-Modell', sV, sH)
        return false
    end
    calib.scaleV, calib.scaleH, calib.ok = sV, sH, true
    VX.Log.debug('Gizmo kalibriert: fov %.2f, Faktor V %.4f, H %.4f', cam.fov, sV, sH)
    return true
end

function M.ray(u, v)
    local Mth = VX.Math
    local nx, ny = 2.0 * u - 1.0, 1.0 - 2.0 * v
    local d = Mth.add(cam.forward, Mth.add(Mth.scale(cam.right, nx * cam.tanH), Mth.scale(cam.up, ny * cam.tanV)))
    return cam.pos, (Mth.normalize(d))
end

function M.project(p)
    local dx, dy, dz = p.x - cam.pos.x, p.y - cam.pos.y, p.z - cam.pos.z
    local f, r, u = cam.forward, cam.right, cam.up
    local z = dx * f.x + dy * f.y + dz * f.z
    if z < NEAR_CLIP then return false, 0, 0, z end
    local nx = (dx * r.x + dy * r.y + dz * r.z) / (z * cam.tanH)
    local ny = (dx * u.x + dy * u.y + dz * u.z) / (z * cam.tanV)
    return true, (nx + 1.0) * 0.5 * viewport.w, (1.0 - ny) * 0.5 * viewport.h, z
end

function M.depth(p)
    return (p.x - cam.pos.x) * cam.forward.x + (p.y - cam.pos.y) * cam.forward.y + (p.z - cam.pos.z) * cam.forward.z
end

function M.toPixels(u, v) return u * viewport.w, v * viewport.h end

local function pointInPolygon(px, py, poly)
    local inside, j = false, #poly
    for i = 1, #poly do
        local xi, yi, xj, yj = poly[i][1], poly[i][2], poly[j][1], poly[j][2]
        if ((yi > py) ~= (yj > py)) and (px < (xj - xi) * (py - yi) / (yj - yi) + xi) then
            inside = not inside
        end
        j = i
    end
    return inside
end

function M.hover(handles, u, v)
    local Mth = VX.Math
    local px, py = M.toPixels(u, v)
    local radius = M.pickRadius()
    local backPenalty = BACK_PENALTY_PX * viewport.h / 1080.0
    local best, bestScore = nil, math.huge

    for _, h in ipairs(handles) do
        if not h.locked then
            local score = math.huge
            if h.kind == 'plane' then
                local poly, ok = {}, true
                for i, c in ipairs(h.quad) do
                    local vis, x, y = M.project(c)
                    if not vis then ok = false break end
                    poly[i] = { x, y }
                end
                if ok and pointInPolygon(px, py, poly) then score = 0.5 * radius end
            elseif h.ringPts then
                local pts, segs = h.ringPts, h.segments
                local va, ax, ay = M.project(pts[0])
                for i = 1, #segs do
                    local vb, bx, by = M.project(pts[i])
                    if va and vb then
                        local d = Mth.distPointSegment2D(px, py, ax, ay, bx, by)
                        if segs[i].back then d = d + backPenalty end
                        if d < score then score = d end
                    end
                    va, ax, ay = vb, bx, by
                end
            else
                local segs = h.pickSegments or h.segments
                for i = 1, #segs do
                    local s = segs[i]
                    local va, ax, ay = M.project(s[1])
                    local vb, bx, by = M.project(s[2])
                    if va and vb then
                        local d = Mth.distPointSegment2D(px, py, ax, ay, bx, by)
                        if s.back then d = d + backPenalty end
                        if d < score then score = d end
                    end
                end
            end
            score = score + (h.priority or 0)
            if score <= radius and score < bestScore then
                best, bestScore = h.id, score
            end
        end
    end
    return best, bestScore
end

VX.GizmoPick = M
