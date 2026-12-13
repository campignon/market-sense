-- Small in-process stand-ins for the WoW calls reached by the manifest.
-- All event delivery, clocks and server responses are explicit in the tests.
local function widget()
    local f = { scripts = {}, events = {}, shown = true }
    local function noop() end
    for _, method in ipairs({ "SetClampedToScreen", "SetBackdrop",
        "SetBackdropColor", "SetWidth", "SetJustifyH", "SetAutoFocus", "SetHitRectInsets",
        "SetStatusBarTexture", "SetStatusBarColor", "SetAllPoints", "SetColorTexture",
        "SetLooping", "SetDegrees", "SetDuration", "SetWordWrap", "SetHighlightTexture",
        "SetNumeric", "ClearFocus" }) do f[method] = noop end
    function f:SetWidth(w) self.w = w end
    function f:SetPoint(point, ...)
        self.points = self.points or {}
        self.points[point] = {...}
    end
    function f:ClearAllPoints() self.points = nil end
    function f:SetAtlas(atlas) self.atlas = atlas end
    function f:SetTexCoord(...) self.texCoord = {...} end
    function f:SetTexture(texture) self.texture = texture end
    function f:SetupMenu(callback) self.menu = callback end
    function f:SetVerticalScroll(offset)
        self.offset = offset
        if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self, offset) end
    end
    function f:GetVerticalScroll() return self.offset or 0 end
    function f:SetScrollChild(child) self.scrollChild = child end
    function f:SetSize(w, h) self.w, self.h = w, h end
    function f:SetHeight(h) self.h = h end
    function f:GetWidth() return self.w or 1600 end
    function f:GetHeight() return self.h or 900 end
    function f:GetEffectiveScale() return 1 end
    function f:GetRight() return 950 end
    function f:GetBottom() return 200 end
    function f:CreateFontString() return widget() end
    function f:CreateTexture() return widget() end
    function f:CreateAnimationGroup() return widget() end
    function f:CreateAnimation() return widget() end
    function f:Play() self.playing = true end
    function f:Stop() self.playing = false end
    function f:IsPlaying() return self.playing end
    function f:IsObjectType(kind) return kind == "Frame" end
    function f:SetTitle(title) self.title = title end
    function f:SetMinMaxValues(low, high) self.low, self.high = low, high end
    function f:SetValue(value) self.value = value end
    function f:SetScript(event, callback) self.scripts[event] = callback end
    function f:HookScript(event, callback)
        local prior = self.scripts[event]
        self.scripts[event] = function(...)
            if prior then prior(...) end
            callback(...)
        end
    end
    function f:RegisterEvent(event) self.events[event] = true end
    function f:UnregisterEvent(event) self.events[event] = nil end
    function f:SetText(text)
        self.text = text
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
    end
    function f:GetText() return self.text end
    function f:SetChecked(value) self.checked = value end
    function f:GetChecked() return self.checked end
    function f:SetAmount(amount)
        self.amount = amount
        if self.changed then self.changed() end
    end
    function f:GetAmount() return self.amount end
    function f:SetOnValueChangedCallback(callback) self.changed = callback end
    function f:GetStringHeight()
        local _, breaks = self.text:gsub("\n", "")
        return (breaks + 1) * 12
    end
    function f:SetEnabled(value) self.enabled = value end
    function f:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function f:SetShown(shown)
        if self.shown == shown then return end
        self.shown = shown
        local script = self.scripts[shown and "OnShow" or "OnHide"]
        if script then script(self) end
    end
    function f:Hide() self:SetShown(false) end
    function f:Show() self:SetShown(true) end
    return f
end

