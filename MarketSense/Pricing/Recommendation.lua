local _, ns = ...
local Recommendation = {}
ns.Recommendation = Recommendation

local cuts = { Alliance = 5, Horde = 5, Neutral = 15 }

function Recommendation.cut(house)
    return cuts[house]
end

function Recommendation.minimum(row, age, maxAgeHours)
    if type(row) == "table" and ns.finite(row.min) and row.min > 0 and row.min <= 9007199254740991
        and ns.integer(age) and ns.finite(maxAgeHours) and age <= maxAgeHours * 3600 then
        return row.min
    end
end

-- vendor is the unit proceeds for this copy. Zero is known, nil is unknown.
-- repair is optional. Its cost, when known, is the total quote in copper.
function Recommendation.choose(options, tradeable, vendor, quantity, row, age, house, canDisenchant, disenchantNet, repair)
    if not options or not options.enabled or type(tradeable) ~= "boolean" or not ns.integer(vendor) then return end
    if quantity == nil then quantity = 1 end
    if not ns.integer(quantity) or quantity == 0 then return end
    local vendorTotal = vendor * 1.0 * quantity
    if not ns.integer(vendorTotal) then return end

    local function profitable(net)
        local gain = net - vendorTotal
        return gain > 0 and gain >= options.minGain
            and (vendorTotal == 0 or gain * 100 / vendorTotal >= options.minPercent)
    end
    local auctionNet, unknownRepair
    if tradeable then
        local minimum = Recommendation.minimum(row, age, options.maxAgeHours)
        local cut = cuts[house]
        if not minimum or not cut then return end
        local gross = ns.Statistics.roundCopper(minimum * 1.0 * quantity)
        if not ns.integer(gross) then return end
        auctionNet = gross - math.floor(gross * cut / 100)
        if repair then
            if ns.integer(repair.cost) then
                auctionNet = auctionNet - repair.cost
            else
                -- Before repair, this is only an upper bound on the direct sale.
                unknownRepair = true
            end
        end
    end
    if options.recommendDisenchant and canDisenchant == true and cuts[house] and ns.finite(disenchantNet)
        and disenchantNet <= 9007199254740991 and (not auctionNet or disenchantNet > auctionNet)
        and profitable(disenchantNet) then return "disenchant" end
    if auctionNet and profitable(auctionNet) then
        if unknownRepair then return end
        return "auction"
    end
    if vendor > 0 then return "merchant" end
end
