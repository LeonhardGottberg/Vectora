local M = {}

local floor, min, max, concat = math.floor, math.min, math.max, table.concat

local strokes, fills = {}, {}
local cur = nil
local curR, curG, curB, curA, curW, curU, curV = nil, nil, nil, nil, nil, nil, nil
local lastSent = ''
local wasEmpty = true

local function r4(x) return floor(x * 10000 + 0.5) / 10000 end

function M.reset()
    strokes, fills, cur = {}, {}, nil
    curR = nil
end

function M.begin()
    M.reset()
    VX.GizmoPick.update()
end

local function emit2d(u1, v1, u2, v2, r, g, b, al, w)
    if cur and curR == r and curG == g and curB == b and curA == al and curW == w and curU == u1 and curV == v1 then
        local p = cur.p
        p[#p + 1] = u2
        p[#p + 1] = v2
    else
        cur = { r = r, g = g, b = b, a = al, w = w, p = { u1, v1, u2, v2 } }
        strokes[#strokes + 1] = cur
        curR, curG, curB, curA, curW = r, g, b, al, w
    end
    curU, curV = u2, v2
end

local function projectScalar(px, py, pz, cam, near)
    local dx, dy, dz = px - cam.pos.x, py - cam.pos.y, pz - cam.pos.z
    local f = cam.forward
    local z = dx * f.x + dy * f.y + dz * f.z
    if z < near then return nil end
    local r, u = cam.right, cam.up
    local nx = (dx * r.x + dy * r.y + dz * r.z) / (z * cam.tanH)
    local ny = (dx * u.x + dy * u.y + dz * u.z) / (z * cam.tanV)
    return r4((nx + 1.0) * 0.5), r4((1.0 - ny) * 0.5)
end

function M.line(a, b, color, alpha, width)
    local P = VX.GizmoPick
    local cam = P.camera()
    local near = P.NEAR_CLIP
    local f, cp = cam.forward, cam.pos
    local ax, ay, az = a.x, a.y, a.z
    local bx, by, bz = b.x, b.y, b.z
    local da = (ax - cp.x) * f.x + (ay - cp.y) * f.y + (az - cp.z) * f.z
    local db = (bx - cp.x) * f.x + (by - cp.y) * f.y + (bz - cp.z) * f.z
    if da < near and db < near then return false end
    if da < near then
        local t = (near - da) / (db - da)
        ax, ay, az = ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t
        da = near
    elseif db < near then
        local t = (near - da) / (db - da)
        bx, by, bz = ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t
        db = near
    end
    local r, u = cam.right, cam.up
    local invH1, invV1 = 1.0 / (da * cam.tanH), 1.0 / (da * cam.tanV)
    local d1x, d1y, d1z = ax - cp.x, ay - cp.y, az - cp.z
    local u1 = r4(((d1x * r.x + d1y * r.y + d1z * r.z) * invH1 + 1.0) * 0.5)
    local v1 = r4((1.0 - (d1x * u.x + d1y * u.y + d1z * u.z) * invV1) * 0.5)
    local invH2, invV2 = 1.0 / (db * cam.tanH), 1.0 / (db * cam.tanV)
    local d2x, d2y, d2z = bx - cp.x, by - cp.y, bz - cp.z
    local u2 = r4(((d2x * r.x + d2y * r.y + d2z * r.z) * invH2 + 1.0) * 0.5)
    local v2 = r4((1.0 - (d2x * u.x + d2y * u.y + d2z * u.z) * invV2) * 0.5)
    local al = r4(((color[4] or 255) / 255) * (alpha or 1.0))
    emit2d(u1, v1, u2, v2, color[1], color[2], color[3], al, width or 1)
    return true
end

local boxU, boxV, boxX, boxY, boxZ, boxD = {}, {}, {}, {}, {}, {}

function M.obb(mn, mx, pos, m, edges, color, alpha, width)
    local P = VX.GizmoPick
    local cam = P.camera()
    local near = P.NEAR_CLIP
    local cp, cf, cr, cu = cam.pos, cam.forward, cam.right, cam.up
    local tanH, tanV = cam.tanH, cam.tanV
    local px, py, pz = pos.x, pos.y, pos.z
    local m1, m2, m3, m4, m5, m6, m7, m8, m9 = m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9]
    local mnx, mny, mnz, mxx, mxy, mxz = mn.x, mn.y, mn.z, mx.x, mx.y, mx.z

    local allBehind, anyBehind = true, false
    local minU, maxU, minV, maxV = 1e9, -1e9, 1e9, -1e9
    for i = 0, 7 do
        local lx = (i & 1) == 0 and mnx or mxx
        local ly = (i & 2) == 0 and mny or mxy
        local lz = (i & 4) == 0 and mnz or mxz
        local wx = px + m1 * lx + m2 * ly + m3 * lz
        local wy = py + m4 * lx + m5 * ly + m6 * lz
        local wz = pz + m7 * lx + m8 * ly + m9 * lz
        local dx, dy, dz = wx - cp.x, wy - cp.y, wz - cp.z
        local z = dx * cf.x + dy * cf.y + dz * cf.z
        local idx = i + 1
        boxX[idx], boxY[idx], boxZ[idx], boxD[idx] = wx, wy, wz, z
        if z >= near then
            allBehind = false
            local u = r4(((dx * cr.x + dy * cr.y + dz * cr.z) / (z * tanH) + 1.0) * 0.5)
            local v = r4((1.0 - (dx * cu.x + dy * cu.y + dz * cu.z) / (z * tanV)) * 0.5)
            boxU[idx], boxV[idx] = u, v
            if u < minU then minU = u end
            if u > maxU then maxU = u end
            if v < minV then minV = v end
            if v > maxV then maxV = v end
        else
            anyBehind = true
            boxU[idx] = nil
        end
    end
    if allBehind then return 0 end
    if not anyBehind and (maxU < -0.05 or minU > 1.05 or maxV < -0.05 or minV > 1.05) then
        return 0
    end

    local r, g, b = color[1], color[2], color[3]
    local al = r4(((color[4] or 255) / 255) * (alpha or 1.0))
    local w = width or 1
    local drawn = 0
    if not anyBehind then
        for i = 1, #edges do
            local e = edges[i]
            local i1, i2 = e[1], e[2]
            emit2d(boxU[i1], boxV[i1], boxU[i2], boxV[i2], r, g, b, al, w)
            drawn = drawn + 1
        end
        return drawn
    end

    for i = 1, #edges do
        local e = edges[i]
        local i1, i2 = e[1], e[2]
        local d1, d2 = boxD[i1], boxD[i2]
        if d1 >= near and d2 >= near then
            emit2d(boxU[i1], boxV[i1], boxU[i2], boxV[i2], r, g, b, al, w)
            drawn = drawn + 1
        elseif d1 >= near or d2 >= near then
            local t = (near - d1) / (d2 - d1)
            local cx = boxX[i1] + (boxX[i2] - boxX[i1]) * t
            local cy = boxY[i1] + (boxY[i2] - boxY[i1]) * t
            local cz = boxZ[i1] + (boxZ[i2] - boxZ[i1]) * t
            local dx, dy, dz = cx - cp.x, cy - cp.y, cz - cp.z
            local cu2 = r4(((dx * cr.x + dy * cr.y + dz * cr.z) / (near * tanH) + 1.0) * 0.5)
            local cv2 = r4((1.0 - (dx * cu.x + dy * cu.y + dz * cu.z) / (near * tanV)) * 0.5)
            if d1 < near then
                emit2d(cu2, cv2, boxU[i2], boxV[i2], r, g, b, al, w)
            else
                emit2d(boxU[i1], boxV[i1], cu2, cv2, r, g, b, al, w)
            end
            drawn = drawn + 1
        end
    end
    return drawn
end

function M.fill(points, color, alpha)
    local P = VX.GizmoPick
    local cam, near = P.camera(), P.NEAR_CLIP
    local p = {}
    local n = 0
    for i = 1, #points do
        local pt = points[i]
        local u, v = projectScalar(pt.x, pt.y, pt.z, cam, near)
        if not u then return false end
        n = n + 1; p[n] = u
        n = n + 1; p[n] = v
    end
    fills[#fills + 1] = {
        r = color[1], g = color[2], b = color[3],
        a = r4(((color[4] or 255) / 255) * (alpha or 1.0)),
        p = p,
    }
    cur, curR = nil, nil
    return true
end

function M.rect2d(u1, v1, u2, v2, color, alpha, width, fillAlpha)
    local a, b = r4(min(u1, u2)), r4(min(v1, v2))
    local c, d = r4(max(u1, u2)), r4(max(v1, v2))
    local cr, cg, cb = color[1], color[2], color[3]
    if fillAlpha and fillAlpha > 0 then
        fills[#fills + 1] = { r = cr, g = cg, b = cb, a = r4(fillAlpha), p = { a, b, c, b, c, d, a, d } }
    end
    strokes[#strokes + 1] = {
        r = cr, g = cg, b = cb, a = r4(((color[4] or 255) / 255) * (alpha or 1.0)),
        w = width or 1, p = { a, b, c, b, c, d, a, d, a, b },
    }
    cur, curR = nil, nil
end

local function encodePayload()
    local buf = { '{"s":[' }
    local bi = 1
    for i = 1, #strokes do
        local s = strokes[i]
        if i > 1 then bi = bi + 1; buf[bi] = ',' end
        bi = bi + 1; buf[bi] = '{"c":['
        bi = bi + 1; buf[bi] = s.r
        bi = bi + 1; buf[bi] = ','
        bi = bi + 1; buf[bi] = s.g
        bi = bi + 1; buf[bi] = ','
        bi = bi + 1; buf[bi] = s.b
        bi = bi + 1; buf[bi] = ','
        bi = bi + 1; buf[bi] = s.a
        bi = bi + 1; buf[bi] = '],"w":'
        bi = bi + 1; buf[bi] = s.w
        bi = bi + 1; buf[bi] = ',"p":['
        bi = bi + 1; buf[bi] = concat(s.p, ',')
        bi = bi + 1; buf[bi] = ']}'
    end
    bi = bi + 1; buf[bi] = '],"f":['
    for i = 1, #fills do
        local f = fills[i]
        if i > 1 then bi = bi + 1; buf[bi] = ',' end
        bi = bi + 1; buf[bi] = '{"c":['
        bi = bi + 1; buf[bi] = f.r
        bi = bi + 1; buf[bi] = ','
        bi = bi + 1; buf[bi] = f.g
        bi = bi + 1; buf[bi] = ','
        bi = bi + 1; buf[bi] = f.b
        bi = bi + 1; buf[bi] = ','
        bi = bi + 1; buf[bi] = f.a
        bi = bi + 1; buf[bi] = '],"p":['
        bi = bi + 1; buf[bi] = concat(f.p, ',')
        bi = bi + 1; buf[bi] = ']}'
    end
    bi = bi + 1; buf[bi] = ']}'
    return concat(buf)
end

function M.flush()
    local empty = #strokes == 0 and #fills == 0
    if empty and wasEmpty then return end
    local key = empty and '' or encodePayload()
    if key == lastSent then return end
    lastSent = key
    wasEmpty = empty
    SendNuiMessage('{"type":"overlay","payload":' .. (empty and '{"s":[],"f":[]}' or key) .. '}')
end

function M.clear()
    strokes, fills, cur, curR = {}, {}, nil, nil
    lastSent, wasEmpty = '', true
    SendNuiMessage('{"type":"overlay","payload":{"s":[],"f":[]}}')
end

VX.Overlay = M
