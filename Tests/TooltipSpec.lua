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
    MarketSenseDB.preferences.exactVariant = true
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
    MarketSenseDB.preferences.exactVariant = true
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
    toggle(3)
    assert(not t:contains(L.disenchanting))
    channel(t, L, "disenchant")
    toggle(4)
    channel(t, L, "merchant")
    toggle(3)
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

local function equipmentMarket()
    local e = fixture("frFR")
    e.items[6266] = {class=2, level=20, sparseLevel=20, quality=3, bind=2, vendor=1000}
    e.items[10978] = {name="Éclat", icon=101, commodity=true, class=7, bind=0, vendor=50}
    -- One shard per disenchantment. Its fractional unit buyout yields 6,000 copper after the cut.
    e.rows = {{id=10978, qty=19, buyout=120000}}
    for suffix, offers in ipairs({{2, 8045}, {20, 5050}, {30, 7000}}) do
        for i = 1, offers[1] do
            e.rows[#e.rows+1] = {id=6266, link="item:6266::::::"..suffix, qty=1, buyout=offers[2]}
        end
    end
    e.enchanter = true
    e:begin() e:reply() e:drain()
    return e, e.ns.Storage.get(e.ns.Scanner.market)
end

test("the 52 listing reference market switches the best action without changing tooltip prices", function()
    local e, market = equipmentMarket()
    local L, prefs = e.ns.L, MarketSenseDB.preferences
    local tip = e:tooltip(6266, "item:6266::::::1")
    local function prices()
        assert(tip:contains("Minimum (variante) [8045 copper]\nMinimum (toutes variantes) [5050 copper]\nMédian"))
        assert(tip:contains("2 annonces pour cette variante · 52 au total"))
        assert(tip:contains("Éclat [6316 copper]") and tip:contains(L.netValue.." [6000 copper]"))
    end
    prices()
    channel(tip, L, "disenchant")
    eq(market.allVariants[6266].listings, 52)
    eq(market.allVariants[10978], nil)

    local buttons = {}
    for _, f in ipairs(e.frames) do
        if f.template == "UICheckButtonTemplate" then buttons[#buttons+1] = f end
    end
    local panel, exact = e.category.panel, buttons[2]
    panel:OnRefresh()
    eq(exact:GetChecked(), false)
    exact:SetChecked(true)
    exact.scripts.OnClick(exact)
    prices()
    channel(tip, L, "auction")

    -- The highest qualifying absolute gain reveals the unmodified direct-sale proceeds.
    e.enchanter = false
    for _, example in ipairs({{false, 4798}, {true, 7643}}) do
        prefs.exactVariant = example[1]
        prefs.minGain = example[2] - 1000
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "auction")
        prefs.minGain = prefs.minGain + 1
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "merchant")
    end
    eq(e.calls, 1) eq(e.browses, 0)
    local saved = MarketSenseDB
    local reload = fixture("frFR", saved)
    eq(saved.preferences.exactVariant, true)
    eq(reload.ns.Storage.get(reload.ns.Scanner.market), market)
    reload.category.panel:OnDefault()
    eq(saved.preferences.exactVariant, false)
end)

test("missing and stale variants use only the selected reference and show each observation's age", function()
    local e, market = equipmentMarket()
    local L, prefs = e.ns.L, MarketSenseDB.preferences
    local absent = e:tooltip(6266, "item:6266::::::4")
    assert(absent:contains("Minimum (toutes variantes) [5050 copper]"))
    assert(not absent:contains("Médian") and not absent:contains("Maximum") and not absent:contains("Minimum ["))
    channel(absent, L, "disenchant")
    local shard = e:tooltip(10978, "item:10978")
    channel(shard, L, "auction")
    assert(not shard:contains(L.minimumAll))
    prefs.exactVariant = true
    absent:RebuildFromTooltipInfo()
    channel(absent, L, nil)
    shard:RebuildFromTooltipInfo()
    channel(shard, L, "auction")

    local row = market.items["6266/i=20/7=1"]
    row.at = market.scannedAt - 86401
    local tip = e:tooltip(6266, "item:6266::::::1")
    assert(tip:contains("2 annonces\nDernier scan (variante) : il y a 1 j"))
    assert(tip:contains("52 annonces toutes variantes confondues\nDernier scan (toutes variantes) : à l'instant"))
    channel(tip, L, nil)
    prefs.exactVariant = false
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "disenchant")
    market.allVariants[6266].at, row.at = row.at, nil
    tip:RebuildFromTooltipInfo()
    channel(tip, L, nil)
    prefs.exactVariant = true
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "auction")
end)

