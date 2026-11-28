-- Small in-process stand-ins for the WoW calls reached by the manifest.
-- All event delivery, clocks and server responses are explicit in the tests.
local function widget()
    local f = { scripts = {}, events = {}, shown = true }
    local function noop() end
    for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetClampedToScreen", "SetBackdrop",
        "SetBackdropColor", "SetWidth", "SetJustifyH" }) do f[method] = noop end
    function f:SetSize(w, h) self.w, self.h = w, h end
    function f:SetHeight(h) self.h = h end
    function f:GetWidth() return self.w or 1600 end
    function f:GetHeight() return self.h or 900 end
    function f:GetEffectiveScale() return 1 end
    function f:GetRight() return 950 end
    function f:GetBottom() return 200 end
    function f:CreateFontString() return widget() end
    function f:SetScript(event, callback) self.scripts[event] = callback end
    function f:RegisterEvent(event) self.events[event] = true end
    function f:UnregisterEvent(event) self.events[event] = nil end
    function f:SetText(text) self.text = text end
    function f:GetStringHeight()
        local _, breaks = self.text:gsub("\n", "")
        return (breaks + 1) * 12
    end
    function f:SetEnabled(value) self.enabled = value end
    function f:Hide() self.shown = false end
    function f:Show() self.shown = true end
    return f
end

return function(locale, saved)
    local env = { ns = {}, calls = 0, browses = 0, pages = 0, buffer = {}, ready = true, full = true, rows = {}, items = {},
        catalog = {}, loads = {}, now = 1700000000, uptime = 37, region = "EU", npc = "Alliance", faction = "Alliance",
        rules = {}, frames = {} }
    MarketSenseDB, MarketSenseLastHouse = saved, nil
    SlashCmdList = {}
    Enum = { GameRule = { RPRuleset = 1, PvPRuleset = 2, HardcoreRuleset = 3 },
        ItemClass = { Weapon = 2, Armor = 4 }, ItemBind = { None = 0, OnEquip = 2, OnUse = 3 },
        TooltipDataLineType = { SellPrice = 11, ItemBinding = 20 }, TooltipDataType = { Item = 0 } }
    ITEM_SOULBOUND = "Soulbound"
    GetLocale = function() return locale or "enUS" end
    GetCurrentRegionName = function() return env.region end
    UnitExists = function() return not env.noNPC end
    UnitFactionGroup = function(unit)
        if unit == "npc" then return env.npc end
        return env.faction
    end
    C_GameRules = { IsGameRuleActive = function(rule) return env.rules[rule] or false end }
    GetTime = function() return env.uptime end
    GetServerTime = function() return math.floor(env.now) end
    debugprofilestop = function() return 0 end
    date, BreakUpLargeNumbers = os.date, tostring
    C_AuctionHouse = {
        ReplicateItems = function()
            env.calls = env.calls + 1
            if env.reject then error("rejected") end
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
        SendBrowseQuery = function() env.browses = env.browses + 1 end,
        RequestMoreBrowseResults = function() env.pages = env.pages + 1 end,
        SendSearchQuery = function() end,
        HasFullBrowseResults = function() return env.full end,
        GetBrowseResults = function() return env.catalog end,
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
        GetDetailedItemLevelInfo = function(link) return (lookup(link)).level end,
        IsItemDataCachedByID = function(id) return not (lookup(id)).cold end,
        GetItemInfo = function(link)
            local item = lookup(link)
            if item.cold then return nil end
            return "item", "item:" .. select(2, lookup(link)), nil, nil, nil, nil, nil, nil, nil, nil,
                item.vendor, nil, nil, item.bind
        end,
        RequestLoadItemDataByID = function(id) env.loads[id] = (env.loads[id] or 0) + 1 end,
        GetItemLinkByGUID = function() return env.guidLink end,
    }
    C_TooltipInfo = { GetItemByID = function(id)
        local item = lookup(id)
        return { lines = item.refused and {} or { { type = 11, price = item.vendor } } }
    end }
    C_CurrencyInfo = { GetCoinTextureString = function(value) return ("[%d copper]"):format(value) end }
    C_Container = { GetContainerItemInfo = function()
        return { hasNoValue = env.noValue or false, itemID = 42, stackCount = 1, isBound = env.bagBound or false }
    end }
    TooltipDataProcessor = {
        AddTooltipPreCall = function(_, fn) env.pre = fn end,
        AddTooltipPostCall = function(_, fn) env.post = fn end,
    }
    UIParent, AuctionHouseFrame = widget(), widget()
    CreateFrame = function()
        local frame = widget()
        table.insert(env.frames, frame)
        return frame
    end
    for line in io.lines("MarketSense/MarketSense.toc") do
        local path = line:match("^([^#].-%.lua)%s*$")
        if path then assert(loadfile("MarketSense/" .. path:gsub("\\", "/")))("MarketSense", env.ns) end
    end
    function env:event(name, ...)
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
        self:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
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
        function t:AddLine(label) self.lines[#self.lines + 1] = label end
        function t:RebuildFromTooltipInfo()
            self.lines = {}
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
