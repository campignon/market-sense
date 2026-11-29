local _, ns = ...
local Options = {}
ns.Options = Options

function Options.install(preferences)
    local panel = CreateFrame("Frame")
    panel:Hide()
    local L, refreshing = ns.L, false
    local function label(text, x, y, font)
        local line = panel:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
        line:SetPoint("TOPLEFT", x, y)
        line:SetText(text)
        return line
    end
    local function change(key, value)
        if not refreshing and ns.Storage.validPreference(key, value) and preferences[key] ~= value then
            preferences[key] = value
            ns.Tooltips.refresh()
        end
    end
    label("MarketSense", 16, -16, "GameFontNormalLarge")
    local enabled = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    enabled:SetPoint("TOPLEFT", 12, -48)
    label(L.showRecommendations, 48, -58)
    enabled:SetScript("OnClick", function(self) change("enabled", self:GetChecked()) end)

    label(L.minGain, 16, -104)
    local money = CreateFrame("Frame", nil, panel, "LargeMoneyInputFrameTemplate")
    money:SetSize(220, 33)
    money:SetPoint("TOPLEFT", 285, -94)
    money:SetOnValueChangedCallback(function() change("minGain", money:GetAmount()) end)

    local function numberBox(key, y)
        label(L[key], 16, y)
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetPoint("TOPLEFT", 290, y + 6)
        box:SetSize(100, 26)
        box:SetAutoFocus(false)
        box:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                local value = self:GetText():gsub(",", ".")
                change(key, tonumber(value))
            end
        end)
        box:SetScript("OnEditFocusLost", function(self) self:SetText(tostring(preferences[key])) end)
        box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        return box
    end
    local percent = numberBox("minPercent", -152)
    local hours = numberBox("maxAgeHours", -196)
    local help = label(L.thresholdHelp, 16, -244)
    help:SetPoint("TOPRIGHT", -16, -244)
    help:SetJustifyH("LEFT")

    function panel:OnRefresh()
        refreshing = true
        enabled:SetChecked(preferences.enabled)
        money:SetAmount(preferences.minGain)
        percent:SetText(tostring(preferences.minPercent))
        hours:SetText(tostring(preferences.maxAgeHours))
        refreshing = false
    end
    function panel:OnDefault()
        for key, value in pairs(ns.Storage.defaults) do preferences[key] = value end
        self:OnRefresh()
        ns.Tooltips.refresh()
    end
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -22)
    reset:SetSize(200, 24)
    reset:SetText(SETTINGS_DEFAULTS)
    reset:SetScript("OnClick", function() panel:OnDefault() end)
    panel:SetScript("OnShow", panel.OnRefresh)
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "MarketSense"))
end
