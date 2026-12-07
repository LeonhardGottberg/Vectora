local M = {}

function M.waitFor(predicate, timeoutMs, stepMs)
    local deadline = GetGameTimer() + (timeoutMs or 1000)
    while not predicate() do
        if GetGameTimer() >= deadline then return false end
        Wait(stepMs or 0)
    end
    return true
end

function M.awaitControl(entity, timeoutMs)
    local N = VX.Natives
    if not entity or entity == 0 or not DoesEntityExist(entity) then return false end
    if not NetworkGetEntityIsNetworked(entity) then return true end
    if N.NetworkHasControlOfEntity(entity) then return true end
    return M.waitFor(function()
        if N.NetworkHasControlOfEntity(entity) then return true end
        N.NetworkRequestControlOfEntity(entity)
        return false
    end, timeoutMs or Config.Physics.ControlTimeoutMs)
end

function M.loadModel(hash, timeoutMs)
    local N = VX.Natives
    if not hash or not N.IsModelInCdimage(hash) then return false end
    if N.HasModelLoaded(hash) then return true end
    N.RequestModel(hash, false)
    return M.waitFor(function() return N.HasModelLoaded(hash) end, timeoutMs or Config.ModelLoadTimeoutMs)
end

function M.releaseModel(hash)
    if hash then VX.Natives.SetModelAsNoLongerNeeded(hash) end
end

VX.Async = M
