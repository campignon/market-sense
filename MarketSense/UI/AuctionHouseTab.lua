local addonName, ns = ...
local Tab = {}
ns.AuctionHouseTab = Tab

local tabs = LibStub("LibAHTab-1-0")

function Tab.install()
    if Tab.button then return true end
    local house = AuctionHouseFrame
    if not (house and house.Tabs and house.Tabs[1] and house.SetDisplayMode) then return false end
    local page = ns.Panel.create(house)
    tabs:CreateTab(addonName, page, "MarketSense")
    tabs:CreateTab(addonName .. "Opportunities", ns.FarmPanel.create(house), ns.L.farmTab)
    Tab.button = tabs:GetButton(addonName)
    if Tab.selectionPending then
        Tab.selectionPending = nil
        tabs:SetSelected(addonName)
    end
    return true
end

function Tab.select()
    if not ns.Scanner.opened then return false end
    if Tab.button then
        tabs:SetSelected(addonName)
    else
        Tab.selectionPending = true
        Tab.install()
    end
    return true
end
