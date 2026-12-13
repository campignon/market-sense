local _, ns = ...
local UI = {sort="value", rows={}, choices={}}
ns.FarmPanel = UI
local L, Farm = ns.L, ns.Farm
local height = 21
local dash = "—"

local function money(value)
    if not value then return dash end
    if value > 9007199254740991 then
        return ("%.3g |TInterface\\MoneyFrame\\UI-GoldIcon:0|t"):format(value / 10000)
    end
    return ns.Tooltips.money(value)
end

local function decimal(n, digits)
    if not n then return dash end
    local s = n > 1e9 and ("%.3g"):format(n) or ("%." .. digits .. "f"):format(n)
    return (GetLocale() == "frFR" and s:gsub("%.", ",") or s)
end

local function label(parent, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function block(page, y, font)
    local text = label(page, font)
    text:SetPoint("TOPLEFT", 4, -y)
    text:SetPoint("TOPRIGHT", -4, -y)
    return text
end

local function edit(page, caption, x, width)
    local title = label(page, "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", x, -27)
    title:SetText(caption)
    local box = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x+4, -42)
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

local function explainEstimate(source)
    local reason = source.reason
    if not reason and not UI.rate then reason = "farmNoRate" end
    if not reason and not Farm.hourly(source, UI.rate) then reason = "farmUnavailable" end
    if reason then GameTooltip:AddLine(L[reason], 1, 0.82, 0, true) end
end

local function itemHover(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. button.data.id)
    explainEstimate(button.data.source)
    GameTooltip:Show()
end

local function sourceHover(button)
    local s = button.data
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(s.name)
    GameTooltip:AddLine(ns.FarmSources.zone(s.zone), 1, 1, 1)
    GameTooltip:AddLine(L.farmCounts:format(s.drops, s.opened, s.quantity or dash), 1, 1, 1, true)
    GameTooltip:AddLine(L.farmReports:format(s.reports > 0 and s.reports or dash,
        s.installs > 0 and s.installs or dash), 1, 1, 1, true)
    explainEstimate(s)
    GameTooltip:Show()
end

local paintGrid
local function grid(page, name, columns, widths, keys)
    local head = CreateFrame("Frame", nil, page)
    head:SetHeight(height)
    local scroll = CreateFrame("ScrollFrame", name, page, "UIPanelScrollFrameTemplate")
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    local g = {head=head, scroll=scroll, child=child, widths=widths, headers={}, buttons={}, rows={}}
    scroll:HookScript("OnVerticalScroll", function(_, offset)
        if g.first ~= math.floor(offset/height)+1 then paintGrid(g, offset) end
    end)
    scroll:HookScript("OnSizeChanged", function()
        if g.first then paintGrid(g, scroll:GetVerticalScroll()) end
    end)
    for i, caption in ipairs(columns) do
        local b = CreateFrame("Button", nil, head)
        b.textLabel = label(b, "GameFontNormalSmall")
        b.textLabel:SetPoint("LEFT", 2, 0)
        b.textLabel:SetText(caption)
        b.key = keys and keys[i]
        b.textLabel:SetPoint("RIGHT", b.key and -15 or -2, 0)
        if b.key then
            b.arrow = b:CreateTexture(nil, "OVERLAY")
            b.arrow:SetAtlas("auctionhouse-ui-sortarrow")
            b.arrow:SetSize(10, 10)
            b.arrow:SetPoint("LEFT", b.textLabel, "RIGHT", 3, 0)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            b:SetScript("OnClick", function(self)
                UI.ascending = self.key == UI.sort and not UI.ascending
                UI.sort = self.key
                Farm.order(UI.rows, UI.sort, UI.ascending)
                scroll:SetVerticalScroll(0)
                UI.paint()
            end)
        end
        g.headers[i] = b
    end
    return g
end

local function positionColumns(g, width)
    g.child:SetWidth(width)
    local x = 0
    for i, fraction in ipairs(g.widths) do
        local b = g.headers[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, 0)
        b:SetSize(width * fraction, height)
        x = x + width * fraction
    end
end

