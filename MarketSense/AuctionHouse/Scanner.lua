local _, ns = ...
local Scanner = {opened=false}
ns.Scanner = Scanner
-- Keep listening while another dispatch would still be guarded. These are
-- local limits; channel readiness does not report replication quota.
local slowAfter, responseGuard = 120, 900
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

local function finish(result, displayMarket)
    local job = Scanner.job
    if not job then return end
    accounting(job)
    ns.Diagnostics.finish(job, result)
    Scanner.result, Scanner.resultMarket, Scanner.resultPhase = result, displayMarket or job.market, job.phase
    Scanner.job = nil
end

function Scanner.refreshMarket()
    local market = ns.Client.openMarket()
    if Scanner.market ~= market then
        if Scanner.job then finish("marketChanged", market) end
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

function Scanner.close(reason)
    finish(reason or "interrupted")
    request, receipt, dirty = nil, nil, nil
    Scanner.opened, Scanner.market = false, ns.Client.offlineMarket()
end

local function joinable()
    return request and request.market == Scanner.market and GetTime()-request.start < responseGuard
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
    local response = remaining("lastResponseAt", responseGuard)
    local pending = remaining("pendingAt", responseGuard)
    if pending > response then return "pendingGuard", pending end
    if response > 0 then return "localCooldown", response end
    return ns.Client.channelBlocker()
end

local function baseline(market, origin)
    local ok, signature, count, sample = pcall(ns.Client.signature, true)
    if not ok then ns.Diagnostics.log("baseline read failed: "..tostring(signature)) return nil end
    ns.Diagnostics.log("baseline "..origin.." rows="..count.." sample="..tostring(signature))
    return {market=market, start=GetTime(), at=GetServerTime(), sample=sample, count=count, origin=origin}
end

-- Passive observation supplies a before-image for a possible manual join.
-- Calls establish neither ownership of a global event nor quota consumption.
function Scanner.observeRequest()
    if Scanner.calling or not ns.Storage.db then return end
    local market = ns.Client.openMarket()
    local db = ns.Storage.db
    local delay = remaining("pendingAt", responseGuard)
    receipt = nil
    if not market or (delay > 0 and (db.pendingMarket ~= market or not request)) then
        -- Across houses or visits we lost the before-image. Another call
        -- cannot establish which dispatch a late global event belongs to.
        db.pendingAt = GetServerTime()
        db.pendingMarket, request, dirty = nil, nil, nil
        if Scanner.job then finish("marketChanged", market) end
        ns.Diagnostics.log("ReplicateItems external; market attribution unavailable")
        return
    end
    local at = GetServerTime()
    if at > 0 then db.pendingAt, db.pendingMarket = at, market end
    local job = Scanner.job
    if job then
        job.externalCalls = job.externalCalls + 1
        job.contested, job.awaitingOverlap = true, true
    end
    if request and request.market == market then
        request.contested = true
        request.signal, request.nextProbe = nil, nil
    end
    ns.Diagnostics.log("ReplicateItems external market="..market)
    if not request or request.market ~= market or GetTime()-request.start >= responseGuard then
        request = baseline(market, "external")
        dirty = nil
    end
end

local function beginReading(job)
    job.contested = job.contested or receipt.contested or (request and request.market == job.market)
    job.total, job.receivedAt, job.signature = receipt.total, receipt.at, receipt.signature
    job.receipt, job.sentAt, job.responseSeconds = receipt, receipt.sentAt, receipt.responseSeconds
    job.firstEventAt = job.firstEventAt or receipt.firstEventAt
    job.probes = receipt.probes
    ns.Scanner.phase(job, "reading")
    job.nextCheck = GetTime()+1
    job.worker = coroutine.create(function() ns.Reader.run(job) end)
end

local function bufferChanged(count, sample)
    if count ~= request.count then return true end
    -- One cold sample row does not invalidate evidence from other readable
    -- rows. Resolving a formerly missing field is not evidence of replacement.
    for i, before in pairs(request.sample) do
        if sample[i] and sample[i] ~= before then return true end
    end
    return false
end

local function receive()
    local event = dirty
    local probe = not event
    dirty = nil
    local job = Scanner.job
    if not request then return end
    if event then
        if event.time-request.start >= responseGuard then
            if job and not job.worker then job.expiredEvent = true end
            return
        end
        request.signal = event
        request.firstEventAt = request.firstEventAt or event.at
    elseif request.nextProbe and GetTime() >= request.nextProbe and joinable() then
        event = request.signal
        request.probes = (request.probes or 0) + 1
        if job then job.probes = request.probes end
    else
        return
    end
    if request.market ~= ns.Client.openMarket() then return end
    if job and job.request == request and not job.worker and job.phase ~= "checkingResponse" then
        Scanner.phase(job, "checkingResponse")
    end
    local ok, signature, count, sample = pcall(ns.Client.signature, true)
    if not ok then
        request = nil
        if job then job.error = signature finish("readError") end
        return
    end
    if not bufferChanged(count, sample) or (probe and count == 0) then
        if not request.ambiguous then ns.Diagnostics.log("unchanged or inconclusive sample rows="..count) end
        request.ambiguous = true
        -- A notification can precede a readable buffer. Recheck locally;
        -- never send another request and never poll without a notification.
        request.nextProbe = GetTime() + math.min(8, 2 ^ math.min(3, request.probes or 0))
        return
    end
    local confirmedAt = probe and GetServerTime() or event.at
    local responding = request
    receipt = {market=request.market, time=probe and GetTime() or event.time, at=event.at, signature=signature, total=count,
        contested=request.contested, sentAt=request.at, confirmedAt=confirmedAt, responseSeconds=event.time-request.start,
        firstEventAt=request.firstEventAt, origin=request.origin, probes=request.probes}
    request = nil
    ns.Storage.db.pendingAt, ns.Storage.db.pendingMarket = nil, nil
    if confirmedAt > 0 then ns.Storage.db.lastResponseAt = confirmedAt end
    ns.Diagnostics.log("fresh global response rows="..count.." local guard=900s evidence=changed-buffer")
    if job and job.request == responding and not job.worker then beginReading(job) end
