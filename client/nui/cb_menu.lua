local Nui = VX.Nui
local KIND_PERM <const> = { object = 'spawn.object', propset = 'spawn.propset', plantYFT = 'spawn.plantYFT' }

Nui.on('init', nil, function()
    return {
        version = VX.Version,
        permissions = VX.Perms.get(),
        favourites = VX.Storage.favourites(),
        settings = VX.Storage.settings(),
        locale = VX.I18n.payload(),
        preview = { enabled = Config.Preview and Config.Preview.Enabled == true,
            debounceMs = Config.Preview and Config.Preview.DebounceMs or 150 },
    }
end)

Nui.on('setLanguage', nil, function(data)
    local ok, err = VX.I18n.set(type(data.id) == 'string' and data.id or nil)
    if not ok then return false, err end
    return VX.I18n.payload()
end)

Nui.on('viewport', nil, function(data)
    local w, h = tonumber(data.width), tonumber(data.height)
    if not (w and h) then return false, VX.L('err.fieldMissing', { field = 'width/height' }) end
    VX.GizmoPick.setViewport(w, h)
    return true
end)

Nui.on('closeMenu', nil, function()
    VX.Preview.clear()
    Nui.focus(false)
    return true
end)

Nui.on('selectSpawn', nil, function(data)
    local kind, model = data.kind, data.model
    VX.Preview.clear()
    if type(model) ~= 'string' or model == '' then
        VX.State.currentSpawn = nil
        Nui.focus(false)
        return true
    end
    if not KIND_PERM[kind] then return false, VX.L('err.unknownKind', { kind = tostring(kind) }) end
    if not VX.Perms.has(KIND_PERM[kind]) then return false, 'forbidden: ' .. KIND_PERM[kind] end
    if not VX.Perms.has('spawn.byName') and not VX.Catalog.isAllowed(kind, model) then
        return false, VX.L('err.notInSpawnList')
    end
    VX.State.currentSpawn = { kind = kind == 'plantYFT' and 'object' or kind, model = model }
    Nui.focus(false)
    if VX.Brush and VX.Brush.available() and not VX.Brush.isActive() then
        Nui.send('notify', { level = 'info', text = VX.L('brush.hint') })
    end
    return true
end)

Nui.on('previewModel', nil, function(data)
    local kind, model = data.kind, data.model
    if type(model) ~= 'string' or model == '' or not VX.Main.isActive() then
        VX.Preview.clear()
        return { ok = true, data = { shown = false } }
    end
    if not KIND_PERM[kind] then VX.Preview.clear(); return false, VX.L('err.unknownKind', { kind = tostring(kind) }) end
    if not VX.Perms.has(KIND_PERM[kind]) then VX.Preview.clear(); return false, 'forbidden: ' .. KIND_PERM[kind] end
    if not VX.Perms.has('spawn.byName') and not VX.Catalog.isAllowed(kind, model) then
        VX.Preview.clear()
        return false, VX.L('err.notInSpawnList')
    end
    return { ok = true, data = { shown = VX.Preview.show(kind, model) } }
end)

Nui.on('saveFavourites', nil, function(data)
    return VX.Storage.saveFavourites(data.favourites or {})
end)

Nui.on('saveSettings', nil, function(data)
    if type(data.settings) ~= 'table' then return false, VX.L('err.fieldMissing', { field = 'settings' }) end
    local s = VX.Storage.settings()
    for k, v in pairs(data.settings) do if k ~= 'language' then s[k] = v end end
    return VX.Storage.saveSettings(s)
end)

Nui.on('loadPermissions', nil, function() return VX.Perms.get() or {} end)

Nui.on('hudButtons', nil, function(data)
    VX.GizmoInput.setUiRects(type(data.rects) == 'table' and data.rects or {})
    return true
end)

Nui.on('historyUndo', nil, function() return VX.Main.history('undo') end)
Nui.on('historyRedo', nil, function() return VX.Main.history('redo') end)
