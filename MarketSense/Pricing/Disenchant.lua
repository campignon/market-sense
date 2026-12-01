local _, ns = ...
local Disenchant = {}
ns.Disenchant = Disenchant

function Disenchant.resolve(id, class, quality, level)
    if not ns.integer(id) or id == 0 or ns.DisenchantExcluded[id]
        or (class ~= 2 and class ~= 4) or (quality ~= 2 and quality ~= 3 and quality ~= 4)
        or not ns.integer(level) then return end
    for _, band in ipairs(ns.DisenchantRules[class * 10 + quality]) do
        if level >= band[1] and level <= band[2] then
            return ns.DisenchantYields[band[4]], band[3]
        end
    end
end

-- Return the net total and the fresh gross unit minimum for each material row.
function Disenchant.value(rows, snapshot, now, maxAgeHours, house, quantity)
    local minimums = {}
    if not rows or not snapshot or type(snapshot.items) ~= "table" or not ns.integer(now) then return nil, minimums end
    for i, yield in ipairs(rows) do
        local row = snapshot.items[tostring(yield[1])]
        if type(row) == "table" then
            local at = row.at
            if at == nil then at = snapshot.scannedAt end
            if ns.integer(at) and at > 0 then
                minimums[i] = ns.Recommendation.minimum(row, now - at, maxAgeHours)
            end
        end
    end

    local cut = ns.Recommendation.cut(house)
    if quantity == nil then quantity = 1 end
    if not cut or not ns.integer(quantity) or quantity == 0 then return nil, minimums end
    local weightedSum = 0.0
    for i, yield in ipairs(rows) do
        local minimum = minimums[i]
        if not minimum then return nil, minimums end
        -- The yield already includes the probability of receiving this material.
        weightedSum = weightedSum + minimum * 1.0 * yield[5]
    end
    local net = weightedSum / ns.DisenchantUnitScale * quantity * (100 - cut) / 100
    if ns.finite(net) and net > 0 and net <= 9007199254740991 then return net, minimums end
    return nil, minimums
end
