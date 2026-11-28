local _, ns = ...
local Scanner = { opened = false }
ns.Scanner = Scanner
local localRequestInterval, responseTimeout, cacheTimeout = 900, 120, 45
local pendingExternalRequestAt

local function finish(result)
    Scanner.resultMarket = Scanner.job.market
    Scanner.result = result
    Scanner.job = nil
end

function Scanner.cancel(reason)
    if Scanner.job then finish(reason) end
end

function Scanner.open()
    if Scanner.opened then return end
    Scanner.opened, Scanner.disabled = true, false
    Scanner.refreshMarket()
end

function Scanner.refreshMarket()
    Scanner.market = ns.Client.openMarket()
    if Scanner.market then MarketSenseLastHouse = Scanner.market end
end

function Scanner.close()
    if Scanner.job then finish("interrupted") end
    Scanner.opened, Scanner.market = false, ns.Client.offlineMarket()
    ns.Catalog.filtered = false
end

function Scanner.blocker()
    if not Scanner.opened then return "closed" end
    if Scanner.job then return Scanner.job.phase end
    if not ns.Storage.db then return "schema" end
    local last = ns.Storage.db.lastManualRequestAt
    local remaining = 0
    if last then
        local now = GetServerTime()
        if now > 0 and last > now then
            ns.Storage.db.lastManualRequestAt = nil
        elseif now > 0 then
            remaining = math.max(0, localRequestInterval - (now - last))
        end
    end
    if Scanner.disabled then return "apiDisabled", remaining end
    if not ns.Client.available() then return "api", remaining end
    if not Scanner.market then return "marketUnknown", remaining end
    local channel = ns.Client.channelBlocker()
    if channel then return channel, remaining end
    if ns.Catalog.filtered then return "filtered", remaining end
    if remaining > 0 then return "localCooldown", remaining end
end

function Scanner.observeRequest()
    if Scanner.calling then return end
    pendingExternalRequestAt = GetTime()
    Scanner.cancel("otherRequest")
end

function Scanner.start()
    if not Scanner.opened then return false end
    Scanner.refreshMarket()
    if Scanner.blocker() then return false end
    Scanner.job = { market = Scanner.market, start = GetTime(), phase = "waiting" }
    Scanner.result = nil
    Scanner.calling = true
    local ok = pcall(C_AuctionHouse.ReplicateItems)
    Scanner.calling = false
    if not ok then Scanner.cancel("requestError") return false end
    -- A normal API return records dispatch. Only the completed worker publishes a scan.
    local sentAt = GetServerTime()
    if sentAt > 0 then ns.Storage.db.lastManualRequestAt = sentAt end
    return true
end

local function process(job)
    local groups, seenIDs, pending, requested = {}, {}, {}, {}
    local volumes = {}
    local itemCount, listings = 0, 0
    local ops = 0
    local function checkpoint()
        ops = ops + 1
        if ops >= 200 or debugprofilestop() >= job.sliceEnd then
            coroutine.yield()
            ops = 0
        end
    end

    local function collect(index)
        local state, id, key, quantity, buyout = ns.Client.read(index)
        if state == "pending" then
            if not requested[id] then
                requested[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
            return false
        end
        if state == "invalid" then error("invalidRows", 0) end
        volumes[id] = (volumes[id] or 0) + quantity
        if state == "ok" then
            if not groups[key] then groups[key] = ns.Statistics.new() end
            if not ns.Statistics.add(groups[key], quantity, buyout) then error("invalidRows", 0) end
            if not seenIDs[id] then
                seenIDs[id] = true
                itemCount = itemCount + 1
            end
            listings = listings + 1
        end
        job.resolved = job.resolved + 1
        return true
    end
    for index = 0, job.total - 1 do
        if not collect(index) then pending[#pending + 1] = index end
        checkpoint()
    end
    local deadline = GetTime() + cacheTimeout
    while #pending > 0 do
        job.phase = "loading"
        job.nextRead = GetTime() + 0.25
        coroutine.yield()
        if GetTime() >= deadline then error("missingRows", 0) end
        local remaining = {}
        for _, index in ipairs(pending) do
            if not collect(index) then remaining[#remaining + 1] = index end
            checkpoint()
        end
        pending = remaining
    end
    job.phase = "verifying"
    while not job.catalog do coroutine.yield() end
    if not ns.Catalog.verify(job.catalog, volumes, checkpoint) then error("incomplete", 0) end
    job.catalog = {} -- Release the catalog while retaining the completed state.
    job.phase = "calculating"
    local snapshot = { scannedAt = job.receivedAt, items = {}, itemCount = itemCount, listings = listings }
    for key, group in pairs(groups) do
        snapshot.items[key] = ns.Statistics.finish(group, checkpoint)
        groups[key] = nil
        checkpoint()
    end
    snapshot.duration = GetTime() - job.start
    if not ns.Storage.replace(job.market, snapshot, checkpoint) then error("invalidRows", 0) end
end

function Scanner.received()
    local job = Scanner.job
    local externalStart = pendingExternalRequestAt
    pendingExternalRequestAt = nil
    if not job or job.phase ~= "waiting" then return end
    -- The event carries no request ID. Never publish an ambiguous first reply.
    if externalStart and job.start - externalStart < responseTimeout then finish("overlap") return end
    local ok, total = pcall(C_AuctionHouse.GetNumReplicateItems)
    if not ok then finish("readError") return end
    if not ns.integer(total) then finish("invalidRows") return end
    job.total, job.resolved = total, 0
    job.receivedAt, job.phase = GetServerTime(), "reading"
    job.browseState, job.catalogDeadline = "first", GetTime() + responseTimeout
    job.worker = coroutine.create(function() process(job) end)
end

function Scanner.tick()
    local job = Scanner.job
    if not job then return end
    local market = ns.Client.openMarket()
    if market ~= job.market then
        finish("marketChanged")
        Scanner.market, Scanner.resultMarket = market, market
        if market then MarketSenseLastHouse = market end
        return
    end
    if not job.worker then
        if GetTime() - job.start >= responseTimeout then finish("noResponse") end
        return
    end
    ns.Catalog.tick(job)
    if not Scanner.job or (job.nextRead and GetTime() < job.nextRead) then return end
    local ok, count = pcall(C_AuctionHouse.GetNumReplicateItems)
    if not ok then finish("readError") return end
    if count ~= job.total then finish("changed") return end
    job.sliceEnd = debugprofilestop() + 3
    local resumed, reason = coroutine.resume(job.worker)
    if not resumed then
        finish((reason == "invalidRows" or reason == "missingRows" or reason == "incomplete") and reason or "readError")
    elseif coroutine.status(job.worker) == "dead" then
        finish("success")
    end
end

function Scanner.disable()
    Scanner.disabled = true
    Scanner.cancel("apiDisabled")
end
