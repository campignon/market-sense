local ns, test, eq = ...
local S = ns.Statistics
local function compute(rows)
    local group = S.new()
    for _, row in ipairs(rows) do S.add(group, row[1], row[2]) end
    return S.finish(group)
end

test("empty distribution and invalid input", function()
    eq(compute({}), nil)
    local bad = { 0, -1, false, "2", math.huge, 0/0, 1.25 }
    for _, value in ipairs(bad) do
        eq(compute({{value, 3}}), nil)
        eq(compute({{1, value}}), nil)
    end
    eq(compute({{1}, {nil, 3}}), nil)
end)
test("single lot retains fractional copper until display", function()
    local prices = compute({{2, 3}})
    eq(prices.min, 1.5)
    eq(prices.max, 1.5)
    eq(prices.median, 1.5)
    eq(S.roundCopper(prices.median), 2)
    eq(S.roundCopper(100/3), 33)
end)
test("weighted odd median in arbitrary order", function()
    local prices = compute({{20, 18000}, {1, 200}, {5, 10000}, {20, 16000}, {1, 300}})
    eq(prices.min, 200)
    eq(prices.max, 2000)
    eq(prices.median, 900)
    eq(prices.quantity, 47)
    eq(prices.listings, 5)
end)
test("even central ranks straddle two prices", function()
    eq(compute({{2, 7}, {2, 1}}).median, 2)
    eq(compute({{2, 7}, {1, 1}, {1, 6}}).median, 3.5)
end)
test("equal prices and extreme buyouts keep all valid listings", function()
    local prices = compute({{1, 1}, {97, 970}, {2, 20}, {1, 99999999999}, {2, 0}})
    eq(prices.median, 10)
    eq(prices.min, 1)
    eq(prices.max, 99999999999)
    eq(prices.listings, 4)
end)
test("large distribution yields and scales with price levels", function()
    local group, checkpoints = S.new(), 0
    for i = 50000, 1, -1 do S.add(group, 10000, i * 10000) end
    local result = S.finish(group, function() checkpoints = checkpoints + 1 end)
    eq(result.quantity, 500000000)
    eq(result.listings, 50000)
    eq(result.median, 25000.5)
    assert(checkpoints > 100)
end)
test("Forever bonus IDs match across tooltip and auction links", function()
    local key = ns.Identity.fromLink("item:6604::::::::32:1488::1:1:12751:1:28:5250:::::")
    eq(key, "6604/b=12751")
    eq(ns.Identity.fromLink("|cff00ff00|Hitem:6604:::::::123:44:22::3:1:12751|h[Cape]|h|r"), key)
    assert(ns.Identity.fromLink("item:6604::::::::32:1488::1:1:12750") ~= key)
    eq(ns.Identity.fromLink("item:42::::::::::::2:33:22"), "42/b=22,33")
    eq(ns.Identity.fromLink("item:42::::::-4"), "42/7=-4")
    eq(ns.Identity.fromLink("item:42:::::::567:60"), "42")
    eq(ns.Identity.fromLink("item:42::::::::::::2:11"), nil)
    eq(ns.Identity.fromLink("spell:42"), nil)
end)

test("weighted medians match an expanded reference across small distributions", function()
    local seed = 42
    local function draw(limit)
        seed = (seed * 16807) % 2147483647
        return seed % limit + 1
    end
    for _ = 1, 200 do
        local rows, units = {}, {}
        for _ = 1, draw(30) do
            local q, buyout = draw(10), draw(25)
            rows[#rows + 1] = {q, buyout}
            for _ = 1, q do units[#units + 1] = buyout / q end
        end
        table.sort(units)
        local n = #units
        local result = compute(rows)
        eq(result.min, units[1])
        eq(result.max, units[n])
        eq(result.median, (units[math.floor((n+1)/2)] + units[math.floor(n/2)+1]) / 2)
        eq(result.quantity, n)
        eq(result.listings, #rows)
    end
end)
