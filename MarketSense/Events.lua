local addonName, ns = ...
local frame = CreateFrame("Frame")
local scanner, panel = ns.Scanner, ns.Panel
local elapsedSincePaint = 0

local function update(_, elapsed)
    scanner.tick()
    elapsedSincePaint = elapsedSincePaint + elapsed
    if elapsedSincePaint < 0.25 then return end
    elapsedSincePaint = 0
    if not scanner.market then scanner.refreshMarket() end
    if not panel.frame then panel.show() else panel.refresh() end
end

frame:SetScript("OnEvent", function(self, event, arg, success)
    if ns.Diagnostics.enabled then ns.Diagnostics.event(scanner.job, event) end
    if event == "ADDON_LOADED" then
        if arg ~= addonName then return end
        MarketSenseDB = ns.Storage.open(MarketSenseDB)
        if ns.Client.available() then
            hooksecurefunc(C_AuctionHouse, "ReplicateItems", scanner.observeRequest)
            ns.Catalog.install()
        end
        ns.Diagnostics.install()
        ns.Tooltips.install()
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_ENTERING_WORLD" then
        scanner.close()
        self:SetScript("OnUpdate", nil)
    elseif event == "AUCTION_HOUSE_SHOW" then
        scanner.open()
        panel.show()
        self:SetScript("OnUpdate", update)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        scanner.close()
        if panel.frame then panel.frame:Hide() end
        self:SetScript("OnUpdate", nil)
    elseif event == "AUCTION_HOUSE_DISABLED" then
        scanner.disable()
        panel.refresh()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        scanner.received()
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if scanner.job then scanner.job.browseEvents = scanner.job.browseEvents + 1 end
        ns.Catalog.page(false, arg)
    elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        ns.Catalog.page(true)
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if scanner.job then scanner.job.itemEvents = scanner.job.itemEvents + 1 end
        ns.Reader.itemLoaded(arg, success)
        ns.Tooltips.loaded(arg, success)
    end
end)

for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_DISABLED", "REPLICATE_ITEM_LIST_UPDATE", "ITEM_DATA_LOAD_RESULT",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE" }) do
    frame:RegisterEvent(event)
end
