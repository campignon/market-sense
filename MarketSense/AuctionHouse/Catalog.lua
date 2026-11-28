local _, ns = ...
local Catalog = {}
ns.Catalog = Catalog

local function unavailable(job, reason)
    job.catalogReason, job.browseState, job.catalog = reason, nil, nil
end

local function observe(name, query)
    if Catalog.sending then return end
    if name == "SendBrowseQuery" then
        Catalog.filtered = not query or query.searchString ~= "" or (query.minLevel or 0) > 0
            or (query.maxLevel or 0) > 0 or next(query.filters or {}) ~= nil or next(query.itemClassFilters or {}) ~= nil
    elseif name ~= "RequestMoreBrowseResults" then
        Catalog.filtered = true
    end
    local job = ns.Scanner.job
    if not job or (not job.browseState and not job.catalog) then return end
    if name == "RequestMoreBrowseResults" and job.browseState == "more" then
        job.browseState, job.paging, job.pageDeadline = "waiting", true, GetTime()+30
    elseif name ~= "RequestMoreBrowseResults" then
        unavailable(job, "userSearch")
    end
end

function Catalog.install()
    for _, name in ipairs({ "SendBrowseQuery", "SearchForFavorites", "SearchForItemKeys",
        "RequestMoreBrowseResults", "SendSearchQuery", "SendSellSearchQuery" }) do
        if C_AuctionHouse[name] then hooksecurefunc(C_AuctionHouse, name, function(query) observe(name, query) end) end
    end
end

function Catalog.start(job)
    local ah = C_AuctionHouse
    if not (ah.SendBrowseQuery and ah.RequestMoreBrowseResults and ah.HasFullBrowseResults and ah.GetBrowseResults) then
        unavailable(job, "browseAPI")
        return
    end
    if Catalog.filtered then unavailable(job, "filtered") return end
    job.browseState, job.pageDeadline = "first", GetTime() + 30
end

function Catalog.page(failed, added)
    local job = ns.Scanner.job
    if not job or job.browseState ~= "waiting" then return end
    if failed then unavailable(job, "browseFailure") return end
    local ok, full = pcall(C_AuctionHouse.HasFullBrowseResults)
    if not ok or type(full) ~= "boolean" then unavailable(job, "browseUnreadable") return end
    if full then
        local fetched, rows = pcall(C_AuctionHouse.GetBrowseResults)
        if not fetched or type(rows) ~= "table" then unavailable(job, "browseUnreadable") return end
        job.catalog, job.browseState = rows, nil
    else
        if job.paging and (type(added) ~= "table" or not next(added)) then return end
        job.browseState, job.pageDeadline = "more", GetTime() + 30
    end
end

function Catalog.tick(job)
    if not job.browseState then return end
    if GetTime() >= job.pageDeadline then unavailable(job, "browseTimeout") return end
    if job.browseState == "waiting" or ns.Client.channelBlocker() then return end
    local first = job.browseState == "first"
    Catalog.sending, job.browseState, job.paging = true, "waiting", not first
    job.pageDeadline = GetTime()+30
    local ok
    if first then
        ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
    else
        ok = pcall(C_AuctionHouse.RequestMoreBrowseResults)
    end
    Catalog.sending = false
    if not ok then unavailable(job, "browseRequestError") end
end

-- Browse and replication have different observation times. Differences qualify
-- individual IDs and never reconstruct a distribution from a catalog minimum.
function Catalog.compare(job, volumes, issues, checkpoint)
    while job.browseState do coroutine.yield() end
    if not job.catalog then return false end
    local totals, entries, last = {}, 0, 0
    for index, row in pairs(job.catalog) do
        local key = type(row) == "table" and row.itemKey
        if not ns.integer(index) or index == 0 or type(key) ~= "table" or not ns.integer(key.itemID)
            or key.itemID == 0 or not ns.integer(row.totalQuantity) then
            job.catalogReason = "invalidCatalog"
            return false
        end
        entries, last = entries + 1, math.max(last, index)
        totals[key.itemID] = (totals[key.itemID] or 0) + row.totalQuantity
        checkpoint()
    end
    job.catalog = nil
    if job.catalogReason then return false end
    if entries ~= last then job.catalogReason = "catalogHole" return false end
    local function difference(id, rep, browse)
        job.differences = job.differences + 1
        if #job.examples < 4 then job.examples[#job.examples+1] = id .. "=" .. rep .. "/" .. browse end
        issues[id] = issues[id] or "volume"
    end
    for id, qty in pairs(volumes) do
        local catalog = totals[id] or 0
        if catalog ~= qty then difference(id, qty, catalog) end
        totals[id] = nil
        checkpoint()
    end
    for id, qty in pairs(totals) do
        if qty > 0 then difference(id, 0, qty) end
        checkpoint()
    end
    return true
end
