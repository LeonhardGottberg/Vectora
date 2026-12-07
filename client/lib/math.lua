local M = {}

local sin, cos, atan, asin, sqrt, abs, rad, deg, floor, huge =
    math.sin, math.cos, math.atan, math.asin, math.sqrt, math.abs, math.rad, math.deg, math.floor, math.huge

M.EPS = 1e-9

function M.clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

function M.snap(value, step)
    if not step or step <= 0 then return value end
    return floor(value / step + 0.5) * step
end

function M.wrapDeg(a)
    a = (a + 180.0) % 360.0 - 180.0
    if a == -180.0 then a = 180.0 end
    return a
end

function M.v3copy(v) return { x = v.x, y = v.y, z = v.z } end
function M.v3fromArray(a) return { x = a[1] + 0.0, y = a[2] + 0.0, z = a[3] + 0.0 } end

function M.add(a, b)   return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z } end
function M.sub(a, b)   return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z } end
function M.scale(a, s) return { x = a.x * s, y = a.y * s, z = a.z * s } end
function M.dot(a, b)   return a.x * b.x + a.y * b.y + a.z * b.z end

function M.cross(a, b)
    return {
        x = a.y * b.z - a.z * b.y,
        y = a.z * b.x - a.x * b.z,
        z = a.x * b.y - a.y * b.x,
    }
end

function M.len(a) return sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
function M.dist(a, b) return M.len(M.sub(a, b)) end

function M.normalize(a)
    local l = M.len(a)
    if l < M.EPS then return { x = 0.0, y = 0.0, z = 0.0 }, 0.0 end
    return { x = a.x / l, y = a.y / l, z = a.z / l }, l
end

function M.vmin(a, b) return { x = a.x < b.x and a.x or b.x, y = a.y < b.y and a.y or b.y, z = a.z < b.z and a.z or b.z } end
function M.vmax(a, b) return { x = a.x > b.x and a.x or b.x, y = a.y > b.y and a.y or b.y, z = a.z > b.z and a.z or b.z } end

function M.eulerToMat3(pitch, roll, yaw)
    local p, r, y = rad(pitch), rad(roll), rad(yaw)
    local cp, sp = cos(p), sin(p)
    local cr, sr = cos(r), sin(r)
    local cy, sy = cos(y), sin(y)
    return {
        cy * cr - sy * sp * sr, -sy * cp, cy * sr + sy * sp * cr,
        sy * cr + cy * sp * sr,  cy * cp, sy * sr - cy * sp * cr,
        -cp * sr,                sp,      cp * cr,
    }
end

function M.mat3ToEuler(m)
    local sp = M.clamp(m[8], -1.0, 1.0)
    local pitch = asin(sp)
    local roll, yaw
    if abs(sp) < 0.9999999 then
        yaw  = atan(-m[2], m[5])
        roll = atan(-m[7], m[9])
    else
        roll = 0.0
        yaw  = atan(m[4], m[1])
    end
    return deg(pitch), deg(roll), deg(yaw)
end

function M.mat3FromBasis(right, forward, up)
    local f = M.normalize(forward)
    local r = M.normalize(M.sub(right, M.scale(f, M.dot(right, f))))
    local u = M.cross(r, f)
    if up and M.dot(u, up) < 0 then u = M.scale(u, -1.0) end
    return {
        r.x, f.x, u.x,
        r.y, f.y, u.y,
        r.z, f.z, u.z,
    }
end

function M.mat3Col(m, c) return { x = m[c], y = m[3 + c], z = m[6 + c] } end
function M.mat3Right(m)   return M.mat3Col(m, 1) end
function M.mat3Forward(m) return M.mat3Col(m, 2) end
function M.mat3Up(m)      return M.mat3Col(m, 3) end

function M.mat3MulVec(m, v)
    return {
        x = m[1] * v.x + m[2] * v.y + m[3] * v.z,
        y = m[4] * v.x + m[5] * v.y + m[6] * v.z,
        z = m[7] * v.x + m[8] * v.y + m[9] * v.z,
    }
