-- lua Tests/FarmingBenchmark.lua [--prices] [--rows]
-- Optional stdin columns: item ID, unit buyout, vendor (or ?), listings, quantity.
local ns = {}
local function loadModule(path)
    assert(loadfile("MarketSense/" .. path .. ".lua"))("MarketSense",ns)
end
GetLocale = function() return "enUS" end
loadModule("Core")
loadModule("Pricing/Statistics")
loadModule("Pricing/Recommendation")
collectgarbage("collect")
local initial = collectgarbage("count")
loadModule("Data/Farming")
collectgarbage("collect")
local catalogKiB = collectgarbage("count") - initial
loadModule("Farming/Sources")
loadModule("Farming/Opportunities")

local snapshot = {scannedAt=1,items={}}
local vendors = {}
local function add(id, minimum, vendor, listings, quantity)
    snapshot.items[tostring(id)] = {min=minimum,listings=listings,quantity=quantity}
    vendors[id] = vendor
end
if arg[1] == "--prices" then
    for line in io.lines() do
        local id, minimum, vendor, listings, quantity = line:match("^(%d+) (%S+) (%S+) (%d+) (%d+)$")
        assert(id, "Invalid price input")
        add(tonumber(id), assert(tonumber(minimum)), tonumber(vendor), tonumber(listings), tonumber(quantity))
    end
else
    for id in pairs(ns.FarmingData.items) do add(id, 1000, 100, 1, 1) end
end
local function lookup(id) return tostring(id), 1, vendors[id] end
local function build()
    return ns.Farm.list(snapshot, "Horde", 1, 24, 42, nil, lookup, {}, "value")
end
collectgarbage("collect")
local before = collectgarbage("count")
local rows = build()
collectgarbage("collect")
local resultKiB = collectgarbage("count") - before
local pairsCount, estimated, withYield = 0, 0, 0
for rank, row in ipairs(rows) do
    if row.value then estimated = estimated + 1 end
    for _, s in ipairs(row.sources) do
        pairsCount = pairsCount + 1
        if s.units then withYield = withYield + 1 end
        if arg[2] == "--rows" then
            print(("row %d %d %d %d %d %s %s"):format(rank,row.id,s.id,row.net,row.gain,
                s.units and ("%.10f"):format(s.units) or "?", s.value and ("%.10f"):format(s.value) or "?"))
        end
    end
end
print(("%d estimated items, %d estimated pairs"):format(estimated,withYield))
local runs, start = 500, os.clock()
for i=1,runs do build() end
local elapsed = (os.clock()-start)*1000/runs
start = os.clock()
for i=1,runs do
    for _,row in ipairs(rows) do
        for _,s in ipairs(row.sources) do ns.Farm.hourly(s,60) end
    end
end
print(("%d items, %d pairs; catalogue %.1f KiB, results %.1f KiB; build %.3f ms, hours %.3f ms (%d passes)")
    :format(#rows,pairsCount,catalogKiB,resultKiB,elapsed,(os.clock()-start)*1000/runs,runs))
