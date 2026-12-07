local M = {}

local ALIAS <const> = { ['vectora-db-json'] = 'vectora-json' }

local function canon(format) return ALIAS[format] or format end

function M.export(format, doc, opts)
    opts = opts or {}
    format = canon(format)
    if format == 'ymap' then
        return VX.YmapExport.build(doc, opts)
    elseif format == 'vectora-json' then
        return VX.Schema.encode(doc), { warnings = {}, errors = {} }
    elseif format == 'backup' then
        return VX.Storage.backupAll(), { warnings = {}, errors = {} }
    end
    return nil, { warnings = {}, errors = { VX.L('err.unknownFormat', { format = tostring(format) }) } }
end

local function saveDocs(docs, result, opts)
    result.saved = {}
    local names = {}
    for name in pairs(docs) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local doc = docs[name]
        local blocked, why = false, nil
        if opts.taken then blocked, why = opts.taken(name) end
        if blocked then
            result.errors[#result.errors + 1] = tostring(why or name)
        else
            local ok, err = VX.Storage.write(name, doc)
            if ok then
                result.saved[#result.saved + 1] = name
                if opts.spawn and opts.open then
                    result.spawn = result.spawn or {}
                    local report, oerr = opts.open(name, doc, opts)
                    if report then result.spawn[name] = report
                    else result.errors[#result.errors + 1] = name .. ': ' .. tostring(oerr) end
                end
            else
                result.errors[#result.errors + 1] = name .. ': ' .. tostring(err)
            end
        end
    end
end

function M.import(format, content, opts)
    opts = opts or {}
    format = canon(format)
    local result = { warnings = {}, errors = {}, docs = {} }

    if format == 'ymap' then
        local doc, r = VX.YmapImport.parse(content, opts)
        result.warnings, result.errors, result.counts = r.warnings, r.errors, r.counts
        if not doc then return false, result end
        result.docs[opts.name or doc.name] = doc

    elseif format == 'vectora-json' or format == 'backup' then
        local decoded, err = VX.Schema.decode(content)
        if not decoded then
            result.errors[1] = VX.L('err.jsonInvalid', { err = tostring(err) })
            return false, result
        end
        local docs, warnings = VX.Migration.importLegacy(decoded, opts.name or 'import')
        result.warnings = warnings
        for name, doc in pairs(docs) do
            VX.Schema.stripLegacy(doc)
            local ok, errors = VX.Schema.validate(doc)
            if ok then
                result.docs[name] = doc
            else
                result.errors[#result.errors + 1] = name .. ': ' .. table.concat(errors, '; ')
            end
        end
        if next(result.docs) == nil then
            if #result.errors == 0 then result.errors[1] = VX.L('err.noDatabaseInContent') end
            return false, result
        end
    else
        result.errors[1] = VX.L('err.unknownImportFormat', { format = tostring(format) })
        return false, result
    end

    saveDocs(result.docs, result, opts)
    return #result.errors == 0, result
end

VX.Formats = M