end

function M.mat3Mul(a, b)
    local r = {}
    for i = 0, 2 do
        for j = 1, 3 do
            r[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[3 + j] + a[i * 3 + 3] * b[6 + j]
        end
    end
    return r
end

function M.mat3Transpose(m)
    return { m[1], m[4], m[7], m[2], m[5], m[8], m[3], m[6], m[9] }
end

function M.mat3MaxDiff(a, b)
    local d = 0.0
    for i = 1, 9 do
        local e = abs(a[i] - b[i])
        if e > d then d = e end
    end
    return d
end

function M.quatIdentity() return { x = 0.0, y = 0.0, z = 0.0, w = 1.0 } end
function M.quatFromArray(a) return { x = a[1] + 0.0, y = a[2] + 0.0, z = a[3] + 0.0, w = a[4] + 0.0 } end

function M.quatMul(a, b)
    return {
        w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
        x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
    }
end

function M.quatConj(q) return { x = -q.x, y = -q.y, z = -q.z, w = q.w } end

function M.quatNormalize(q)
    local l = sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
    if l < M.EPS then return M.quatIdentity() end
    return { x = q.x / l, y = q.y / l, z = q.z / l, w = q.w / l }
end

function M.quatCanonical(q)
    if q.w < 0 then return { x = -q.x, y = -q.y, z = -q.z, w = -q.w } end
    return q
end

function M.quatFromAxisAngle(axis, angle)
    local h = angle * 0.5
    local s = sin(h)
    return { x = axis.x * s, y = axis.y * s, z = axis.z * s, w = cos(h) }
end

function M.eulerToQuat(pitch, roll, yaw)
    local hp, hr, hy = rad(pitch) * 0.5, rad(roll) * 0.5, rad(yaw) * 0.5
    local cp, sp = cos(hp), sin(hp)
    local cr, sr = cos(hr), sin(hr)
    local cy, sy = cos(hy), sin(hy)
    return {
        x = cy * sp * cr - sy * cp * sr,
        y = cy * cp * sr + sy * sp * cr,
        z = sy * cp * cr + cy * sp * sr,
        w = cy * cp * cr - sy * sp * sr,
    }
end

function M.quatToMat3(q)
    local x, y, z, w = q.x, q.y, q.z, q.w
    return {
        1 - 2 * (y * y + z * z), 2 * (x * y - z * w),     2 * (x * z + y * w),
        2 * (x * y + z * w),     1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
        2 * (x * z - y * w),     2 * (y * z + x * w),     1 - 2 * (x * x + y * y),
    }
end

function M.mat3ToQuat(m)
    local m00, m01, m02 = m[1], m[2], m[3]
    local m10, m11, m12 = m[4], m[5], m[6]
    local m20, m21, m22 = m[7], m[8], m[9]
    local tr = m00 + m11 + m22
    local q
    if tr > 0 then
        local s = sqrt(tr + 1.0) * 2
        q = { w = 0.25 * s, x = (m21 - m12) / s, y = (m02 - m20) / s, z = (m10 - m01) / s }
    elseif m00 > m11 and m00 > m22 then
        local s = sqrt(1.0 + m00 - m11 - m22) * 2
        q = { w = (m21 - m12) / s, x = 0.25 * s, y = (m01 + m10) / s, z = (m02 + m20) / s }
    elseif m11 > m22 then
        local s = sqrt(1.0 + m11 - m00 - m22) * 2
        q = { w = (m02 - m20) / s, x = (m01 + m10) / s, y = 0.25 * s, z = (m12 + m21) / s }
    else
        local s = sqrt(1.0 + m22 - m00 - m11) * 2
        q = { w = (m10 - m01) / s, x = (m02 + m20) / s, y = (m12 + m21) / s, z = 0.25 * s }
    end
    return M.quatCanonical(M.quatNormalize(q))
end

function M.quatToEuler(q) return M.mat3ToEuler(M.quatToMat3(q)) end

function M.quatRotate(q, v) return M.mat3MulVec(M.quatToMat3(q), v) end

function M.quatSameRotation(a, b, eps)
    local d = abs(a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w)
    return d >= 1.0 - (eps or 1e-9)
end

function M.ymapFromWorld(q) return M.quatConj(q) end

function M.worldFromYmap(fq) return M.quatCanonical(M.quatNormalize(M.quatConj(fq))) end

function M.worldFromLegacyQuaternion(lq)
    return M.quatCanonical(M.quatNormalize({ x = lq.x, y = lq.y, z = lq.z, w = -lq.w }))
end

function M.aabbEmpty()
    return { min = { x = huge, y = huge, z = huge }, max = { x = -huge, y = -huge, z = -huge } }
end

function M.aabbFromModel(mn, mx, pos, m, s)
    local sx, sy, sz = 1.0, 1.0, 1.0
    if s then sx, sy, sz = s.x, s.y, s.z end
    local cx, cy, cz = (mn.x + mx.x) * 0.5 * sx, (mn.y + mx.y) * 0.5 * sy, (mn.z + mx.z) * 0.5 * sz
    local ex, ey, ez = (mx.x - mn.x) * 0.5 * abs(sx), (mx.y - mn.y) * 0.5 * abs(sy), (mx.z - mn.z) * 0.5 * abs(sz)

    local wx = pos.x + m[1] * cx + m[2] * cy + m[3] * cz
    local wy = pos.y + m[4] * cx + m[5] * cy + m[6] * cz
    local wz = pos.z + m[7] * cx + m[8] * cy + m[9] * cz

    local hx = abs(m[1]) * ex + abs(m[2]) * ey + abs(m[3]) * ez
    local hy = abs(m[4]) * ex + abs(m[5]) * ey + abs(m[6]) * ez
    local hz = abs(m[7]) * ex + abs(m[8]) * ey + abs(m[9]) * ez

    return {
        min = { x = wx - hx, y = wy - hy, z = wz - hz },
        max = { x = wx + hx, y = wy + hy, z = wz + hz },
    }
end

function M.obbCorners(mn, mx, pos, m)
    local out = {}
    for i = 0, 7 do
        local l = {
            x = (i & 1) == 0 and mn.x or mx.x,
            y = (i & 2) == 0 and mn.y or mx.y,
            z = (i & 4) == 0 and mn.z or mx.z,
        }
        out[i + 1] = M.add(pos, M.mat3MulVec(m, l))
    end
    return out
end

function M.aabbUnion(acc, b)
    acc.min = M.vmin(acc.min, b.min)
    acc.max = M.vmax(acc.max, b.max)
    return acc
end

function M.aabbExpand(b, d)
    return {
        min = { x = b.min.x - d, y = b.min.y - d, z = b.min.z - d },
        max = { x = b.max.x + d, y = b.max.y + d, z = b.max.z + d },
    }
end

function M.rayPlane(origin, dir, planePoint, planeNormal)
    local denom = M.dot(dir, planeNormal)
    if abs(denom) < 1e-8 then return nil end
    local t = M.dot(M.sub(planePoint, origin), planeNormal) / denom
    if t < 0 then return nil end
    return M.add(origin, M.scale(dir, t)), t
end

function M.axisDragNormal(a, d)
    local n, l = M.normalize(M.cross(a, M.cross(d, a)))
    if l < 1e-6 then return nil end
    return n
end

function M.signedAngle(k, a, b)
    return atan(M.dot(k, M.cross(a, b)), M.dot(a, b))
end

function M.distPointSegment2D(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local l2 = dx * dx + dy * dy
    local t = 0.0
    if l2 > 0 then t = M.clamp(((px - ax) * dx + (py - ay) * dy) / l2, 0.0, 1.0) end
    local qx, qy = ax + t * dx - px, ay + t * dy - py
    return sqrt(qx * qx + qy * qy), t
end

VX.Math = M
