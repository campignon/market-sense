local _, ns = ...
local Identity = {}
ns.Identity = Identity

-- Fields are numbered starting at the item ID. Viewer level, specialization,
-- instance difficulty and per-copy IDs must not split identical goods.
function Identity.fromLink(link, itemLevel)
    if type(link) ~= "string" then return nil end
    local payload = link:match("|Hitem:([^|]+)|h") or link:match("^item:([^|]+)$")
    if not payload then return nil end
    local fields = {}
    for field in (payload .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = field
    end
    if not fields[1]:match("^%d+$") then return nil end
    local id = tonumber(fields[1])
    if not ns.integer(id) or id == 0 then return nil end
    local count = tonumber(fields[13] == "" and "0" or fields[13] or "0")
    if not ns.integer(count) or (count > 0 and count > #fields - 13) then return nil end
    local parts = { tostring(id) }
    if itemLevel then parts[#parts + 1] = "i=" .. itemLevel end
    for i = 2, 7 do -- Enchant, four socketed gems and the legacy suffix field.
        if fields[i] and fields[i] ~= "" and not fields[i]:match("^%-?%d+$") then return nil end
        local value = tonumber(fields[i])
        if value and value ~= 0 then parts[#parts + 1] = i .. "=" .. value end
    end
    if count > 0 then
        local bonuses = {}
        for i = 1, count do
            local bonus = tonumber(fields[13 + i])
            if not ns.integer(bonus) or bonus == 0 then return nil end
            bonuses[i] = bonus
        end
        table.sort(bonuses)
        parts[#parts + 1] = "b=" .. table.concat(bonuses, ",")
    end
    return table.concat(parts, "/"), id
end
