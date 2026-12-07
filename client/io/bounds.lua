local M = {}

local cache = {}

function M.modelDims(hash)
    local c = cache[hash]
    if c ~= nil then return c or nil, c == false and VX.L('err.modelInvalid') or nil end
    if type(hash) ~= 'number' then return nil, VX.L('err.noModelOrHash') end

    local N = VX.Natives
    if not N.IsModelInCdimage(hash) then
        cache[hash] = false
        return nil, VX.L('err.modelNotLoadable')
    end
    local wasLoaded = N.HasModelLoaded(hash)
    if not wasLoaded and not VX.Async.loadModel(hash) then
        return nil, VX.L('err.modelNotLoadable')
    end
    local mn, mx = N.GetModelDimensions(hash)
    if not wasLoaded then VX.Async.releaseModel(hash) end

    if not mn or not mx or ((mx.x - mn.x) <= 0 and (mx.y - mn.y) <= 0 and (mx.z - mn.z) <= 0) then
        return nil, VX.L('err.modelNoDims')
    end
    c = { min = { x = mn.x, y = mn.y, z = mn.z }, max = { x = mx.x, y = mx.y, z = mx.z } }
    cache[hash] = c
    return c
end

function M.dimsOf(entity)
    if not VX.Natives.GetModelDimensions then return nil end
    local hash = GetEntityModel(entity)
    local c = cache[hash]
    if c ~= nil then return c or nil end
    local mn, mx = VX.Natives.GetModelDimensions(hash)
    if mn and mx and ((mx.x - mn.x) > 0 or (mx.y - mn.y) > 0 or (mx.z - mn.z) > 0) then
        c = { min = { x = mn.x, y = mn.y, z = mn.z }, max = { x = mx.x, y = mx.y, z = mx.z } }
        cache[hash] = c
        return c
    end
    return nil
end

function M.entityAabb(e)
    local Mth = VX.Math
    local dims, err = M.modelDims(e.hash)
    if not dims then return nil, err end
    local m = Mth.quatToMat3(Mth.quatFromArray(e.quat))
    return Mth.aabbFromModel(dims.min, dims.max, Mth.v3fromArray(e.pos), m)
end

function M.mapExtents(entities, lodOf)
    local Mth = VX.Math
    local ent, str = Mth.aabbEmpty(), Mth.aabbEmpty()
    local boxes, errors = {}, {}
    for i, e in ipairs(entities) do
        local box, err = M.entityAabb(e)
        if box then
            boxes[i] = box
            Mth.aabbUnion(ent, box)
            Mth.aabbUnion(str, Mth.aabbExpand(box, lodOf(e)))
        else
            errors[#errors + 1] = ('%s (%s): %s'):format(e.id or '?', e.model or tostring(e.hash), err)
        end
    end
    if #errors > 0 then return nil, errors end
    if #boxes == 0 then return nil, { VX.L('err.nothingToExport') } end
    return { entities = ent, streaming = str, boxes = boxes }, errors
end

VX.Bounds = M