end

function Scanner.start()
    if not Scanner.opened or Scanner.job then return false end
    Scanner.refreshMarket()
    receive()
    local blocker = Scanner.blocker()
    if blocker then ns.Diagnostics.log("manual blocked="..blocker) return false end
    local now = GetTime()
    local job = {market=Scanner.market, start=now, phaseAt=now, phase="preparing", times={}, missing={}, issueExamples={}, firstEvents={},
        responseLimit=responseGuard, slowAfter=slowAfter,
        read=0, ids=0, pendingRows=0, pendingIDs=0, loads=0, deferred=0, unresolved=0, invalid=0,
        events=0, itemEvents=0, externalCalls=0}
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
        job.request, job.sentAt = request, request.at
        job.firstEventAt = request.firstEventAt
        Scanner.phase(job, request.signal and "checkingResponse" or "waiting")
        ns.Diagnostics.log("join outstanding "..request.origin.." request")
        return true
    end
    job.origin = "manual"
    request = baseline(job.market, "manual")
    if not request then finish("readError") return false end
    Scanner.phase(job, "dispatching")
    dirty, Scanner.calling = nil, true
    job.request, job.sentAt = request, request.at
    ns.Diagnostics.log("ReplicateItems manual")
    local ok, err = pcall(C_AuctionHouse.ReplicateItems)
    Scanner.calling = false
    if not ok then
        if Scanner.job == job then
            request, dirty, job.error = nil, nil, err
            finish("requestError")
        end
        return false
    end
    if job.sentAt > 0 then ns.Storage.db.pendingAt, ns.Storage.db.pendingMarket = job.sentAt, job.market end
    if Scanner.job ~= job then return false end
    Scanner.phase(job, "waiting")
    ns.Diagnostics.log("dispatch returned; acceptance unknown; wait limit="..responseGuard.."s")
    return true
end

function Scanner.received()
    local job = Scanner.job
    if job then
        job.events = job.events + 1
        job.firstEventAt = job.firstEventAt or GetServerTime()
        if job.contested and job.worker then
            if not job.eventAfterOverlap or job.awaitingOverlap then
                -- Once the price histograms are being consumed, a new
                -- competing response can no longer be audited in full.
                if job.phase == "calculating" or job.phase == "publishing" or job.phase == "auditing" then
                    job.lateOverlap = true
                end
            end
            job.eventAfterOverlap, job.awaitingOverlap = true, false
        end
    end
    if not dirty and (request or job) then dirty = {time=GetTime(), at=GetServerTime()} end
end

function Scanner.checkBuffer(job)
    if job.market ~= ns.Client.openMarket() then error("marketChanged", 0) end
    if job.lateOverlap then error("overlap", 0) end
    local sample = ns.Client.signature()
    if sample ~= job.signature then
        ns.Diagnostics.log("buffer changed before="..job.signature.." after="..tostring(sample))
        error("changed", 0)
    end
end

function Scanner.tick()
    local job = Scanner.job
    if not job and not dirty and not (request and request.nextProbe and GetTime() >= request.nextProbe) then return end
    Scanner.refreshMarket()
    if job ~= Scanner.job then return end
    local event = dirty ~= nil
    receive()
    if not job and request and not joinable() then request = nil end
    if not job or Scanner.job ~= job then return end
    ns.Diagnostics.progress(job)
    local now = GetTime()
    if not job.worker then
        if job.request ~= request or not joinable() then
            local ambiguous = job.request.ambiguous
            if request == job.request then request, dirty = nil, nil end
            finish(ambiguous and "stale" or (job.expiredEvent and "lateResponse" or "noResponse"))
        elseif not job.slow and now-request.start >= slowAfter then
            job.slow = true
            ns.Diagnostics.log("still waiting; request remains active")
        end
        return
    end
    -- Coalesce cache-update storms. Check at least once a second and again
    -- immediately before the atomic store. Events alone never restart a reader.
    if now >= job.nextCheck or (event and now >= (job.lastCheck or 0)+0.25) then
        local ok, err = pcall(Scanner.checkBuffer, job)
        if not ok then
            job.error = err
            finish((err == "overlap" or err == "changed" or err == "marketChanged") and err or "readError")
            return
        end
        job.lastCheck, job.nextCheck = now, now+1
    end
    job.sliceEnd = debugprofilestop()+3
    local ok, err = coroutine.resume(job.worker)
    if not ok then
        job.error = err
        local known = err == "changed" or err == "invalidRows" or err == "marketChanged" or err == "overlap"
        local phaseError = {calculating="calculationError", publishing="saveError"}
        finish(known and err or phaseError[job.phase] or "readError")
    elseif coroutine.status(job.worker) == "dead" then
        if receipt == job.receipt then receipt.used = not job.readIssues end
        if job.readIssues then finish(job.freshListings == 0 and "noFreshPrices" or "readIssues")
        else finish("success") end
    end
end

function Scanner.disable()
    Scanner.disabled = true
    ns.Diagnostics.log("event=AUCTION_HOUSE_DISABLED")
    finish("apiDisabled")
    request, receipt, dirty = nil, nil, nil
end
