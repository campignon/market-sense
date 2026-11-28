local _, ns = ...
local Catalog = {}
ns.Catalog = Catalog

-- Browse returns unit totals, including bid-only offers. It cannot supply the
-- missing distribution or the number of auctions at a given price.
function Catalog.verify(rows, volumes, checkpoint)
    local entries, last = 0, 0
    for index, row in pairs(rows) do
        if not ns.integer(index) or index < 1 or type(row) ~= "table" then return false end
        entries, last = entries + 1, math.max(last, index)
        local key = row.itemKey
        local quantity = row.totalQuantity
        if type(key) ~= "table" or not ns.integer(key.itemID) or key.itemID == 0
            or not ns.integer(quantity) then return false end
        local left = (volumes[key.itemID] or 0) - quantity
        if left < 0 then return false end
        volumes[key.itemID] = left > 0 and left or nil
        checkpoint()
    end
    return entries == last and next(volumes) == nil
end

local function observe(name, query)
    if Catalog.sending then return end
    if name == "SendBrowseQuery" then
        Catalog.filtered = not query or query.searchString ~= "" or (query.minLevel or 0) > 0
            or (query.maxLevel or 0) > 0 or next(query.filters or {}) ~= nil
            or next(query.itemClassFilters or {}) ~= nil
    elseif name == "SearchForFavorites" or name == "SearchForItemKeys" then
        Catalog.filtered = true
    end
    local job = ns.Scanner.job
    if not job or job.catalog then return end
    if name == "RequestMoreBrowseResults" and (job.browseState == "waiting" or job.browseState == "more") then
        -- The native scroll box may already have asked for the next page.
        job.browseState = "waiting"
    else
        ns.Scanner.cancel("userSearch")
    end
end

function Catalog.install()
    for _, name in ipairs({ "SendBrowseQuery", "SearchForFavorites", "SearchForItemKeys",
        "RequestMoreBrowseResults", "SendSearchQuery", "SendSellSearchQuery" }) do
        if C_AuctionHouse[name] then
            hooksecurefunc(C_AuctionHouse, name, function(query) observe(name, query) end)
        end
    end
end

function Catalog.page(failed)
    local job = ns.Scanner.job
    if not job or job.browseState ~= "waiting" then return end
    if failed then ns.Scanner.cancel("catalogError") return end
    local ok, full = pcall(C_AuctionHouse.HasFullBrowseResults)
    if not ok or type(full) ~= "boolean" then ns.Scanner.cancel("catalogError") return end
    if full then
        local fetched, rows = pcall(C_AuctionHouse.GetBrowseResults)
        if not fetched or type(rows) ~= "table" then ns.Scanner.cancel("catalogError") return end
        job.catalog = rows
        job.browseState = nil
    else
        job.browseState = "more"
    end
end

function Catalog.tick(job)
    if not job.browseState then return end
    if GetTime() >= job.catalogDeadline then ns.Scanner.cancel("catalogError") return end
    if job.browseState == "waiting" then return end
    local channel = ns.Client.channelBlocker()
    if channel == "readinessUnknown" then ns.Scanner.cancel(channel) return end
    if channel then return end
    local first = job.browseState == "first"
    Catalog.sending, job.browseState = true, "waiting"
    local ok
    if first then
        ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
    else
        ok = pcall(C_AuctionHouse.RequestMoreBrowseResults)
    end
    Catalog.sending = false
    if not ok then ns.Scanner.cancel("catalogError") end
end
