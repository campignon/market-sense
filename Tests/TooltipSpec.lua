local _, test, eq = ...
local fixture = dofile("Tests/ClientFixture.lua")

local function withPrices(locale)
    local e = fixture(locale)
    e.rows = { {id=42, qty=2, buyout=3, link="item:42"} }
    e.catalog = { {itemKey={itemID=42}, totalQuantity=2} }
    e:begin()
    e:reply()
    e:drain()
    e:event("AUCTION_HOUSE_CLOSED")
    return e
end

test("vendor unit price without a scan, native unit/stack distinction", function()
    local e = fixture()
    local t = e:tooltip(42, "item:42")
    assert(t:contains("Vendor sell price (each) [10 copper]"))
    assert(t:contains("No auction data"))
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
    assert(e:tooltip(42, nil):contains("variant unavailable"))
    eq(e.calls, 1)
    eq(e.browses, 1)
end)
test("intrinsic binding and a soulbound copy of a tradeable item differ", function()
    local e = withPrices()
    e.items[42] = { vendor = 2, bind = 1 }
    local t = e:tooltip(42, "item:42")
    assert(t:contains("Vendor"))
    assert(not t:contains("Auction house"))
    e.items[42].bind = 2
    t = e:tooltip(42, "item:42", {{type=20, leftText="Soulbound"}})
    assert(t:contains("Bound copy"))
    assert(t:contains("Median"))
    e.bagBound = true
    t.data.lines = {}
    t.info = {getterName = "GetBagItem", getterArgs = {0, 1}}
    t:RebuildFromTooltipInfo()
    assert(t:contains("Bound copy"))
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
