local _, ns = ...
local Client = {}
ns.Client = Client

function Client.scope()
    if not GetCurrentRegionName or not C_GameRules or not C_GameRules.IsGameRuleActive or not Enum.GameRule then return nil end
    local rules = Enum.GameRule
    if not (rules.HardcoreRuleset and rules.PvPRuleset and rules.RPRuleset) then return nil end
    local region = GetCurrentRegionName()
    if not region or region == "" then return nil end
    local active = C_GameRules.IsGameRuleActive
    local pvp, rp = active(rules.PvPRuleset), active(rules.RPRuleset)
    local ruleset = "Normal"
    if active(rules.HardcoreRuleset) then ruleset = "Hardcore"
    elseif pvp and rp then ruleset = "RP-PvP"
    elseif pvp then ruleset = "PvP"
    elseif rp then ruleset = "RP" end
    return region .. "/" .. ruleset .. "/"
end

local function validHouse(house)
    return house == "Alliance" or house == "Horde" or house == "Neutral"
end

function Client.openMarket()
    local scope = Client.scope()
    if not scope or not UnitExists("npc") then return nil end
    local house = UnitFactionGroup("npc") or "Neutral"
    if validHouse(house) then return scope .. house end
end

function Client.offlineMarket()
    local scope, faction = Client.scope(), UnitFactionGroup("player")
    if not scope or not validHouse(faction) then return nil end
    if MarketSenseLastHouse == scope .. "Neutral" then return MarketSenseLastHouse end
    return scope .. faction
end

function Client.available()
    local ah = C_AuctionHouse
    return ah and ah.ReplicateItems and ah.GetNumReplicateItems and ah.GetReplicateItemInfo
        and ah.GetReplicateItemLink and ah.IsThrottledMessageSystemReady
end

function Client.channelBlocker()
    local ok, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
    if not ok or type(ready) ~= "boolean" then return "readinessUnknown" end
    if not ready then return "channelBusy" end
end

function Client.itemKey(link)
    local id, _, _, _, _, class = C_Item.GetItemInfoInstant(link)
    if not id or not class then return nil end
    local level
    if class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor then
        level = C_Item.GetDetailedItemLevelInfo(link)
        if not ns.integer(level) or level == 0 then return nil end
    end
    local key, linkedID = ns.Identity.fromLink(link, level)
    return key, linkedID, level ~= nil
end

-- GetReplicateItemInfo is zero-based. None of the presentation fields or
-- hasAllInfo are required for these three financial fields.
function Client.row(index)
    local _, _, quantity, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id =
        C_AuctionHouse.GetReplicateItemInfo(index)
    return id, quantity, buyout
end

-- No generation handle exists. Sample only stable, non-display fields. An
-- unchanged populated buffer cannot establish a fresh response on its own.
function Client.signature(capture)
    local n = C_AuctionHouse.GetNumReplicateItems()
    if not ns.integer(n) then error("invalidRows", 0) end
    local parts = {tostring(n)}
    local sample = capture and {}
    local points = math.min(n, 5)
    for i = 1, points do
        local index = math.floor((n-1)*(i-1)/math.max(1, points-1))
        local id, qty, price = Client.row(index)
        local triple = tostring(id) .. "/" .. tostring(qty) .. "/" .. tostring(price)
        parts[#parts+1] = triple
        if sample and ns.integer(id) and id > 0 and ns.integer(qty) and qty > 0 and ns.integer(price) then
            sample[i] = triple
        end
    end
    return table.concat(parts, ":"), n, sample
end
