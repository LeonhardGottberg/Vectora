local M = {}

local ENUMS <const> = {
    { label = 'object', first = 'FindFirstObject', next = 'FindNextObject', close = 'EndFindObject' },
}

local cache, lastScan = {}, -1

local function collect(camPos)
    local out = {}
    local maxD2 = Config.EntityHandleDrawDistance ^ 2
    for _, en in ipairs(ENUMS) do
        local iter, ent = _G[en.first]()
        if iter and iter ~= -1 then
            local ok = ent ~= nil and ent ~= 0
            while ok do
                local c = GetEntityCoords(ent, false, true)
                local dx, dy, dz = c.x - camPos.x, c.y - camPos.y, c.z - camPos.z
                if dx * dx + dy * dy + dz * dz <= maxD2 then
                    local id = VX.Registry.idOf(ent)
                    out[#out + 1] = { ent = ent, text = ('%s %d%s'):format(en.label, ent, id and (' [' .. id .. ']') or '') }
                end
                ok, ent = _G[en.next](iter)
            end
            _G[en.close](iter)
        end
    end
    return out
end

function M.toggle()
    VX.State.showHandles = not VX.State.showHandles
end

function M.tick(camPos)
    if not VX.State.showHandles or not camPos then return 0 end
    local now = GetGameTimer()
    if now - lastScan > 250 then
        cache = collect(camPos)
        lastScan = now
    end
    local N = VX.Natives
    local drawn = 0
    for _, item in ipairs(cache) do
        if DoesEntityExist(item.ent) then
            local c = GetEntityCoords(item.ent, false, true)
            local on, sx, sy = N.GetScreenCoordFromWorldCoord(c.x, c.y, c.z)
            if on then
                N.BgSetTextScale(0.3, 0.3)
                N.BgSetTextColor(255, 255, 255, 230)
                N.BgDisplayText(item.text, sx, sy)
                drawn = drawn + 1
            end
        end
    end
    return drawn
end

VX.Handles = M
