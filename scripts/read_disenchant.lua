-- Development reader. Upstream modules only receive a private namespace and select.
local folder, maxLevel = arg[1], assert(tonumber(arg[2]))
local buddy = {IsForever = true}
for _, file in ipairs({"Materials.lua", "Uncommon.lua", "Rare.lua", "Epic.lua"}) do
    local input = assert(io.open(folder .. "/" .. file, "rb"))
    local source = input:read("*a")
    input:close()
    assert(source:byte(1) ~= 27, "expected Lua source")
    local env = {select = select}
    local chunk
    if setfenv then
        chunk = assert(loadstring(source, file))
        setfenv(chunk, env)
    else
        chunk = assert(load(source, file, "t", env))
    end
    chunk("DisenchantBuddy", buddy)
end

for _, family in ipairs({"UncommonWeapons", "UncommonArmor", "RareItem", "EpicItem"}) do
    local resolve = assert(buddy["GetMaterialsFor" .. family])
    for level = 1, maxLevel do
        local rows = resolve(level)
        local values = {}
        if rows then
            for i, row in ipairs(rows) do
                for k in pairs(row) do
                    assert(k == "itemId" or k == "probability" or k == "minQuantity" or k == "maxQuantity",
                        "unrecognized result field")
                end
                values[i] = table.concat({row.itemId or "?", assert(row.probability),
                    assert(row.minQuantity), assert(row.maxQuantity)}, ",")
            end
            for k in pairs(rows) do assert(type(k) == "number" and values[k], "invalid result array") end
        end
        print(family .. " " .. level .. " " .. (#values > 0 and table.concat(values, ";") or "-"))
    end
end