test("v0.3.0 saved prices and preferences survive without reconstructing equipment totals", function()
    local e, market = equipmentMarket()
    local saved = MarketSenseDB
    market.allVariants = nil
    saved.preferences.exactVariant, saved.preferences.minPercent = nil, 35
    local reload = fixture("frFR", saved)
    reload.items = e.items
    eq(saved.preferences.exactVariant, false) eq(saved.preferences.minPercent, 35)
    eq(reload.ns.Storage.get(reload.ns.Scanner.market), market)
    local tip = reload:tooltip(6266, "item:6266::::::1")
    assert(tip:contains("Minimum [8045 copper]") and not tip:contains(reload.ns.L.minimumAll))
    channel(tip, reload.ns.L, nil)
    saved.preferences.exactVariant = true
    tip:RebuildFromTooltipInfo()
    channel(tip, reload.ns.L, "auction")
    eq(reload.calls, 0)
end)

test("different equipment levels with equal minima still show the combined listing count", function()
    local e = fixture()
    e.items[77] = {class=4, vendor=10, bind=2, level=30}
    local a, b = "item:77", "item:77::::::::::::1:123"
    local levelInfo = C_Item.GetDetailedItemLevelInfo
    C_Item.GetDetailedItemLevelInfo = function(link)
        if link == b then return 35, false, 30 end
        return levelInfo(link)
    end
    e.rows = {{id=77, qty=2, buyout=101, link=a}, {id=77, qty=4, buyout=202, link=b}}
    e:begin() e:reply() e:drain()
    local market = e.ns.Storage.get(e.ns.Scanner.market)
    eq(market.items["77/i=30"].min, 50.5)
    eq(market.items["77/i=35/b=123"].min, 50.5)
    eq(market.allVariants[77].min, 50.5)
    local tip = e:tooltip(77, b)
    assert(tip:contains("4 units · 1 listing for this variant · 2 total"))
    assert(tip:contains("Minimum (variant) [51 copper]\nMinimum (all variants) [51 copper]\nMedian"))
    assert(not tip:contains("Median (all variants)"))
end)

local function harness(locale)
    local e = fixture(locale)
    local id, link = 15010, "item:15010::::::::::::1:101"
    e.npc, e.faction, e.bagID, e.enchanter = "Horde", "Horde", id, true
    e.items[id] = {class=4, quality=2, level=11, sparseLevel=11, bind=2, vendor=137}
    e.items[10940] = {class=7, commodity=true, name="Dust", icon=100, bind=0, vendor=0}
    e.items[10938] = {class=7, commodity=true, icon=101, bind=0, vendor=0,
        name=locale == "frFR" and "Essence de magie supérieure" or "Greater Magic Essence"}
    e.rows = {{id=id, link=link, qty=1, buyout=1699}, {id=10940, qty=1, buyout=132}, {id=10938, qty=1, buyout=163}}
    for i = 1, 24 do
        e.rows[#e.rows + 1] = {id=id, link="item:15010::::::::::::1:102", qty=1, buyout=795}
    end
    e:begin() e:reply() e:drain()
    e:event("AUCTION_HOUSE_CLOSED")
    local tip = e:tooltip(id, link, {{type=20, bonding=Enum.TooltipDataItemBinding.BindOnEquip}, {type=11, price=137}})
    tip.info = {getterName="GetBagItem", getterArgs={0,1}}
    e.durability, e.maxDurability = 55, 55
    return e, tip
end

test("the tradeable Primal Harness keeps the same economic choice at 55, 42 and zero durability", function()
    local e, tip = harness("frFR")
    tip.data.repairCost = 25
    local L, prefs = e.ns.L, MarketSenseDB.preferences
    eq(prefs.minGain, 100) eq(prefs.minPercent, 20)
    for _, exact in ipairs({false, true}) do
        prefs.exactVariant = exact
        for _, wear in ipairs({55, 42, 0}) do
            e.durability = wear
            tip:RebuildFromTooltipInfo()
            channel(tip, L, "auction")
            assert(tip:contains(L.minimumVariant.." [1699 copper]\n"..L.minimumAll.." [795 copper]"))
            assert(tip:contains("1 annonce pour cette variante · 25 au total"))
            assert(tip:contains(L.netValue.." [197 copper]"))
        end
        e.bagBound = true
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "merchant")
        e.bagBound = false
    end
    -- At 950 copper net, disenchanting beats the all-variant price but loses to the exact price.
    local market = e.ns.Storage.get(e.ns.Scanner.market)
    market.items["10940"].min, market.items["10938"].min = 800, 400 / 3
    for _, wear in ipairs({55, 42, 0}) do
        e.durability = wear
        prefs.exactVariant = false
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "disenchant")
        prefs.exactVariant = true
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "auction")
    end
    eq(e.calls, 1) eq(e.browses, 0)
