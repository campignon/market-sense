local _, ns = ...
local Reader = {}
local loadConcurrency, attemptWindow = 16, 8
ns.Reader = Reader

function Reader.itemLoaded(id, success)
    local job = ns.Scanner.job
    local ticket = job and job.active and job.active[id]
    if ticket and not ticket.notified then
        ticket.notified, ticket.signal = true, success
    end
end

local function resolvePending(job, waiting, queue, issues, refreshIdentity, identify, add, checkpoint)
    job.missingIDs = #queue
    if #queue == 0 then return end
    ns.Scanner.phase(job, "loading")
    local active, head, count = {}, 1, 0
    local stalled = 0
    job.active = active
    local function resolve(id, rows)
        -- A cold item key may now be classified. Once an actual variant
        -- was accepted, keep its identity rule throughout this observation.
        refreshIdentity(id)
        local left = 0
        for i = 1, #rows, 3 do
            local key, missing = identify(rows[i], id)
            if key then
                stalled = 0
                add(id, key, rows[i+1], rows[i+2])
                job.pendingRows = job.pendingRows - 1
            elseif missing == "invalid" then
                issues[id] = "invalid"
                job.invalid = job.invalid + 1
                job.pendingRows = job.pendingRows - 1
            else
                rows[left+1], rows[left+2], rows[left+3] = rows[i], rows[i+1], rows[i+2]
                left = left + 3
            end
            checkpoint()
        end
        for i = #rows, left+1, -1 do rows[i] = nil checkpoint() end
    end
    local function request(id, ticket)
        ticket.attempts = ticket.attempts + 1
        ticket.deadline, ticket.signal, ticket.notified = GetTime()+attemptWindow, nil, false
        job.loads = job.loads + 1
        if not pcall(C_Item.RequestLoadItemDataByID, id) then ticket.signal, ticket.notified = false, true end
    end
    while head <= #queue or count > 0 do
        while head <= #queue and count < loadConcurrency and (stalled < 2*loadConcurrency or count == 0) do
            local id = queue[head]
            head = head + 1
            local rows = waiting[id]
            -- Two exhausted batches with no recovered row indicate a stalled
            -- loader. Probe the rest from the native buffer; any recovery
            -- immediately reopens the load queue.
            local probe = stalled >= 2*loadConcurrency
            if not issues[id] and (probe or C_Item.IsItemDataCachedByID(id)) then resolve(id, rows) end
            if probe and stalled >= 2*loadConcurrency and #rows > 0 and not issues[id] then
                issues[id] = "cacheStalled"
                job.stalledIDs = (job.stalledIDs or 0) + 1
                job.unresolved = job.unresolved + #rows/3
            end
            if #rows > 0 and not issues[id] then
                local ticket = {attempts=0}
                active[id], count = ticket, count + 1
                request(id, ticket)
            else
                job.pendingRows = job.pendingRows - #rows/3
                waiting[id], job.pendingIDs = nil, job.pendingIDs - 1
            end
            checkpoint()
        end
        local now = GetTime()
        for id, ticket in pairs(active) do
            if ticket.signal ~= nil or now >= ticket.deadline then
                local expired, rows = now >= ticket.deadline, waiting[id]
                if ticket.signal == false then
                    job.loadFailures = (job.loadFailures or 0)+1
                    ticket.failed = true
                elseif expired and not ticket.notified then
                    job.loadTimeouts = (job.loadTimeouts or 0)+1
                end
                ticket.signal = nil
                resolve(id, rows)
                if #rows == 0 or issues[id] or (expired and ticket.attempts == 2) then
                    if #rows > 0 then
                        if not issues[id] then stalled = stalled+1 end
                        issues[id] = issues[id] or (ticket.failed and "loadFailed" or "unresolved")
                        job.unresolved = job.unresolved + #rows/3
                        job.pendingRows = job.pendingRows - #rows/3
                    end
                    active[id], waiting[id], count = nil, nil, count - 1
                    job.pendingIDs = job.pendingIDs - 1
                elseif expired then
                    request(id, ticket)
                end
                -- A cache notification can precede a usable auction link.
                -- Keep the ticket until its deadline even after a notification.
            end
        end
        if count > 0 then coroutine.yield() end
    end
    job.active = nil
end

