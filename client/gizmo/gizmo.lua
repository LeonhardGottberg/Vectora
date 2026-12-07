local M = {}

local Phase <const> = { IDLE = 'IDLE', ACTIVE = 'ACTIVE', HOVER = 'HOVER', DRAG = 'DRAG', LOOK = 'LOOK' }
local AXIS_LOCK_DOT <const> = 0.98
local TANGENT_DEG_PER_PX <const> = 0.4
local RING_FIT <const> = 1.08
local GRID_EXTENT_FACTOR <const> = 2.5
local NOTICE_MS <const> = 4000
local GROUP_CACHE_MS <const> = 250
local GIZMO_LABEL <const> = { translate = 'hist.move', rotate = 'hist.rotate', ground = 'hist.ground' }

local S = {
    phase = Phase.IDLE,
    entity = nil,
    group = {},
    pressConsumed = false,
    mode = 'translate',
    space = Config.Gizmo.DefaultSpace,
    snapEnabled = Config.Gizmo.SnapEnabled,
    snapIndex = 2,
    hover = nil,
    drag = nil,
    tx = nil,
    allow = { translate = true, rotate = true },
    hud = {},
    frameTransforms = nil,
    dimsCache = {},
    groupCache = nil,
    groupRev = 0,
    buildCache = nil,
    cachedHandles = nil,
    pendingDraw = nil,
    renderState = nil,
}

local function requestControl(e)
    if not NetworkGetEntityIsNetworked(e) then return true end
    local N = VX.Natives
    if N.NetworkHasControlOfEntity(e) then return true end
    N.NetworkRequestControlOfEntity(e)
    return false
end

local function setNotice(msg) S.notice, S.noticeAt = msg, GetGameTimer() end

local function copyT(t)
    return { pos = VX.Math.v3copy(t.pos), quat = { x = t.quat.x, y = t.quat.y, z = t.quat.z, w = t.quat.w } }
end

local function axesFor(t)
    if S.space == 'local' then
        local m = VX.Math.quatToMat3(t.quat)
        return { x = VX.Math.mat3Right(m), y = VX.Math.mat3Forward(m), z = VX.Math.mat3Up(m) }
    end
    return { x = { x = 1, y = 0, z = 0 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0, y = 0, z = 1 } }
end

local function sameT(a, b)
    return VX.Math.dist(a.pos, b.pos) < 1e-6 and VX.Math.quatSameRotation(a.quat, b.quat, 1e-12)
end

