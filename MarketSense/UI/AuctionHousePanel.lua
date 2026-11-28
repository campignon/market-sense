local _, ns = ...
local Panel = {}
ns.Panel = Panel

local function makeLabel(parent, font, x, y, width)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    return label
end

local function create(parent)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    frame:SetSize(366, 136)
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 15,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    frame:SetBackdropColor(0.05, 0.05, 0.05, 0.96)
    makeLabel(frame, "GameFontNormal", 12, -10, 340):SetText("MarketSense")
    frame.last = makeLabel(frame, "GameFontHighlightSmall", 12, -30, 342)
    frame.details = makeLabel(frame, "GameFontHighlightSmall", 12, -47, 342)
    frame.status = makeLabel(frame, "GameFontNormalSmall", 12, -67, 342)
    frame.button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.button:SetSize(246, 23)
    frame.button:SetPoint("BOTTOMLEFT", 10, 9)
    frame.button:SetText(ns.L.scanButton)
    frame.button:SetScript("OnClick", function()
        ns.Scanner.start()
        Panel.refresh()
    end)
    return frame
end

function Panel.show()
    if not AuctionHouseFrame then return end
    local frame = Panel.frame or create(AuctionHouseFrame)
    Panel.frame = frame
    frame:ClearAllPoints()
    local scale = UIParent:GetEffectiveScale() / AuctionHouseFrame:GetEffectiveScale()
    if (AuctionHouseFrame:GetRight() or 0) + frame:GetWidth() + 4 < UIParent:GetWidth() * scale then
        frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 3, -3)
    elseif (AuctionHouseFrame:GetBottom() or 0) > frame:GetHeight() + 32 then
        frame:SetPoint("TOPRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", 0, -28)
    else
        frame:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", 0, 3)
    end
    frame:Show()
    Panel.refresh()
end

function Panel.refresh()
    local frame, scanner, L = Panel.frame, ns.Scanner, ns.L
    if not frame or not scanner.opened then return end
    local snapshot = ns.Storage.get(scanner.market)
    if snapshot then
        frame.last:SetText(L.lastScan:format(date(L.dateFormat, snapshot.scannedAt)))
        frame.details:SetText(L.summary:format(ns.count(snapshot.itemCount, "oneItem", "manyItems"),
            ns.count(snapshot.listings, "oneListing", "manyListings"),
            ns.number(math.floor(snapshot.duration + 0.5))))
    else
        frame.last:SetText(L.never)
        frame.details:SetText("")
    end
    local blocker, remaining = scanner.blocker()
    local job = scanner.job
    local result = scanner.resultMarket == scanner.market and scanner.result
    local status = blocker and L[blocker] or L.ready
    if remaining and remaining > 0 then
        local countdown = L.localCooldown:format(math.floor(remaining / 60), remaining % 60)
        if blocker == "localCooldown" then status = countdown else status = status .. "\n" .. countdown end
    end
    if job and (job.phase == "reading" or job.phase == "loading") then
        status = status .. " " .. L.progress:format(ns.number(job.resolved), ns.number(job.total))
    elseif result and not job and result ~= blocker then
        status = L[result] .. "\n" .. status
    end
    frame.status:SetText(status)
    frame:SetHeight(math.max(136, 104 + frame.status:GetStringHeight()))
    frame.button:SetEnabled(blocker == nil)
end