local function verifyOverlap(job, volumes, groups, issues, identify, checkpoint)
    -- A competing dispatch and a later global notification could replace
    -- unsampled rows. Compare the economic contents once while the histograms
    -- are still available. Normal cache events never trigger this extra pass.
    ns.Scanner.phase(job, "auditing")
    local auditVolumes, auditGroups = {}, {}
    local function changed(id, measure, index)
        ns.Diagnostics.log(("audit mismatch id=%s field=%s index=%s"):format(tostring(id), measure, tostring(index)))
        error("changed", 0)
    end
    for index = 0, job.total - 1 do
        local id, quantity, buyout = ns.Client.row(index)
        if not volumes[id] then changed(id, "itemID", index) end
        if ns.integer(quantity) then auditVolumes[id] = (auditVolumes[id] or 0) + quantity end
        if not issues[id] and ns.integer(buyout) and buyout > 0 then
            local key = identify(index, id)
            local group = groups[id] and groups[id][key]
            if not group or quantity == 0 or not ns.integer(quantity) then changed(id, "variant/quantity", index) end
            local price = buyout / quantity
            local audit = auditGroups[group]
            if not audit then
                audit = {weights={}, quantity=0, listings=0}
                auditGroups[group] = audit
            end
            local weight = (audit.weights[price] or 0) + quantity
            if weight > (group.weights[price] or 0) then changed(id, "priceWeight", index) end
            audit.weights[price] = weight
            audit.quantity, audit.listings = audit.quantity+quantity, audit.listings+1
        end
        job.auditRows = index+1
        checkpoint()
    end
    for id, qty in pairs(volumes) do
        if (auditVolumes[id] or 0) ~= qty then changed(id, "totalQuantity") end
        for _, group in pairs(groups[id] or {}) do
            local audit = auditGroups[group]
            if not issues[id] and (not audit or audit.quantity ~= group.quantity or audit.listings ~= group.listings) then
                changed(id, "listings/quantity")
            end
            checkpoint()
        end
        checkpoint()
    end
end

