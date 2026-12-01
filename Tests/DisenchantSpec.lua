local ns, test, eq = ...
local de = ns.Disenchant

test("expectation weights each yield once and applies the proportional house cut to the quantity", function()
    local scale = ns.DisenchantUnitScale
    local yields = {{1,75,2,3,1.875*scale},{2,20,1,2,0.3*scale},{3,5,1,1,0.05*scale}}
    local market = {scannedAt=10000, items={
        ["1"]={min=1000, median=2000, max=6000}, ["2"]={min=3000, median=4000, max=8000},
        ["3"]={min=4500, median=5500, max=9000},
    }}
    local net, prices = de.value(yields, market, 10000, 24, "Alliance")
    eq(prices[1], 1000) eq(prices[2], 3000) eq(prices[3], 4500)
    eq(0.75 * 2.5 * prices[1] + 0.20 * 1.5 * prices[2] + 0.05 * prices[3], 3000)
    eq(net, 2850)
    eq(de.value(yields, market, 10000, 24, "Horde"), 2850)
    eq(de.value(yields, market, 10000, 24, "Neutral"), 2550)
    eq(de.value(yields, market, 10000, 24, "Neutral", 2), 5100)
    eq(de.value(yields, market, 10000, 24, "Horde", 0), nil)
    eq(de.value(yields, market, 10000, 24, "Other"), nil)
    market.items["20725"] = {min=100}
    local row = de.resolve(1, 2, 4, 80)
    eq(de.value(row, market, 10000, 24, "Horde"), 158.65)
    market.items["20725"].min = 1
    assert(math.abs(de.value(row, market, 10000, 24, "Horde") - 1.5865) < 1e-12)
end)

test("fractional yields preserve an exact tie with a direct sale", function()
    local rows = de.resolve(1, 4, 2, 21)
    local market = {scannedAt=10, items={["10940"]={min=447}, ["10998"]={min=8286}, ["10978"]={min=5394}}}
    local value = de.value(rows, market, 10, 24, "Alliance")
    eq(value, 3876)
    local prefs = {enabled=true, recommendDisenchant=true, minGain=100, minPercent=20, maxAgeHours=24}
    eq(ns.Recommendation.choose(prefs, true, 100, 1, {min=4080}, 0, "Alliance", true, value), "auction")
end)

test("every material needs a fresh minimum on the same market", function()
    local yields = {{1,75,2,3,1.875*ns.DisenchantUnitScale},{2,20,1,2,0.3*ns.DisenchantUnitScale}}
    local market = {scannedAt=90000, items={["1"]={min=200},["2"]={min=100}}}
    market.items["2"].at = 3600
    assert(de.value(yields, market, 90000, 24, "Alliance"))
    for _, invalid in ipairs({3599,90001,-1,0,false,"now"}) do
        market.items["2"].at = invalid
        eq(de.value(yields, market, 90000, 24, "Alliance"), nil)
    end
    market.items["2"].at = nil
    for _, invalid in ipairs({0,-1,0/0,math.huge,false}) do
        market.items["2"].min = invalid
        eq(de.value(yields, market, 90000, 24, "Alliance"), nil)
    end
    market.items["2"] = nil
    eq(de.value(yields, market, 90000, 24, "Alliance"), nil)
    eq(de.value(yields, nil, 90000, 24, "Alliance"), nil)
end)

test("Forever rules use the class and sparse level, including ordinary IDs outside the public export", function()
    local armor, skill = de.resolve(6266, 4, 2, 13)
    eq(armor[1][1], 10940)
    eq(skill, 0)
    eq(de.resolve(9770, 4, 2, 10), armor)
    eq(de.resolve(999999, 4, 2, 13), armor) -- shield or held-in-offhand armor
    eq(de.resolve(999999, 2, 2, 13)[1][1], 10938) -- an actual off-hand weapon
    for _, id in ipairs({11287,11288,11289,11290,20406,20407,20408,4614,276538}) do
        eq(de.resolve(id, 2, 2, 13), nil)
    end
    eq(de.resolve(6266, 2, 1, 13), nil)
    eq(de.resolve(6266, 7, 2, 13), nil)
    eq(de.resolve(6266, 4, 2, 4), nil)
    eq(de.resolve(6266, 4, 4, 39), nil)
    eq(de.resolve(6266, 4, 2, nil), nil)
end)

test("complete Forever yields only at inclusive family boundaries", function()
    for _, pair in ipairs({{20,16},{21,21},{25,21},{26,26},{30,26},{31,31},{65,61}}) do
        eq(de.resolve(1, 2, 2, pair[1]), ns.DisenchantYields["UncommonWeapons" .. pair[2]])
    end
    eq(de.resolve(1, 2, 2, 21)[1][1], 10939)
    eq(de.resolve(1, 2, 2, 26)[1][1], 10939)
    eq(de.resolve(1, 2, 2, 66), nil)
    eq(de.resolve(1, 4, 2, 90), nil)
    eq(de.resolve(1, 4, 3, 86)[2][2], 0.5)
    eq(de.resolve(1, 4, 3, 87), nil)
    local crystal = de.resolve(1, 2, 4, 92)
    eq(#crystal, 1)
    for i, v in ipairs({20725,100,1,2,1.67*ns.DisenchantUnitScale}) do eq(crystal[1][i], v) end
    eq(de.resolve(1, 2, 4, 93), nil)
end)

test("all embedded bands and marginal yields are internally consistent", function()
    for _, bands in pairs(ns.DisenchantRules) do
        local last = 0
        for _, band in ipairs(bands) do
            assert(band[1] > last and band[1] <= band[2] and ns.integer(band[3]))
            last = band[2]
            assert(ns.DisenchantYields[band[4]])
        end
    end
    for _, rows in pairs(ns.DisenchantYields) do
        local seen = {}
        for _, r in ipairs(rows) do
            assert(ns.integer(r[1]) and r[1] > 0 and not seen[r[1]])
            seen[r[1]] = true
            assert(r[2] > 0 and r[2] <= 100 and r[3] >= 1 and r[4] >= r[3])
            local mean = r[5] / ns.DisenchantUnitScale
            assert(ns.integer(r[5]) and mean >= r[3]*r[2]/100 and mean <= r[4]*r[2]/100)
        end
    end
end)
