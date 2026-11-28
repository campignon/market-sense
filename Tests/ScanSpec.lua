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
    e:tick(901)
    return e.ns.Scanner.start()
end

test("another addon's full scan on AH open leaves the first manual scan available", function()
    local e = fixture("frFR")
    eq(e.calls, 0)
    e:event("AUCTION_HOUSE_SHOW")
    local panel = e.ns.Panel.frame
    assert(panel.button.enabled)
    eq(e.calls, 0)
    C_AuctionHouse.ReplicateItems()
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e:tick()
    assert(panel.button.enabled, "external request blocked the first MarketSense click")
    eq(panel.status.text, e.ns.L.ready)
    eq(MarketSenseDB.lastManualRequestAt, nil)
    eq(next(MarketSenseDB.markets), nil)
    panel.button.scripts.OnClick()
    eq(e.calls, 2)
    eq(panel.status.text, e.ns.L.waiting)
    eq(MarketSenseDB.lastManualRequestAt, GetServerTime())
    eq(next(MarketSenseDB.markets), nil)
end)

test("reload before first click and unattributed legacy timestamps leave the button ready", function()
    local first = fixture()
    first:event("AUCTION_HOUSE_SHOW")
    first:event("AUCTION_HOUSE_CLOSED")
    local saved = MarketSenseDB
    eq(saved.lastManualRequestAt, nil)
    local fresh = fixture(nil, saved)
    fresh:event("AUCTION_HOUSE_SHOW")
    assert(fresh.ns.Panel.frame.button.enabled)
    eq(fresh.calls, 0)

    local e, snapshot = seed()
    saved = MarketSenseDB
    saved.lastRequestAt, saved.lastManualRequestAt = math.floor(e.now), nil
    local upgraded = fixture(nil, saved)
    upgraded:event("AUCTION_HOUSE_SHOW")
    eq(MarketSenseDB.lastRequestAt, nil)
    eq(MarketSenseDB.lastManualRequestAt, nil)
    eq(upgraded.ns.Storage.get(upgraded.ns.Scanner.market), snapshot)
    assert(upgraded.ns.Scanner.start())
end)

test("only the outstanding manual request sets the local countdown across reload", function()
    local e = fixture()
    e:begin()
    local sentAt = MarketSenseDB.lastManualRequestAt
    eq(sentAt, GetServerTime())
    assert(sentAt ~= GetTime())
    local reloaded = fixture("frFR", MarketSenseDB)
    reloaded.now, reloaded.uptime = sentAt + 72, 3
    reloaded:event("AUCTION_HOUSE_SHOW")
    C_AuctionHouse.ReplicateItems() -- Does not extend the existing local interval.
    reloaded:event("REPLICATE_ITEM_LIST_UPDATE")
    reloaded.ns.Panel.refresh()
    local panel = reloaded.ns.Panel.frame
    eq(reloaded.ns.Scanner.job, nil)
    eq(next(MarketSenseDB.markets), nil)
    eq(MarketSenseDB.lastManualRequestAt, sentAt)
    eq(panel.status.text, "Délai local MarketSense : 13 min 48 s")
    eq(panel.button.enabled, false)
    reloaded:tick(827)
    eq(panel.status.text, "Délai local MarketSense : 0 min 01 s")
    reloaded:tick(1)
    eq(panel.status.text, reloaded.ns.L.ready)
    assert(panel.button.enabled)
    eq(reloaded.calls, 1) -- Only the external call, even when the cooldown expires.
end)

test("invalid and future saved timestamps cannot manufacture a cooldown", function()
    for _, invalid in ipairs({0, -1, "1700000000", 1700000005, math.huge}) do
        local e = fixture(nil, {schemaVersion=1, markets={}, lastManualRequestAt=invalid})
        e:event("AUCTION_HOUSE_SHOW")
        assert(e.ns.Panel.frame.button.enabled)
        eq(MarketSenseDB.lastManualRequestAt, nil)
        e:tick(5)
        eq(e.ns.Scanner.blocker(), nil)
    end
end)

test("a throwing dispatch records a failure without starting the local cooldown", function()
    local e = fixture()
    e.reject = true
    e:event("AUCTION_HOUSE_SHOW")
    e.ns.Panel.frame.button.scripts.OnClick()
    eq(e.ns.Scanner.result, "requestError")
    eq(MarketSenseDB.lastManualRequestAt, nil)
    assert(e.ns.Panel.frame.button.enabled)
    eq(e.ns.Panel.frame.status.text, e.ns.L.requestError .. "\n" .. e.ns.L.ready)
    e.reject = false
    assert(e.ns.Scanner.start())
    eq(e.calls, 2)
end)

