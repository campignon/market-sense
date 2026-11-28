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
        and ah.SendBrowseQuery and ah.RequestMoreBrowseResults and ah.HasFullBrowseResults and ah.GetBrowseResults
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
    return ns.Identity.fromLink(link, level)
end

-- The replicate API is zero-based. The tenth return is the price for the lot.
-- A missing link cannot safely be replaced by a generic link for the item ID.
function Client.read(index)
    local _, _, quantity, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id, complete =
        C_AuctionHouse.GetReplicateItemInfo(index)
    if not ns.integer(id) or id == 0 then return "invalid" end
    if not complete then return "pending", id end
    if not ns.integer(quantity) or quantity == 0 or not ns.integer(buyout) then return "invalid" end
    if buyout == 0 then return "skip", id, nil, quantity end
    local link = C_AuctionHouse.GetReplicateItemLink(index)
    if not link then return "pending", id end
    local key, linkedID = Client.itemKey(link)
    if not key then return "pending", id end
    if linkedID ~= id then return "invalid" end
    return "ok", id, key, quantity, buyout
end
