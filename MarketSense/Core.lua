local _, ns = ...

function ns.finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

function ns.integer(value)
    return ns.finite(value) and value >= 0 and value == math.floor(value) and value <= 9007199254740991
end

function ns.number(value)
    return BreakUpLargeNumbers(value)
end

function ns.count(value, single, plural)
    return ns.number(value) .. " " .. ns.L[value == 1 and single or plural]
end
