local _, ns = ...
local Storage = {}
ns.Storage = Storage

local function validPrices(row)
    return type(row) == "table"
        and ns.finite(row.min) and ns.finite(row.median) and ns.finite(row.max)
        and row.min > 0 and row.min <= row.median and row.median <= row.max and row.max <= 9007199254740991
        and ns.integer(row.quantity) and ns.integer(row.listings)
        and row.quantity >= row.listings and row.listings > 0
end

local function validSnapshot(snapshot, checkpoint)
    if type(snapshot) ~= "table" or type(snapshot.items) ~= "table"
        or not ns.integer(snapshot.scannedAt) or snapshot.scannedAt < 1 or snapshot.scannedAt > 32503680000
        or not ns.finite(snapshot.duration) or snapshot.duration < 0
        or not ns.integer(snapshot.itemCount) or not ns.integer(snapshot.listings) then
        return false
    end
    local seen, count, listings = {}, 0, 0
    for key, row in pairs(snapshot.items) do
        if type(key) ~= "string" or not validPrices(row) then return false end
        local id = key:match("^(%d+)$") or key:match("^(%d+)/")
        if not id or id == "0" then return false end
        if not seen[id] then
            seen[id] = true
            count = count + 1
        end
        listings = listings + row.listings
        if checkpoint then checkpoint() end
    end
    return count == snapshot.itemCount and listings == snapshot.listings
end

function Storage.open(saved)
    Storage.db = nil
    if type(saved) == "table" and ns.integer(saved.schemaVersion) and saved.schemaVersion ~= 1 then
        return saved -- Preserve unrecognized schemas, including on logout.
    end
    if type(saved) ~= "table" or saved.schemaVersion ~= 1 or type(saved.markets) ~= "table" then
        saved = { schemaVersion = 1, markets = {} }
    end
    for key, snapshot in pairs(saved.markets) do
        if type(key) ~= "string" or not validSnapshot(snapshot) then saved.markets[key] = nil end
    end
    -- The original v1 field also included other addons' calls. Its owner is unknowable.
    saved.lastRequestAt = nil
    if not ns.integer(saved.lastManualRequestAt) or saved.lastManualRequestAt <= 0 then
        saved.lastManualRequestAt = nil
    end
    Storage.db = saved
    return saved
end

function Storage.get(key)
    return Storage.db and Storage.db.markets[key]
end

function Storage.replace(key, snapshot, checkpoint)
    if not Storage.db or type(key) ~= "string" or not validSnapshot(snapshot, checkpoint) then return false end
    Storage.db.markets[key] = snapshot
    return true
end