local function rowButton(g, index, isItem)
    local b = g.buttons[index]
    if b then return b end
    b = CreateFrame("Button", nil, g.child)
    b:SetHeight(height)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    b.selection = b:CreateTexture(nil, "BACKGROUND")
    b.selection:SetAllPoints()
    b.selection:SetColorTexture(0.75, 0.53, 0.13, 0.30)
    if isItem then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("LEFT", 2, 0)
        b.icon:SetSize(17, 17)
    end
    b.cells = {}
    for i = 1, #g.headers do
        local cell = label(b)
        b.cells[i] = cell
    end
    b:SetScript("OnEnter", isItem and itemHover or sourceHover)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if isItem then
            UI.selected = self.data.id
            UI.sources.scroll:SetVerticalScroll(0)
        else
            UI.choices[UI.selected] = self.data.id
            Farm.pick(UI.detail, self.data)
            Farm.order(UI.rows, UI.sort, UI.ascending)
            for i, row in ipairs(UI.rows) do
                if row == UI.detail then
                    local top = (i-1)*height
                    local scroll = UI.items.scroll
                    local offset = scroll:GetVerticalScroll()
                    if top < offset or top+height > offset+scroll:GetHeight() then
                        scroll:SetVerticalScroll(math.min(top, math.max(0, #UI.rows*height-scroll:GetHeight())))
                    end
                    break
                end
            end
        end
        UI.paint()
    end)
    g.buttons[index] = b
    return b
end

local function cells(b, g, values)
    local x, width = 0, g.child:GetWidth()
    for i, fraction in ipairs(g.widths) do
        local cell = b.cells[i]
        local inset = i == 1 and b.icon and 23 or 2
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", b, "LEFT", x + inset, 0)
        cell:SetWidth(math.max(1, width*fraction - inset - 2))
        cell:SetText(values[i])
        x = x + width*fraction
    end
end

local function paintHours(g)
    for i = 1, g.visible or 0 do
        local b = g.buttons[i]
        local units, gold = Farm.hourly(b.data.source or b.data, UI.rate)
        if g == UI.items then
            b.cells[5]:SetText(money(gold))
        else
            b.cells[6]:SetText(decimal(units, 1))
            b.cells[7]:SetText(money(gold))
        end
    end
end

-- Keep the full scroll range, but reuse just the buttons intersecting the viewport.
paintGrid = function(g, offset)
    local first = math.floor(offset/height)+1
    local last = math.min(#g.rows, first+math.ceil(g.scroll:GetHeight()/height))
    local isItem = g == UI.items
    g.first, g.visible = first, math.max(0, last-first+1)
    for i = first, last do
        local row = g.rows[i]
        local b = rowButton(g, i-first+1, isItem)
        b.data = row
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -(i-1)*height)
        b:SetPoint("TOPRIGHT", 0, -(i-1)*height)
        if isItem then
            cells(b, g, {row.name, money(row.net), money(row.gain), money(row.value), dash})
            b.icon:SetTexture(row.icon or 134400)
            b.selection:SetShown(row == UI.detail)
        else
            local levels = row.low == row.high and row.low or row.low .. "–" .. row.high
            cells(b, g, {row.name .. " (" .. levels .. ")", ns.FarmSources.zone(row.zone),
                decimal(row.probability*100, 1) .. "%", decimal(row.units, 3), money(row.value), dash, dash})
            b.selection:SetShown(UI.detail and row == UI.detail.source or false)
        end
        b:Show()
    end
    for i = g.visible+1, #g.buttons do
        g.buttons[i].data = nil
        g.buttons[i]:Hide()
    end
    paintHours(g)
end

local function showRows(g, rows)
    g.rows = rows
    g.child:SetHeight(math.max(1, #rows * height))
    local limit = math.max(0, #rows*height - g.scroll:GetHeight())
    if g.scroll:GetVerticalScroll() > limit then g.scroll:SetVerticalScroll(limit) end
    paintGrid(g, g.scroll:GetVerticalScroll())
end

function UI.paint()
    local page = UI.frame
    local detail
    for i, r in ipairs(UI.rows) do
        if r.id == UI.selected then detail = r end
    end
    detail = detail or UI.rows[1]
    UI.detail, UI.selected = detail, detail and detail.id
    for _, b in ipairs(UI.items.headers) do
        if b.arrow then
            b.arrow:SetShown(b.key == UI.sort)
            if b.key == UI.sort then
                b.arrow:SetTexCoord(0, 1, UI.ascending and 1 or 0, UI.ascending and 0 or 1)
            end
        end
    end
    showRows(UI.items, UI.rows)
    page.detailTitle:SetText(detail and detail.name or "")
    page.prices:SetText(detail and L.farmPrices:format(money(detail.vendor), money(detail.gross), money(detail.net),
        detail.relative and decimal(detail.relative*100, 1) .. "%" or dash) or "")
    page.supply:SetText(detail and L.farmSupply:format(ns.number(detail.listings), ns.number(detail.quantity)) or "")
    UI.sources.head:SetShown(detail ~= nil)
    UI.sources.scroll:SetShown(detail ~= nil)
    showRows(UI.sources, detail and detail.sources or {})
end

local function itemInfo(id)
    if C_Item.IsItemDataCachedByID(id) then
        local name, _, quality, _, _, _, _, stack, _, icon, vendor, _, _, bind = C_Item.GetItemInfo(id)
        if canaccessallvalues and not canaccessallvalues(name, icon, vendor, bind, stack, quality) then return end
        if name and vendor ~= nil and bind ~= nil and stack ~= nil and quality ~= nil then
            if (quality == 1 or quality == 2) and stack and stack > 1 and (bind == 0 or bind == 2 or bind == 3) then
                return name, icon, vendor
            end
            return
        end
    end
    if not UI.requested[id] then UI.queue[id] = true end
end

function UI.refresh()
    local page = UI.frame
    if not page or not page:IsVisible() or not ns.Scanner.opened then return end
    local market = ns.Scanner.market
    local latest = ns.Storage.get(market)
    local snapshot = ns.Storage.farmSnapshot(latest)
    local prefs = ns.Storage.db and ns.Storage.db.preferences or ns.Storage.defaults
    local now = GetServerTime()
    local hours = prefs.maxAgeHours
    local level = tonumber(page.level:GetText())
    local age = snapshot and now - snapshot.scannedAt
    local fresh = age and age >= 0 and age <= hours*3600
    if UI.dirty or market ~= UI.market or snapshot ~= UI.snapshot or level ~= UI.level
        or hours ~= UI.hours or fresh ~= UI.fresh or (UI.expires and now >= UI.expires) then
        if market ~= UI.market then UI.choices, UI.selected = {}, nil end
        if snapshot ~= UI.snapshot then UI.requested, UI.pending = {}, {} end
        UI.dirty, UI.market, UI.snapshot, UI.level, UI.hours, UI.fresh = false, market, snapshot, level, hours, fresh
        UI.queue = {}
        UI.rows, UI.expires, UI.oldPrices = Farm.list(snapshot, market and market:match("([^/]+)$"), now, hours,
            level, UI.zone, itemInfo, UI.choices, UI.sort, UI.ascending)
        UI.paint()
    end
    local count = 0
    for id in pairs(UI.queue) do
        UI.queue[id], UI.requested[id] = nil, "loading"
        UI.pending[id] = now + 10
        C_Item.RequestLoadItemDataByID(id)
        count = count + 1
        if count == 6 then break end
    end
    for id, deadline in pairs(UI.pending) do
        if now >= deadline then UI.pending[id] = nil end
    end
    local summary = ns.Storage.lastSuccess(latest)
    local when = summary and date(L.dateFormat, summary.at) .. " (" .. ns.Tooltips.age(now-summary.at) .. ")"
    local status = ns.Panel.marketName(market) .. (when and "  ·  " .. when or "")
    if page.status:GetText() ~= status then page.status:SetText(status) end
    local message
    if not fresh or UI.oldPrices then message = L.farmScan
    elseif not ns.integer(level) then message = L.farmLevelHint
    elseif not UI.rows[1] then message = (next(UI.queue) or next(UI.pending)) and L.farmLoading or L.farmEmpty end
    page.message:SetText(message or "")
end

local function layout(page)
    if not page.detailTitle then return end
    local width = math.max(1, page:GetWidth()-28)
    local divide = math.floor(page:GetHeight()*0.49)
    local function area(g, top, bottom)
        g.head:ClearAllPoints()
        g.head:SetPoint("TOPLEFT", 4, -top)
        g.head:SetWidth(width)
        g.scroll:ClearAllPoints()
        g.scroll:SetPoint("TOPLEFT", 4, -top-height)
        g.scroll:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", -24, -bottom)
        positionColumns(g, width)
    end
    area(UI.items, 71, divide)
    for _, pair in ipairs({{page.detailTitle, 8}, {page.prices, 27}, {page.supply, 42}}) do
        pair[1]:ClearAllPoints()
        pair[1]:SetPoint("TOPLEFT", 4, -divide-pair[2])
        pair[1]:SetPoint("TOPRIGHT", -4, -divide-pair[2])
    end
    area(UI.sources, divide+60, page:GetHeight()-38)
    UI.paint()
end

local function build(page)
    page.status = block(page, 4)
    page.level = edit(page, L.farmLevel, 4, 45)
    page.level:SetNumeric(true)
    local level = UnitLevel("player")
    page.level:SetText(ns.integer(level) and tostring(level) or "")
    page.level:SetScript("OnTextChanged", UI.refresh)
    local zoneLabel = label(page, "GameFontNormalSmall")
    zoneLabel:SetPoint("TOPLEFT", 130, -27)
    zoneLabel:SetText(L.farmZone)
    page.zone = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    page.zone:SetPoint("TOPLEFT", 126, -40)
    page.zone:SetSize(205, 24)
    page.zone:SetupMenu(function(_, menu)
        menu:SetScrollMode(300)
        local function selected(id) return UI.zone == id end
        local function choose(id)
            UI.zone, UI.dirty = id, true
            UI.refresh()
        end
        menu:CreateRadio(L.farmAllZones, selected, choose, nil)
        local ids = {}
        for id in pairs(ns.FarmingData.zones) do ids[#ids+1] = id end
        table.sort(ids, function(a,b) return ns.FarmSources.zone(a) < ns.FarmSources.zone(b) end)
        for _, id in ipairs(ids) do menu:CreateRadio(ns.FarmSources.zone(id), selected, choose, id) end
    end)
    page.rate = edit(page, L.farmRate, 355, 88)
    page.rate:SetScript("OnTextChanged", function(self)
        UI.rate = Farm.rate(self:GetText())
        paintHours(UI.items)
        paintHours(UI.sources)
    end)
    UI.items = grid(page, "MarketSenseFarmItemsScroll", {L.farmItem,L.farmNet,L.farmGain,L.farmValue,L.farmHour},
                    {.32,.16,.17,.17,.18}, {[2]="net",[3]="gain",[4]="value"})
    UI.sources = grid(page, "MarketSenseFarmSourcesScroll",
        {L.farmCreature,L.farmZone,L.farmChance,L.farmUnits,L.farmValue,L.farmUnitsHour,L.farmHour},
        {.25,.17,.08,.115,.145,.09,.15})
    page.message = block(page, 99)
    page.prices, page.supply = block(page, 0), block(page, 0)
    page.detailTitle = block(page, 0, "GameFontNormal")
    local note = label(page)
    note:SetPoint("BOTTOMLEFT", 4, 19)
    note:SetPoint("BOTTOMRIGHT", -4, 19)
    note:SetText(L.farmNote)
    local credit = label(page)
    credit:SetPoint("BOTTOMLEFT", 4, 3)
    credit:SetText("Data from Everloot (https://everloot.app), CC BY-SA 4.0.")
    page:SetScript("OnSizeChanged", layout)
    layout(page)
end

function UI.create(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:Hide()
    page:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -45)
    page:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -16, 34)
    UI.frame = page
    page:SetScript("OnShow", function()
        UI.queue, UI.requested, UI.pending, UI.dirty = {}, {}, {}, true
        if not page.level then build(page) end
        page:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        UI.refresh()
    end)
    page:SetScript("OnHide", function() page:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end)
    page:SetScript("OnEvent", function(_, _, id)
        if UI.requested[id] == "loading" then
            UI.requested[id], UI.pending[id], UI.dirty = "done", nil, true
        end
    end)
    return page
end
