local ns, test, eq = ...
local choose = ns.Recommendation.choose
local options = {enabled=true, minGain=100, minPercent=20, maxAgeHours=24}
local function at(vendor, low, median, quantity, prefs, house)
    return choose(prefs or options, true, vendor, quantity, {min=low, median=median, max=100000}, 0, house or "Alliance")
end

test("only the minimum can qualify", function()
    eq(at(500, 631, 631), "auction") -- 631 - 31 - 500 = 100, exactly 20%.
    eq(at(500, 629, 631), "merchant")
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
        eq(at(10, 1, value), "merchant")
        eq(at(10, 1, 200, value), nil)
    end
    eq(at(10, 25, 20), "merchant")
    eq(at(-1, 20, 20), nil)
    eq(choose({enabled=false}, false, 1), nil)
end)

test("three channels use the same thresholds, direct sale wins equal net proceeds", function()
    local prefs = {enabled=true, recommendDisenchant=true, minGain=100, minPercent=20, maxAgeHours=24}
    local function compare(gross, net, tradeable, known, vendor, age)
        return choose(prefs, tradeable, vendor, 1, {min=gross}, age or 0, "Alliance", known, net)
    end
    eq(compare(3157,2000,true,true,1000), "auction")
    eq(compare(2105,3000,true,true,1000), "disenchant")
    eq(compare(842,900,true,true,1000), "merchant")
    eq(compare(1157,1150,true,true,1000), "merchant")
    eq(compare(nil,3000,false,true,1000), "disenchant")
    eq(compare(nil,500,false,true,1000), "merchant")
    eq(compare(3157,3000,true,true,1000), "auction")
    eq(compare(3157,3000.01,true,true,1000), "disenchant")
    eq(compare(2105,3000,true,false,1000), "auction")
    eq(compare(nil,3000,false,nil,1000), "merchant")
    eq(compare(nil,3000,true,true,1000), nil)
    eq(compare(2105,3000,true,true,1000,86401), nil)
    eq(compare(2105,3000,true,true,nil), nil)
    eq(compare(nil,100,false,true,0), "disenchant")
    eq(compare(nil,99,false,true,0), nil)
    eq(compare(nil,1200,false,true,1000), "disenchant")
    prefs.recommendDisenchant = false
    eq(compare(nil,3000,false,true,1000), "merchant")
    prefs.enabled = false
    eq(compare(nil,3000,false,true,1000), nil)
end)

test("the native repair quote is deducted once after commission and before both gain thresholds", function()
    local prefs = {enabled=true, recommendDisenchant=true, maxAgeHours=24, minGain=0, minPercent=0}
    local function sale(cost, vendor, minimum, quantity, house, materials)
        return choose(prefs, true, vendor or 4516, quantity or 1, {min=minimum or 4997}, 0, house or "Horde",
            true, materials or 3344, {cost=cost})
    end
    for _, sample in ipairs({{0,"auction"}, {100,"auction"}, {232,"merchant"}, {300,"merchant"}}) do
        eq(sale(sample[1]), sample[2])
    end
    prefs.minGain = 100
    eq(sale(132), "auction") eq(sale(133), "merchant")
    prefs.minPercent = 20
    -- Selling two items for 631 copper each nets 1,199 before the total repair bill.
    eq(sale(119, 450, 631, 2, "Horde", 0), "auction") -- exactly 20% after repair
    eq(sale(120, 450, 631, 2, "Horde", 0), "merchant")
    prefs.minGain, prefs.minPercent = 0, 0
    eq(sale(10, 0, 1.5, 10, "Neutral", 3), "auction") -- 15 - 2 - 10 ties 3
    eq(sale(11, 0, 1.5, 10, "Neutral", 3), "disenchant")
    eq(sale(11, 0, 1.5, 10, "Alliance", 3), "auction")
    eq(sale(5000, 4516, 4997, 1, "Horde", 4600), "disenchant")
end)

test("a missing repair quote permits only decisions independent of its amount", function()
    local prefs = {enabled=true, recommendDisenchant=true, maxAgeHours=24, minGain=100, minPercent=0}
    local function decision(vendor, materials, cost, tradeable)
        return choose(prefs, tradeable ~= false, vendor, 1, {min=4997}, 0, "Horde", true, materials, {cost=cost})
    end
    eq(decision(4516, 3344), nil)
    eq(decision(4516, 4700), nil)
    eq(decision(4516, 4748), nil) -- a free repair could still give direct sale the tie
    eq(decision(4516, 4748.1), "disenchant")
    eq(decision(4649, 3344), "merchant") -- at most 99 copper gain before repairing
    eq(decision(4648, 3344), nil)
    eq(decision(4516, 4700, nil, false), "disenchant")
    eq(decision(4516, 3344, 5000, false), "merchant")
    for _, invalid in ipairs({-1, "100", 0.5, math.huge, 0/0}) do
        eq(decision(4516, 3344, invalid), nil)
    end
end)
