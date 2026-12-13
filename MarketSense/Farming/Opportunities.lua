local _, ns = ...
local Farm = {}
ns.Farm = Farm
local minimumRelativeGain = 0.10

function Farm.price(row, age, maxAgeHours, house, vendor)
    local minimum = ns.Recommendation.minimum(row, age, maxAgeHours)
    local cut = ns.Recommendation.cut(house)
    if not minimum or not cut or not ns.integer(vendor) then return end
    local gross = ns.Statistics.roundCopper(minimum)
    local net = gross - math.floor(gross * cut / 100)
    local gain = net - vendor
    if gain <= 0 or (vendor > 0 and gain / vendor < minimumRelativeGain) then return end
    return net, gain, vendor > 0 and gain / vendor or nil
end

function Farm.rate(text)
    if type(text) ~= "string" then return end
    local value = tonumber((text:gsub(",", ".")))
    if ns.finite(value) and value >= 0 then return value end
end

function Farm.hourly(source, rate)
    if not source or not source.value or not source.units or not ns.finite(rate) or rate < 0 then return end
    local units, revenue = source.units * rate, source.value * rate
    if ns.finite(units) and ns.finite(revenue) then return units, revenue end
end

function Farm.order(rows, sort, ascending)
    table.sort(rows, function(a, b)
        local x, y = a[sort], b[sort]
        -- Only reverse the primary values. Missing estimates keep their net price order.
        if ascending and x and y and x ~= y then return x < y end
        if x == nil and y == nil then x, y = a.net, b.net end
        if x == nil then return false end
        if y == nil then return true end
        if x ~= y then return x > y end
        return a.id < b.id
    end)
end

function Farm.pick(row, source)
    row.source, row.value = source, source.value
end

-- A single committed snapshot and a single observation time for the whole list.
function Farm.list(snapshot, house, now, hours, level, zone, lookup, choices, sort, ascending)
    local rows = {}
    if not snapshot or not ns.integer(level) or not ns.finite(hours) then return rows end
    local age = now - snapshot.scannedAt
    if age < 0 or age > hours * 3600 then return rows end
    local expires = math.floor(snapshot.scannedAt + hours * 3600) + 1
    local oldPrices, recentPrices = false, false
    for id in pairs(ns.FarmingData.items) do
        local row = snapshot.items[tostring(id)]
        local at = type(row) == "table" and (row.at or snapshot.scannedAt)
        if ns.integer(at) and ns.integer(row.listings) and row.listings > 0
            and ns.integer(row.quantity) and row.quantity >= row.listings
            and ns.Recommendation.minimum(row, now - at, hours) then
            recentPrices = true
            expires = math.min(expires, math.floor(at + hours * 3600) + 1)
            local sources = ns.FarmSources.forItem(id, level, zone)
            if sources[1] then
                local name, icon, vendor = lookup(id)
                local net, gain, relative = Farm.price(row, now - at, hours, house, vendor)
                if name and net then
                    local item = {id=id, name=name, icon=icon, vendor=vendor, gross=row.min, net=net,
                        gain=gain, relative=relative, listings=row.listings, quantity=row.quantity, sources=sources}
                    local selected = sources[1]
                    for _, source in ipairs(sources) do
                        source.value = source.units and source.units * net
                        if choices[id] == source.id then selected = source end
                    end
                    Farm.pick(item, selected)
                    rows[#rows+1] = item
                end
            end
        elseif ns.integer(at) and now - at > hours * 3600 then
            oldPrices = true
        end
    end
    Farm.order(rows, sort, ascending)
    return rows, expires, oldPrices and not recentPrices
end
