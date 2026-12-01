local _, test, eq = ...
local fixture = dofile("Tests/ClientFixture.lua")

local function withPrices(locale, rows)
    local e = fixture(locale)
    e.rows = rows or { {id=42, qty=2, buyout=3, link="item:42"} }
    e:begin()
    e:reply()
    e:drain()
    e:event("AUCTION_HOUSE_CLOSED")
    return e
end

test("vendor unit price without a scan, native unit/stack distinction", function()
    local e = fixture()
    local t = e:tooltip(42, "item:42")
    assert(t:contains("Vendor sell price (per item) [10 copper]"))
    assert(t:contains("No prices available for this Auction House."))
    assert(not e:tooltip(42, "item:42", {{type=11, price=10}}):contains("Vendor"))
    assert(e:tooltip(42, "item:42", {{type=11, price=200}}):contains("Vendor"))
    assert(not e:tooltip(42, "item:42", {{type=11, price=8}}):contains("Vendor"))
    eq(e.calls, 0)
    eq(e.browses, 0)
end)
test("zero, vendor refusal and an unsellable bag copy never acquire a price", function()
    local e = fixture()
    e.items[1] = { vendor = 0, bind = 0 }
    e.items[2] = { vendor = 60, bind = 0, refused = true }
    assert(not e:tooltip(1, "item:1"):contains("Vendor"))
    assert(not e:tooltip(2, "item:2"):contains("Vendor"))
    local t = e:tooltip(42, "item:42")
    e.noValue = true
    t.info = { getterName = "GetBagItem", getterArgs = {0, 1} }
    t:RebuildFromTooltipInfo()
    assert(not t:contains("Vendor"))
end)
test("cold item cache rebuilds the visible tooltip exactly once", function()
    local e = fixture()
    e.items[7] = { cold = true, bind = 0, vendor = 100 }
    local t = e:tooltip(7, "item:7")
    assert(t:contains("unavailable"))
    assert(not t:contains("copper"))
    t:RebuildFromTooltipInfo()
    eq(e.loads[7], 1)
    e.items[7].cold = false
    e:event("ITEM_DATA_LOAD_RESULT", 7, true)
    assert(t:contains("[100 copper]"))
    assert(not t:contains("unavailable"))
    local n = #t.lines
    e.post(t, t.data)
    eq(#t.lines, n)
    t:RebuildFromTooltipInfo()
    eq(#t.lines, n)
end)
test("a late item event cannot redraw a recycled tooltip", function()
    local e = fixture()
    e.items[7] = { cold = true }
    local t = e:tooltip(7, "item:7")
    t.data = {id=8, hyperlink="item:8", lines={}}
    t:RebuildFromTooltipInfo()
    t.RebuildFromTooltipInfo = function() error("recycled tooltip rebuilt") end
    e:event("ITEM_DATA_LOAD_RESULT", 7, true)
    assert(t:contains("[10 copper]"))
end)
test("old snapshot remains readable away from AH, including absent variants", function()
    local e = withPrices()
    e.now = e.now + 86400 * 3
    local t = e:tooltip(42, "item:42")
    for _, label in ipairs({"Minimum", "Median", "Maximum"}) do assert(t:contains(label .. " [2 copper]")) end
    assert(t:contains("2 units · 1 listing"))
    assert(t:contains("3 d ago"))
    assert(e:tooltip(42, "item:42::::::::::::1:123"):contains("No buyout"))
    assert(e:tooltip(2, "item:2"):contains("No buyout"))
    assert(e:tooltip(42, nil):contains("Could not identify this exact item."))
    eq(e.calls, 1)
    eq(e.browses, 0)
end)
test("intrinsic binding and a soulbound copy of a tradeable item differ", function()
    local e = withPrices()
    e.items[42] = { vendor = 2, bind = 1 }
    local t = e:tooltip(42, "item:42")
    assert(t:contains("Vendor"))
    assert(not t:contains("Auction House"))
    e.items[42].bind = 2
    t = e:tooltip(42, "item:42", {{type=20, leftText="Soulbound"}})
    assert(t:contains("Bound item · prices for tradeable items"))
    assert(t:contains("Median"))
    e.bagBound = true
    t.data.lines = {}
    t.info = {getterName = "GetBagItem", getterArgs = {0, 1}}
    t:RebuildFromTooltipInfo()
    assert(t:contains("Bound item · prices for tradeable items"))
end)
test("French strings, English fallback, and native coin formatting", function()
    local e = withPrices("frFR")
    local L, tip = e.ns.L, e:tooltip(42, "item:42")
    assert(tip:contains("Médian [2 copper]"))
    assert(tip:contains("à l'instant"))
    eq(e.ns.Panel.frame.button.text, "Scanner l'hôtel des ventes")
    for key in pairs(getmetatable(L).__index) do assert(rawget(L, key), "missing French text " .. key) end
    L.minimum = nil
    eq(L.minimum, "Minimum")
    eq(fixture("deDE").ns.L.minimum, "Minimum")
end)
test("persisted snapshot reopens in the normal tooltip entry point", function()
    withPrices()
    local e = fixture(nil, MarketSenseDB)
    local tip = e:tooltip(42, "item:42")
    assert(tip:contains("Median [2 copper]"))
    eq(e.calls, 0)
end)

local function channel(tip, L, expected)
    local recommendations = 0
    for _, line in ipairs(tip.lines) do
        if line == L.auction or line == L.merchant or line == L.disenchant then recommendations = recommendations + 1 end
    end
    eq(recommendations, expected and 1 or 0)
    if expected then
        eq(tip.lines[#tip.lines], L[expected])
        local rgb = tip.colors[L[expected]]
        local colors = {auction={0,1,0}, merchant={1,0.82,0}, disenchant={0.64,0.21,0.93}}
        for i = 1, 3 do eq(rgb[i], colors[expected][i]) end
    end
end

test("a bound or auction-ineligible copy goes directly to a real vendor", function()
    local e = fixture("frFR")
    local L = e.ns.L
    e.items[42] = {vendor=10, bind=1}
    local t = e:tooltip(42, "item:42")
    channel(t, L, "merchant")
    e.items[42].refused = true
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    e.items[42] = {vendor=10, bind=2}
    channel(e:tooltip(42, "item:42", {{type=20,leftText=ITEM_SOULBOUND}}), L, "merchant")
    t.info = {getterName="GetBagItem", getterArgs={0,1}}
    e.cannotAuction = true
    t:RebuildFromTooltipInfo()
    channel(t, L, "merchant")
    e.noValue = true
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    eq(e.calls, 0)
end)

test("only the hovered stack qualifies, including stacks without a vendor price", function()
    local e = withPrices("frFR", {{id=42, qty=20, buyout=420, link="item:42"}})
    local L, t = e.ns.L, e:tooltip(42, "item:42")
    channel(t, L, "merchant")
    t.info = {getterName="GetBagItem", getterArgs={0,1}}
    e.stackCount = 10
    t:RebuildFromTooltipInfo()
    channel(t, L, "auction")
    e.bagBound = true
    t:RebuildFromTooltipInfo()
    channel(t, L, "merchant")
    e.bagBound, e.noValue = false, true
    MarketSenseDB.preferences.minPercent = 5000
    t:RebuildFromTooltipInfo()
    channel(t, L, "auction")
    e.stackCount = 1
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    e.bagID = 43
    e.noValue = false
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
end)

test("missing prices, binding, unreadable lines and unknown variants give no recommendation", function()
    local e = withPrices()
    local t, L = e:tooltip(42, "item:42"), e.ns.L
    channel(t, L, "merchant")
    channel(e:tooltip(42, nil), L, nil)
    channel(e:tooltip(42, "item:42::::::::::::1:99"), L, nil)
    channel(e:tooltip(42, "item:8"), L, nil)
    e.items[42] = {vendor=10}
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    e.items[42] = {bind=0}
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    e.items[42] = {vendor=10, bind=0}
    t.data.lines = {{type=11}}
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    t.data.lines = nil
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
end)

test("native loot, quest and mail tooltips use the quantity belonging to their item", function()
    local e = withPrices(nil, {{id=42, qty=1, buyout=21, link="item:42"}})
    local L, t = e.ns.L, e:tooltip(42, "item:42")
    local itemID, quantity = 42, 10
    GetLootSlotInfo = function() return nil, "item", quantity end
    GetLootSlotLink = function() return "item:" .. itemID end
    GetLootRollItemInfo, GetLootRollItemLink = GetLootSlotInfo, GetLootSlotLink
    GetQuestItemInfo = function() return "item", nil, quantity, nil, nil, itemID end
    GetQuestLogChoiceInfo, GetQuestLogRewardInfo = GetQuestItemInfo, GetQuestItemInfo
    GetInboxItem = function() return "item", itemID, nil, quantity end
    GetSendMailItem = GetInboxItem
    for _, name in ipairs({"GetLootItem","GetLootRollItem","GetQuestItem","GetQuestLogItem","GetInboxItem","GetSendMailItem"}) do
        t.info = {getterName=name, getterArgs={name:find("Quest") and "reward" or 1, 1}}
        t:RebuildFromTooltipInfo()
        channel(t, L, "auction")
    end
    quantity = nil
    t:RebuildFromTooltipInfo()
    channel(t, L, "merchant")
    itemID = 43
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
end)

test("V0.1.0 observations keep prices and use the original date, irrespective of legacy flags", function()
    local e = withPrices("frFR")
    local s = e.ns.Storage.get(e.ns.Scanner.market)
    s.partial, s.catalogChecked, s.retained = true, false, 1
    s.items["42"].observed, s.items["42"].at = true, s.scannedAt - 86400
    s.itemCount, s.listings = 0, 0
    e = fixture("frFR", MarketSenseDB)
    local t, L = e:tooltip(42, "item:42"), e.ns.L
    channel(t, L, "merchant")
    assert(t:contains("il y a 1 j") and not t:contains("partielle"))
    e.now = e.now + 1
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    assert(t:contains("Médian [2 copper]"))
end)

test("native options update a visible tooltip and restore defaults", function()
    local e = withPrices("frFR", {{id=42, qty=1, buyout=32, link="item:42"}})
    local prefs, t, L = MarketSenseDB.preferences, e:tooltip(42, "item:42"), e.ns.L
    local panel = e.category.panel
    eq(e.category.name, "MarketSense")
    panel:OnRefresh()
    local check, money, percent, hours, defaults
    for _, frame in ipairs(e.frames) do
        if frame.parent == panel then
            if frame.template == "UICheckButtonTemplate" then check = check or frame
            elseif frame.template == "LargeMoneyInputFrameTemplate" then money = frame
            elseif frame.template == "UIPanelButtonTemplate" then defaults = frame
            elseif not percent then percent = frame else hours = frame end
        end
    end
    eq(check:GetChecked(), true) eq(money:GetAmount(), 100)
    eq(percent:GetText(), "20") eq(hours:GetText(), "24")
    channel(t, L, "merchant")
    money:SetAmount(0)
    channel(t, L, "auction")
    local function enter(box, value)
        box:SetText(value)
        box.scripts.OnTextChanged(box, true)
        box.scripts.OnEditFocusLost(box)
    end
    enter(percent, "210,1")
    eq(prefs.minPercent, 210.1)
    channel(t, L, "merchant")
    enter(percent, "-2")
    eq(tonumber(percent:GetText()), 210.1)
    enter(percent, "210")
    channel(t, L, "auction")
    e.now = e.now + 3600
    enter(hours, "0.5")
    channel(t, L, nil)
    enter(hours, "1")
    channel(t, L, "auction")
    check:SetChecked(false)
    check.scripts.OnClick(check)
    channel(t, L, nil)
    eq(e.calls, 1)
    defaults.scripts.OnClick()
    eq(check:GetChecked(), true) eq(money:GetAmount(), 100)
    eq(percent:GetText(), "20") eq(hours:GetText(), "24")
    channel(t, L, "merchant")
    eq(e.calls, 1)
end)

test("opening saved preferences preserves valid choices and repairs only invalid fields", function()
    local e = withPrices()
    local saved, old = MarketSenseDB, e.ns.Storage.get(e.ns.Scanner.market)
    saved.preferences = {enabled=false, minGain=0, minPercent=210.5, maxAgeHours=0.5}
    local reload = fixture(nil, saved)
    local prefs = reload.ns.Storage.db.preferences
    eq(prefs.enabled, false) eq(prefs.minGain, 0)
    eq(prefs.showDisenchant, true) eq(prefs.recommendDisenchant, true)
    eq(prefs.minPercent, 210.5) eq(prefs.maxAgeHours, 0.5)
    channel(reload:tooltip(42, "item:42"), reload.ns.L, nil)
    prefs.minPercent, prefs.maxAgeHours = 0/0, -1
    fixture(nil, saved)
    eq(saved.preferences.minPercent, 20) eq(saved.preferences.maxAgeHours, 24)
    eq(saved.preferences.enabled, false) eq(saved.preferences.minGain, 0)
    eq(saved.markets["EU/Normal/Alliance"], old)
end)

local function enchantingFixture(locale)
    local e = withPrices(locale, {
        {id=10940, qty=1, buyout=1000, link="item:10940"},
        {id=10938, qty=1, buyout=3000, link="item:10938"},
    })
    e.items[6266] = {class=4, quality=2, level=50, sparseLevel=13, bind=1, vendor=100}
    e.items[10938] = {name="Essence", icon=1234}
    e.items[10940] = {name="Dust", icon=4567}
    return e
end

test("disenchanting uses the native base level, separate spell eligibility and the hovered quantity", function()
    local e = enchantingFixture("frFR")
    local L = e.ns.L
    local t = e:tooltip(6266, "item:6266")
    assert(t:contains("Chance · Matériau Prix HV min. par unité"))
    assert(t:contains("80 %  |T4567:0|t 1–2 × Dust [1000 copper]"))
    assert(t:contains("20 %  |T1234:0|t 1–2 × Essence [3000 copper]"))
    assert(t:contains("Valeur moyenne nette à l'HV [1995 copper]"))
    channel(t, L, "merchant")
    e.enchanter = true
    t:RebuildFromTooltipInfo()
    channel(t, L, "disenchant")
    e.bagID, e.stackCount = 6266, 2
    t.info = {getterName="GetBagItem", getterArgs={0,1}}
    t:RebuildFromTooltipInfo()
    assert(t:contains("Valeur moyenne nette à l'HV (2 objets) [3990 copper]"))
    assert(t:contains("Dust [1000 copper]") and t:contains("Essence [3000 copper]"))
    local band = e.ns.DisenchantRules[42][1]
    band[3] = 10
    for _, rank in ipairs({false, 9, 10}) do
        e.enchantingRank = rank
        t:RebuildFromTooltipInfo()
        channel(t, L, rank == 10 and "disenchant" or "merchant")
    end
    local prices = e.ns.Storage.get(e.ns.Scanner.market)
    prices.items["10940"].at = prices.scannedAt - 86401
    t:RebuildFromTooltipInfo()
    channel(t, L, "merchant")
    assert(t:contains(L.disenchanting) and not t:contains(L.netValue))
    assert(t:contains("80 %  |T4567:0|t 1–2 × Dust") and not t:contains("Dust ["))
    assert(t:contains("20 %  |T1234:0|t 1–2 × Essence [3000 copper]"))
    eq(e.calls, 1)
end)

test("tradeable equipment needs its own recent variant price even with valuable materials", function()
    local e = enchantingFixture()
    e.enchanter, e.items[6266].bind = true, 2
    local t, L = e:tooltip(6266, "item:6266"), e.ns.L
    assert(t:contains("Chance · Material Min. AH buyout per item"))
    assert(t:contains("Average net Auction House value [1995 copper]"))
    channel(t, L, nil)
    local market = e.ns.Storage.get(e.ns.Scanner.market)
    market.items["6266/i=50"] = {min=1000, median=5000, max=9000, listings=1, quantity=1}
    t:RebuildFromTooltipInfo()
    channel(t, L, "disenchant")
    market.items["6266/i=50"].min = 2100 -- exactly the same net as the materials
    t:RebuildFromTooltipInfo()
    channel(t, L, "auction")
    market.items["6266/i=50"].at = market.scannedAt - 86401
    t:RebuildFromTooltipInfo()
    channel(t, L, nil)
    market.items["6266/i=50"].at = nil
    market.items["10938"] = nil
    MarketSenseDB.markets["EU/Normal/Neutral"] = {scannedAt=market.scannedAt, items={["10938"]={min=99999}}}
    t:RebuildFromTooltipInfo()
    assert(t:contains("20%  |T1234:0|t 1–2 × Essence") and not t:contains("Essence ["))
    assert(t:contains("Dust [1000 copper]") and not t:contains(L.netValue))
    channel(t, L, "auction")
end)

test("unit price and net value round only for display, including a sub-copper advantage", function()
    local e = enchantingFixture()
    e.enchanter, e.items[6266].bind = true, 2
    e.items[10938].name = "Greater Magic Essence"
    local market = e.ns.Storage.get(e.ns.Scanner.market)
    market.items["6266/i=50"] = {min=2100, median=7000, max=9000, listings=1, quantity=1}
    local dust = market.items["10940"]
    dust.min, dust.median, dust.max = 1000.25, 5000, 6000
    local t = e:tooltip(6266, "item:6266")
    assert(t:contains("Dust [1000 copper]") and t:contains("Greater Magic Essence [3000 copper]"))
    assert(t:contains("Average net Auction House value [1995 copper]"))
    -- Direct sale yields 1995 copper. Disenchanting yields 1995.285 before display rounding.
    channel(t, e.ns.L, "disenchant")
    eq(e.calls, 1) eq(e.browses, 0)
end)

test("several cold material details arrive out of order without stale or duplicate lines", function()
    local e = enchantingFixture()
    e.items[10938].cold, e.items[10940].cold = true, true
    local t = e:tooltip(6266, "item:6266")
    local reused = e:tooltip(6266, "item:6266")
    reused.data = {id=42, hyperlink="item:42", lines={}}
    reused:RebuildFromTooltipInfo()
    reused.RebuildFromTooltipInfo = function() error("redrew old materials on a different item") end
    eq(e.loads[10938], 2) eq(e.loads[10940], 2)
    e.items[10938].cold = false
    e:event("ITEM_DATA_LOAD_RESULT", 10938, true)
    assert(not t:contains("Disenchanting") and not t:contains("Essence"))
    eq(e.loads[10940], 2)
    e.items[10940].cold = false
    e:event("ITEM_DATA_LOAD_RESULT", 10940, true)
    assert(t:contains("Disenchanting") and t:contains("80%  |T4567:0|t 1–2 × Dust [1000 copper]"))
    assert(t:contains("20%  |T1234:0|t 1–2 × Essence [3000 copper]"))
    local n = #t.lines
    e:event("ITEM_DATA_LOAD_RESULT", 10940, true)
    e.post(t, t.data)
    eq(#t.lines, n)
    local excluded = e.items[6266]
    e.items[11290] = excluded
    assert(not e:tooltip(11290, "item:11290"):contains("Disenchanting"))
end)

test("a partly cached equipment record waits for the correct base level", function()
    local e = enchantingFixture()
    e.items[6266].sparseLevel = nil
    local t = e:tooltip(6266, "item:6266")
    assert(not t:contains("Disenchanting"))
    eq(e.loads[6266], 1)
    e.items[6266].sparseLevel = 13
    e:event("ITEM_DATA_LOAD_RESULT", 6266, true)
    assert(t:contains("80%  |T4567:0|t 1–2 × Dust [1000 copper]"))
    eq(e.loads[6266], 1)
end)

test("disenchant options work independently, update open tooltips and persist across reload", function()
    local e = enchantingFixture()
    e.enchanter = true
    local t, L = e:tooltip(6266, "item:6266"), e.ns.L
    local panel, buttons = e.category.panel, {}
    panel:OnRefresh()
    for _, frame in ipairs(e.frames) do
        if frame.parent == panel and frame.template == "UICheckButtonTemplate" then
            buttons[#buttons + 1] = frame
        end
    end
    local function toggle(i)
        buttons[i]:SetChecked(not buttons[i]:GetChecked())
        buttons[i].scripts.OnClick(buttons[i])
    end
    toggle(2)
    assert(not t:contains(L.disenchanting))
    channel(t, L, "disenchant")
    toggle(3)
    channel(t, L, "merchant")
    toggle(2)
    assert(t:contains(L.disenchanting))
    channel(t, L, "merchant")
    toggle(1)
    channel(t, L, nil)
    assert(t:contains(L.netValue))
    local saved = MarketSenseDB
    local reload = fixture(nil, saved)
    eq(saved.preferences.recommendDisenchant, false)
    eq(saved.preferences.showDisenchant, true)
    eq(saved.preferences.enabled, false)
    reload.category.panel:OnDefault()
    eq(saved.preferences.showDisenchant, true)
    eq(saved.preferences.recommendDisenchant, true)
    eq(saved.preferences.enabled, true)
end)
