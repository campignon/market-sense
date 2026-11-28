local _, ns = ...
local Tips = {}
ns.Tooltips = Tips
local drawn = setmetatable({}, { __mode = "k" })
local pending = setmetatable({}, { __mode = "k" })

local function accessible(...)
    return not canaccessallvalues or canaccessallvalues(...)
end

local function readable(value)
    return accessible(value) and type(value) == "table" and (not canaccesstable or canaccesstable(value))
end

function Tips.money(copper)
    return C_CurrencyInfo.GetCoinTextureString(ns.Statistics.roundCopper(copper))
end

function Tips.age(seconds)
    local L = ns.L
    if seconds < 60 then return L.justNow end
    if seconds < 3600 then return L.minutes:format(ns.number(math.floor(seconds / 60))) end
    if seconds < 86400 then return L.hours:format(ns.number(math.floor(seconds / 3600))) end
    return L.days:format(ns.number(math.floor(seconds / 86400)))
end

local function priceLine(tip, label, copper)
    tip:AddDoubleLine(label, Tips.money(copper), 0.9, 0.9, 0.9, 1, 1, 1)
end

local function nativeFacts(data)
    local sellPrice, bound
    if not readable(data.lines) then return nil, nil end
    for _, line in ipairs(data.lines) do
        if readable(line) and accessible(line.type, line.price, line.leftText) then
            if line.type == Enum.TooltipDataLineType.SellPrice then sellPrice = line.price end
            if line.type == Enum.TooltipDataLineType.ItemBinding and line.leftText
                and (line.leftText == ITEM_SOULBOUND or line.leftText == ITEM_ACCOUNTBOUND
                    or line.leftText == ITEM_BNETACCOUNTBOUND) then bound = true end
        end
    end
    return sellPrice, bound
end

local function instanceFacts(info, id)
    if not readable(info.getterArgs) then return end
    local source, slot = info.getterArgs[1], info.getterArgs[2]
    if not accessible(source, slot) then return true end
    if info.getterName == "GetBagItem" then
        local item = C_Container.GetContainerItemInfo(source, slot)
        if readable(item) and accessible(item.itemID, item.hasNoValue, item.isBound, item.stackCount)
            and item.itemID == id then return item.hasNoValue, item.isBound, item.stackCount end
    elseif info.getterName == "GetInventoryItem" and source == "player" and ns.integer(slot) then
        local location = ItemLocation:CreateFromEquipmentSlot(slot)
        if C_Item.DoesItemExist(location) then
            local bound = C_Item.IsBound(location)
            if accessible(bound) then return nil, bound, 1 end
        end
    end
end

local function awaitData(tip, data, id)
    local old = pending[tip]
    if old and old.id == id then
        old.data = data
        return
    end
    pending[tip] = { data = data, id = id }
    C_Item.RequestLoadItemDataByID(id)
end

function Tips.loaded(id, success)
    for tip, ticket in pairs(pending) do
        if ticket.id == id then
            if not tip:IsForbidden() and tip:IsShown() and tip:GetPrimaryTooltipData() == ticket.data then
                -- Keep the ticket during the rebuild. A still-missing hyperlink must
                -- not cause an immediate request/rebuild loop.
                if success then tip:RebuildFromTooltipInfo() end
            end
            pending[tip] = nil
        end
    end
end

