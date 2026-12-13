local addonName, ns = ...
local frame = CreateFrame("Frame")
local scanner, panel = ns.Scanner, ns.Panel
local elapsedSincePaint = 0
local observing

local function observeReplication()
    if not observing and C_AuctionHouse and C_AuctionHouse.ReplicateItems then
        hooksecurefunc(C_AuctionHouse, "ReplicateItems", scanner.observeRequest)
        observing = true
    end
end

local function update(_, elapsed)
    local job = scanner.job
    scanner.tick()
    elapsedSincePaint = elapsedSincePaint + elapsed
    if elapsedSincePaint < 0.25 and job == scanner.job then return end
    elapsedSincePaint = 0
    if not observing then observeReplication() end
    if not scanner.job then scanner.refreshMarket() end
    if not ns.AuctionHouseTab.button then ns.AuctionHouseTab.install() end
    panel.refresh()
    ns.FarmPanel.refresh()
end

frame:SetScript("OnEvent", function(self, event, arg, success)
    if event == "UPDATE_INVENTORY_DURABILITY" or event == "MERCHANT_SHOW" or event == "MERCHANT_CLOSED" then
        ns.Tooltips.refresh()
        return
    end
    if ns.Diagnostics.enabled then ns.Diagnostics.event(scanner.job, event) end
    if event == "ADDON_LOADED" then
        if arg ~= addonName then return end
        MarketSenseDB = ns.Storage.open(MarketSenseDB)
        observeReplication()
        ns.Diagnostics.install()
        ns.Tooltips.install()
        if ns.Storage.db then ns.Options.install(ns.Storage.db.preferences) end
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGOUT" then
        ns.AuctionHouseTab.selectionPending = nil
        scanner.close("sessionEnded")
        self:SetScript("OnUpdate", nil)
    elseif event == "AUCTION_HOUSE_SHOW" then
        observeReplication()
        scanner.open()
        ns.AuctionHouseTab.install()
        self:SetScript("OnUpdate", update)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ns.AuctionHouseTab.selectionPending = nil
        scanner.close()
        self:SetScript("OnUpdate", nil)
    elseif event == "AUCTION_HOUSE_DISABLED" then
        scanner.disable()
        panel.refresh()
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        -- Buy, sell and search share this event. It carries no request ID.
        if scanner.job and ns.Diagnostics.enabled then scanner.job.houseError = arg end
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        scanner.received()
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if scanner.job then scanner.job.itemEvents = scanner.job.itemEvents + 1 end
        ns.Reader.itemLoaded(arg, success)
        ns.Tooltips.loaded(arg, success)
    end
end)

for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_DISABLED", "AUCTION_HOUSE_SHOW_ERROR", "REPLICATE_ITEM_LIST_UPDATE", "ITEM_DATA_LOAD_RESULT",
    "UPDATE_INVENTORY_DURABILITY", "MERCHANT_SHOW", "MERCHANT_CLOSED" }) do
    frame:RegisterEvent(event)
end
