local _, test, eq = ...
local fixture = dofile("Tests/ClientFixture.lua")

local function seed()
    local e = fixture()
    e.rows = { { id = 42, qty = 3, buyout = 12, link = "item:42" }, { id = 43, qty = 2, buyout = 0, bid = 900 } }
    e.catalog = { { itemKey = { itemID = 42 }, totalQuantity = 3 }, { itemKey = { itemID = 43 }, totalQuantity = 2 } }
    e:begin()
    e:reply()
    e:drain()
    eq(e.ns.Scanner.result, "success")
    return e, MarketSenseDB.markets["EU/Normal/Alliance"]
end
local function again(e)
    e.now = e.now + 901
    return e.ns.Scanner.start()
end

test("manifest loads and opening, waiting and closing never scan automatically", function()
    local e = fixture()
    e:event("AUCTION_HOUSE_SHOW")
    e:tick(1000)
    assert(e.ns.Panel.frame.button.enabled)
    eq(e.calls, 0)
    eq(e.browses, 0)
    assert(e.ns.Panel.frame.last.text:find("none"))
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e:event("AUCTION_HOUSE_CLOSED")
    eq(e.ns.Scanner.start(), false)
    eq(e.frames[1].scripts.OnUpdate, nil)
end)
test("complete snapshot uses buyouts, unique items, and original receipt time", function()
    local e, s = seed()
    eq(s.itemCount, 1)
    eq(s.listings, 1)
    eq(s.items["42"].median, 4)
    eq(s.items["43"], nil)
    assert(s.duration > 0)
    eq(s.scannedAt, 1700000000)
    eq(e.ns.Scanner.blocker(), "recent")
    eq(e.calls, 1)
end)
test("single-flight scan, repeated events and retried rows count once", function()
    local e = fixture()
    e.items[7] = { class = 4, level = 20 }
    e.rows = { {id=7, qty=1, buyout=20, link="item:7::::::::::::1:12751", pending=true},
        {id=7, qty=1, buyout=22, link="item:7::::::::::::1:12752"} }
    e.catalog = { { itemKey = { itemID = 7 }, totalQuantity = 1 }, { itemKey = { itemID = 7 }, totalQuantity = 1 } }
    e:begin()
    eq(e.ns.Scanner.start(), false)
    e:reply()
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    eq(e.loads[7], 1)
    e.rows[1].pending = false
    e:drain()
    local s = e.ns.Storage.get(e.ns.Scanner.market)
    eq(s.itemCount, 1)
    eq(s.listings, 2)
    eq(s.items["7/i=20/b=12751"].min, 20)
    eq(s.items["7/i=20/b=12752"].min, 22)
end)
test("replacement removes absent items, including an empty successful market", function()
    local e, old = seed()
    e.rows, e.catalog = {}, {}
    assert(again(e))
    e:reply()
    e:drain()
    local new = e.ns.Storage.get(e.ns.Scanner.market)
    assert(new ~= old)
    eq(new.items["42"], nil)
    eq(new.itemCount, 0)
end)
test("incomplete replicates and unlisted extra items preserve the last valid snapshot", function()
    local e, old = seed()
    for _, catalog in ipairs({ {}, { {itemKey={itemID=42}, totalQuantity=4} },
        { {itemKey={itemID=42}, totalQuantity=3}, {itemKey={itemID=43}, totalQuantity=2},
          {itemKey={itemID=80}, totalQuantity=1} } }) do
        e.catalog = catalog
        assert(again(e))
        e:reply()
        e:drain()
        eq(e.ns.Scanner.result, "incomplete")
        eq(e.ns.Storage.get(e.ns.Scanner.market), old)
    end
end)
test("partial pages are never accepted or sent while throttled", function()
    local e = fixture()
    e:begin()
    e.full, e.ready = false, false
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e:tick()
    eq(e.browses, 0)
    e.ready = true
    e:tick()
    eq(e.browses, 1)
    e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    e.ready = false
    e:tick()
    eq(e.pages, 0)
    eq(e.ns.Storage.get(e.ns.Scanner.market), nil)
    e.ready = true
    e:tick()
    eq(e.pages, 1)
    e.full = true
    e:event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
    e:drain()
    eq(e.ns.Scanner.result, "success")
end)
test("missing links, malformed rows, changed buffer, request error and timeouts roll back", function()
    local e, old = seed()
    assert(again(e))
    e:tick(121)
    eq(e.ns.Scanner.result, "noResponse")
    assert(again(e))
    e.rows[1].link = nil
    e:reply()
    e:tick(46)
    eq(e.ns.Scanner.result, "missingRows")
    assert(again(e))
    e.rows[1].link = "item:999"
    e:reply()
    eq(e.ns.Scanner.result, "invalidRows")
    assert(again(e))
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e.count = 0
    e:tick()
    eq(e.ns.Scanner.result, "changed")
    e.reject = true
    eq(again(e), false)
    eq(e.ns.Scanner.result, "requestError")
    eq(e.ns.Storage.get(e.ns.Scanner.market), old)
end)
test("closing during wait, read or catalog verification discards the job", function()
    local e, old = seed()
    for mode = 1, 3 do
        assert(again(e))
        if mode >= 2 then e:event("REPLICATE_ITEM_LIST_UPDATE") end
        if mode == 3 then e:tick() end
        e:event("AUCTION_HOUSE_CLOSED")
        e:event("REPLICATE_ITEM_LIST_UPDATE")
        e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        eq(e.ns.Scanner.result, "interrupted")
        eq(e.ns.Storage.get(e.ns.Scanner.market), old)
        e:event("AUCTION_HOUSE_SHOW")
    end
end)
test("another addon or manual search takes precedence", function()
    local e, old = seed()
    assert(again(e))
    C_AuctionHouse.ReplicateItems()
    eq(e.ns.Scanner.result, "otherRequest")
    assert(again(e))
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e:tick()
    C_AuctionHouse.SendBrowseQuery({searchString="linen"})
    eq(e.ns.Scanner.result, "userSearch")
    eq(e.ns.Scanner.blocker(), "filtered")
    eq(e.ns.Storage.get(e.ns.Scanner.market), old)
end)
test("client and server restrictions preserve data", function()
    local e, old = seed()
    e.ready = false
    eq(again(e), false)
    eq(e.ns.Scanner.blocker(), "busy")
    e.ready = true
    assert(e.ns.Scanner.start())
    e:event("AUCTION_HOUSE_DISABLED")
    eq(e.ns.Scanner.result, "busy")
    eq(e.ns.Storage.get(e.ns.Scanner.market), old)
end)
test("region, ruleset and actual auctioneer isolate markets, including Blackwater", function()
    local e, old = seed()
    e:event("AUCTION_HOUSE_CLOSED")
    e.npc = nil
    e.now = e.now + 901
    e:begin()
    e:reply()
    e:drain()
    e:event("AUCTION_HOUSE_CLOSED")
    eq(e.ns.Scanner.market, "EU/Normal/Neutral")
    assert(e.ns.Storage.get(e.ns.Scanner.market) ~= old)
    e.rules[1], e.rules[2], e.region, e.faction = true, true, "US", "Horde"
    e:event("PLAYER_ENTERING_WORLD")
    eq(e.ns.Scanner.market, "US/RP-PvP/Horde")
    eq(e.ns.Storage.get(e.ns.Scanner.market), nil)
    eq(MarketSenseDB.markets["EU/Normal/Alliance"], old)
    e.noNPC = true
    e:event("AUCTION_HOUSE_SHOW")
    eq(e.ns.Scanner.market, nil)
end)
test("schema initializes, reopens, rejects corrupt markets and preserves unknown versions", function()
    local e, old = seed()
    local store, saved = e.ns.Storage, MarketSenseDB
    saved.markets.broken = { items = true }
    eq(store.open(saved), saved)
    eq(saved.markets.broken, nil)
    eq(store.get("EU/Normal/Alliance"), old)
    local bad = { scannedAt = old.scannedAt, duration = 1, itemCount = 1, listings = 1, items = old.items }
    bad.listings = 2
    eq(store.replace("EU/Normal/Alliance", bad), false)
    eq(store.get("EU/Normal/Alliance"), old)
    eq(store.open("broken").schemaVersion, 1)
    local future = { schemaVersion = 9, untouched = "data" }
    local loaded = fixture(nil, future)
    eq(MarketSenseDB, future)
    eq(MarketSenseDB.untouched, "data")
    loaded:event("AUCTION_HOUSE_SHOW")
    eq(loaded.ns.Scanner.blocker(), "schema")
end)

