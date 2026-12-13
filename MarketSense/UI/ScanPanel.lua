local _, ns = ...
local Panel = {}
ns.Panel = Panel

local function label(parent, font, anchor, offset, text)
    local line = parent:CreateFontString(nil, "OVERLAY", font)
    if anchor then
        line:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -offset)
    else
        line:SetPoint("TOPLEFT", 18, -offset)
    end
    line:SetWidth(670)
    line:SetJustifyH("LEFT")
    line:SetText(text or "")
    return line
end

function Panel.create(parent)
    local L = ns.L
    local page = CreateFrame("Frame", nil, parent)
    page:Hide()
    page:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -50)
    page:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -16, 36)
    Panel.frame = page
    page.heading = label(page, "GameFontNormalLarge", nil, 12, L.analysis)
    local description = label(page, "GameFontHighlight", page.heading, 8, L.scanDescription)
    page.market = label(page, "GameFontNormal", description, 26)
    page.last = label(page, "GameFontHighlight", page.market, 10)
    page.details = label(page, "GameFontHighlight", page.last, 6)

    page.button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    page.button:SetSize(250, 26)
    page.button:SetPoint("TOPLEFT", page.details, "BOTTOMLEFT", -2, -24)
    page.button:SetText(L.scanButton)
    page.button:SetScript("OnClick", function()
        ns.Scanner.start()
        Panel.refresh()
    end)
    page.status = label(page, "GameFontHighlight", page.button, 12)
    page.progress = CreateFrame("StatusBar", nil, page)
    page.progress:SetPoint("TOPLEFT", page.status, "BOTTOMLEFT", 0, -10)
    page.progress:SetSize(250, 10)
    page.progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    page.progress:SetStatusBarColor(0.94, 0.72, 0.22)
    local track = page.progress:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0.18, 0.16, 0.12, 0.9)
    page.spinner = page:CreateTexture(nil, "ARTWORK")
    page.spinner:SetAtlas("auctionhouse-ui-loadingspinner")
    page.spinner:SetSize(26, 26)
    page.spinner:SetPoint("TOPLEFT", page.status, "BOTTOMLEFT", 0, -6)
    local animation = page.spinner:CreateAnimationGroup()
    animation:SetLooping("REPEAT")
    local rotation = animation:CreateAnimation("Rotation")
    rotation:SetDegrees(-360)
    rotation:SetDuration(1.2)
    page.animation = animation
    page:SetScript("OnShow", Panel.refresh)
    page:SetScript("OnHide", function() animation:Stop() end)
    return page
end

function Panel.marketName(key)
    if not key then return ns.L.marketUnknown end
    local region, rule, house = key:match("^([^/]+)/([^/]+)/([^/]+)$")
    return ns.L.currentMarket:format(region, ns.L[rule] or rule, ns.L[house] or house)
end

local function availability(blocker, delay)
    local L = ns.L
    if delay then return L[blocker]:format(math.floor(delay/60), delay%60) end
    if blocker then return L[blocker] end
    local action, cooldown = ns.Scanner.readyStatus()
    if cooldown and cooldown > 0 then
        return L[action] .. "\n" .. L.localCooldown:format(math.floor(cooldown/60), cooldown%60)
    end
    return L[action]
end

function Panel.refresh()
    local page, scanner, L = Panel.frame, ns.Scanner, ns.L
    if not page or not page:IsVisible() or not scanner.opened then return end
    local snapshot = ns.Storage.get(scanner.market)
    local summary = ns.Storage.lastSuccess(snapshot)
    page.market:SetText(Panel.marketName(scanner.market))
    page.last:SetText(summary and L.successDate:format(date(L.dateFormat, summary.at))
        or (snapshot and L.noSuccess or L.never))
    local details = ""
    if summary then
        if summary.rows then
            details = L.observedRows:format(ns.number(summary.rows))
        else
            details = L.pricedListings:format(ns.number(summary.buyouts))
        end
    end
    page.details:SetText(details)

    local job = scanner.job
    local blocker, delay = scanner.blocker()
    page.button:SetEnabled(not blocker)
    local status, value, total
    if job then
        status = L[job.phase]
        if job.phase == "waiting" and job.slow then status = L.slowWaiting
        elseif job.phase == "waiting" and job.origin == "join-external" then status = L.joinWaiting end
        if job.phase == "reading" or job.phase == "auditing" then
            value = job.phase == "reading" and job.read or (job.auditRows or 0)
            total = job.total
        elseif job.phase == "loading" then
            value, total = job.deferred-job.pendingRows, job.deferred
            status = status .. " " .. L.pendingItems:format(ns.count(job.pendingIDs, "oneItem", "manyItems"),
                ns.count(job.pendingRows, "oneListing", "manyListings"))
        end
        if job.phase == "auditing" then
            status = status .. "\n" .. L.auditProgress:format(ns.number(value), ns.number(total))
        elseif job.total then
            status = status .. "\n" .. L.readProgress:format(ns.number(job.read), ns.number(job.total))
        end
    else
        status = availability(blocker, delay)
        if scanner.resultMarket == scanner.market and scanner.result then
            local result = L[scanner.result]
            if scanner.result ~= blocker then status = result .. "\n" .. status end
        end
    end
    page.status:SetText(status)
    local measured = total and total > 0
    page.progress:SetShown(measured == true)
    if measured then
        page.progress:SetMinMaxValues(0, total)
        page.progress:SetValue(value)
    end
    local spinning = job ~= nil and not measured
    page.spinner:SetShown(spinning)
    if spinning then
        if not page.animation:IsPlaying() then page.animation:Play() end
    else
        page.animation:Stop()
    end
end
