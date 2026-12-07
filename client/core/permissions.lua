local M = {}

local E <const> = VX.Const.Events
local perms = nil

function M.set(tbl)
    perms = type(tbl) == 'table' and tbl or nil
    if VX.Nui and VX.Nui.send then VX.Nui.send('updatePermissions', { permissions = perms }) end
    if not M.view() and VX.Main and VX.Main.isActive() then VX.Main.disable() end
end

function M.get() return perms end

function M.has(path)
    if not perms then return false end
    return VX.Util.getPath(perms, path) == true
end

function M.view() return perms ~= nil and perms.view == true end

function M.scopeNode(entity, action)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if GetEntityType(entity) ~= 3 then return nil end
    local entry = VX.Registry and VX.Registry.entry(entity)
    local own = entry ~= nil
    local net = NetworkGetEntityIsNetworked(entity) and 'networked' or 'nonNetworked'
    return ('%s.%s.%s'):format(action, own and 'own' or 'other', net)
end

local function scoped(entity, action)
    local node = perms and M.scopeNode(entity, action)
    return node ~= nil and M.has(node)
end

function M.canModify(entity) return scoped(entity, 'modify') end
function M.canDelete(entity) return scoped(entity, 'delete') end

local SPAWN_PERM <const> = {
    object = 'spawn.object', propset = 'spawn.propset', plantYFT = 'spawn.plantYFT',
}

function M.canSpawn(def)
    local kind = type(def) == 'table' and def.kind or def
    if kind == 'object' and type(def) == 'table' then
        local isPlant = (VX.Plants and VX.Plants.isPlantEntity and VX.Plants.isPlantEntity(def))
            or (VX.Catalog and VX.Catalog.isPlant and VX.Catalog.isPlant(def.model))
        if isPlant then
            return M.has('spawn.plantYFT') or M.has('spawn.object'), 'spawn.plantYFT'
        end
    end
    local perm = SPAWN_PERM[kind] or ('spawn.' .. tostring(kind))
    return M.has(perm), perm
end

function M.maxEntities()
    if not perms then return 0 end
    return perms.maxEntities
end

function M.isDatabaseFull()
    local max = M.maxEntities()
    if max == nil then return false end
    return VX.Registry.count() >= max
end

function M.request()
    TriggerServerEvent(E.SV_REQUEST_PERMISSIONS)
end

RegisterNetEvent(E.CL_PERMISSIONS, function(tbl) M.set(tbl) end)
RegisterNetEvent(E.CL_REFRESH_PERMISSIONS, function() M.request() end)

VX.Perms = M