return function(locale, saved)
    local env = { ns = {}, calls = 0, browses = 0, buffer = {}, ready = true, rows = {}, items = {},
        loads = {}, now = 1700000000, uptime = 37, region = "EU", npc = "Alliance", faction = "Alliance",
        rules = {}, frames = {} }
    MarketSenseDB, MarketSenseLastHouse = saved, nil
    SlashCmdList = {}
    LibStub, strmatch = nil, string.match
    WOW_PROJECT_ID, WOW_PROJECT_CAMELOT, WOW_PROJECT_MAINLINE = 42, 42, 1
    Enum = { GameRule = { RPRuleset = 1, PvPRuleset = 2, HardcoreRuleset = 3 },
        ItemClass = { Weapon = 2, Armor = 4 }, ItemBind = { None = 0, OnAcquire = 1, OnEquip = 2, OnUse = 3, Quest = 4 },
        TooltipDataLineType = { SellPrice = 11, ItemBinding = 20, TradeTimeRemaining = 36 },
        TooltipDataItemBinding = { Soulbound = 3, BindOnEquip = 7, BindOnUse = 8, AccountUntilEquipped = 9 },
        TooltipDataType = { Item = 0 } }
    ITEM_SOULBOUND = "Soulbound"
    ITEM_CONJURED = locale == "frFR" and "Objet invoqué" or "Conjured Item"
    ITEM_BIND_QUEST = locale == "frFR" and "Objet de quête" or "Quest Item"
    ITEM_DURATION_SEC = locale == "frFR" and "Durée : %d sec" or "Duration: %d sec"
    ITEM_WRAPPED_BY = locale == "frFR" and "|cff00ff00<Cadeau de %s>|r" or "|cff00ff00<Gift from %s>|r"
    ITEM_SPELL_CHARGES = locale == "frFR" and "%d |4charge:charges;" or "%d |4Charge:Charges;"
    ITEM_SPELL_CHARGES_NONE = locale == "frFR" and "Pas de charges" or "No charges"
    SETTINGS_DEFAULTS = "Defaults"
    GetLocale = function() return locale or "enUS" end
    UnitLevel = function() return env.level or 42 end
    GetCurrentRegionName = function() return env.region end
    UnitExists = function() return not env.noNPC end
    UnitFactionGroup = function(unit)
        if unit == "npc" then return env.npc end
        return env.faction
    end
    C_GameRules = { IsGameRuleActive = function(rule) return env.rules[rule] or false end }
    C_SpellBook = {IsSpellKnown = function(id) return id == 13262 and env.enchanter == true end}
    C_TradeSkillUI = {GetProfessionInfoBySkillLineID = function(id)
        if id == 333 then return {skillLevel=env.enchantingRank} end
    end}
    GetTime = function() return env.uptime end
    GetServerTime = function() return math.floor(env.now) end
    debugprofilestop = function() return 0 end
    date, BreakUpLargeNumbers = os.date, tostring
    C_AuctionHouse = {
        ReplicateItems = function()
            env.calls = env.calls + 1
            if env.reject then error("rejected") end
            if env.onRequest then env.onRequest() end
        end,
        GetNumReplicateItems = function() return env.count or #env.buffer end,
        GetReplicateItemInfo = function(index)
            assert(index >= 0 and index < #env.buffer, "wrong replicate index")
            local row = env.buffer[index + 1]
            return nil, nil, row.qty, 1, nil, 1, nil, row.bid or 0, 0, row.buyout, 0, nil, nil, nil,
                nil, 0, row.id, not row.pending
        end,
        GetReplicateItemLink = function(index) return env.buffer[index + 1].link end,
        GetItemKeyInfo = function(key)
            local item = env.items[key.itemID]
            return item and {itemID=key.itemID, isCommodity = item.commodity == true}
        end,
        IsThrottledMessageSystemReady = function() return env.ready end,
        IsSellItemValid = function(_, displayError)
            assert(displayError == false)
            return not env.cannotAuction and not env.bagBound
                and not (env.accountBound or env.locked or env.questItem or env.hasLoot)
                and (env.durability == nil or env.durability == env.maxDurability)
        end,
        SendBrowseQuery = function() env.browses = env.browses + 1 end,
    }
    hooksecurefunc = function(object, name, hook)
        local original = object[name]
        object[name] = function(...) original(...) hook(...) end
    end
    local function lookup(link)
        local id = tonumber(link) or tonumber(link:match("item:(%d+)"))
        return env.items[id] or { vendor = 10, bind = 0 }, id
    end
    C_Item = {
        GetItemInfoInstant = function(link)
            local item, id = lookup(link)
            return id, nil, nil, nil, nil, item.class or 7
        end,
        GetDetailedItemLevelInfo = function(link)
            local item = lookup(link)
            return item.level, false, item.sparseLevel
        end,
        IsItemDataCachedByID = function(id) return not (lookup(id)).cold end,
        GetItemInfo = function(link)
            local item = lookup(link)
            if item.cold then return nil end
            return item.name or "item", "item:" .. select(2, lookup(link)), item.quality, item.level, nil,
                nil, nil, item.stack, nil, item.icon, item.vendor, item.class or 7, nil, item.bind
        end,
        RequestLoadItemDataByID = function(id) env.loads[id] = (env.loads[id] or 0) + 1 end,
        GetItemLinkByGUID = function() return env.guidLink end,
        GetItemGUID = function() return env.slotGUID end,
        DoesItemExist = function() return true end,
        GetItemID = function() return env.bagID or 42 end,
        IsBound = function() return env.bagBound or false end,
        IsBoundToAccountUntilEquip = function() return env.accountBound or false end,
        IsLocked = function() return env.locked or false end,
        GetStackCount = function() return env.stackCount or 1 end,
    }
    C_TooltipInfo = { GetItemByID = function(id)
        local item = lookup(id)
        if item.baseLines then return {lines=item.baseLines} end
        return { lines = item.refused and {} or { { type = 11, price = item.vendor } } }
    end }
    C_CurrencyInfo = { GetCoinTextureString = function(value) return ("[%d copper]"):format(value) end }
    GetInventoryItemDurability = function() return env.durability, env.maxDurability end
    C_Container = {
        GetContainerItemInfo = function()
            return { hasNoValue = env.noValue or false, itemID = env.bagID or 42, stackCount = env.stackCount or 1,
                isBound = env.bagBound or false, hasLoot = env.hasLoot or false }
        end,
        GetContainerItemDurability = function() return env.durability, env.maxDurability end,
        GetContainerItemQuestInfo = function() return {isQuestItem=env.questItem or false} end,
    }
    ItemLocation = {CreateFromBagAndSlot = function() return {} end, CreateFromEquipmentSlot = function() return {} end}
    TooltipDataProcessor = {
        AddTooltipPreCall = function(_, fn) env.pre = fn end,
        AddTooltipPostCall = function(_, fn) env.post = fn end,
    }
    UIParent, AuctionHouseFrame = widget(), widget()
    AuctionHouseFrame.Tabs = {widget(), widget(), widget()}
    function AuctionHouseFrame:SetDisplayMode(mode)
        self.displayMode = mode
        for i, button in ipairs(self.Tabs) do button.selected = mode[1] == i end
    end
    PanelTemplates_TabResize = function() end
    PanelTemplates_DeselectTab = function(button) button.selected = false end
    PanelTemplates_SelectTab = function(button) button.selected = true end
    CreateFrame = function(_, _, parent, template)
        local frame = widget()
        frame.parent, frame.template = parent, template
        table.insert(env.frames, frame)
        return frame
    end
    Settings = {
        RegisterCanvasLayoutCategory = function(panel, name) return {panel=panel, name=name} end,
        RegisterAddOnCategory = function(category) env.category = category end,
    }
    for line in io.lines("MarketSense/MarketSense.toc") do
        local path = line:match("^([^#].-%.lua)%s*$")
        if path then assert(loadfile("MarketSense/" .. path:gsub("\\", "/")))("MarketSense", env.ns) end
    end
    function env:event(name, ...)
        if AuctionHouseFrame then
            if name == "AUCTION_HOUSE_SHOW" and not self.houseOpen then
                AuctionHouseFrame:Show()
                AuctionHouseFrame:SetDisplayMode({1})
                self.houseOpen = true
            elseif name == "AUCTION_HOUSE_CLOSED" then
                self.houseOpen = false
                AuctionHouseFrame:Hide()
            end
        end
        for _, frame in ipairs(self.frames) do
            if frame.events[name] then frame.scripts.OnEvent(frame, name, ...) end
        end
    end
    function env:tick(dt)
        dt = dt or 0.3
        self.now = self.now + dt
        self.uptime = self.uptime + dt
        local callback = self.frames[1].scripts.OnUpdate
        if callback then callback(self.frames[1], dt) end
    end
    function env:begin()
        self:event("AUCTION_HOUSE_SHOW")
        self.ns.AuctionHouseTab.select()
        self.ns.Panel.frame.button.scripts.OnClick()
        assert(self.ns.Scanner.job, "scan did not start")
    end
    function env:deliver()
        self.buffer = self.rows
        self:event("REPLICATE_ITEM_LIST_UPDATE")
    end
    function env:reply()
        self:deliver()
        self:tick()
    end
    function env:drain()
        for _ = 1, 1000 do
            if not self.ns.Scanner.job then return end
            self:tick()
        end
        error("scan never terminated")
    end
    function env:tooltip(id, link, lines)
        local t = { lines = {}, shown = true, info = { getterName = "GetHyperlink" },
            data = { id = id, hyperlink = link, lines = lines or {} } }
        function t:IsForbidden() return false end
        function t:IsShown() return self.shown end
        function t:GetPrimaryTooltipData() return self.data end
        function t:GetPrimaryTooltipInfo() return self.info end
        function t:GetProcessingTooltipInfo() return self.info end
        function t:AddDoubleLine(label, value) self.lines[#self.lines + 1] = label .. " " .. value end
        function t:AddLine(label, r, g, b)
            self.lines[#self.lines + 1] = label
            self.colors[label] = {r,g,b}
        end
        function t:RebuildFromTooltipInfo()
            self.lines, self.colors = {}, {}
            env.pre(self, self.data)
            env.post(self, self.data)
        end
        function t:contains(text) return table.concat(self.lines, "\n"):find(text, 1, true) ~= nil end
        t:RebuildFromTooltipInfo()
        return t
    end
    env:event("ADDON_LOADED", "OtherAddon")
    env:event("ADDON_LOADED", "MarketSense")
    env:event("PLAYER_ENTERING_WORLD")
    return env
end