end)

test("wear cannot override another restriction on the hovered copy", function()
    for _, locale in ipairs({"enUS", "frFR"}) do
        local e, tip = harness(locale)
        local L = e.ns.L
        e.durability = 42
        tip.data.repairCost = 25
        for _, flag in ipairs({"bagBound", "accountBound", "questItem", "hasLoot", "locked"}) do
            e[flag] = true
            for _, wear in ipairs({55, 42, 0}) do
                e.durability = wear
                tip:RebuildFromTooltipInfo()
                channel(tip, L, "merchant")
            end
            e[flag] = nil
        end
        local lines = tip.data.lines
        for _, extra in ipairs({{type=20,leftText=ITEM_SOULBOUND}, {type=20,bonding=Enum.TooltipDataItemBinding.AccountUntilEquipped},
            {type=36}, {type=0,leftText=ITEM_BIND_QUEST}, {type=0,leftText=ITEM_CONJURED},
            {type=0,leftText=ITEM_WRAPPED_BY:format("Player")}, {type=0,leftText=ITEM_DURATION_SEC:format(45)}}) do
            lines[3] = extra
            tip:RebuildFromTooltipInfo()
            channel(tip, L, "merchant")
        end
        local full = locale == "frFR" and "3 charges" or "3 Charges"
        e.items[e.bagID].baseLines = {{type=0,leftText=full}}
        local single = locale == "frFR" and "1 charge" or "1 Charge"
        for _, partial in ipairs({single, "|cffff0000"..single.."|r", ITEM_SPELL_CHARGES_NONE, false}) do
            lines[3] = partial and {type=0,leftText=partial} or nil
            tip:RebuildFromTooltipInfo()
            channel(tip, L, "merchant")
        end
        lines[3] = {type=0,leftText="|cffffffff"..full.."|r"}
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "auction")
        e.items[e.bagID].baseLines = {}
        tip:RebuildFromTooltipInfo()
        channel(tip, L, nil)
        assert(tip:contains(L.minimumAll) and tip:contains(L.netValue))
        e.items[e.bagID].baseLines = {lines[3]}
        tip.data.guid, e.slotGUID = "original", "replacement"
        tip:RebuildFromTooltipInfo()
        channel(tip, L, nil)
        e.slotGUID = "original"
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "auction")
        e.cannotAuction = true
        for _, wear in ipairs({55, -1, 56}) do
            e.durability = wear
            tip:RebuildFromTooltipInfo()
            channel(tip, L, wear == 55 and "merchant" or nil)
        end
        tip.info = {getterName="GetInventoryItem", getterArgs={"player",5}}
        e.cannotAuction = false
        e.durability = 0
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "auction")
        e.bagBound = true
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "merchant")
    end
end)

