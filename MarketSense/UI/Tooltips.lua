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
    if not readable(data.lines) then return end
    for _, line in ipairs(data.lines) do
        if not readable(line) or not accessible(line.type, line.price, line.leftText) then return end
        if line.type == Enum.TooltipDataLineType.SellPrice then
            if not ns.integer(line.price) then return end
            sellPrice = line.price
        end
        if line.type == Enum.TooltipDataLineType.ItemBinding and line.leftText
            and (line.leftText == ITEM_SOULBOUND or line.leftText == ITEM_ACCOUNTBOUND
                or line.leftText == ITEM_BNETACCOUNTBOUND) then bound = true end
    end
    return sellPrice, bound, true
end

local function contextualStack(info, id)
    if not readable(info.getterArgs) then return {} end
    local getter = info.getterName
    local source, slot, quest = info.getterArgs[1], info.getterArgs[2], info.getterArgs[3]
    if not accessible(source, slot, quest) then return end
    local count, itemID, link, _
    if getter == "GetLootItem" then
        count = select(3, GetLootSlotInfo(source))
        link = GetLootSlotLink(source)
    elseif getter == "GetLootRollItem" then
        count = select(3, GetLootRollItemInfo(source))
        link = GetLootRollItemLink(source)
    elseif getter == "GetQuestItem" then
        _, _, count, _, _, itemID = GetQuestItemInfo(source, slot)
    elseif getter == "GetQuestLogItem" and (source == "choice" or source == "reward") then
        local read = source == "choice" and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
        _, _, count, _, _, itemID = read(slot, quest)
    elseif getter == "GetInboxItem" then
        _, itemID, _, count = GetInboxItem(source, slot or 1)
    elseif getter == "GetSendMailItem" then
        _, itemID, _, count = GetSendMailItem(source)
    end
    if not accessible(link, itemID, count) then return end
    if link then itemID = C_Item.GetItemInfoInstant(link) end
    if not accessible(itemID) or (itemID and itemID ~= id) then return end
    return {count=itemID and count}
end

-- Charges in the native tooltip are localized, including Blizzard's singular/plural escape.
local function chargeLine(text)
    if text == ITEM_SPELL_CHARGES_NONE then return true end
    local count = tonumber(text:match("%d+"))
    if not count then return false end
    local formatted = ITEM_SPELL_CHARGES:format(count)
    return text == formatted or text == formatted:gsub("|4([^:;]*):([^;]*);", count == 1 and "%1" or "%2")
end