local function render(tip, data)
    if tip:IsForbidden() or not readable(data) or not tip.GetPrimaryTooltipData
        or not tip.GetPrimaryTooltipInfo or not tip.GetProcessingTooltipInfo
        or tip:GetPrimaryTooltipData() ~= data or not tip.AddDoubleLine or drawn[tip] == data then return end
    local info = tip:GetPrimaryTooltipInfo()
    if not readable(info) or info.excludeLines or not accessible(data.id, data.guid, data.hyperlink)
        or not ns.integer(data.id) or data.id == 0 then return end
    if tip:GetProcessingTooltipInfo() ~= info then return end
    drawn[tip] = data
    local L, id = ns.L, data.id
    local link = data.guid and C_Item.GetItemLinkByGUID(data.guid)
    if not accessible(link) then return end
    link = link or data.hyperlink
    if not link and info.getterName == "GetHyperlink" and readable(info.getterArgs) then
        if not accessible(info.getterArgs[1]) then return end
        link = info.getterArgs[1]
    end
    local name, baseLink, _, _, _, _, _, _, _, _, vendor, _, _, bind = C_Item.GetItemInfo(link or id)
    if not accessible(name, vendor, bind) then return end
    if not name then
        tip:AddLine(L.itemPending, 0.72, 0.72, 0.72)
        awaitData(tip, data, id)
        return
    end
    if not link and info.getterName == "GetItemByID" and accessible(baseLink) then link = baseLink end
    local native, bound = nativeFacts(data)
    if vendor == nil or bind == nil then awaitData(tip, data, id) end
    local noValue, instanceBound, count = instanceFacts(info, id)
    local nativeStack = native and vendor and vendor > 0 and native > vendor and native % vendor == 0
        and (not count or native == vendor * count)
    if vendor and vendor > 0 and not noValue and (tip.isShopping or native == nil or nativeStack) then
        -- Some unsellable items have a nominal price in GetItemInfo. When
        -- context hides the native line, consult the client's item-only tooltip.
        local reference = native
        if reference == nil and noValue == false then reference = vendor end
        if reference == nil then
            local base = C_TooltipInfo.GetItemByID(id)
            if readable(base) then reference = nativeFacts(base) end
        end
        if reference and reference > 0 then priceLine(tip, L.vendor, vendor) end
    end
    local kinds = Enum.ItemBind
    if bind ~= kinds.None and bind ~= kinds.OnEquip and bind ~= kinds.OnUse then return end
    local market = ns.Scanner.market
    local house = market and market:match("([^/]+)$")
    tip:AddLine(house and L.houseHeader:format(L[house]) or L.auctions, 1, 0.82, 0)
    if bound or instanceBound then tip:AddLine(L.boundCopy, 0.72, 0.72, 0.72) end
    local snapshot = ns.Storage.get(market)
    if not snapshot then
        local message = not ns.Storage.db and L.schema or (not market and L.marketUnknown or L.noData)
        tip:AddLine(message, 0.8, 0.8, 0.8)
        return
    end
    local key, linkedID
    if snapshot.commodities and snapshot.commodities[id] then key, linkedID = tostring(id), id
    elseif link then key, linkedID = ns.Client.itemKey(link) end
    if not key or linkedID ~= id then
        tip:AddLine(L.variantUnknown, 0.8, 0.8, 0.8)
        if not C_Item.IsItemDataCachedByID(id) then awaitData(tip, data, id) end
        return
    end
    local row = snapshot.items[key]
    if row then
        if row.at then tip:AddLine(L.retained, 1, 0.82, 0) end
        if row.observed then tip:AddLine(L.observed, 1, 0.82, 0) end
        priceLine(tip, L.minimum, row.min)
        priceLine(tip, L.median, row.median)
        priceLine(tip, L.maximum, row.max)
        tip:AddLine(L.volume:format(ns.count(row.quantity, "oneUnit", "manyUnits"),
            ns.count(row.listings, "oneListing", "manyListings")), 0.8, 0.8, 0.8)
    else
        local uncertain = snapshot.catalogChecked == false or (snapshot.issues and snapshot.issues[id])
        tip:AddLine(uncertain and L.uncertainOffers or L.noOffers, 0.8, 0.8, 0.8)
    end
    tip:AddLine(L.lastScan:format(Tips.age(GetServerTime() - (row and row.at or snapshot.scannedAt))), 0.7, 0.7, 0.7)
end

function Tips.install()
    local item = Enum.TooltipDataType.Item
    TooltipDataProcessor.AddTooltipPreCall(item, function(tip, data)
        if not tip:IsForbidden() and readable(data) and tip.GetPrimaryTooltipData
            and tip.GetProcessingTooltipInfo and tip.GetPrimaryTooltipInfo and tip:GetPrimaryTooltipData() == data
            and tip:GetProcessingTooltipInfo() == tip:GetPrimaryTooltipInfo() then
            drawn[tip] = nil -- The native primary pass has just cleared the lines.
        end
    end)
    TooltipDataProcessor.AddTooltipPostCall(item, render)
end
