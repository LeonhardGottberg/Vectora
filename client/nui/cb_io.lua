local Nui = VX.Nui
local Y = VX.Ymaps

local EXPORTS <const> = { ymap = true, ['vectora-json'] = true, ['vectora-db-json'] = true, backup = true }
local IMPORTS <const> = { ymap = true, ['vectora-json'] = true, ['vectora-db-json'] = true, backup = true }

local trim = VX.Util.trim

local function exportOne(format, y)
    local doc = Y.toDoc(y.id)
    local content, res = VX.Formats.export(format, doc, { name = y.name })
    if not content then
        return { id = y.id, name = y.name, error = table.concat(res.errors or { VX.L('err.exportFailed') }, '; '),
            warnings = res.warnings or {}, count = 0 }
    end
    return { id = y.id, name = y.name, content = content, warnings = res.warnings or {}, count = res.count or #doc.entities,
        entities = res.entities, plants = res.plants, groups = res.groups and #res.groups or nil }
end

Nui.on('exportAll', nil, function(d)
    if not EXPORTS[d.format] then return false, VX.L('err.unknownFormat', { format = tostring(d.format) }) end
    if d.format == 'backup' then
        return { items = { { id = 'backup', name = VX.L('ymap.backupAll'), content = VX.Storage.backupAll(),
            warnings = {}, count = #VX.Storage.list() } } }
    end
    if Y.count() == 0 then return false, VX.L('ymap.err.noneOpen') end
    Y.flushAll()
    local snap = {}
    for _, y in ipairs(Y.all()) do snap[#snap + 1] = y end
    local items = {}
    for _, y in ipairs(snap) do
        if Y.get(y.id) then
            items[#items + 1] = exportOne(d.format, y)
            Wait(0)
        end
    end
    return { items = items }
end)

Nui.on('importDb', nil, function(d)
    if not IMPORTS[d.format] then return false, VX.L('err.unknownFormat', { format = tostring(d.format) }) end
    if type(d.content) ~= 'string' or d.content == '' then return false, VX.L('err.noContent') end
    local name = trim(d.name)
    if d.format ~= 'backup' and (type(name) ~= 'string' or name == '') then return false, VX.L('err.nameMissing') end
    if d.format ~= 'backup' then
        local free, why = Y.nameFree(name)
        if not free then return false, why end
    end
    local ok, res = VX.Formats.import(d.format, d.content, {
        name = name, spawn = d.spawn == true, relative = d.relative == true,
        yield = function() Wait(0) end,
        taken = function(n)
            local free, why = Y.nameFree(n)
            return not free, why
        end,
        open = function(n, doc, o)
            if not VX.Freecam.isActive() then
                if not VX.Perms.view() then return nil, 'forbidden: view' end
                VX.Main.enable()
            end
            return Y.open(n, { doc = doc, relative = o.relative, asCopy = false })
        end,
    })
    res.docs = nil
    return { ok = ok, data = res, error = (not ok) and table.concat(res.errors or {}, '; ') or nil }
end)