local function saleDetails(lines)
    if not readable(lines) or not readable(lines[1]) then return end
    local charges
    local durationPrefix = ITEM_DURATION_SEC and ITEM_DURATION_SEC:match("^(.+)%%")
    local giftPrefix = ITEM_WRAPPED_BY and ITEM_WRAPPED_BY:match("(<[^%%]+)%%s")
    if not durationPrefix or not ITEM_SPELL_CHARGES or not ITEM_SPELL_CHARGES_NONE then return end
    for _, line in ipairs(lines) do
        if not readable(line) or not accessible(line.type, line.leftText, line.bonding) then return end
        if line.type == Enum.TooltipDataLineType.TradeTimeRemaining then return false end
        if line.type == Enum.TooltipDataLineType.ItemBinding and line.bonding ~= nil then
            local kind = Enum.TooltipDataItemBinding
            if line.bonding ~= kind.BindOnEquip and line.bonding ~= kind.BindOnUse then return false end
        end
        local text = line.leftText
        if text then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if text == ITEM_CONJURED or text == ITEM_BIND_QUEST
                or text:sub(1, #durationPrefix) == durationPrefix
                or (giftPrefix and text:find(giftPrefix, 1, true)) then return false end
            if chargeLine(text) then charges = (charges or "") .. "\n" .. text end
        end
    end
    return true, charges
end

local function isWorn(bagItem, source, slot)
    local current, maximum
    if bagItem then
        current, maximum = C_Container.GetContainerItemDurability(source, slot)
    elseif GetInventoryItemDurability then
        current, maximum = GetInventoryItemDurability(slot)
    else
        return
    end
    if not accessible(current, maximum) then return end
    if current == nil and maximum == nil then return false end -- No durability on this item.
    if not ns.integer(current) or not ns.integer(maximum) or current > maximum then return end
    return current < maximum
end

-- IsSellItemValid also rejects worn gear. Inspect other restrictions on this copy
-- before treating repair as a prerequisite to posting it.
local function auctionAfterRepair(location, bagItem, source, slot, data)
    local bound = C_Item.IsBound(location)
    local accountBound, locked = C_Item.IsBoundToAccountUntilEquip(location), C_Item.IsLocked(location)
    if not accessible(bound, accountBound, locked) or bound == nil or accountBound == nil or locked == nil then return end
    if bound or accountBound or locked then return false end
    if bagItem then
        local quest = C_Container.GetContainerItemQuestInfo(source, slot)
        if not readable(quest) or not accessible(quest.isQuestItem, bagItem.hasLoot)
            or quest.isQuestItem == nil or bagItem.hasLoot == nil then return end
        if quest.isQuestItem or bagItem.hasLoot then return false end
    end
    local ordinary, charges = saleDetails(data.lines)
    if not ordinary then return ordinary end
    local base = C_TooltipInfo.GetItemByID(data.id)
    if not readable(base) then return end
    local permitted, fullCharges = saleDetails(base.lines)
    return permitted and charges == fullCharges
end

-- A missing or recycled inventory slot cannot describe the hovered copy.
local function instanceFacts(info, id, data, checkWear)
    if info.getterName ~= "GetBagItem" and info.getterName ~= "GetInventoryItem" then return contextualStack(info, id) end
    if not readable(info.getterArgs) then return end
    local source, slot = info.getterArgs[1], info.getterArgs[2]
    if not accessible(source, slot) then return end
    local location, noValue, bound, count, bagItem
    if info.getterName == "GetBagItem" then
        local item = C_Container.GetContainerItemInfo(source, slot)
        if not readable(item) or not accessible(item.itemID, item.hasNoValue, item.isBound, item.stackCount)
            or item.itemID ~= id then return end
        noValue, bound, count = item.hasNoValue, item.isBound, item.stackCount
        bagItem = item
        location = ItemLocation:CreateFromBagAndSlot(source, slot)
    elseif source == "player" and ns.integer(slot) then
        location = ItemLocation:CreateFromEquipmentSlot(slot)
        if not C_Item.DoesItemExist(location) then return end
        local equipped = C_Item.GetItemID(location)
        if not accessible(equipped) or equipped ~= id then return end
        bound, count = C_Item.IsBound(location), C_Item.GetStackCount(location)
    else
        return {}
    end
    if not accessible(bound, count) then return end
    local copy = {noValue=noValue, bound=bound, count=count}
    if C_AuctionHouse and C_AuctionHouse.IsSellItemValid then
        local auctionable = C_AuctionHouse.IsSellItemValid(location, false)
        if not accessible(auctionable) or type(auctionable) ~= "boolean" then return end
        copy.auctionable = auctionable
    end
    if not checkWear or bound ~= false then return copy end
    local worn = isWorn(bagItem, source, slot)
    if worn == false then return copy end
    if data.guid then
        local guid = C_Item.GetItemGUID(location)
        if not accessible(guid) or guid ~= data.guid then
            copy.unknownAuction = true
            return copy
        end
    end
    if copy.auctionable ~= true then
        copy.auctionable = worn and auctionAfterRepair(location, bagItem, source, slot, data)
        copy.unknownAuction = copy.auctionable == nil
        if not copy.auctionable then return copy end
    end
    -- An empty quote leaves repair cost unknown. A generic item has no repair quote.
    copy.repair = {}
    if worn and accessible(data.repairCost) and ns.integer(data.repairCost) then
        copy.repair.cost = data.repairCost
    end
    return copy
end

local function vendorPrice(id, nominal, native, copy)
    if copy.noValue then return 0 end
    if not ns.integer(nominal) then return end
    if native then
        -- A native sell line can describe the stack or a damaged single copy.
        if nominal > 0 and native > nominal and native % nominal == 0
            and (not copy.count or native == nominal * copy.count) then
            return nominal, true
        end
        if native ~= nominal and copy.count and copy.count > 1 then return end
        return native
    end
    if nominal == 0 or copy.noValue == false then return nominal end
    -- An item with a nominal price can still be refused by the merchant.
    local base = C_TooltipInfo.GetItemByID(id)
    if not readable(base) then return end
    local reference, _, known = nativeFacts(base)
    if known then return reference and reference > 0 and nominal or 0 end
end

local function awaitData(tip, data, id)
    local requests = pending[tip] or {}
    pending[tip] = requests
    local outstanding = requests[id]
    requests[id] = data
    if not outstanding then C_Item.RequestLoadItemDataByID(id) end
end

function Tips.refresh()
    for tip, data in pairs(drawn) do
        if not tip:IsForbidden() and tip:IsShown() and tip:GetPrimaryTooltipData() == data then
            tip:RebuildFromTooltipInfo()
        end
    end
end

function Tips.loaded(id, success)
    for tip, requests in pairs(pending) do
        if requests[id] then
            if not tip:IsForbidden() and tip:IsShown() and tip:GetPrimaryTooltipData() == requests[id] then
                -- Keep the ticket during the rebuild. A still-missing hyperlink must
                -- not cause an immediate request/rebuild loop.
                if success then tip:RebuildFromTooltipInfo() end
            end
            requests[id] = nil
            if not next(requests) then pending[tip] = nil end
        end
    end
end

local function scanAgeLine(tip, age, label)
    if age >= 0 then tip:AddLine(label:format(Tips.age(age)), 0.75, 0.75, 0.75) end
end

local function marketPrices(tip, id, link, data, bound, market, house, exactVariant)
    local L = ns.L
    tip:AddLine(" ")
    tip:AddLine(house and L.houseHeader:format(L[house]) or L.auctions, 1, 0.82, 0)
    if bound then tip:AddLine(L.boundCopy, 0.72, 0.72, 0.72) end
    local snapshot = ns.Storage.get(market)
    if not snapshot then
        local message = not ns.Storage.db and L.schema or (not market and L.marketUnknown or L.noData)
        tip:AddLine(message, 0.8, 0.8, 0.8)
        return
    end
    local key, linkedID, equipment
    if snapshot.commodities and snapshot.commodities[id] then key, linkedID = tostring(id), id
    elseif link then key, linkedID, equipment = ns.Client.itemKey(link) end
    local all = snapshot.allVariants and snapshot.allVariants[id]
    if not key or linkedID ~= id then
        tip:AddLine(L.variantUnknown, 0.8, 0.8, 0.8)
        if not C_Item.IsItemDataCachedByID(id) then awaitData(tip, data, id) end
        if not all or (linkedID and linkedID ~= id) then return end
    end
    local row = snapshot.items[key]
    local now = GetServerTime()
    local age = now - (row and row.at or snapshot.scannedAt)
    local allAge = all and now - (all.at or snapshot.scannedAt)
    local showAll = all and (not row or row.listings ~= all.listings or age ~= allAge)
    if row then priceLine(tip, showAll and L.minimumVariant or L.minimum, row.min) end
    if showAll then priceLine(tip, L.minimumAll, all.min) end
    if row then
        priceLine(tip, L.median, row.median)
        priceLine(tip, L.maximum, row.max)
        local volume = ns.count(row.listings, "oneListing", "manyListings")
        if showAll and age == allAge then volume = L.variantListings:format(volume, ns.number(all.listings)) end
        if not equipment or row.quantity ~= row.listings then
            volume = L.volume:format(ns.count(row.quantity, "oneUnit", "manyUnits"), volume)
        end
        tip:AddLine(volume, 0.75, 0.75, 0.75)
    elseif showAll then
        tip:AddLine(L.allListings:format(ns.count(all.listings, "oneListing", "manyListings")), 0.75, 0.75, 0.75)
    elseif key then
        tip:AddLine(L.noOffers, 0.8, 0.8, 0.8)
    end
    if row and all and age ~= allAge then
        scanAgeLine(tip, age, L.lastScanVariant)
        tip:AddLine(L.allListings:format(ns.count(all.listings, "oneListing", "manyListings")), 0.75, 0.75, 0.75)
        scanAgeLine(tip, allAge, L.lastScanAll)
    else
        scanAgeLine(tip, allAge or age, L.lastScan)
    end
    if not exactVariant and (equipment or all) then return all, allAge end
    return row, age
end

local function canDisenchant(skill)
    if not C_SpellBook or not C_SpellBook.IsSpellKnown then return end
    local known = C_SpellBook.IsSpellKnown(13262)
    if not accessible(known) or known ~= true then return end
    if skill == 0 then return true end
    if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
        local profession = C_TradeSkillUI.GetProfessionInfoBySkillLineID(333)
        if readable(profession) and accessible(profession.skillLevel) and ns.integer(profession.skillLevel) then
            return profession.skillLevel >= skill
        end
    end
end

local function materialLines(tip, data, rows, minimums, value, count)
    local labels, ready = {}, true
    for i, row in ipairs(rows) do
        local name, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(row[1])
        if not accessible(name, icon) then
            ready = false
        elseif name and icon then
            local amount = row[3] == row[4] and row[3] or (row[3] .. "–" .. row[4])
            labels[i] = ("|T%s:0|t %s × %s"):format(icon, amount, name)
        else
            ready = false
            awaitData(tip, data, row[1])
        end
    end
    if not ready then return end
    local L = ns.L
    tip:AddLine(" ")
    tip:AddLine(L.disenchanting, 1, 0.82, 0)
    tip:AddDoubleLine(L.chanceMaterial, L.minUnitBuyout, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
    for i, label in ipairs(labels) do
        local chance = tostring(rows[i][2])
        if GetLocale() == "frFR" then chance = chance:gsub("%.", ",") end
        local price = minimums[i] and Tips.money(minimums[i]) or ""
        tip:AddDoubleLine(L.chance:format(chance) .. "  " .. label, price, 0.9, 0.9, 0.9, 1, 1, 1)
    end
    if value then
        tip:AddLine(" ")
        priceLine(tip, count and count > 1 and L.netQuantity:format(ns.number(count)) or L.netValue, value)
    end
end

local function disenchantInfo(tip, data, link, class, quality, preferences, market, house, count)
    if not preferences.showDisenchant and not (preferences.enabled and preferences.recommendDisenchant) then return end
    if not accessible(class, quality) then return end
    if class == nil then
        awaitData(tip, data, data.id)
        return
    end
    if class ~= 2 and class ~= 4 then return end
    local _, _, level = C_Item.GetDetailedItemLevelInfo(link or data.id)
    if not accessible(level) then return end
    if level == nil or quality == nil then
        awaitData(tip, data, data.id)
        return
    end
    local rows, skill = ns.Disenchant.resolve(data.id, class, quality, level)
    if not rows then return end
    local value, minimums = ns.Disenchant.value(rows, ns.Storage.get(market), GetServerTime(), preferences.maxAgeHours, house, count)
    if preferences.showDisenchant then materialLines(tip, data, rows, minimums, value, count) end
    if value and preferences.enabled and preferences.recommendDisenchant then return canDisenchant(skill), value end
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
    if link then
        local linkedID = C_Item.GetItemInfoInstant(link)
        if not accessible(linkedID) or (linkedID and linkedID ~= id) then return end
    end
    local name, baseLink, quality, _, _, _, _, _, _, _, vendor, class, _, bind = C_Item.GetItemInfo(link or id)
    if not accessible(name, vendor, bind) then return end
    if not name then
        tip:AddLine(L.itemPending, 0.72, 0.72, 0.72)
        awaitData(tip, data, id)
        return
    end
    if not link and info.getterName == "GetItemByID" and accessible(baseLink) then link = baseLink end
    local native, bound, linesKnown = nativeFacts(data)
    if vendor == nil or bind == nil then awaitData(tip, data, id) end
    local kinds = Enum.ItemBind
    local tradeableType = bind == kinds.None or bind == kinds.OnEquip or bind == kinds.OnUse
    local preferences = ns.Storage.db and ns.Storage.db.preferences or ns.Storage.defaults
    local checkWear = tradeableType and linesKnown and not bound and accessible(class)
        and (class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor)
    local copy = instanceFacts(info, id, data, checkWear)
    local unitVendor, nativeStack
    if copy then unitVendor, nativeStack = vendorPrice(id, vendor, native, copy) end
    if unitVendor and unitVendor > 0 and (tip.isShopping or native == nil or nativeStack) then
        priceLine(tip, L.vendor, unitVendor)
    end
    local market = ns.Scanner.market
    local house = market and market:match("([^/]+)$")
    local row, age
    if tradeableType then
        row, age = marketPrices(tip, id, link, data, bound or (copy and copy.bound), market, house, preferences.exactVariant)
        if copy and copy.repair and copy.repair.cost and copy.repair.cost > 0 then
            priceLine(tip, L.repairCost, copy.repair.cost)
        end
    end
    local count = copy and (copy.count or (nativeStack and native / unitVendor))
    local capable, net = disenchantInfo(tip, data, link, class, quality, preferences, market, house, count)
    if not copy or copy.unknownAuction or not ns.Storage.db or not linesKnown then return end
    local tradeable = tradeableType and not bound and not copy.bound and copy.auctionable ~= false
    local boundType = bind ~= nil and (bind == kinds.OnAcquire or bind == kinds.Quest or bind == kinds.ToWoWAccount
        or bind == kinds.ToBnetAccount or bind == kinds.ToBnetAccountUntilEquipped)
    if not tradeableType and not boundType and not (bound or copy.bound or copy.auctionable == false) then return end
    local result = ns.Recommendation.choose(preferences, tradeable, unitVendor, count, row, age, house, capable, net, copy.repair)
    if not result then return end
    tip:AddLine(" ")
    if result == "auction" then tip:AddLine(L.auction, 0, 1, 0)
    elseif result == "merchant" then tip:AddLine(L.merchant, 1, 0.82, 0)
    elseif result == "disenchant" then tip:AddLine(L.disenchant, 0.64, 0.21, 0.93) end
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
