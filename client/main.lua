VX.State = {
    speed        = Config.Camera.Speed,
    currentSpawn = nil,
    showControls = true,
    showHandles  = false,
}

local M = {}

local C <const> = Config.Controls
local E <const> = VX.Const.Events

local ed = {
    target = nil, hit = nil,
    lastHud = 0,
    busy = false,
    looking = false,
    sel = nil,
    preview = {},
    pendingDelete = nil,
    lastOverlay = nil,
}

local function any(fn, controls)
    if type(controls) ~= 'table' then return fn(0, controls) end
    for _, c in ipairs(controls) do if fn(0, c) then return true end end
    return false
end
local function pressed(c) return any(IsDisabledControlJustPressed, c) end
local function released(c) return any(IsDisabledControlJustReleased, c) end

local function async(fn)
    if ed.busy then return end
    ed.busy = true
    CreateThread(function()
        local ok, err = pcall(fn)
        if not ok then VX.Log.error('Editor-Aktion: %s', tostring(err)) end
        ed.busy = false
    end)
end

function M.enable()
    if VX.Freecam.isActive() then return end
    VX.Freecam.enable()
    VX.Nui.send('showHud', {})
end

function M.disable()
    ed.sel, ed.preview, ed.looking, ed.pendingDelete, ed.wasFocused, ed.lastOverlay = nil, {}, false, nil, false, nil
    VX.GizmoInput.reset()
    VX.Brush.reset()
    VX.Preview.clear()
    if VX.Gizmo.isOpen() then VX.Gizmo.close() end
    VX.Freecam.disable()
    VX.Overlay.clear()
    VX.Nui.send('hideHud', {})
    VX.Nui.focus(false)
end

function M.toggle()
    if VX.Freecam.isActive() then M.disable() else M.enable() end
end

function M.isActive() return VX.Freecam.isActive() end

local function pickAt(u, v)
    local origin, dir = VX.GizmoPick.ray(u, v)
    local hit, ent, dist = VX.Transform.raycast(origin, dir, 500.0, PlayerPedId())
    if ent and dist and dist >= 100.0 then ent = nil end
    return hit, ent
end

local function updateTarget()
    if ed.looking then
        ed.hit, ed.target = nil, nil
        return
    end
    local u, v = VX.GizmoInput.cursor()
    ed.hit, ed.target = pickAt(u, v)
end

local function spawnCurrent()
    local cur = VX.State.currentSpawn
    if not cur or not ed.hit then return end
    local _, _, yaw = VX.Freecam.rotation()
    local q = VX.Math.eulerToQuat(0, 0, yaw)
    local def = {
        kind = cur.kind, model = cur.model, hash = GetHashKey(cur.model),
        pos = { ed.hit.x, ed.hit.y, ed.hit.z }, rot = { 0.0, 0.0, yaw }, quat = { q.x, q.y, q.z, q.w },
        state = { physics = VX.Physics.default(), collision = true, visible = true },
    }
    VX.Ymaps.require(function()
        async(function()
            VX.History.run('hist.spawn', {}, function()
                local h, err = VX.Spawn.fromDef(def)
                if not h then
                    VX.Nui.send('notify', { level = 'error', text = err })
                    return
                end
                VX.Transform.placeOnGround(h)
                VX.Registry.refreshOne(h)
            end)
        end)
    end, 'spawn')
end

local function notifyWarn(err) if err then VX.Nui.send('notify', { level = 'warn', text = err }) end end

local function selectForGizmo(entity)
    if not entity or not DoesEntityExist(entity) or GetEntityType(entity) ~= 3 or not VX.Perms.canModify(entity) then return false end
    local opened, gerr = VX.Gizmo.open(entity)
    if not opened then notifyWarn(gerr) end
    return opened
end

local function openProperties(entity)
    if not DoesEntityExist(entity) or GetEntityType(entity) ~= 3 or not VX.Perms.canModify(entity) then return end
    VX.Nui.send('openPropertiesMenu', VX.Nui.entityInfo(entity))
    VX.Nui.focus(true)
