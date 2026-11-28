local _, ns = ...
local Scanner = {opened=false}
ns.Scanner = Scanner
local responseWindow, responseGuard = 120, 900
local request, receipt, dirty

local function remaining(field, duration)
    local db, now = ns.Storage.db, GetServerTime()
    local at = db and db[field]
    if not at or now <= 0 then return 0 end
    if at > now then db[field] = nil return 0 end
    return math.max(0, duration - (now-at))
end

local function accounting(job)
    local now = GetTime()
    job.times[job.phase] = (job.times[job.phase] or 0) + now-job.phaseAt
    job.phaseAt = now
end

function Scanner.phase(job, phase)
    accounting(job)
    job.phase = phase
    ns.Diagnostics.log("phase="..phase.." read="..job.read.." pendingIDs="..job.pendingIDs.." pendingRows="..job.pendingRows)
end

local function finish(result)
    local job = Scanner.job
    if not job then return end
    accounting(job)
    ns.Diagnostics.finish(job, result)
    Scanner.result, Scanner.resultMarket, Scanner.resultPhase = result, job.market, job.phase
    Scanner.job = nil
end

function Scanner.refreshMarket()
    local market = ns.Client.openMarket()
    if Scanner.market ~= market then
        if Scanner.job then finish("marketChanged") end
        if request and request.market ~= market then request, dirty = nil, nil end
        if receipt and receipt.market ~= market then receipt = nil end
    end
    Scanner.market = market
    if market then MarketSenseLastHouse = market end
end

function Scanner.open()
    if not Scanner.opened then Scanner.disabled = false end
    Scanner.opened = true
    Scanner.refreshMarket()
end

function Scanner.close()
    finish("interrupted")
    request, receipt, dirty = nil, nil, nil
    Scanner.opened, Scanner.market = false, ns.Client.offlineMarket()
    ns.Catalog.filtered = false
end

local function joinable()
    return request and request.market == Scanner.market and GetTime()-request.start < responseWindow
end

local function reusable()
    return receipt and not receipt.used and receipt.market == Scanner.market and GetTime()-receipt.time < responseGuard
end

function Scanner.readyStatus()
    if reusable() then return "reuseReady", remaining("lastResponseAt", responseGuard) end
    if joinable() then return "joinReady" end
    return "ready"
end

function Scanner.blocker()
    if not Scanner.opened then return "closed" end
    if Scanner.job then return Scanner.job.phase end
    if not ns.Storage.db then return "schema" end
    if Scanner.disabled then return "apiDisabled" end
    if not ns.Client.available() then return "api" end
    if not Scanner.market then return "marketUnknown" end
    if joinable() or reusable() then return end
    local delay = remaining("lastResponseAt", responseGuard)
    if delay > 0 then return "localCooldown", delay end
    delay = remaining("pendingAt", responseWindow)
    if delay > 0 then return "pendingGuard", delay end
    return ns.Client.channelBlocker()
end

local function baseline(market, origin)
    local ok, signature, count, complete = pcall(ns.Client.signature)
    if not ok then ns.Diagnostics.log("baseline read failed: "..tostring(signature)) return nil end
    ns.Diagnostics.log("baseline "..origin.." rows="..count.." sample="..tostring(signature))
    return {market=market, start=GetTime(), signature=signature, count=count, complete=complete, origin=origin}
end

-- Passive observation supplies a before-image for a possible manual join.
-- Calls establish neither ownership of a global event nor quota consumption.
function Scanner.observeRequest()
    if Scanner.calling or not ns.Storage.db then return end
    local market = ns.Client.openMarket()
    if not market then return end
    local db = ns.Storage.db
    local delay = remaining("pendingAt", responseWindow)
    if delay > 0 and db.pendingMarket ~= market then
        -- Late global notifications from two houses cannot be attributed.
        if db.pendingMarket then db.pendingAt = GetServerTime() end
        db.pendingMarket, request, dirty = nil, nil, nil
        ns.Diagnostics.log("ReplicateItems external; outstanding calls span markets")
        return
    end
    local at = GetServerTime()
    if at > 0 then db.pendingAt, db.pendingMarket = at, market end
    local job = Scanner.job
    if job then
        job.externalCalls = job.externalCalls + 1
        job.contested = true
    end
    if request and request.market == market then request.contested, request.laterCall = true, true end
    ns.Diagnostics.log("ReplicateItems external market="..market)
    if not request or request.market ~= market or GetTime()-request.start >= responseWindow then
        request = baseline(market, "external")
        dirty = nil
    end
end

local function beginReading(job)
    job.contested = job.contested or receipt.contested or (request and request.market == job.market)
    job.total, job.receivedAt, job.signature = receipt.total, receipt.at, receipt.signature
    ns.Scanner.phase(job, "reading")
    ns.Catalog.start(job)
    job.nextCheck = GetTime()+1
    job.worker = coroutine.create(function() ns.Reader.run(job) end)
end

