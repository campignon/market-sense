local _, ns = ...
local Statistics = {}
ns.Statistics = Statistics

function Statistics.new()
    return { weights = {}, prices = {}, quantity = 0, listings = 0 }
end

function Statistics.add(group, quantity, lotBuyout)
    if not ns.integer(quantity) or quantity == 0 or not ns.integer(lotBuyout) or lotBuyout == 0 then
        return false
    end
    local price = lotBuyout / quantity
    if not group.weights[price] then
        group.prices[#group.prices + 1] = price
        group.weights[price] = 0
        group.min = math.min(group.min or price, price)
        group.max = math.max(group.max or price, price)
    end
    group.weights[price] = group.weights[price] + quantity
    group.quantity = group.quantity + quantity
    group.listings = group.listings + 1
    return true
end

-- A min-heap lets the scan yield even during a single very large item's median.
local function siftDown(heap, index, size)
    local value = heap[index]
    while index * 2 <= size do
        local child = index * 2
        if child < size and heap[child + 1] < heap[child] then child = child + 1 end
        if value <= heap[child] then break end
        heap[index] = heap[child]
        index = child
    end
    heap[index] = value
end

-- Consumes the accumulator. Only the five returned numbers are persisted.
function Statistics.finish(group, checkpoint)
    if group.listings == 0 then return nil end
    local heap, size = group.prices, #group.prices
    for i = math.floor(size / 2), 1, -1 do
        siftDown(heap, i, size)
        if checkpoint and i % 64 == 0 then checkpoint() end
    end
    local lowerRank = math.floor((group.quantity + 1) / 2)
    local upperRank = math.floor(group.quantity / 2) + 1
    local cumulative, lower = 0, nil
    while size > 0 do
        local price = heap[1]
        cumulative = cumulative + group.weights[price]
        if cumulative >= lowerRank and not lower then lower = price end
        if cumulative >= upperRank then
            return { min = group.min, max = group.max, median = (lower + price) / 2,
                quantity = group.quantity, listings = group.listings }
        end
        heap[1] = heap[size]
        size = size - 1
        siftDown(heap, 1, size)
        if checkpoint and size % 64 == 0 then checkpoint() end
    end
end

function Statistics.roundCopper(value)
    return math.floor(value + 0.5)
end