end

local function editorInput()
    local I = VX.GizmoInput
    I.begin(not I.held('Look'))
    local looking = I.held('Look')
    return not I.ctrl(), looking
end

local function setSelection(list, primary)
    if #list == 0 then
        if VX.Gizmo.isOpen() then VX.Gizmo.close() end
        return
    end
    local out = {}
    for _, e in ipairs(list) do
        if DoesEntityExist(e) and GetEntityType(e) == 3 and VX.Perms.canModify(e) then out[#out + 1] = e end
    end
    if #out == 0 then return end
    local p = primary
    if p then
        local keep = false
        for _, e in ipairs(out) do if e == p then keep = true break end end
        if not keep then p = nil end
    end
    local ok, err = VX.Gizmo.openGroup(out, p)
    if not ok then notifyWarn(err) end
end

local function addToSelection(list)
    local out = VX.Gizmo.isOpen() and VX.Gizmo.entities() or {}
    local seen = {}
    for _, e in ipairs(out) do seen[e] = true end
    for _, e in ipairs(list) do if not seen[e] then out[#out + 1] = e; seen[e] = true end end
    setSelection(out, VX.Gizmo.isOpen() and VX.Gizmo.entity() or list[1])
end

local function toggleInSelection(entity)
    if not VX.Select.isYmapProp(entity) then return end
    local cur = VX.Gizmo.isOpen() and VX.Gizmo.entities() or {}
    local out, removed = {}, false
    for _, e in ipairs(cur) do
        if e == entity then removed = true else out[#out + 1] = e end
    end
    if not removed then out[#out + 1] = entity end
    local primary = removed and (VX.Gizmo.entity() ~= entity and VX.Gizmo.entity() or out[1]) or entity
    setSelection(out, primary)
end

local function deleteAt(entity)
    if not entity then return end
    if VX.Gizmo.isOpen() and VX.Gizmo.count() > 1 and VX.Gizmo.contains(entity) then
        ed.pendingDelete = VX.Gizmo.entities()
        VX.Nui.send('confirmDeleteGroup', { n = #ed.pendingDelete })
        VX.Nui.focus(true)
        return
    end
    async(function()
        local ok, err = VX.History.run('hist.delete', { entity }, VX.Spawn.remove, entity)
        if not ok then notifyWarn(err) end
    end)
end

function M.deletePending(confirm)
    local list = ed.pendingDelete
    ed.pendingDelete = nil
    if not confirm or not list then return 0, {} end
    if VX.Gizmo.isOpen() then VX.Gizmo.close() end
    local n, errs = 0, {}
    VX.History.run('hist.delete', list, function()
        for i = #list, 1, -1 do
            local e = list[i]
            if DoesEntityExist(e) then
                local ok, err = VX.Spawn.remove(e)
                if ok then n = n + 1 else errs[#errs + 1] = err end
            end
        end
    end)
    return n, errs
end

local function mouseInput()
    local I, Sel = VX.GizmoInput, VX.Select
    local tapped, tu, tv = I.lookTap()
    if tapped and not VX.Gizmo.isDragging() and not I.uiAt(tu, tv) then
        if VX.Brush.isActive() then
            VX.Brush.eraseAt(tu, tv)
        else
            local _, ent = pickAt(tu, tv)
            deleteAt(ent)
        end
    end
    if VX.Brush.isActive() then
        ed.sel, ed.preview = nil, {}
        VX.Brush.frame(I, ed.looking)
        return
    end
    if ed.looking then ed.sel = nil; return end

    local u, v = I.cursor()
    if I.pressed('Grab') and not VX.Gizmo.pressConsumed() and not VX.Gizmo.isDragging() then
        ed.sel = { u = u, v = v, ctrl = I.ctrl(), entity = ed.target, box = false }
    end
    local s = ed.sel
    if not s then return end
    if I.held('Grab') then
        if not s.box and Sel.isDrag(s.u, s.v, u, v) then s.box, s.snap = true, Sel.snapshot() end
        if s.box then
            s.curU, s.curV = u, v
            ed.preview = Sel.inRect(s.u, s.v, u, v, s.snap)
        end
        return
    end
    ed.sel, ed.preview = nil, {}
    if s.box then
        local list = Sel.inRect(s.u, s.v, u, v, s.snap)
        if s.ctrl then addToSelection(list) else setSelection(list) end
    elseif s.ctrl then
        if s.entity then toggleInSelection(s.entity) end
    elseif s.entity then
        selectForGizmo(s.entity)
    else
        setSelection({})
    end
end

local function toggleBrush()
    local ok, err = VX.Brush.toggle()
    if not ok then notifyWarn(err) return end
    VX.Nui.send('notify', { level = 'info', text = VX.L(VX.Brush.isActive() and 'brush.on' or 'brush.off') })
    ed.lastHud = 0
end

local function editorKeys()
    if VX.Gizmo.isDragging() then return end
    if pressed(C.Brush) then toggleBrush() end
    if pressed(C.Spawn) then spawnCurrent() end
    if released(C.PropMenu) then
        local t = ed.target or (VX.Gizmo.isOpen() and VX.Gizmo.entity()) or nil
        if t then openProperties(t) end
    end
end

local function highlight(targetT)
    local Sel = VX.Select
    if ed.sel and ed.sel.box then Sel.drawRect(ed.sel.u, ed.sel.v, ed.sel.curU, ed.sel.curV) end
    if VX.Gizmo.count() > 1 then
        Sel.drawBoxes(VX.Gizmo.entities(), Config.Selection.SelectedColor, VX.Gizmo.transforms(), VX.Gizmo.dims())
    end
    if #ed.preview > 0 then Sel.drawBoxes(ed.preview, Config.Selection.PreviewColor) end
    if ed.target and not VX.Gizmo.isDragging() and not VX.Gizmo.contains(ed.target) then
        Sel.box(ed.target, nil, targetT)
    end
end

local function sameGizmoState(a, b)
    if a == b then return true end
    if not a or not b then return false end
    return a.phase == b.phase and a.mode == b.mode and a.space == b.space
        and a.hover == b.hover and a.active == b.active
        and a.snapEnabled == b.snapEnabled and a.snapStep == b.snapStep
        and a.count == b.count and a.groupRev == b.groupRev
        and a.px == b.px and a.py == b.py and a.pz == b.pz and a.L == b.L
        and a.qx == b.qx and a.qy == b.qy and a.qz == b.qz and a.qw == b.qw
end

local function sameTargetState(last, ent, t)
    if last.target ~= ent then return false end
    if not ent then return true end
    if not t or not last.tPos then return false end
    local p, q, lp, lq = t.pos, t.quat, last.tPos, last.tQuat
    return p.x == lp.x and p.y == lp.y and p.z == lp.z
        and q.x == lq.x and q.y == lq.y and q.z == lq.z and q.w == lq.w
end

local function globalKeys()
    if released(C.SpawnMenu) then VX.Nui.send('openSpawnMenu', {}); VX.Nui.focus(true) end
    if released(C.DbMenu) then M.openMenu('database') end
    if released(C.SaveLoadDbMenu) then M.openMenu('storage') end
    if released(C.HelpMenu) then VX.Nui.send('openHelpMenu', {}); VX.Nui.focus(true) end
    if pressed(C.ToggleControls) then
        VX.State.showControls = not VX.State.showControls
        VX.Nui.send(VX.State.showControls and 'showControls' or 'hideControls', {})
    end
    if pressed(C.EntityHandles) then VX.Handles.toggle() end
    if pressed(C.CycleLanguage) then VX.I18n.set() end
end

local wheel = { up = false, down = false }
local function brushWheel()
    local up, down = any(IsDisabledControlPressed, C.IncreaseSpeed) or pressed(C.IncreaseSpeed),
        any(IsDisabledControlPressed, C.DecreaseSpeed) or pressed(C.DecreaseSpeed)
    local ctrl = VX.GizmoInput.ctrl()
    if up and not wheel.up then VX.Brush.adjust(1, ctrl); ed.lastHud = 0 end
    if down and not wheel.down then VX.Brush.adjust(-1, ctrl); ed.lastHud = 0 end
    wheel.up, wheel.down = up, down
end

local function historyHud()
    local h = VX.History.hud()
    local I = VX.GizmoInput
    if not VX.Nui.hasFocus() then h.hover, h.down = I.uiHover(), I.uiDown() end
    return h
end

local function sendHud()
    local now = GetGameTimer()
    local interval = 1000 / Config.HudRateHz
    if now - ed.lastHud < interval then return end
    ed.lastHud = (now - ed.lastHud < 2 * interval) and (ed.lastHud + interval) or now
    local _, _, yaw = VX.Freecam.rotation()
    local t = ed.target
    if t and not DoesEntityExist(t) then t, ed.target = nil, nil end
    local cur = VX.State.currentSpawn
    VX.Nui.send('hud', {
        speed = VX.State.speed, currentSpawn = cur and cur.model,
        target = t and {
            handle = t, id = VX.Registry.idOf(t), kind = GetEntityType(t),
            model = VX.Catalog.modelName(GetEntityModel(t)) or tostring(GetEntityModel(t)),
            netId = NetworkGetEntityIsNetworked(t) and NetworkGetNetworkIdFromEntity(t) or nil,
        } or nil,
        cursor = ed.hit, cam = { heading = yaw },
        gizmo = VX.Gizmo.isOpen() and VX.Gizmo.hud() or nil,
        db = { count = VX.Registry.count(), max = VX.Perms.maxEntities() },
        ymap = { name = VX.Ymaps.activeName(), open = VX.Ymaps.count() },
        history = historyHud(),
        brush = VX.Brush.hud(),
    })
end

function M.frame()
    if not VX.Freecam.isActive() and not VX.Perms.view() then return end
    if VX.Natives.IsUsingKeyboardAndMouse(0) and pressed(C.Toggle) then
        TriggerServerEvent(E.SV_REQUEST_TOGGLE)
    end

    if VX.Freecam.isActive() then
        VX.GizmoPick.update()
        local allowMove, allowLook = true, true
        if VX.Nui.hasFocus() then
            if not ed.wasFocused then VX.GizmoInput.reset(); ed.wasFocused = true end
            allowMove, allowLook = false, false
            ed.sel, ed.preview, ed.looking, ed.lastOverlay = nil, {}, false, nil
            VX.Brush.endStroke()
            VX.Overlay.reset()
            VX.Overlay.flush()
        else
            if ed.wasFocused then
                ed.wasFocused = false
                VX.Gizmo.invalidate()
            end
            local brushBefore = VX.Brush.isActive()
            if brushBefore then VX.Overlay.reset() end
            if VX.Gizmo.isOpen() then
                allowMove, allowLook = VX.Gizmo.tick(true, true)
                ed.looking = VX.Gizmo.phase() == 'LOOK'
            else
                allowMove, allowLook = editorInput()
                ed.looking = allowLook
            end
            updateTarget()
            if VX.GizmoInput.uiHover() or VX.Brush.isActive() then ed.target = nil end
            mouseInput()
            local click = VX.GizmoInput.uiClicked()
            if click == 'undo' or click == 'redo' then M.history(click) end
            editorKeys()
            globalKeys()

            local brushNow = VX.Brush.isActive()
            local dynamic = brushBefore or brushNow or ed.sel ~= nil or #ed.preview > 0 or VX.Gizmo.isDragging()
            if dynamic then
                if not brushBefore then VX.Overlay.reset() end
                if VX.Gizmo.isOpen() then VX.Gizmo.draw() end
                highlight()
                VX.Overlay.flush()
                ed.lastOverlay = nil
            else
                local camRev = VX.GizmoPick.revision()
                local gizmoOpen = VX.Gizmo.isOpen()
                local gizmoState = gizmoOpen and VX.Gizmo.renderState() or nil
                local hoverTarget = (ed.target and not VX.Gizmo.contains(ed.target)) and ed.target or nil
                local targetT = hoverTarget and VX.Transform.read(hoverTarget) or nil
                local last = ed.lastOverlay
                if not (last and last.camRev == camRev and last.gizmoOpen == gizmoOpen
                    and sameGizmoState(gizmoState, last.gizmoState)
                    and sameTargetState(last, hoverTarget, targetT)) then
                    VX.Overlay.reset()
                    if gizmoOpen then VX.Gizmo.draw() end
                    highlight(targetT)
                    VX.Overlay.flush()
                    ed.lastOverlay = {
                        camRev = camRev,
                        gizmoOpen = gizmoOpen,
                        gizmoState = gizmoState,
                        target = hoverTarget,
                        tPos = targetT and targetT.pos or nil,
                        tQuat = targetT and targetT.quat or nil,
                    }
                end
            end
        end
        local brush = VX.Brush.isActive() and not VX.Nui.hasFocus()
        if brush then brushWheel() end
        VX.Freecam.update(allowMove, allowLook, not brush)
        sendHud()
        VX.Handles.tick(VX.Freecam.position())
    end
end

function M.maintain()
    VX.Ymaps.maintain()
end

function M.cloneForGizmo(target)
    local list = type(target) == 'table' and target or { target }
    local valid = {}
    for _, e in ipairs(list) do if e and DoesEntityExist(e) and VX.Perms.canModify(e) then valid[#valid + 1] = e end end
    if #valid == 0 then return false end
    if not VX.Perms.has('properties.clone') then
        VX.Nui.send('notify', { level = 'warn', text = VX.L('err.noPermission', { perm = 'properties.clone' }) })
        return false
    end
    if ed.busy then return false end
    if not VX.Ymaps.active() then
        VX.Ymaps.require(function() M.cloneForGizmo(valid) end, 'clone')
        return false
    end
    async(function()
        VX.History.run('hist.clone', {}, function()
            local cloneOf, clones, firstErr = {}, {}, nil
            for _, e in ipairs(valid) do
                local h, err = VX.Spawn.clone(e)
                if h then
                    cloneOf[e] = h
                    clones[#clones + 1] = h
                else
                    firstErr = firstErr or err
                end
            end
            if #clones == 0 then
                VX.Nui.send('notify', { level = 'error', text = firstErr })
                return
            end
            if #clones == 1 then selectForGizmo(clones[1]) else setSelection(clones, cloneOf[valid[1]] or clones[1]) end
            VX.Nui.send('notify', { level = 'info', text = #clones == 1 and VX.L('notify.cloned') or VX.L('notify.clonedGroup', { n = #clones }) })
            if firstErr then notifyWarn(firstErr) end
        end)
    end)
    return true
end

function M.history(dir)
    local ok, err
    if dir == 'redo' then ok, err = VX.History.redo() else ok, err = VX.History.undo() end
    if not ok and err then notifyWarn(err) end
    ed.lastHud = 0
    return ok, err
end

local function reselect(map)
    ed.lastOverlay = nil
    if not VX.Gizmo.isOpen() then return end
    VX.Gizmo.invalidate()
    local out, changed = {}, false
    for _, e in ipairs(VX.Gizmo.entities()) do
        local n = map[e] or e
        if n ~= e then changed = true end
        if DoesEntityExist(n) then out[#out + 1] = n else changed = true end
    end
    if not changed then return end
    local p = VX.Gizmo.entity()
    setSelection(out, map[p] or p)
end

function M.openMenu(menu)
    if menu == 'database' then
        VX.Nui.send('openDatabase', VX.Nui.databaseList())
    elseif menu == 'storage' then
        VX.Nui.send('openStorage', VX.Nui.storageInfo())
    else
        return
    end
    VX.Nui.focus(true)
end

function M.start()
    VX.I18n.init()
    VX.I18n.onChange(function()
        local p = VX.I18n.payload()
        VX.Nui.send('setLocale', p)
        VX.Nui.send('notify', { level = 'info', text = VX.L('notify.language', { name = p.name }) })
    end)
    VX.Catalog.load()
    VX.Migration.importExternalOnce()
    VX.History.onApplied(function(info)
        reselect(info.map)
        local pairs_ = {}
        for from, to in pairs(info.map) do pairs_[#pairs_ + 1] = { from = from, to = to } end
        VX.Nui.send('historyApplied', {
            dir = info.dir, action = VX.L(info.label), map = pairs_,
            errors = info.errors, db = VX.Nui.databaseList(),
        })
        if #info.errors > 0 then
            VX.Nui.send('notify', { level = 'warn', text = VX.L('hist.err.partial', { err = table.concat(info.errors, '; ') }) })
        end
        ed.lastHud = 0
    end)
    VX.Perms.request()
    TriggerEvent('chat:addSuggestion', '/vectora', VX.L('chat.toggle'), {})
end

RegisterNetEvent(E.CL_TOGGLE, function() M.toggle() end)
RegisterNetEvent(E.CL_OPEN_MENU, function(menu) M.openMenu(menu) end)

RegisterCommand('vectora', function() TriggerServerEvent(E.SV_REQUEST_TOGGLE) end, false)
RegisterCommand('vectora_db', function() TriggerServerEvent(E.SV_REQUEST_MENU, 'database') end, false)
RegisterCommand('vectora_savedb', function() TriggerServerEvent(E.SV_REQUEST_MENU, 'storage') end, false)
RegisterCommand('vectora_perms', function()
    local p = VX.Perms.get()
    if not p then VX.Log.info('Rechte noch nicht empfangen') else
        local spawn = {}
        for k, v in pairs(p.spawn or {}) do spawn[#spawn + 1] = k .. '=' .. tostring(v) end
        table.sort(spawn)
        VX.Log.info('view=%s maxEntities=%s | spawn: %s', tostring(p.view), tostring(p.maxEntities), table.concat(spawn, ' '))
    end
    VX.Perms.request()
end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= VX.Resource then return end
    VX.Preview.clear()
    if VX.Gizmo.isOpen() then VX.Gizmo.close() end
    VX.Freecam.disable()
    SetNuiFocus(false, false)
    local ok, err = pcall(VX.Ymaps.flushAll)
    if not ok then VX.Log.error('YMAP-Speichern beim Stopp: %s', tostring(err)) end
    if Config.CleanUpOnStop then VX.Registry.clear(true, true) end
end)

local lastLog = { msg = nil, at = -1e9 }
local function logOnce(what, err)
    local msg = tostring(err)
    local t = GetGameTimer()
    if msg ~= lastLog.msg or t - lastLog.at >= 5000 then
        VX.Log.error('%s: %s', what, msg)
        lastLog.msg, lastLog.at = msg, t
    end
end

local FAIL_LIMIT <const> = 120

CreateThread(function()
    M.start()
    local fails = 0
    while true do
        local ok, err = pcall(M.frame)
        if ok then
            fails = 0
        else
            fails = fails + 1
            logOnce('Editor-Frame', err)
            if fails == FAIL_LIMIT and VX.Freecam.isActive() then
                pcall(M.disable)
                pcall(VX.Nui.send, 'notify', { level = 'error', text = VX.L('err.editorStopped', { err = tostring(err) }) })
            end
        end
        if VX.Freecam.isActive() or VX.Perms.view() then Wait(0) else Wait(Config.IdleTickMs or 500) end
    end
end)

CreateThread(function()
    while true do
        Wait(1000)
        local ok, err = pcall(M.maintain)
        if not ok then logOnce('Sekundentakt', err) end
    end
end)

VX.Main = M
