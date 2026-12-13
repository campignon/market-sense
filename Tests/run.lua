-- Run from the repository root with a standalone Lua interpreter.
local ns = {}
local count = 0
local function loadModule(path)
    return assert(loadfile("MarketSense/" .. path .. ".lua"))("MarketSense", ns)
end
local function test(name, run)
    local ok, message = pcall(run)
    if not ok then error(name .. "\n" .. tostring(message), 0) end
    count = count + 1
    print("ok " .. count .. " - " .. name)
end
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
loadModule("Core")
loadModule("Pricing/Statistics")
loadModule("Pricing/Identity")
loadModule("Pricing/Recommendation")
loadModule("Data/DisenchantData")
loadModule("Pricing/Disenchant")
local suites = { "PricingSpec", "DisenchantSpec", "RecommendationSpec", "ScanSpec", "AuctionHouseTabSpec",
    "TooltipSpec", "FarmingSpec" }
for _, suite in ipairs(suites) do
    assert(loadfile("Tests/" .. suite .. ".lua"))(ns, test, equal, loadModule)
end
print(("%d tests passed (%s)"):format(count, _VERSION))