local function receive()
    if not dirty then return end
    local event = dirty
    dirty = nil
    local job = Scanner.job
    if not request then return end
    if event.time-request.start >= responseWindow then
        if not job then request = nil end
        return
    end
    if request.market ~= ns.Client.openMarket() then return end
    local ok, signature, count, complete = pcall(ns.Client.signature)
    if not ok then
        if job then job.error = signature finish("readError") end
        return
    end
    if not signature or (count == request.count and (not complete or not request.complete or request.signature == signature)) then
        if not request.ambiguous then ns.Diagnostics.log("unchanged or inconclusive sample rows="..count) end
        request.ambiguous = true
        return
    end
    receipt = {market=request.market, time=event.time, at=event.at, signature=signature, total=count, contested=request.contested}
    request = nil
    ns.Storage.db.pendingAt, ns.Storage.db.pendingMarket = nil, nil
    if event.at > 0 then ns.Storage.db.lastResponseAt = event.at end
    ns.Diagnostics.log("fresh global response rows="..count.." local guard=900s evidence=changed-buffer")
    if job and not job.worker then beginReading(job) end
end

function Scanner.start()
    if not Scanner.opened or Scanner.job then return false end
    Scanner.refreshMarket()
    receive()
    local blocker = Scanner.blocker()
    if blocker then ns.Diagnostics.log("manual blocked="..blocker) return false end
    local now = GetTime()
    local job = {market=Scanner.market, start=now, phaseAt=now, phase="waiting", times={}, missing={}, examples={}, issueExamples={}, firstEvents={},
        read=0, ids=0, pendingRows=0, pendingIDs=0, loads=0, deferred=0, unresolved=0, invalid=0,
        differences=0, uncertain=0, retained=0, events=0, itemEvents=0, browseEvents=0, externalCalls=0}
    Scanner.job, Scanner.result = job, nil
    ns.Diagnostics.log("manual market="..job.market)
    if reusable() then
        local ok, signature = pcall(ns.Client.signature)
        if ok and signature == receipt.signature then
            job.origin = "reuse"
            ns.Diagnostics.log("reuse receipt at="..receipt.at)
            beginReading(job)
            return true
        end
        receipt = nil
        if not joinable() then
            finish(ok and "changed" or "readError")
            return false
        end
    end
    if joinable() then
        job.origin = "join-"..request.origin
        ns.Diagnostics.log("join outstanding "..request.origin.." request")
        return true
    end
    job.origin = "manual"
    request = baseline(job.market, "manual")
    if not request then finish("readError") return false end
    dirty, Scanner.calling = nil, true
    ns.Diagnostics.log("ReplicateItems manual")
    local ok, err = pcall(C_AuctionHouse.ReplicateItems)
    Scanner.calling = false
    if not ok then request, dirty = nil, nil job.error = err finish("requestError") return false end
    local at = GetServerTime()
    if at > 0 then ns.Storage.db.pendingAt, ns.Storage.db.pendingMarket = at, job.market end
    ns.Diagnostics.log("dispatch returned; acceptance unknown; outstanding window=120s")
    return true
end

function Scanner.received()
    local job = Scanner.job
    if job then
        job.events = job.events + 1
        if job.contested and job.worker then job.eventAfterOverlap = true end
    end
    if not dirty and (request or job) then dirty = {time=GetTime(), at=GetServerTime()} end
end

function Scanner.checkBuffer(job)
    if job.market ~= ns.Client.openMarket() then error("marketChanged", 0) end
    local sample = ns.Client.signature()
    if sample ~= job.signature then
        ns.Diagnostics.log("buffer changed before="..job.signature.." after="..tostring(sample))
        error("changed", 0)
    end
end

function Scanner.tick()
    local job = Scanner.job
    if not job and not dirty then return end
    Scanner.refreshMarket()
    if job ~= Scanner.job then return end
    local event = dirty ~= nil
    receive()
    if not job or Scanner.job ~= job then return end
    ns.Diagnostics.progress(job)
    local now = GetTime()
    if not job.worker then
        if not joinable() then
            local ambiguous = request and request.ambiguous
            if request and not request.laterCall then ns.Storage.db.pendingAt, ns.Storage.db.pendingMarket = nil, nil end
            request, dirty = nil, nil
            finish(ambiguous and "stale" or "noResponse")
        end
        return
    end
    -- Coalesce cache-update storms. Check at least once a second and again
    -- immediately before the atomic store. Events alone never restart a reader.
    if now >= job.nextCheck or (event and now >= (job.lastCheck or 0)+0.25) then
        local ok, err = pcall(Scanner.checkBuffer, job)
        if not ok then
            job.error = err
            finish(err == "changed" and "changed" or "readError")
            return
        end
        job.lastCheck, job.nextCheck = now, now+1
    end
    ns.Catalog.tick(job)
    job.sliceEnd = debugprofilestop()+3
    local ok, err = coroutine.resume(job.worker)
    if not ok then
        job.error = err
        local known = err == "changed" or err == "invalidRows" or err == "marketChanged"
        finish(known and err or "readError")
    elseif coroutine.status(job.worker) == "dead" then
        if receipt and receipt.signature == job.signature then receipt.used = not job.partial end
        if job.partial then finish(job.freshListings == 0 and "noFreshPrices" or "partial")
        else finish("success") end
    end
end

function Scanner.disable()
    Scanner.disabled = true
    ns.Diagnostics.log("event=AUCTION_HOUSE_DISABLED")
    finish("apiDisabled")
    request, dirty = nil, nil
end
