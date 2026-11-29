local ns, test, eq = ...
local choose = ns.Recommendation.choose
local options = {enabled=true, minGain=100, minPercent=20, maxAgeHours=24}
local function at(vendor, low, median, quantity, prefs, house)
    return choose(prefs or options, true, vendor, quantity, {min=low, median=median, max=100000}, 0, house or "Alliance")
end

test("minimum then median can qualify, maximum cannot", function()
    eq(at(500, 631, 631), "auction") -- 631 - 31 - 500 = 100, exactly 20%.
    eq(at(500, 629, 631), "auction")
    eq(at(500, 629, 630), "merchant")
end)

test("both thresholds must be met, including percentages above 100", function()
    eq(at(100, 150, 150), "merchant") -- relative only
    eq(at(1000, 1200, 1200), "merchant") -- absolute only
    local prefs = {enabled=true, minGain=0, minPercent=150, maxAgeHours=24}
    eq(at(100, 263, 263, 1, prefs), "auction")
    prefs.minPercent = 150.1
    eq(at(100, 263, 263, 1, prefs), "merchant")
    prefs.minPercent, prefs.minGain = 0.07, 0
    eq(at(10000, 10533, 10533, 1, prefs), "auction") -- exactly 7 copper
end)

test("disabled thresholds still require positive net gain", function()
    local prefs = {enabled=true, minGain=0, minPercent=0, maxAgeHours=24}
    eq(at(95, 99, 99, 1, prefs), "merchant")
    eq(at(95, 100, 100, 1, prefs), "merchant")
    eq(at(95, 101, 101, 1, prefs), "auction")
    prefs.minGain = 2
    eq(at(95, 101, 101, 1, prefs), "merchant")
end)

test("commission is floored once per sale in each house", function()
    local prefs = {enabled=true, minGain=1, minPercent=0, maxAgeHours=24}
    for _, house in ipairs({"Alliance", "Horde"}) do
        eq(at(188, 198, 198, nil, prefs, house), "auction") -- 9 copper cut
    end
    eq(at(188, 198, 198, nil, prefs, "Neutral"), "merchant")
    eq(at(168, 198, 198, nil, prefs, "Neutral"), "auction") -- 29 copper cut
    prefs.minGain = 20
    eq(at(0, 10, 10, 2, prefs), nil) -- combined price 20, cut 1
end)

test("absolute gain uses the hovered quantity, preserving fractional unit prices", function()
    eq(at(10, 21, 21, nil), "merchant")
    eq(at(10, 21, 21, 10), "auction")
    eq(at(10, 21, 21, 9), "merchant")
    local prefs = {enabled=true, minGain=3, minPercent=0, maxAgeHours=24}
    eq(at(0, 1.5, 1.5, 2, prefs), "auction")
    prefs.minGain = 4
    eq(at(0, 1.5, 1.5, 2, prefs), nil)
    prefs.minGain = 2
    eq(at(0, 1.5, 1.5, nil, prefs), "auction")
    eq(at(0, 1.49, 1.49, nil, prefs), nil)
end)

test("known zero vendor price skips only the relative threshold", function()
    eq(at(0, 105, 105), "auction")
    eq(at(0, 104, 104), nil)
    eq(at(nil, 10000, 10000), nil)
    eq(choose(options, false, 0), nil)
    eq(choose(options, false, 1), "merchant")
    eq(choose(options, nil, 1), nil)
end)

test("freshness is inclusive, never accepts future or missing observations", function()
    local row = {min=631, median=631}
    eq(choose(options, true, 500, 1, row, 86400, "Alliance"), "auction")
    for _, age in ipairs({86401, -1, math.huge, 0/0, "1"}) do
        eq(choose(options, true, 500, 1, row, age, "Alliance"), nil)
    end
    eq(choose(options, true, 500, 1, row, nil, "Alliance"), nil)
    eq(choose(options, true, 500, 1, nil, 0, "Alliance"), nil)
    eq(choose(options, true, 500, 1, row, 0, "Unknown"), nil)
end)

test("invalid decision inputs produce no channel", function()
    for _, value in ipairs({0, -1, math.huge, 0/0, "2"}) do
        eq(at(10, value, 200), nil)
        eq(at(10, 1, value), nil)
        eq(at(10, 1, 200, value), nil)
    end
    eq(at(10, 25, 20), nil)
    eq(at(-1, 20, 20), nil)
    eq(choose({enabled=false}, false, 1), nil)
end)