test("localized tooltips separate only visible sections and keep long material names beside unit prices", function()
    for _, locale in ipairs({"enUS", "frFR"}) do
        local e, tip = harness(locale)
        local L = e.ns.L
        local market = e.ns.Storage.get(e.ns.Scanner.market)
        local name = e.items[10938].name
        for _, showAll in ipairs({true, false}) do
            market.allVariants[15010].listings = showAll and 25 or 1
            market.allVariants[15010].min = showAll and 795 or 1699
            for _, showMaterials in ipairs({true, false}) do
                MarketSenseDB.preferences.showDisenchant = showMaterials
                tip:RebuildFromTooltipInfo()
                local view = table.concat(tip.lines, "\n")
                local header = L.houseHeader:format(L.Horde)
                assert(view:find(" \n"..header.."\n", 1, true))
                local minima = (showAll and L.minimumVariant or L.minimum).." [1699 copper]\n"
                if showAll then minima = minima..L.minimumAll.." [795 copper]\n" end
                assert(tip:contains(minima..L.median.." [1699 copper]\n"..L.maximum.." [1699 copper]"))
                eq(tip:contains(L.minimumAll), showAll)
                eq(tip:contains(" \n"..L.disenchanting.."\n"..L.chanceMaterial.." "..L.minUnitBuyout), showMaterials)
                eq(tip:contains("|T101:0|t 1–2 × "..name.." [163 copper]\n \n"..L.netValue.." [197 copper]"), showMaterials)
                assert(tip:contains("\n \n"..L.auction))
                assert(not tip:contains(" \n \n"))
                channel(tip, L, "auction")
                local listings = e.ns.count(1, "oneListing", "manyListings")
                local labels = {showAll and L.variantListings:format(listings, "25") or listings, L.lastScan:format(L.justNow)}
                for _, label in ipairs(labels) do
                    local c = tip.colors[label]
                    assert(c and c[1] == c[2] and c[2] == c[3] and c[1] >= 0.7 and c[1] < 0.9)
                end
            end
        end
        MarketSenseDB.preferences.enabled = false
        tip:RebuildFromTooltipInfo()
        assert(tip.lines[#tip.lines] ~= " ")
        channel(tip, L, nil)
    end
end)

test("bag repair costs use the native quote in both languages and both pricing modes", function()
    for _, locale in ipairs({"frFR", "enUS"}) do
        local e, tip = harness(locale)
        local L, prefs = e.ns.L, MarketSenseDB.preferences
        local market = e.ns.Storage.get(e.ns.Scanner.market)
        market.items["10940"].min = 400
        local label = locale == "frFR" and "Coût de réparation" or "Repair cost"
        eq(L.repairCost, label)
        eq(L.minGain, locale == "frFR" and "Gain net minimum" or "Minimum net gain")
        eq(L.minPercent, L.minGain.." (%)")

        e.durability, tip.data.repairCost = 0, 300
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "disenchant") -- 756 - 300 falls below the materials
        assert(tip:contains(label.." [300 copper]\n \n"..L.disenchanting))
        assert(tip:contains(L.minimumAll.." [795 copper]") and tip:contains(L.netValue.." [502 copper]"))
        tip.data.repairCost = 225
        e:event("MERCHANT_SHOW")
        channel(tip, L, "auction")
        assert(tip:contains(label.." [225 copper]"))
        tip.data.repairCost = 300
        e:event("MERCHANT_CLOSED")
        channel(tip, L, "disenchant")
        prefs.exactVariant = true
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "auction") -- 1,615 - 300 still beats the materials

        e.durability, tip.data.repairCost = 42, nil
        tip:RebuildFromTooltipInfo()
        channel(tip, L, nil)
        assert(not tip:contains(label) and tip:contains(L.netValue.." [502 copper]"))
        local protected = {}
        local previousAccess = canaccessallvalues
        canaccessallvalues = function(value, ...) return value ~= protected end
        tip.data.repairCost = protected
        tip:RebuildFromTooltipInfo()
        canaccessallvalues = previousAccess
        channel(tip, L, nil)
        assert(not tip:contains(label))
        tip.data.repairCost = 0
        tip:RebuildFromTooltipInfo()
        channel(tip, L, "auction")
        assert(not tip:contains(label))

        prefs.exactVariant, prefs.enabled = false, false
        tip.data.repairCost = 300
        tip:RebuildFromTooltipInfo()
        channel(tip, L, nil)
        assert(tip:contains(label.." [300 copper]"))
        prefs.enabled = true
        e.durability = 55
        e:event("UPDATE_INVENTORY_DURABILITY") -- still hovering; ignore even a stale positive quote
        channel(tip, L, "auction")
        assert(not tip:contains(label))
        assert(tip:contains(L.netValue.." [502 copper]"))
        eq(e.calls, 1) eq(e.browses, 0)
    end
end)

test("only worn, tradeable copies use a repair quote", function()
    local e, tip = harness("enUS")
    local L = e.ns.L
    tip.data.repairCost = 1000
    e.durability = 42
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "merchant")
    assert(tip:contains("Repair cost [1000 copper]"))
    -- Some contexts may already accept the item. Durability still determines its repair cost.
    C_AuctionHouse.IsSellItemValid = function() return true end
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "merchant")
    assert(tip:contains("Repair cost [1000 copper]"))
    e.bagBound = true
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "merchant")
    assert(not tip:contains(L.repairCost))
    e.bagBound = false
    C_AuctionHouse.IsSellItemValid = function() return false end
    e.questItem = true
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "merchant")
    assert(not tip:contains(L.repairCost))
    e.questItem = false
    tip.info = {getterName="GetInventoryItem", getterArgs={"player",5}}
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "merchant")
    assert(tip:contains("Repair cost [1000 copper]"))
    tip.info = {getterName="GetHyperlink", getterArgs={tip.data.hyperlink}}
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "auction")
    assert(not tip:contains(L.repairCost))
    tip.info = {getterName="GetBagItem", getterArgs={0,1}}
    e.durability, e.maxDurability = nil, nil
    C_AuctionHouse.IsSellItemValid = function() return true end
    tip:RebuildFromTooltipInfo()
    channel(tip, L, "auction")
    assert(not tip:contains(L.repairCost))
end)
