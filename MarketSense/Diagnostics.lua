local _, ns = ...
local D = {lines={}, enabled=false}
ns.Diagnostics = D

function D.log(message)
    if not D.enabled then return end
    if #D.lines >= 32 then table.remove(D.lines, 1) end
    D.lines[#D.lines+1] = date("%Y-%m-%d %H:%M:%S", GetServerTime()) .. " " .. message
end

function D.event(job, name)
    if not D.enabled then return end
    if not job then
        if name == "REPLICATE_ITEM_LIST_UPDATE" and D.endedWait then
            D.log("unattributed replication event after "..D.endedWait)
            D.endedWait = nil
            if ns.Storage.db then ns.Storage.db.diagnostic = table.concat(D.lines,"\n") end
        end
        return
    end
    D.endedWait = nil
    if not job.firstEvents[name] then
        job.firstEvents[name] = true
        D.log("event="..name)
    end
end

function D.progress(job)
    if not D.enabled or job.phase == "waiting" or job.phase == "checkingResponse"
        or GetTime() < (job.nextLog or job.start+10) then return end
    job.nextLog = GetTime()+10
    D.log(("phase=%s read=%d/%d ids=%d pendingIDs=%d pendingRows=%d loads=%d events=%d"):format(
        job.phase, job.read, job.total or 0, job.ids, job.pendingIDs, job.pendingRows, job.loads, job.events))
end

function D.finish(job, result)
    if not D.enabled then return end
    D.endedWait = (job.phase == "waiting" or job.phase == "checkingResponse") and result or nil
    local fields = {"read","ids","invalid","deferred","auditRows","freshListings","missingIDs","pendingIDs","pendingRows","loads",
        "unresolved","stalledIDs","loadFailures","loadTimeouts","events","itemEvents","externalCalls"}
    local parts = {"result="..result, "phase="..job.phase, "market="..job.market,
        "request="..(job.origin or "?"), "total="..(job.total or "unknown"), "sentAt="..(job.sentAt or "none"),
        "firstEventAt="..(job.firstEventAt or "none"), "receipt="..(job.receivedAt or "none"),
        "waitLimit="..job.responseLimit.."s", "slowAfter="..job.slowAfter.."s", "localProbes="..(job.probes or 0)}
    if job.responseSeconds then parts[#parts+1] = ("dispatchToEvent=%.2fs"):format(job.responseSeconds) end
    if job.receipt then
        parts[#parts+1] = "bufferConfirmedAt="..job.receipt.confirmedAt
        parts[#parts+1] = "observedCaller="..job.receipt.origin
    end
    if job.houseError then parts[#parts+1] = "globalHouseError="..job.houseError end
    for _, key in ipairs(fields) do parts[#parts+1] = key.."="..(job[key] or 0) end
    parts[#parts+1] = "sharedRows="..(job.deferred-(job.missingIDs or job.pendingIDs))
    for key, n in pairs(job.missing) do parts[#parts+1] = "missing."..key.."="..n end
    for key, seconds in pairs(job.times) do parts[#parts+1] = ("%s=%.2fs"):format(key,seconds) end
    parts[#parts+1] = ("elapsed=%.2fs"):format(GetTime()-job.start)
    if #job.issueExamples > 0 then parts[#parts+1] = "issues "..table.concat(job.issueExamples,",") end
    if job.error then parts[#parts+1] = "error="..tostring(job.error):sub(1,160) end
    D.log(table.concat(parts," "))
    if ns.Storage.db then ns.Storage.db.diagnostic = table.concat(D.lines,"\n") end
end

function D.install()
    SLASH_MARKETSENSE1 = "/marketsense"
    SlashCmdList.MARKETSENSE = function(command)
        command = command:lower():match("^%s*(.-)%s*$")
        if command == "debug" then
            D.enabled = not D.enabled
            D.log("diagnostics enabled")
            print("MarketSense · "..(D.enabled and ns.L.debugOn or ns.L.debugOff))
        elseif command == "report" then
            local report = #D.lines > 0 and table.concat(D.lines,"\n") or (ns.Storage.db and ns.Storage.db.diagnostic)
            print(report or ns.L.noReport)
        elseif command == "" then
            if not ns.AuctionHouseTab.select() then print(ns.L.closed) end
        else
            print("/marketsense debug  |  /marketsense report")
        end
    end
end