local function changedMembers(members)
    local changed = {}
    for _, m in ipairs(members) do
        if not sameT(m.before, m.after) then
            changed[#changed + 1] = { entity = m.entity, before = copyT(m.before), after = copyT(m.after) }
        end
    end
    return changed
end

local function beginHistory(kind)
    if not VX.History then return end
    if S.tx then VX.History.abort(S.tx) end
    S.tx = VX.History.begin(GIZMO_LABEL[kind] or 'hist.move', M.entities())
end

local function endHistory(changed)
    local t = S.tx
    S.tx = nil
    if not t or not VX.History then return end
    if changed then VX.History.commit(t) else VX.History.abort(t) end
end

local function isGroup() return #S.group > 1 end
function M.count() return #S.group end
function M.entities() local o = {} for i, e in ipairs(S.group) do o[i] = e end return o end
function M.contains(e)
    for _, x in ipairs(S.group) do if x == e then return true end end
    return false
end
function M.pressConsumed() return S.pressConsumed end
function M.isDragging() return S.phase == Phase.DRAG end

function M.open(entity)
    return M.openGroup({ entity }, entity)
end

function M.openGroup(list, primary)
    VX.Log.debug('gizmo open %d', #(list or {}))
    local group, seen = {}, {}
    for _, e in ipairs(list or {}) do
        if e and not seen[e] and DoesEntityExist(e) and (not GetEntityType or GetEntityType(e) == 3) then
            seen[e] = true
            group[#group + 1] = e
        end
    end
    if #group == 0 then return false, VX.L('err.entityMissing') end
    S.allow.translate = VX.Perms.has('properties.position')
    S.allow.rotate = VX.Perms.has('properties.rotation')
    if not S.allow.translate and not S.allow.rotate then return false, VX.L('err.noRights') end

    local keepMode = S.phase ~= Phase.IDLE and S.mode
    if S.phase ~= Phase.IDLE then M.close() end
    primary = (primary and seen[primary]) and primary or group[1]
    S.group = group
    S.entity = primary
    S.mode = (keepMode and S.allow[keepMode]) and keepMode or (S.allow.translate and 'translate' or 'rotate')
    S.hover, S.drag = nil, nil
    S.dimsCache = {}
    S.groupCache, S.buildCache, S.cachedHandles, S.pendingDraw, S.renderState = nil, nil, nil, nil, nil
    S.groupRev = S.groupRev + 1
    for _, e in ipairs(group) do requestControl(e) end
    VX.GizmoPick.update()
    S.phase = Phase.ACTIVE
    if VX.Brush and VX.Brush.isActive() then VX.Brush.setActive(false) end
    return true
end

function M.close()
    if S.phase == Phase.IDLE then return end
    if S.phase == Phase.DRAG then M.cancel() end
    S.entity, S.hover, S.drag, S.frameTransforms = nil, nil, nil, nil
    S.dimsCache = {}
    S.groupCache, S.buildCache, S.cachedHandles, S.pendingDraw, S.renderState = nil, nil, nil, nil, nil
    S.groupRev = S.groupRev + 1
    S.group = {}
    S.phase = Phase.IDLE
end

function M.invalidate()
    S.groupCache = nil
    S.buildCache = nil
    S.groupRev = S.groupRev + 1
end

local function prune()
    local kept = {}
    for _, e in ipairs(S.group) do if DoesEntityExist(e) then kept[#kept + 1] = e end end
    if #kept == #S.group then return #kept > 0 end
    S.group = kept
    S.groupCache, S.buildCache = nil, nil
    S.groupRev = S.groupRev + 1
    if #kept == 0 then return false end
    if not DoesEntityExist(S.entity or 0) then S.entity = kept[1] end
    return true
end

function M.isOpen() return S.phase ~= Phase.IDLE end
function M.entity() return S.entity end
function M.phase() return S.phase end
function M.transforms() return S.frameTransforms end
function M.dims() return S.dimsCache end
function M.renderState() return S.renderState end

function M.setMode(mode)
    if mode == S.mode or S.phase == Phase.DRAG then return end
    if (mode == 'translate' and S.allow.translate) or (mode == 'rotate' and S.allow.rotate) then
        S.mode = mode
        S.hover = nil
        S.buildCache = nil
    end
end

function M.setSpace(space)
    if S.phase == Phase.DRAG or (space ~= 'world' and space ~= 'local') then return end
    if space ~= S.space then
        S.space = space
        S.groupCache = nil
        S.buildCache = nil
        S.groupRev = S.groupRev + 1
    end
end

local function modelDims(entity)
    local c = S.dimsCache[entity]
    if c ~= nil then return c or nil end
    local d = VX.Bounds and VX.Bounds.dimsOf(entity) or nil
    S.dimsCache[entity] = d or false
    return d
end

local function boxCenter(e, t)
    local d = modelDims(e)
    if not d then return t.pos end
    local m = t.mat or VX.Math.quatToMat3(t.quat)
    local cx = (d.min.x + d.max.x) * 0.5
    local cy = (d.min.y + d.max.y) * 0.5
    local cz = (d.min.z + d.max.z) * 0.5
    return {
        x = t.pos.x + m[1] * cx + m[2] * cy + m[3] * cz,
        y = t.pos.y + m[4] * cx + m[5] * cy + m[6] * cz,
        z = t.pos.z + m[7] * cx + m[8] * cy + m[9] * cz,
    }
end

local function groupCacheValid()
    local gc = S.groupCache
    return gc ~= nil and gc.space == S.space and (GetGameTimer() - gc.at) < GROUP_CACHE_MS
end

local function frameOf()
    if not isGroup() then
        local ft = {}
        S.frameTransforms = ft
        local t = VX.Transform.read(S.entity)
        if t then ft[S.entity] = t end
        return t
    end
    if groupCacheValid() then
        S.frameTransforms = S.groupCache.transforms
        return S.groupCache.frame
    end
    local ft = {}
    S.frameTransforms = ft
    local Mth = VX.Math
    local cx, cy, cz, n = 0, 0, 0, 0
    for i = 1, #S.group do
        local e = S.group[i]
        local t = VX.Transform.read(e)
        if t then
            ft[e] = t
            local bc = boxCenter(e, t)
            cx, cy, cz, n = cx + bc.x, cy + bc.y, cz + bc.z, n + 1
        end
    end
    if n == 0 then return VX.Transform.read(S.entity) end
    local tp = (S.space == 'local') and ft[S.entity] or nil
    local q = tp and tp.quat or Mth.quatIdentity()
    local mat = tp and tp.mat or { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
    local frame = { pos = { x = cx / n, y = cy / n, z = cz / n }, quat = q, mat = mat }
    S.groupRev = S.groupRev + 1
    S.groupCache = { at = GetGameTimer(), space = S.space, frame = frame, transforms = ft, radius = nil }
    return frame
end

local function groupPivot(t)
    if S.mode ~= 'rotate' then return t.pos, 0 end
    if S.groupCache and S.groupCache.radius ~= nil then return t.pos, S.groupCache.radius end
    local Mth = VX.Math
    local ft = S.frameTransforms
    local radius = 0
    for i = 1, #S.group do
        local e = S.group[i]
        local te = (ft and ft[e]) or VX.Transform.read(e)
        if te then
            local d = modelDims(e)
            local corners = d and Mth.obbCorners(d.min, d.max, te.pos, te.mat or Mth.quatToMat3(te.quat)) or { te.pos }
            for j = 1, #corners do
                local dist = Mth.dist(corners[j], t.pos)
                if dist > radius then radius = dist end
            end
        end
    end
    if S.groupCache then S.groupCache.radius = radius end
    return t.pos, radius
end

local function pivotFor(t)
    if isGroup() then return groupPivot(t) end
    local d = modelDims(S.entity)
    if not d then return t.pos, 0 end
    local radius = S.mode == 'rotate' and (VX.Math.dist(d.min, d.max) * 0.5) or 0
    return boxCenter(S.entity, t), radius
end

local function sizeFor(pivot, radius, mode)
    local L = VX.GizmoRender.scaleFor(pivot)
    if mode == 'rotate' then return math.max(L, radius * RING_FIT) end
    return L
end

local function findHandle(handles, id)
    for _, h in ipairs(handles) do if h.id == id then return h end end
end

local function beginDrag(h, t, axes, pivot, size)
    if isGroup() and not prune() then return nil end
    local Mth, P, I = VX.Math, VX.GizmoPick, VX.GizmoInput
    local o = pivot or t.pos
    local origin, dir = P.ray(I.cursor())
    local d = Mth.normalize(Mth.sub(o, P.camera().pos))
    local allControl = true
    for _, e in ipairs(S.group) do if not requestControl(e) then allControl = false end end
    if not allControl then
        setNotice(VX.L('gizmo.waitControl'))
        return nil
    end
    setNotice(nil)
    local drag = { id = h.id, kind = h.kind, start = copyT(t), axes = axes, startCursor = { I.cursor() },
        pivot = Mth.v3copy(o), size = size, members = {} }
    for _, e in ipairs(S.group) do
        local te = VX.Transform.read(e)
        if te then drag.members[#drag.members + 1] = { entity = e, start = copyT(te) } end
    end

    if h.kind == 'axis' then
        if math.abs(Mth.dot(h.axis, d)) > AXIS_LOCK_DOT then return nil end
        drag.axis = h.axis
        drag.normal = Mth.axisDragNormal(h.axis, d)
        if not drag.normal then return nil end
        local hit = Mth.rayPlane(origin, dir, o, drag.normal)
        if not hit then return nil end
        drag.t0 = Mth.dot(Mth.sub(hit, o), h.axis)
    elseif h.kind == 'plane' then
        drag.a, drag.b = axes[h.axisKeys[1]], axes[h.axisKeys[2]]
        drag.normal = h.normal
        local hit = Mth.rayPlane(origin, dir, o, h.normal)
        if not hit then return nil end
        drag.hit0 = hit
    else
        drag.axis = h.axis
        drag.angle = 0.0
        drag.tangentMode = h.edgeOn
        local hit = not h.edgeOn and Mth.rayPlane(origin, dir, o, h.axis) or nil
        if hit then
            drag.rPrev = Mth.normalize(Mth.sub(hit, o))
            drag.r0 = drag.rPrev
        else
            drag.tangentMode = true
            local okA, ax, ay = P.project(o)
            local okB, bx, by = P.project(Mth.add(o, h.axis))
            local tx, ty = 1.0, 0.0
            if okA and okB and (math.abs(bx - ax) + math.abs(by - ay)) > 1e-3 then
                local l = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
                tx, ty = -(by - ay) / l, (bx - ax) / l
            end
            drag.tangent = { tx, ty }
            local toCam = Mth.sub(P.camera().pos, o)
            local r0, l = Mth.normalize(Mth.sub(toCam, Mth.scale(h.axis, Mth.dot(toCam, h.axis))))
            drag.r0 = l > 1e-6 and r0 or axes[h.axisKey == 'x' and 'y' or 'x']
        end
    end
    return drag
end

local RING_START <const> = { rx = 'y', ry = 'z', rz = 'x' }

local function gridPlane(axes, drag)
    local Mth = VX.Math
    if drag and drag.kind == 'plane' then return drag.a, drag.b end
    if drag and drag.kind == 'axis' then
        if math.abs(Mth.dot(drag.axis, axes.z)) < 0.5 then
            local other = math.abs(Mth.dot(drag.axis, axes.x)) > 0.5 and axes.y or axes.x
            return drag.axis, other
        end
        local view = Mth.normalize(Mth.sub(drag.start.pos, VX.GizmoPick.camera().pos))
        local n1, n2 = math.abs(Mth.dot(axes.x, view)), math.abs(Mth.dot(axes.y, view))
        return drag.axis, (n1 >= n2) and axes.y or axes.x
    end
    return axes.x, axes.y
end

local function drawSnapAids(t, axes, L, handles)
    if not S.snapEnabled or not Config.Gizmo.Grid.Enabled then return end
    local I, R = VX.GizmoInput, VX.GizmoRender
    local drag = S.drag
    if S.mode == 'translate' then
        local step = I.snapStep('translate', S)
        local anchor = drag and drag.start.pos or t.pos
        local a, b = gridPlane(axes, drag)
        R.drawGrid(anchor, a, b, step, L * GRID_EXTENT_FACTOR)
    else
        local step = I.snapStep('rotate', S)
        local pv = drag and drag.pivot or select(1, pivotFor(t))
        local ringId = drag and drag.id or S.hover or 'rz'
        local h = findHandle(handles, ringId)
        if not h or h.kind ~= 'ring' then return end
        local r0 = (drag and drag.r0) or axes[RING_START[ringId]]
        R.drawAngleTicks(pv, h.axis, r0, step, (drag and drag.size) or L)
    end
end

local function updateDrag(drag)
    local Mth, P, I = VX.Math, VX.GizmoPick, VX.GizmoInput
    local o = drag.pivot
    local p0 = drag.start.pos
    local origin, dir = P.ray(I.cursor())
    local step, snapLabel

    if drag.kind == 'axis' then
        step, snapLabel = I.snapStep('translate', S)
        local hit = Mth.rayPlane(origin, dir, o, drag.normal)
        if hit then drag.last = Mth.dot(Mth.sub(hit, o), drag.axis) - drag.t0 end
        local delta = Mth.snap(drag.last or 0.0, step)
        drag.value = delta
        drag.current = { pos = Mth.add(p0, Mth.scale(drag.axis, delta)), quat = drag.start.quat }
    elseif drag.kind == 'plane' then
        step, snapLabel = I.snapStep('translate', S)
        local hit = Mth.rayPlane(origin, dir, o, drag.normal)
        if hit then drag.lastOff = Mth.sub(hit, drag.hit0) end
        local off = drag.lastOff or { x = 0, y = 0, z = 0 }
        local da, db = Mth.snap(Mth.dot(off, drag.a), step), Mth.snap(Mth.dot(off, drag.b), step)
        drag.value = { da, db }
        drag.current = { pos = Mth.add(p0, Mth.add(Mth.scale(drag.a, da), Mth.scale(drag.b, db))), quat = drag.start.quat }
    else
        step, snapLabel = I.snapStep('rotate', S)
        if drag.tangentMode then
            local u, v = I.cursor()
            local px, py = P.toPixels(u - drag.startCursor[1], v - drag.startCursor[2])
            local _, h = P.viewport()
            drag.angle = math.rad((px * drag.tangent[1] + py * drag.tangent[2]) * TANGENT_DEG_PER_PX * 1080.0 / h)
        else
            local hit = Mth.rayPlane(origin, dir, o, drag.axis)
            if hit then
                local r, l = Mth.normalize(Mth.sub(hit, o))
                if l > 1e-6 then
                    drag.angle = drag.angle + Mth.signedAngle(drag.axis, drag.rPrev, r)
                    drag.rPrev = r
                end
            end
        end
        local deg = Mth.snap(math.deg(drag.angle), step)
        drag.value = deg
        local q = Mth.quatMul(Mth.quatFromAxisAngle(drag.axis, math.rad(deg)), drag.start.quat)
        drag.current = { pos = drag.start.pos, quat = Mth.quatCanonical(Mth.quatNormalize(q)) }
    end
    drag.snap = step
    drag.snapLabel = snapLabel
    return drag.current
end

local function memberFor(m, s, f)
    local Mth = VX.Math
    local D = Mth.quatMul(f.quat, Mth.quatConj(s.quat))
    local p = Mth.add(f.pos, Mth.quatRotate(D, Mth.sub(m.start.pos, s.pos)))
    local q = Mth.quatCanonical(Mth.quatNormalize(Mth.quatMul(D, m.start.quat)))
    return { pos = p, quat = q }
end

local function applyFrame(drag, f)
    S.groupCache, S.buildCache = nil, nil
    if not isGroup() then
        if DoesEntityExist(S.entity) then VX.Transform.writeNow(S.entity, f.pos, f.quat) end
        return
    end
    local Mth = VX.Math
    local ft = {}
    S.frameTransforms = ft
    for _, m in ipairs(drag.members) do
        if DoesEntityExist(m.entity) then
            local t = memberFor(m, drag.start, f)
            VX.Transform.writeNow(m.entity, t.pos, t.quat)
            ft[m.entity] = { pos = t.pos, quat = t.quat, mat = Mth.quatToMat3(t.quat) }
        end
    end
end

function M.commit()
    local drag = S.drag
    if not drag then return end
    S.drag = nil
    S.phase = Phase.ACTIVE
    M.invalidate()
    if not drag.current then endHistory(false); return end
    local members
    if not isGroup() then
        members = changedMembers({ { entity = S.entity, before = drag.start, after = drag.current } })
    else
        local all = {}
        for _, m in ipairs(drag.members) do
            all[#all + 1] = { entity = m.entity, before = m.start, after = memberFor(m, drag.start, drag.current) }
        end
        members = changedMembers(all)
    end
    for _, m in ipairs(members) do VX.Registry.touch(m.entity) end
    endHistory(#members > 0)
end

function M.cancel()
    local drag = S.drag
    if not drag then return end
    S.drag = nil
    M.invalidate()
    if isGroup() then
        for _, m in ipairs(drag.members) do
            if DoesEntityExist(m.entity) then
                VX.Transform.writeNow(m.entity, m.start.pos, m.start.quat)
                VX.Registry.refreshOne(m.entity)
            end
        end
    elseif DoesEntityExist(S.entity) then
        VX.Transform.writeNow(S.entity, drag.start.pos, drag.start.quat)
        VX.Registry.refreshOne(S.entity)
    end
    S.phase = Phase.ACTIVE
    endHistory(false)
end

local function hotkeys(t)
    local I = VX.GizmoInput
    if I.pressed('ToggleMode') then M.setMode(S.mode == 'translate' and 'rotate' or 'translate') end
    if I.pressed('ToggleSpace') then M.setSpace(S.space == 'world' and 'local' or 'world') end
    if I.pressed('ToggleSnap') then S.snapEnabled = not S.snapEnabled end
    if I.pressed('CycleSnap') then
        local list = S.mode == 'rotate' and Config.Gizmo.SnapAngle or Config.Gizmo.SnapGrid
        S.snapIndex = S.snapIndex % #list + 1
    end
    if I.pressed('Clone') and not S.drag then VX.Main.cloneForGizmo(isGroup() and M.entities() or S.entity) end
    if I.pressed('Ground') and S.allow.translate and isGroup() then
        setNotice(VX.L('gizmo.groundSingle'))
    elseif I.pressed('Ground') and S.allow.translate then
        if not requestControl(S.entity) then
            setNotice(VX.L('gizmo.waitControl'))
            return false
        end
        beginHistory('ground')
        local after = VX.Transform.placeOnGround(S.entity)
        local changed = after ~= nil and not sameT(t, after)
        if changed then VX.Registry.touch(S.entity) end
        endHistory(changed)
        return changed
    end
    return false
end

function M.draw()
    local d = S.pendingDraw
    if not d then return end
    local R = VX.GizmoRender
    if d.snap then drawSnapAids(d.t, d.axes, d.L, d.handles) end
    if d.dragGuide == 'ring' then
        R.drawRotateGuide(d.dp, d.drag.axis, d.drag.r0, math.rad(d.drag.value), d.L)
    elseif d.dragGuide == 'translate' then
        local list = d.drag.kind == 'axis' and { d.drag.axis } or { d.drag.a, d.drag.b }
        R.drawTranslateGuide(d.drag.pivot, d.dp, list, d.L)
    end
    R.draw(d.handles, d.hover, d.active)
end

local function recordRenderState(t, pv, L, hover, active, snapEnabled, snapStep)
    local isLoc = S.space == 'local'
    local q = (t and t.quat) or nil
    S.renderState = {
        phase = S.phase,
        mode = S.mode,
        space = S.space,
        hover = hover,
        active = active,
        snapEnabled = snapEnabled,
        snapStep = snapStep,
        count = #S.group,
        groupRev = S.groupRev,
        px = pv and pv.x or 0,
        py = pv and pv.y or 0,
        pz = pv and pv.z or 0,
        L = L or 0,
        qx = (isLoc or not isGroup()) and q and q.x or 0,
        qy = (isLoc or not isGroup()) and q and q.y or 0,
        qz = (isLoc or not isGroup()) and q and q.z or 0,
        qw = (isLoc or not isGroup()) and q and q.w or 1,
    }
end

function M.tick(skipCamUpdate, deferDraw)
    if S.phase == Phase.IDLE then return true, true end
    local I, P, R, Mth = VX.GizmoInput, VX.GizmoPick, VX.GizmoRender, VX.Math

    S.pressConsumed = false
    S.pendingDraw = nil
    local useCache = isGroup() and S.phase ~= Phase.DRAG and groupCacheValid()
    if not useCache then
        S.frameTransforms = nil
        if not prune() then
            M.close()
            return true, true
        end
    else
        S.frameTransforms = S.groupCache.transforms
    end

    local looking = S.phase == Phase.LOOK
    I.begin(not looking)
    if not skipCamUpdate then P.update() end

    local t, axes, pv, L, handles
    local function layout(tt)
        t = tt
        axes = S.drag and S.drag.axes or axesFor(t)
        local radius
        pv, radius = pivotFor(t)
        L = sizeFor(pv, radius, S.mode)
        local bc = S.buildCache
        local camRev = P.revision()
        local isLoc = S.space == 'local'
        local qx, qy, qz, qw = isLoc and t.quat.x or 0, isLoc and t.quat.y or 0, isLoc and t.quat.z or 0, isLoc and t.quat.w or 1
        if not S.drag and bc and S.cachedHandles
            and bc.camRev == camRev and bc.mode == S.mode and bc.space == S.space
            and bc.px == pv.x and bc.py == pv.y and bc.pz == pv.z and bc.L == L
            and bc.qx == qx and bc.qy == qy and bc.qz == qz and bc.qw == qw then
            handles = S.cachedHandles
        else
            handles = R.build(pv, axes, L, S.mode)
            if not S.drag then
                S.buildCache = {
                    camRev = camRev, mode = S.mode, space = S.space,
                    px = pv.x, py = pv.y, pz = pv.z, L = L,
                    qx = qx, qy = qy, qz = qz, qw = qw,
                }
                S.cachedHandles = handles
            else
                S.buildCache = nil
            end
        end
    end

    local function finish(drawSpec, tHud, pvDraw, LDraw, hoverDraw, activeDraw, allowSnap)
        S.pendingDraw = drawSpec
        local hud = M.updateHud(tHud)
        local snapStep = (allowSnap and S.snapEnabled) and I.snapStep(S.mode == 'rotate' and 'rotate' or 'translate', S) or nil
        recordRenderState(tHud, pvDraw, LDraw, hoverDraw, activeDraw, allowSnap and S.snapEnabled or false, snapStep)
        if not deferDraw then M.draw() end
        return hud
    end

    if looking then
        local t0 = frameOf()
        if not t0 then M.close(); return true, true end
        layout(t0)
        if not I.held('Look') then S.phase = Phase.ACTIVE end
        finish({ snap = true, t = t, axes = axes, L = L, handles = handles }, t, pv, L, nil, nil, true)
        return true, true
    end

    if S.phase == Phase.DRAG then
        if I.pressed('Look') then
            M.cancel()
        elseif not I.held('Grab') then
            updateDrag(S.drag)
            applyFrame(S.drag, S.drag.current)
            M.commit()
        else
            local cur = updateDrag(S.drag)
            applyFrame(S.drag, cur)
            local dp = S.drag.kind == 'ring' and S.drag.pivot
                or Mth.add(S.drag.pivot, Mth.sub(cur.pos, S.drag.start.pos))
            L = S.drag.size or L
            handles = R.build(dp, S.drag.axes, L, S.mode)
            finish({
                snap = true, t = cur, axes = S.drag.axes, L = L, handles = handles,
                dragGuide = S.drag.kind == 'ring' and 'ring' or 'translate',
                drag = S.drag, dp = dp, active = S.drag.id,
            }, cur, dp, L, nil, S.drag.id, true)
            return false, false
        end
    end

    local t0 = frameOf()
    if not t0 then M.close(); return true, true end
    if I.pressed('Look') then
        layout(t0)
        S.phase = Phase.LOOK
        finish({ snap = false, t = t, axes = axes, L = L, handles = handles }, t, pv, L, nil, nil, false)
        return true, true
    end

    local moved = hotkeys(t0)
    if moved then
        M.invalidate()
        if not prune() then M.close(); return true, true end
    end
    layout((moved and frameOf()) or t0)

    local u, v = I.cursor()
    S.hover = P.hover(handles, u, v)
    S.phase = S.hover and Phase.HOVER or Phase.ACTIVE

    if I.pressed('Grab') and S.hover then
        local h = findHandle(handles, S.hover)
        local drag = h and beginDrag(h, t, axes, pv, L)
        if drag then
            S.drag = drag
            beginHistory(S.mode)
            S.pressConsumed = true
            updateDrag(drag)
            S.phase = Phase.DRAG
        end
    end

    local activeId = S.drag and S.drag.id
    finish({ snap = true, t = t, axes = axes, L = L, handles = handles, hover = S.hover, active = activeId },
        t, pv, L, S.hover, activeId, true)
    return not I.ctrl(), false
end

function M.updateHud(t)
    local d = S.drag
    if S.notice and GetGameTimer() - (S.noticeAt or 0) > NOTICE_MS then S.notice = nil end
    local step, key
    if d then step, key = d.snap, d.snapLabel
    else step, key = VX.GizmoInput.snapStep(S.mode == 'rotate' and 'rotate' or 'translate', S) end
    S.hud = {
        phase = S.phase, mode = S.mode, space = S.space, hover = S.hover,
        snapEnabled = S.snapEnabled, snapActive = step ~= nil, count = #S.group,
        snapLabel = key and VX.L(key) or nil,
        value = d and d.value,
        pos = t and t.pos, notice = S.notice,
    }
    return S.hud
end

function M.hud() return S.hud end

VX.Gizmo = M
