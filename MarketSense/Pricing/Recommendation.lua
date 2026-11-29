local _, ns = ...
local Recommendation = {}
ns.Recommendation = Recommendation

local cuts = { Alliance = 5, Horde = 5, Neutral = 15 }

-- vendor is the unit proceeds for this copy. Zero is known, nil is unknown.
function Recommendation.choose(options, tradeable, vendor, quantity, row, age, house)
    if not options or not options.enabled or type(tradeable) ~= "boolean" or not ns.integer(vendor) then return end
    if not tradeable then return vendor > 0 and "merchant" or nil end

    local cut = cuts[house]
    if not cut or not ns.integer(age) or age > options.maxAgeHours * 3600 or type(row) ~= "table"
        or not ns.finite(row.min) or row.min <= 0 or not ns.finite(row.median) or row.median < row.min then return end
    if quantity == nil then quantity = 1 end
    if not ns.integer(quantity) or quantity == 0 then return end
    local vendorTotal = vendor * 1.0 * quantity
    if not ns.integer(vendorTotal) or not ns.integer(ns.Statistics.roundCopper(row.median * quantity)) then return end

    local function profitable(unitPrice)
        local gross = ns.Statistics.roundCopper(unitPrice * quantity)
        local gain = gross - math.floor(gross * cut / 100) - vendorTotal
        return gain > 0 and gain >= options.minGain
            and (vendorTotal == 0 or gain * 100 / vendorTotal >= options.minPercent)
    end
    if profitable(row.min) or profitable(row.median) then return "auction" end
    if vendor > 0 then return "merchant" end
end
