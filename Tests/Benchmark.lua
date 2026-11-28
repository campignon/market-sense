-- Run from the repository root. Generate the same market for every reader.
local fixture = dofile("Tests/ClientFixture.lua")
local cold = os.getenv("MARKETSENSE_BENCH_COLD") == "1"
print("cache="..(cold and "cold" or "warm"))
print("rows  seconds  rows/s  heapMiB* frames deferred info/link/instant/level/load/keyInfo phase CPU seconds")
for _, size in ipairs({50000, 100000, 300000, 500000}) do
    local e = fixture()
    local rows, pool, totals = {}, {}, {}
    for i = 1, 8192 do
        local id = 1000 + (i-1) % 2048
        local gear = id % 8 == 0
        local link = "item:" .. id
        if gear then link = link .. "::::::::::::1:" .. (101 + math.floor((i-1)/2048)) end
        e.items[id] = {commodity = not gear, class = gear and 4 or 7, level = 20}
        pool[i] = {id=id, qty=gear and 1 or 20, buyout=100+i%37, link=link}
    end
    for i = 1, size do
        local row = pool[(i-1) % #pool + 1]
        rows[i] = row
        totals[row.id] = (totals[row.id] or 0) + row.qty
    end
    for id, quantity in pairs(totals) do
        e.catalog[#e.catalog+1] = {itemKey={itemID=id}, totalQuantity=quantity}
    end
    local frames, deliveries = 0, {}
    if cold then
        assert(e.ns.Reader, "Cold workload requires the asynchronous reader")
        for id,item in pairs(e.items) do item.cold = id % 64 == 0 end
        local nativeLink = C_AuctionHouse.GetReplicateItemLink
        C_AuctionHouse.GetReplicateItemLink = function(index)
            if not e.items[e.buffer[index+1].id].cold then return nativeLink(index) end
        end
        local nativeLoad = C_Item.RequestLoadItemDataByID
        C_Item.RequestLoadItemDataByID = function(id)
            nativeLoad(id)
            deliveries[id] = frames+2
        end
    end
    local calls = {}
    local function count(api, name)
        local original = api[name]
        calls[name] = 0
        if not original then return end
        api[name] = function(...)
            calls[name] = calls[name] + 1
            return original(...)
        end
    end
    count(C_AuctionHouse, "GetReplicateItemInfo")
    count(C_AuctionHouse, "GetReplicateItemLink")
    count(C_AuctionHouse, "GetItemKeyInfo")
    count(C_Item, "GetItemInfoInstant")
    count(C_Item, "GetDetailedItemLevelInfo")
    count(C_Item, "RequestLoadItemDataByID")
    _G.debugprofilestop = function() return os.clock()*1000 end
    collectgarbage("collect")
    local base = collectgarbage("count")
    local peak, phases = base, {}
    local started = os.clock()
    e:begin()
    local job = e.ns.Scanner.job
    local phaseStart = os.clock()
    local function account(phase)
        local now = os.clock()
        phases[phase] = (phases[phase] or 0) + now-phaseStart
        phaseStart = now
    end
    local transition = e.ns.Scanner.phase
    if transition then
        e.ns.Scanner.phase = function(scan, phase)
            account(scan.phase)
            transition(scan, phase)
        end
    end
    e.rows = rows
    if e.deliver then e:deliver() else e:event("REPLICATE_ITEM_LIST_UPDATE") end
    while e.ns.Scanner.job do
        local framePhase = job.phase
        e:tick(1/60)
        if not transition then account(framePhase) end
        if frames == 0 then e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
        for id, due in pairs(deliveries) do
            if frames >= due then
                e.items[id].cold, deliveries[id] = false, nil
                e:event("ITEM_DATA_LOAD_RESULT",id,true)
            end
        end
        peak = math.max(peak, collectgarbage("count"))
        frames = frames+1
        assert(frames < 30000)
    end
    account(job.phase)
    local elapsed = os.clock()-started
    local snapshot = e.ns.Storage.get(e.ns.Scanner.market)
    assert(snapshot and not snapshot.partial and snapshot.listings == size, e.ns.Scanner.result)
    local details = {}
    for phase, t in pairs(phases) do details[#details+1] = ("%s=%.3f"):format(phase,t) end
    table.sort(details)
    print(("%d  %.3f  %.0f  %.2f  %d  %d  %d/%d/%d/%d/%d/%d  %s"):format(size,elapsed,size/elapsed,
        (peak-base)/1024,frames,job.deferred or 0,calls.GetReplicateItemInfo,calls.GetReplicateItemLink,
        calls.GetItemInfoInstant,calls.GetDetailedItemLevelInfo,calls.RequestLoadItemDataByID,calls.GetItemKeyInfo,table.concat(details," ")))
end
print("* highest sampled Lua heap increase above the prepared fixture, including uncollected garbage")
