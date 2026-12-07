local Nui = VX.Nui
local Y = VX.Ymaps

function VX.Nui.databaseList()
    VX.Registry.refreshMoving()
    local out = {}
    for _, e in ipairs(VX.Registry.entries()) do
        out[#out + 1] = {
            id = e.id, handle = e.handle, exists = e.exists, ymapId = e.ymap,
            kind = e.def.kind, model = e.def.model or VX.Catalog.modelName(e.def.hash) or tostring(e.def.hash),
            pos = e.def.pos, rot = e.def.rot, physics = e.def.state and e.def.state.physics,
            ymapType = VX.YmapProps.typeOf(e.def),
            ymapCustom = VX.YmapProps.isCustom(e.def) or nil,
        }
    end
    for _, c in ipairs(Y.carriedForNui()) do out[#out + 1] = c end
    return {
        ymaps = Y.listForNui(), activeYmapId = Y.active(),
        entities = out, count = VX.Registry.count(), max = VX.Perms.maxEntities(),
    }
end

function VX.Nui.storageInfo()
    local open = {}
    for _, y in ipairs(Y.all()) do open[#open + 1] = y.name end
    return { names = VX.Storage.list(), open = open }
end

Nui.on('getDatabase', nil, function() return VX.Nui.databaseList() end)

function VX.Nui.ymapProps(h)
    VX.Registry.refreshOne(h)
    local def = VX.Registry.get(h)
    if not def then return nil, VX.L('err.notInDb') end
    local desc = VX.YmapProps.describe(def)
    if not desc then return nil, VX.L('err.ymapPropsKind') end
    desc.handle, desc.id = h, VX.Registry.idOf(h)
    desc.model = def.model or VX.Catalog.modelName(def.hash) or tostring(def.hash)
    desc.canModify = VX.Perms.canModify(h)
    if desc.type == 'entity' then
        desc.auto = {
            static = def.state ~= nil and def.state.physics == VX.Const.Physics.STATIC,
            fullRotation = math.abs(def.rot[1]) > 1e-4 or math.abs(def.rot[2]) > 1e-4,
            flagsExport = VX.YmapExport.flagsOf(def),
        }
    end
    return desc
end

Nui.on('getYmapProps', { exists = true }, function(d)
    return VX.Nui.ymapProps(Nui.handle(d))
end)

Nui.on('setYmapProps', { history = 'hist.ymapProps', modify = true }, function(d)
    local h = Nui.handle(d)
    local def = VX.Registry.get(h)
    if not def then return false, VX.L('err.notInDb') end
    local ymap, err = VX.YmapProps.withChanges(def, type(d.values) == 'table' and d.values or {}, d.reset == true)
    if err then
        if err == 'type' then return false, VX.L('err.ymapPropsKind') end
        return false, VX.L('err.ymapValue', { field = err })
    end
    local copy = VX.Util.deepCopy(def)
    copy.ymap = ymap
    VX.Registry.setDef(h, copy)
    local props, perr = VX.Nui.ymapProps(h)
    if not props then return false, perr end
    return { props = props, db = VX.Nui.databaseList() }
end)

Nui.on('listDbs', nil, function() return VX.Nui.storageInfo() end)

Nui.on('ymapCreate', nil, function(d)
    local y, err = Y.create(d.name)
    if not y then return false, err end
    if d.resume then
        local fn = Y.takePending()
        if fn then
            Nui.focus(false)
            CreateThread(function()
                local ok, e = pcall(fn)
                if not ok then VX.Log.error('Vorgemerkte Aktion: %s', tostring(e)) end
            end)
        end
    end
    local list = VX.Nui.databaseList()
    list.createdId = y.id
    return list
end)

Nui.on('ymapCancelPending', nil, function()
    Y.takePending()
    return true
end)

Nui.on('ymapSetActive', nil, function(d)
    local ok, err = Y.setActive(d.id)
    if not ok then return false, err end
    return VX.Nui.databaseList()
end)

Nui.on('ymapToggle', nil, function(d)
    local ok, err = Y.setExpanded(d.id, d.expanded)
    if not ok then return false, err end
    return true
end)

Nui.on('ymapRename', nil, function(d)
    local ok, err = Y.rename(d.id, d.name)
    if not ok then return false, err end
    return VX.Nui.databaseList()
end)

Nui.on('ymapSave', nil, function(d)
    local ok, err = Y.save(d.id, true)
    if not ok then return false, err end
    return VX.Nui.databaseList()
end)

Nui.on('ymapClose', nil, function(d)
    local ok, err = Y.close(d.id)
    if not ok then return false, err end
    return VX.Nui.databaseList()
end)

Nui.on('ymapCloseAll', nil, function()
    local ok, failed = Y.closeAll()
    local list = VX.Nui.databaseList()
    if not ok then return { ok = false, error = table.concat(failed, '; '), data = list } end
    return list
end)

Nui.on('ymapMoveProps', {
    history = 'hist.moveYmap',
    historyTargets = function(d) return type(d.ids) == 'table' and d.ids or {} end,
}, function(d)
    local res, err = Y.moveProps(d.ids, d.target)
    if not res then return false, err end
    local list = VX.Nui.databaseList()
    list.moved = res.moved
    return list
end)

Nui.on('loadDb', nil, function(d)
    if not Y.validName(d.name) then return false, VX.L('err.invalidName') end
    local report, err = Y.open(d.name, { relative = d.relative == true })
    if not report then return false, err end
    return report
end)

Nui.on('deleteDb', nil, function(d)
    if not Y.validName(d.name) then return false, VX.L('err.invalidName') end
    if Y.isOpen(d.name) then return false, VX.L('ymap.err.deleteOpen', { name = d.name }) end
    VX.Storage.delete(d.name)
    return VX.Nui.storageInfo()
end)