test("large scan yields between frames and publishes only aggregate numbers", function()
    local e = fixture()
    for i = 1, 50000 do e.rows[i] = { id=42, qty=2, buyout=i*2, link="item:42" } end
    e.catalog = { {itemKey={itemID=42}, totalQuantity=100000} }
    e:begin()
    e:reply()
    assert(e.ns.Scanner.job.resolved < #e.rows)
    eq(e.ns.Storage.get(e.ns.Scanner.market), nil)
    e:drain()
    local s = e.ns.Storage.get(e.ns.Scanner.market)
    eq(s.listings, 50000)
    eq(s.items["42"].median, 25000.5)
    for _, value in pairs(s.items["42"]) do eq(type(value), "number") end
end)
test("catalog failures, missing pages and market changes discard the request", function()
    local e, old = seed()
    assert(again(e))
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e:tick()
    e:event("AUCTION_HOUSE_BROWSE_FAILURE")
    eq(e.ns.Scanner.result, "catalogError")
    assert(again(e))
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e:tick(121)
    eq(e.ns.Scanner.result, "catalogError")
    assert(again(e))
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e.npc = "Horde"
    e:tick()
    eq(e.ns.Scanner.result, "marketChanged")
    eq(MarketSenseDB.markets["EU/Normal/Alliance"], old)
    eq(MarketSenseDB.markets["EU/Normal/Horde"], nil)
end)
