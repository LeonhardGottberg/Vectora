local E <const> = VX.Const.Events
local ROOT <const> = VX.Const.ACE_ROOT
local MENUS <const> = { database = true, storage = true }

local function checkAce(src, aceString)
    local res = IsPlayerAceAllowed(src, aceString)
    return res == 1 or res == true
end

local function buildPermissions(src)
    local perms = {}
    for _, node in ipairs(VX.Const.PermissionNodes) do
        VX.Util.setPath(perms, node, checkAce(src, ROOT .. '.' .. node))
    end
    if not checkAce(src, VX.Const.ACE_NOLIMIT) then
        perms.maxEntities = Config.MaxEntities
    end
    perms.view = checkAce(src, VX.Const.ACE_VIEW)
    return perms
end

local RATE_WINDOW_MS <const> = 2000
local RATE_MAX_CALLS <const> = 12
local rateState = {}

local function allowEvent(src)
    local now = GetGameTimer()
    local st = rateState[src]
    if not st or now - st.windowStart >= RATE_WINDOW_MS then
        rateState[src] = { windowStart = now, count = 1, warnedAt = st and st.warnedAt or 0 }
        return true
    end
    st.count = st.count + 1
    if st.count > RATE_MAX_CALLS then
        if now - st.warnedAt >= 5000 then
            st.warnedAt = now
            VX.Log.warn('Spieler %s überschreitet Event-Limit', src)
        end
        return false
    end
    return true
end

AddEventHandler('playerDropped', function()
    rateState[source] = nil
end)

RegisterNetEvent(E.SV_REQUEST_PERMISSIONS, function()
    local src = source
    if not allowEvent(src) then return end
    TriggerClientEvent(E.CL_PERMISSIONS, src, buildPermissions(src))
end)

RegisterNetEvent(E.SV_REQUEST_TOGGLE, function()
    local src = source
    if not allowEvent(src) then return end
    if checkAce(src, VX.Const.ACE_VIEW) then
        TriggerClientEvent(E.CL_PERMISSIONS, src, buildPermissions(src))
        TriggerClientEvent(E.CL_TOGGLE, src)
    end
end)

RegisterNetEvent(E.SV_REQUEST_MENU, function(menu)
    local src = source
    if not allowEvent(src) then return end
    if type(menu) ~= 'string' or not MENUS[menu] then return end
    if checkAce(src, VX.Const.ACE_VIEW) then
        TriggerClientEvent(E.CL_PERMISSIONS, src, buildPermissions(src))
        TriggerClientEvent(E.CL_OPEN_MENU, src, menu)
    end
end)

RegisterCommand('vectora_refresh_perms', function()
    TriggerClientEvent(E.CL_REFRESH_PERMISSIONS, -1)
end, true)

local function whois(src)
    print(('[vectora] Spieler %s (%s) – principal player.%s'):format(src, GetPlayerName(src) or '?', src))
    for i = 0, GetNumPlayerIdentifiers(src) - 1 do
        print('  add_principal identifier.' .. GetPlayerIdentifier(src, i) .. ' group.admin')
    end
    for _, node in ipairs({ 'vectora', VX.Const.ACE_VIEW, 'vectora.spawn.object', VX.Const.ACE_NOLIMIT }) do
        print(('  %-24s %s'):format(node, checkAce(src, node) and 'erlaubt' or 'VERWEIGERT'))
    end
end

RegisterCommand('vectora_whois', function(source, args)
    if source ~= 0 then return end
    if args[1] then
        local src = tonumber(args[1])
        if not src or not GetPlayerName(src) then
            print('[vectora] Kein Spieler mit Server-ID ' .. tostring(args[1]))
            return
        end
        whois(src)
    else
        local any = false
        for _, id in ipairs(GetPlayers()) do whois(tonumber(id)); any = true end
        if not any then print('[vectora] Keine Spieler verbunden.') end
    end
end, true)

VX.Log.info('Server bereit (v%s)', VX.Version)