test("no response uses elapsed session time and keeps the distinct local interval", function()
    local e = fixture("frFR")
    e:begin()
    local start = e.now
    e.now = start + 700
    e:tick(1)
    eq(e.ns.Scanner.job.phase, "waiting")
    eq(e.ns.Panel.frame.status.text, e.ns.L.waiting)
    e:tick(119)
    eq(e.ns.Scanner.result, "noResponse")
    eq(e.ns.Panel.frame.status.text, e.ns.L.noResponse .. "\n" .. e.ns.L.localCooldown:format(1, 20))
    eq(next(MarketSenseDB.markets), nil)
    eq(e.calls, 1)
end)

test("only explicit API signals describe Blizzard availability after an external scan", function()
    local e = fixture()
    C_AuctionHouse.ReplicateItems()
    e.ready = false
    e:event("AUCTION_HOUSE_SHOW")
    local panel = e.ns.Panel.frame
    eq(panel.status.text, e.ns.L.channelBusy)
    eq(e.ns.Scanner.start(), false)
    e:event("AUCTION_HOUSE_DISABLED")
    e.ready = true
    e:tick()
    eq(panel.status.text, e.ns.L.apiDisabled)
    eq(e.ns.Scanner.start(), false)
    eq(MarketSenseDB.lastManualRequestAt, nil)
    eq(e.calls, 1)
    e:event("AUCTION_HOUSE_CLOSED")
    e:event("AUCTION_HOUSE_SHOW")
    assert(e.ns.Scanner.start())
    e:event("AUCTION_HOUSE_DISABLED")
    eq(panel.status.text, e.ns.L.apiDisabled .. "\n" .. e.ns.L.localCooldown:format(15, 0))
end)

test("an unreadable channel status does not claim an API restriction or dispatch", function()
    local e = fixture()
    C_AuctionHouse.IsThrottledMessageSystemReady = function() error("status unavailable") end
    e:event("AUCTION_HOUSE_SHOW")
    eq(e.ns.Panel.frame.status.text, e.ns.L.readinessUnknown)
    eq(e.ns.Scanner.start(), false)
    eq(e.calls, 0)
    eq(MarketSenseDB.lastManualRequestAt, nil)
    C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
    e:tick()
    assert(e.ns.Panel.frame.button.enabled)
end)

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
    eq(e.ns.Scanner.blocker(), "localCooldown")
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

test("replicate and catalog read errors preserve the last success and the dispatch time", function()
    for _, case in ipairs({
        {"GetNumReplicateItems", "response", "readError"},
        {"GetNumReplicateItems", "reading", "readError"},
        {"GetReplicateItemInfo", "reading", "readError"},
        {"HasFullBrowseResults", "catalog", "catalogError"},
        {"GetBrowseResults", "catalog", "catalogError"},
    }) do
        local e, old = seed()
        assert(again(e))
        local sentAt = MarketSenseDB.lastManualRequestAt
        assert(sentAt > old.scannedAt)
        if case[2] ~= "response" then e:event("REPLICATE_ITEM_LIST_UPDATE") end
        if case[2] == "catalog" then e:tick() end
        C_AuctionHouse[case[1]] = function() error("read failed") end
        if case[2] == "response" then e:event("REPLICATE_ITEM_LIST_UPDATE")
        elseif case[2] == "catalog" then e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        else e:tick() end
        e:tick(5)
        eq(e.ns.Scanner.result, case[3])
        eq(e.ns.Scanner.job, nil)
        eq(e.ns.Storage.get(e.ns.Scanner.market), old)
        eq(MarketSenseDB.lastManualRequestAt, sentAt)
        local _, remaining = e.ns.Scanner.blocker()
        eq(e.ns.Panel.frame.status.text, e.ns.L[case[3]] .. "\n"
            .. e.ns.L.localCooldown:format(math.floor(remaining / 60), remaining % 60))
        eq(e.calls, 2)
    end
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

test("an unresolved external request cannot donate an ambiguous response to a manual scan", function()
    local e, old = seed()
    e:tick(901)
    C_AuctionHouse.ReplicateItems()
    assert(e.ns.Scanner.start())
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    eq(e.ns.Scanner.result, "overlap")
    eq(e.ns.Scanner.job, nil)
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    eq(e.ns.Storage.get(e.ns.Scanner.market), old)
end)
test("client and server restrictions preserve data", function()
    local e, old = seed()
    e.ready = false
    eq(again(e), false)
    eq(e.ns.Scanner.blocker(), "channelBusy")
    e.ready = true
    assert(e.ns.Scanner.start())
    e:event("AUCTION_HOUSE_DISABLED")
    eq(e.ns.Scanner.result, "apiDisabled")
    eq(e.ns.Storage.get(e.ns.Scanner.market), old)
end)
test("region, ruleset and actual auctioneer isolate markets, including Blackwater", function()
    local e, old = seed()
    e:event("AUCTION_HOUSE_CLOSED")
    e.npc = nil
    e:tick(901)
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
