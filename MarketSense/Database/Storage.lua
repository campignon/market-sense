local _, ns = ...
local Storage = {}
ns.Storage = Storage
Storage.defaults = {enabled=true, minGain=100, minPercent=20, maxAgeHours=24,
    exactVariant=false, showDisenchant=true, recommendDisenchant=true}

function Storage.validPreference(key, value)
    if type(Storage.defaults[key]) == "boolean" then
        return type(value) == "boolean"
    end
    if key == "minGain" then return ns.integer(value) end
    return (key == "minPercent" or key == "maxAgeHours") and ns.finite(value) and value >= 0
end

local function validPrices(row)
    return type(row) == "table"
        and ns.finite(row.min) and ns.finite(row.median) and ns.finite(row.max)
        and row.min > 0 and row.min <= row.median and row.median <= row.max and row.max <= 9007199254740991
        and ns.integer(row.quantity) and ns.integer(row.listings)
        and row.quantity >= row.listings and row.listings > 0
end

local function validObservationTime(at, scannedAt)
    return at == nil or (ns.integer(at) and at > 0 and at <= scannedAt)
end

local function validSnapshot(snapshot, checkpoint)
    if type(snapshot) ~= "table" or type(snapshot.items) ~= "table"
        or not ns.integer(snapshot.scannedAt) or snapshot.scannedAt < 1 or snapshot.scannedAt > 32503680000
        or not ns.finite(snapshot.duration) or snapshot.duration < 0
        or not ns.integer(snapshot.itemCount) or not ns.integer(snapshot.listings) then
        return false
    end
    if snapshot.allVariants ~= nil and type(snapshot.allVariants) ~= "table" then return false end
    for id, row in pairs(snapshot.allVariants or {}) do
        if not ns.integer(id) or id == 0 or type(row) ~= "table"
            or not ns.finite(row.min) or row.min <= 0 or row.min > 9007199254740991
            or not ns.integer(row.listings) or row.listings < 1
            or not validObservationTime(row.at, snapshot.scannedAt) then return false end
        if checkpoint then checkpoint() end
    end
    for _, field in ipairs({"issues", "commodities"}) do
        if snapshot[field] ~= nil and type(snapshot[field]) ~= "table" then return false end
        for id, value in pairs(snapshot[field] or {}) do
            if not ns.integer(id) or id == 0 or (field == "issues" and type(value) ~= "string")
                or (field == "commodities" and value ~= true) then return false end
            if checkpoint then checkpoint() end
        end
    end
    local seen, count, listings = {}, 0, 0
    for key, row in pairs(snapshot.items) do
        if type(key) ~= "string" or not validPrices(row) then return false end
        local id = key:match("^(%d+)$") or key:match("^(%d+)/")
        if not id or id == "0" then return false end
        if not validObservationTime(row.at, snapshot.scannedAt) then return false end
        if row.at == nil then
            if not seen[id] then seen[id], count = true, count + 1 end
            listings = listings + row.listings
        end
        if checkpoint then checkpoint() end
    end
    return count == snapshot.itemCount and listings == snapshot.listings
end

function Storage.open(saved)
    Storage.db = nil
    if type(saved) == "table" and ns.integer(saved.schemaVersion) and saved.schemaVersion ~= 1 and saved.schemaVersion ~= 2 then
        return saved -- Preserve unrecognized schemas, including on logout.
    end
    if type(saved) ~= "table" or (saved.schemaVersion ~= 1 and saved.schemaVersion ~= 2) or type(saved.markets) ~= "table" then
        saved = { schemaVersion = 2, markets = {} }
    end
    for key, snapshot in pairs(saved.markets) do
        if type(key) ~= "string" or not validSnapshot(snapshot) then saved.markets[key] = nil end
    end
    saved.schemaVersion = 2
    if type(saved.preferences) ~= "table" then saved.preferences = {} end
    for key, default in pairs(Storage.defaults) do
        if not Storage.validPreference(key, saved.preferences[key]) then saved.preferences[key] = default end
    end
    saved.lastRequestAt, saved.lastManualRequestAt = nil, nil
    for _, key in ipairs({"pendingAt", "lastResponseAt"}) do
        if not ns.integer(saved[key]) or saved[key] == 0 then saved[key] = nil end
    end
    Storage.db = saved
    return saved
end

function Storage.get(key)
    return Storage.db and Storage.db.markets[key]
end

-- Older snapshots recorded priced buyout listings only. Keep that distinction
-- when showing their history or carrying it through a per-item read issue.
function Storage.lastSuccess(snapshot)
    if not snapshot then return end
    local summary = snapshot.lastSuccess
    if type(summary) == "table" and ns.integer(summary.at) and summary.at > 0
        and summary.at <= snapshot.scannedAt and (ns.integer(summary.rows) or ns.integer(summary.buyouts)) then
        return summary
    end
    if not next(snapshot.issues or {}) then
        return {at=snapshot.scannedAt, buyouts=snapshot.listings}
    end
end

-- A partial publication keeps only the catalogue prices from the preceding complete scan.
-- Older partial snapshots have a success timestamp but may lack these original prices.
function Storage.farmSnapshot(snapshot)
    if not snapshot then return end
    local success = Storage.lastSuccess(snapshot)
    if not success then return end
    if not next(snapshot.issues or {}) and success.at == snapshot.scannedAt then return snapshot end
    local prior = snapshot.farmLastSuccess
    if type(prior) == "table" and prior.scannedAt == success.at and type(prior.items) == "table" then
        return prior
    end
end

function Storage.replace(key, snapshot, checkpoint, beforeCommit)
    if not Storage.db or type(key) ~= "string" or not validSnapshot(snapshot, checkpoint) then return false end
    if next(snapshot.issues or {}) then
        local old = Storage.get(key)
        local prior = Storage.farmSnapshot(old)
        if prior and old == prior then
            local items = {}
            for id in pairs(ns.FarmingData.items) do
                local itemKey = tostring(id)
                local row = prior.items[itemKey]
                if row then
                    items[itemKey] = {min=row.min, listings=row.listings, quantity=row.quantity, at=row.at}
                end
            end
            snapshot.farmLastSuccess = {scannedAt=prior.scannedAt, items=items}
        else
            snapshot.farmLastSuccess = prior
        end
    end
    if beforeCommit then beforeCommit() end
    Storage.db.markets[key] = snapshot
    return true
end
