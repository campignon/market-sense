local _, ns = ...
local Sources = {}
ns.FarmSources = Sources

local language = GetLocale() == "frFR" and 2 or 1
local zoneNames = {}
-- These minima govern yield estimates only. Each camp has its own sample.
local minimumOpened, minimumDrops = 15, 3

function Sources.zone(id)
    if not zoneNames[id] then
        local map = C_Map and C_Map.GetMapInfo(id)
        zoneNames[id] = map and map.name or ns.FarmingData.zones[id][language]
    end
    return zoneNames[id]
end

function Sources.forItem(id, level, zone)
    local matches = {}
    local records = ns.FarmingData.items[id]
    if not records then return matches end
    for i = 1, #records, 4 do
        local npc, drops, quantity, reports = records[i], records[i+1], records[i+2], records[i+3]
        local c = ns.FarmingData.creatures[npc]
        local opened = c[6]
        if c[4] <= level and (not zone or zone == c[5]) and ns.integer(opened)
            and ns.integer(drops) and drops > 0 and drops <= opened then
            local reason
            if opened < minimumOpened or drops < minimumDrops then
                reason = "farmSmallSample"
            elseif not ns.integer(quantity) or quantity < drops then
                reason = "farmNoQuantity"
            end
            matches[#matches+1] = {id=npc, name=c[language], low=c[3], high=c[4], zone=c[5],
                opened=opened, drops=drops, quantity=quantity, installs=c[7], reports=reports,
                probability=drops/opened, units=not reason and quantity/opened or nil, reason=reason}
        end
    end
    table.sort(matches, function(a, b)
        if a.units == nil and b.units ~= nil then return false end
        if b.units == nil and a.units ~= nil then return true end
        if a.units ~= b.units then return a.units > b.units end
        if a.opened ~= b.opened then return a.opened > b.opened end
        return a.id < b.id
    end)
    return matches
end