local function publish(job, groups, issues, commodity, classes, checkpoint)
    ns.Scanner.phase(job, "calculating")
    local snapshot = {items={}, allVariants={}, issues=issues, commodities={}, scannedAt=job.receivedAt,
        itemCount=0, listings=0}
    for id, variants in pairs(groups) do
        if not issues[id] then
            local class = classes[id]
            local all
            if commodity[id] ~= true and (class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor) then
                all = {min=math.huge, listings=0}
                snapshot.allVariants[id] = all
            end
            for key, group in pairs(variants) do
                local row = ns.Statistics.finish(group, function() checkpoint(true) end)
                snapshot.items[key] = row
                if all then
                    all.min = math.min(all.min, row.min)
                    all.listings = all.listings + row.listings
                end
                snapshot.listings = snapshot.listings + row.listings
                checkpoint()
            end
            snapshot.itemCount = snapshot.itemCount + 1
            if commodity[id] == true then snapshot.commodities[id] = true end
        end
        groups[id] = nil
        checkpoint()
    end
    if ns.Diagnostics.enabled then
        for id, reason in pairs(issues) do
            job.issueExamples[#job.issueExamples+1] = id.."="..reason
            if #job.issueExamples == 6 then break end
        end
    end
    job.readIssues, job.freshListings = next(issues) ~= nil, snapshot.listings
    if job.readIssues then
        if snapshot.listings == 0 then return end
        local prior = ns.Storage.get(job.market)
        if prior and prior.allVariants then
            for id in pairs(issues) do
                local all = prior.allVariants[id]
                if all then
                    snapshot.allVariants[id] = {min=all.min, listings=all.listings, at=all.at or prior.scannedAt}
                end
                checkpoint()
            end
        end
        for key, row in pairs(prior and prior.items or {}) do
            local id = tonumber(key:match("^%d+"))
            if issues[id] then
                snapshot.items[key] = {min=row.min, median=row.median, max=row.max, listings=row.listings,
                    quantity=row.quantity, at=row.at or prior.scannedAt}
                if prior.commodities and prior.commodities[id] then snapshot.commodities[id] = true end
            end
            checkpoint()
        end
    end
    ns.Scanner.phase(job, "publishing")
    if job.readIssues then
        snapshot.lastSuccess = ns.Storage.lastSuccess(ns.Storage.get(job.market))
    else
        snapshot.lastSuccess = {at=job.receivedAt, rows=job.read}
    end
    snapshot.duration = GetTime() - job.start
    if not ns.Storage.replace(job.market, snapshot, checkpoint, function()
        ns.Scanner.checkBuffer(job)
        snapshot.duration = GetTime() - job.start
    end) then error("invalidRows", 0) end
end

function Reader.run(job)
    local ops = 0
    local function checkpoint(force)
        ops = ops + 1
        if (force or ops % 32 == 0) and (ops >= 8192 or debugprofilestop() >= job.sliceEnd) then
            coroutine.yield()
            ops = 0
        end
    end
    local volumes, groups, issues = {}, {}, {}
    local commodity, classes, links, linkCount = {}, {}, {}, 0
    local waiting, queue, generation = {}, {}, {}
    local function classify(id)
        local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, {itemID=id})
        if ok and info and info.itemID == id then return info.isCommodity == true end
        return "unknown"
    end
    local function remember(link, entry)
        if linkCount >= 8192 then links, linkCount = {}, 0 end
        if not links[link] then linkCount = linkCount+1 end
        links[link] = entry
    end
    local function identify(index, id)
        if commodity[id] == nil then commodity[id] = classify(id) end
        if commodity[id] == true then return tostring(id) end
        local link = C_AuctionHouse.GetReplicateItemLink(index)
        if not link then return nil, "link" end
        if type(link) ~= "string" then return nil, "invalid" end
        local cached = links[link]
        if cached then
            if cached.id ~= id then return nil, "invalid" end
            if cached.key then return cached.key end
            if cached.generation == generation[id] then return nil, "level" end
        end
        local class = classes[id]
        if class == false then return nil, "class" end
        if class == nil then
            local base, _, _, _, _, kind = C_Item.GetItemInfoInstant(id)
            if base ~= id or not kind then
                classes[id] = false
                return nil, "class"
            end
            class, classes[id] = kind, kind
        end
        local level
        if class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor then
            level = C_Item.GetDetailedItemLevelInfo(link)
            if not ns.integer(level) or level == 0 then
                remember(link, {id=id, generation=generation[id]})
                return nil, "level"
            end
        end
        local key, linkedID = ns.Identity.fromLink(link, level)
        if not key or linkedID ~= id then return nil, "invalid" end
        remember(link, {id=id, key=key})
        return key
    end
    local function add(id, key, quantity, buyout)
        local variants = groups[id]
        if not variants then variants = {} groups[id] = variants end
        local group = variants[key]
        if not group then group = ns.Statistics.new() variants[key] = group end
        if not ns.Statistics.add(group, quantity, buyout) then issues[id] = "invalid" end
    end
    for index = 0, job.total - 1 do
        local id, quantity, price = ns.Client.row(index)
        if not ns.integer(id) or id == 0 then error("invalidRows", 0) end
        if volumes[id] == nil then volumes[id], job.ids = 0, job.ids + 1 end
        if ns.integer(quantity) and quantity > 0 then volumes[id] = volumes[id] + quantity end
        if not ns.integer(quantity) or quantity == 0 or not ns.integer(price) then
            issues[id], job.invalid = "invalid", job.invalid + 1
        elseif price > 0 and not issues[id] then
            local key, missing = identify(index, id)
            if key then
                add(id, key, quantity, price)
            elseif missing == "invalid" then
                issues[id], job.invalid = "invalid", job.invalid + 1
            else
                local rows = waiting[id]
                if not rows then
                    rows, queue[#queue+1] = {}, id
                    waiting[id], job.pendingIDs = rows, job.pendingIDs + 1
                end
                local n = #rows
                rows[n+1], rows[n+2], rows[n+3] = index, quantity, price
                job.missing[missing] = (job.missing[missing] or 0) + 1
                job.pendingRows, job.deferred = job.pendingRows + 1, job.deferred + 1
            end
        end
        job.read = index + 1
        checkpoint()
    end
    local function refreshIdentity(id)
        generation[id] = (generation[id] or 0)+1
        if classes[id] == false then classes[id] = nil end
        if commodity[id] == "unknown" and not groups[id] then commodity[id] = classify(id) end
    end
    resolvePending(job, waiting, queue, issues, refreshIdentity, identify, add, checkpoint)
    waiting, queue = nil, nil
    if job.contested and job.eventAfterOverlap then
        verifyOverlap(job, volumes, groups, issues, identify, checkpoint)
    end
    links = nil
    publish(job, groups, issues, commodity, classes, checkpoint)
end
