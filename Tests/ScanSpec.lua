local _, test, eq = ...
local fixture = dofile("Tests/ClientFixture.lua")
local function row(id, price, qty, link)
    return {id=id, qty=qty or 1, buyout=price, link=link or "item:"..id}
end
local function current(e) return e.ns.Storage.get(e.ns.Scanner.market) end
local function finish(e) e:reply() e:drain() end
local function seed()
    local e = fixture()
    e.rows={row(42,12,3),row(43,0,2)}
    e:begin()
    finish(e)
    eq(e.ns.Scanner.result, "success")
    return e, current(e)
end
local function again(e)
    e:tick(901)
    assert(e.ns.Scanner.start())
end

test("timely and slow replies use the dispatch clock, including an event queued before expiry", function()
    for _, delay in ipairs({1,119,121,180,899}) do
        local e=fixture()
        e:begin()
        e:tick(delay)
        assert(e.ns.Scanner.job)
        e.rows={row(8,24,3)}
        local at=GetServerTime()
        e:deliver()
        e:tick(3)
        e:drain()
        eq(e.ns.Scanner.result,"success") eq(e.calls,1)
        eq(current(e).scannedAt,at) eq(current(e).items["8"].median,8)
    end
end)

test("an event inside dispatch is armed before the call and duplicate signals start one reader", function()
    local e=fixture()
    e.rows={row(6,16)}
    e.onRequest=function() e:deliver() e:deliver() end
    local readers, run = 0, e.ns.Reader.run
    e.ns.Reader.run=function(job) readers=readers+1 run(job) end
    e:begin() e:drain()
    eq(readers,1) eq(e.calls,1) eq(current(e).listings,1)
end)

test("closing inside dispatch keeps the interruption and guard without arming another wait", function()
    local e=fixture()
    e:event("AUCTION_HOUSE_SHOW")
    e.onRequest=function() e:event("AUCTION_HOUSE_CLOSED") end
    eq(e.ns.Scanner.start(),false)
    eq(e.ns.Scanner.result,"interrupted") eq(e.ns.Scanner.resultPhase,"dispatching")
    e:event("AUCTION_HOUSE_SHOW") e:deliver() e:tick()
    eq(e.ns.Scanner.job,nil) eq(e.ns.Scanner.blocker(),"pendingGuard") eq(e.calls,1)
end)

test("a new external generation at expiry cannot extend an older manual job", function()
    local e=fixture()
    e:begin()
    e.now,e.uptime=e.now+901,e.uptime+901
    C_AuctionHouse.ReplicateItems()
    e:tick()
    eq(e.ns.Scanner.result,"noResponse") eq(e.ns.Scanner.readyStatus(),"joinReady")
    assert(e.ns.Scanner.start())
    e.rows={row(72,3)}
    finish(e) eq(e.calls,2) eq(current(e).items["72"].median,3)
end)

test("a notified buffer can become readable later without a second event or dispatch", function()
    local e=fixture()
    e:begin()
    e:event("REPLICATE_ITEM_LIST_UPDATE") e:tick()
    eq(e.ns.Scanner.job.phase,"checkingResponse")
    e.buffer={row(8,24,3)}
    e:tick(1) e:drain()
    eq(e.calls,1) eq(current(e).items["8"].median,8)
    local silent=fixture()
    silent:begin()
    silent.buffer={row(42,1)}
    silent:tick(900)
    eq(silent.ns.Scanner.result,"noResponse") eq(current(silent),nil)
end)

test("a cold baseline sample permits independent evidence at another index", function()
    local e=fixture()
    e.buffer={{qty=1,buyout=20},row(7,15)}
    e:begin()
    e.rows={row(6,20),row(7,18)}
    finish(e)
    eq(e.ns.Scanner.result,"success") eq(current(e).items["7"].median,18)
end)

test("immediate, late and locally rechecked buffers retain the same V0.4.0 financial aggregates", function()
    for _,delivery in ipairs({"immediate","late","probe"}) do
        local e=fixture()
        e.items[7],e.items[8]={class=4,level=20},{commodity=true}
        local a,b="item:7::::::::::::1:101","item:7::::::::::::1:102"
        e.rows={row(7,101,2,a),row(7,30,1,a),row(7,80,2,b),row(7,0,1,b),
            row(8,30,3),row(8,100,5)}
        e:begin()
        if delivery=="late" then e:tick(180) end
        if delivery=="probe" then
            e:event("REPLICATE_ITEM_LIST_UPDATE") e:tick()
            e.buffer=e.rows
            e:tick(2) e:drain()
        else
            finish(e)
        end
        local s=current(e)
        eq(s.itemCount,2) eq(s.listings,5)
        local expected={
            ["7/i=20/b=101"]={30,50.5,50.5,3,2},
            ["7/i=20/b=102"]={40,40,40,2,1},
            ["8"]={10,20,20,8,2},
        }
        for key, values in pairs(expected) do
            for i, field in ipairs({"min","median","max","quantity","listings"}) do
                eq(s.items[key][field],values[i])
            end
        end
        eq(s.allVariants[7].min,30) eq(s.allVariants[7].listings,3)
        eq(e.calls,1) eq(e.browses,0)
    end
end)

test("a failed or interrupted visit cannot adopt a late response on a new character", function()
    local e, old=seed()
    again(e)
    e:event("AUCTION_HOUSE_CLOSED")
    e.rows={row(12,5)} e:deliver()
    local retry=fixture(nil,MarketSenseDB)
    retry.now=e.now+80
    retry.npc="Horde"
    retry:event("AUCTION_HOUSE_SHOW")
    retry.rows=e.rows
    retry:reply()
    local why,left=retry.ns.Scanner.blocker()
    eq(why,"pendingGuard") eq(left,820)
    eq(current(retry),nil) eq(retry.ns.Storage.get("EU/Normal/Alliance"),old)
    retry:tick(left)
    assert(retry.ns.Scanner.start())
    retry.rows={row(77,8)} finish(retry)
    eq(current(retry).items["12"],nil) eq(retry.calls,1)
end)

test("closing the house drops staged work at each suspendable phase", function()
    for _, phase in ipairs({"waiting","checkingResponse","reading","loading","auditing","calculating","publishing"}) do
        local e, old=seed()
        again(e)
        if phase == "checkingResponse" then
            e:event("REPLICATE_ITEM_LIST_UPDATE") e:tick()
        elseif phase ~= "waiting" then
            e.rows={{id=6,qty=1,buyout=8},row(77,12)}
            local transition=e.ns.Scanner.phase
            e.ns.Scanner.phase=function(job, nextPhase)
                transition(job,nextPhase)
                if nextPhase==phase and coroutine.running() then coroutine.yield() end
            end
            if phase=="reading" then
                -- Force a real slice boundary during the initial index pass.
                for i=3,12000 do e.rows[i]=row(77,12) end
            end
            e:reply()
            if phase~="reading" and phase~="loading" then
                if phase=="auditing" then C_AuctionHouse.ReplicateItems() e:event("REPLICATE_ITEM_LIST_UPDATE") end
                e.rows[1].link="item:6"
                e:event("ITEM_DATA_LOAD_RESULT",6,true)
                for _=1,20 do
                    if e.ns.Scanner.job.phase==phase then break end
                    e:tick()
                end
            end
        end
        eq(e.ns.Scanner.job.phase,phase)
        e:event("AUCTION_HOUSE_CLOSED") e:deliver() e:tick(4)
        eq(e.ns.Scanner.result,"interrupted") eq(e.ns.Scanner.resultPhase,phase)
        eq(current(e),old)
    end
end)

test("a competing dispatch during publication cannot replace valid prices with unaudited rows", function()
    local e,old=seed()
    again(e)
    local transition=e.ns.Scanner.phase
    e.ns.Scanner.phase=function(job,phase)
        transition(job,phase)
        if phase=="publishing" then coroutine.yield() end
    end
    e.rows={row(42,50)}
    e:reply()
    C_AuctionHouse.ReplicateItems()
    e:event("REPLICATE_ITEM_LIST_UPDATE")
    e:drain()
    eq(e.ns.Scanner.result,"overlap") eq(current(e),old)
end)

test("installation, reload, idle events and opening the auction house never scan", function()
    for _, saved in ipairs({{}, {schemaVersion=1, markets={}, lastRequestAt=1700000000, lastManualRequestAt=1700000000}}) do
        local e = fixture("frFR",saved)
        e:event("AUCTION_HOUSE_SHOW")
        e:event("REPLICATE_ITEM_LIST_UPDATE")
        e:tick(400)
        eq(e.calls,0) eq(e.browses,0)
        e.ns.AuctionHouseTab.select()
        assert(e.ns.Panel.frame.button.enabled)
        e:event("AUCTION_HOUSE_CLOSED")
        local reload = fixture(nil,MarketSenseDB)
        reload:begin()
        eq(reload.calls,1)
        eq(reload.ns.Scanner.start(),false)
        eq(MarketSenseDB.lastResponseAt,nil)
        eq(MarketSenseDB.pendingAt,GetServerTime())
    end
end)

test("pending reload guard, fresh-receipt countdown and invalid wall timestamps", function()
    local e = fixture()
    e:begin()
    local reload = fixture("frFR",MarketSenseDB)
    reload.now, reload.uptime = reload.now+70,2
    reload:event("AUCTION_HOUSE_SHOW")
    local why, delay = reload.ns.Scanner.blocker()
    eq(why,"pendingGuard") eq(delay,830)
    reload:tick(830)
    eq(reload.ns.Scanner.blocker(),nil)
    eq(reload.calls,0)
    local good,s = seed()
    local r = fixture(nil,MarketSenseDB)
    r.now = s.scannedAt+60
    r:event("AUCTION_HOUSE_SHOW")
    why,delay = r.ns.Scanner.blocker()
    eq(why,"localCooldown") eq(delay,840)
    MarketSenseDB.lastResponseAt = r.now+5
    eq(r.ns.Scanner.blocker(),nil)
    eq(good.calls,1)
end)

test("external request before the manual click is joined without a second dispatch", function()
    local e = fixture()
    e:event("AUCTION_HOUSE_SHOW")
    C_AuctionHouse.ReplicateItems()
    e.rows={row(8,24,3)}
    e:begin()
    eq(e.calls,1)
    finish(e)
    eq(current(e).items["8"].median,8)
    eq(e.browses,0)
end)

test("witnessed external response is reusable only in the same visit at original time", function()
    local e = fixture()
    C_AuctionHouse.ReplicateItems() -- An earlier AUCTION_HOUSE_SHOW handler.
    e:event("AUCTION_HOUSE_SHOW")
    e.rows={row(9,90)}
    local at = GetServerTime()
    e:deliver() e:tick(1)
    eq(current(e),nil) eq(e.browses,0)
    e:tick(25)
    e:begin()
    e:tick() e:drain()
    eq(current(e).scannedAt,at)
    eq(e.calls,1)
    e:event("AUCTION_HOUSE_CLOSED") e:event("AUCTION_HOUSE_SHOW")
    eq(e.ns.Scanner.blocker(),"localCooldown")
end)

test("overlap during wait and cache-update storms during reading count each index once", function()
    local e = fixture()
    e:begin()
    C_AuctionHouse.ReplicateItems()
    e.rows={row(42,9,3),{id=42,qty=3,buyout=21}}
    e:deliver()
    for _=1,100 do e:event("REPLICATE_ITEM_LIST_UPDATE") end
    e:tick()
    eq(e.ns.Scanner.job.phase, "loading")
    C_AuctionHouse.ReplicateItems()
    for _=1,150 do e:event("REPLICATE_ITEM_LIST_UPDATE") end
    e.rows[2].link = "item:42"
    e:event("ITEM_DATA_LOAD_RESULT",42,true)
    e:drain()
    local r = current(e).items["42"]
    eq(r.listings,2) eq(r.quantity,6) eq(r.median,5)
    eq(e.calls,3) eq(e.browses,0)
end)

test("unchanged buffer and unsolicited cache updates never timestamp old observations", function()
    local e,old=seed()
    again(e)
    e:event("REPLICATE_ITEM_LIST_UPDATE") e:tick(1)
    eq(e.ns.Scanner.job.phase,"checkingResponse")
    e:tick(900)
    eq(e.ns.Scanner.result,"stale")
    eq(current(e),old)
    eq(MarketSenseDB.lastResponseAt,old.scannedAt)
    eq(e.ns.Scanner.blocker(),nil)
end)

test("no response, native call errors, channel availability and explicit disable are distinct", function()
    local e=fixture()
    e:event("AUCTION_HOUSE_SHOW")
    e.ready=false
    eq(e.ns.Scanner.blocker(),"channelBusy") eq(e.ns.Scanner.start(),false)
    e.ready=true
    e.reject=true
    eq(e.ns.Scanner.start(),false) eq(e.ns.Scanner.result,"requestError")
    eq(MarketSenseDB.pendingAt,nil)
    e.reject=false
    assert(e.ns.Scanner.start())
    e.now=e.now+1000
    e:tick(1) eq(e.ns.Scanner.job.phase,"waiting")
    e:tick(119) eq(e.ns.Scanner.job.slow,true)
    e:tick(780) eq(e.ns.Scanner.result,"noResponse")
    eq(e.ns.Scanner.blocker(),nil) eq(MarketSenseDB.lastResponseAt,nil)
    assert(e.ns.Scanner.start())
    e:event("AUCTION_HOUSE_DISABLED")
    eq(e.ns.Scanner.result,"apiDisabled") eq(e.ns.Scanner.blocker(),"apiDisabled")
    eq(e.calls,3)
end)

test("failure after receipt preserves the snapshot and permits manual local reprocessing", function()
    local e,old=seed()
    again(e)
    e.rows={row(8,60,2)}
    local original=C_AuctionHouse.GetReplicateItemLink
    C_AuctionHouse.GetReplicateItemLink=function() error("native read error") end
    e:reply()
    eq(e.ns.Scanner.result,"readError") eq(current(e),old)
    local at=MarketSenseDB.lastResponseAt
    eq(at,GetServerTime())
    C_AuctionHouse.GetReplicateItemLink=original
    e:tick(10) assert(e.ns.Scanner.start())
    e:tick() e:drain()
    eq(e.calls,2) eq(current(e).scannedAt,at) eq(current(e).items["8"].median,30)
end)

test("same-size buffer replacement, closing and market changes preserve published data", function()
    for _, mode in ipairs({"replace","close","market","read"}) do
        local e,old=seed()
        again(e)
        e.rows={row(10,8),{id=11,qty=1,buyout=20}} e:deliver() e:tick()
        if mode=="replace" then
            e.rows={row(10,7),row(11,20)} e:deliver()
        elseif mode=="close" then e:event("AUCTION_HOUSE_CLOSED")
        elseif mode=="market" then e.npc="Horde"
        else C_AuctionHouse.GetNumReplicateItems=function() error("native count failed") end end
        e:tick(2)
        local expected={replace="changed",close="interrupted",market="marketChanged",read="readError"}
        eq(e.ns.Scanner.result,expected[mode])
        eq(e.ns.Storage.get("EU/Normal/Alliance"),old)
    end
end)

test("commodities and bid-only lots need no link, class, vendor or completed item sheet", function()
    local e=fixture()
    e.items[5]={commodity=true}
    e.rows={{id=5,qty=20,buyout=41,pending=true},{id=8,qty=2,buyout=0,pending=true}}
    C_AuctionHouse.GetReplicateItemLink=function() error("unneeded link") end
    C_Item.GetItemInfoInstant=function() error("unneeded class") end
    C_Item.GetItemInfo=function() error("unneeded vendor") end
    e:begin() finish(e)
    local s=current(e)
    eq(s.listings,1) eq(s.itemCount,1) eq(s.items["5"].median,2.05)
    eq(next(e.loads),nil)
end)

test("deferred lots share tickets, accept reordered and duplicate item events, preserve variants", function()
    local e=fixture()
    e.items[7]={class=4,level=20,cold=true}
    e.items[8]={class=2,cold=true}
    e.rows={{id=7,qty=1,buyout=70},row(99,3),{id=7,qty=2,buyout=80},row(8,12)}
    e:begin() e:reply()
    local job=e.ns.Scanner.job
    eq(job.read,4) eq(job.pendingRows,3) eq(job.pendingIDs,2)
    eq(e.loads[7],1) eq(e.loads[8],1)
    e.items[8].level=13
    e:event("ITEM_DATA_LOAD_RESULT",8,true) e:tick()
    eq(job.pendingRows,2)
    e.rows[1].link="item:7::::::::::::1:12751"
    e.rows[3].link="item:7::::::::::::1:12752"
    e:event("ITEM_DATA_LOAD_RESULT",7,true) e:event("ITEM_DATA_LOAD_RESULT",7,true)
    e:drain()
    local s=current(e)
    eq(s.listings,4) eq(s.items["7/i=20/b=12752"].median,40)
    eq(s.items["7/i=20/b=12751"].median,70) eq(s.items["8/i=13"].median,12)
    eq(s.allVariants[7].min,40) eq(s.allVariants[7].listings,2)
    eq(s.allVariants[8].min,12) eq(s.allVariants[8].listings,1)
    eq(job.pendingRows,0) eq(job.loads,2)
end)

test("unresolved or invalid variants quarantine the entire ID and preserve earlier prices and date", function()
    for _,failure in ipairs({"timeout","rejected","invalid"}) do
        local e,old=seed()
        again(e)
        e.rows={row(42,3),{id=42,qty=2,buyout=10},row(55,1)}
        if failure=="invalid" then e.rows[2].link="item:82" end
        e:begin() e:reply()
        if failure=="rejected" then
            for _=1,2 do e:event("ITEM_DATA_LOAD_RESULT",42,false) e:tick() end
        end
        e:drain()
        local s=current(e)
        eq(e.ns.Scanner.result,"readIssues") eq(s.items["42"].median,4)
        eq(s.items["42"].at,old.scannedAt) eq(s.items["55"].median,1)
        eq(s.listings,1) eq(s.itemCount,1)
        assert((e.loads[42] or 0)<=2)
        assert(e:tooltip(42,"item:42"):contains("15 min ago"))
        eq(old.items["42"].at,nil)
        eq(e.ns.Storage.open(MarketSenseDB).markets[e.ns.Scanner.market],s)
    end
end)

test("unusable ID aborts staging and indexed data errors retain previous market",function()
    local e,old=seed()
    again(e)
    e.rows={{id=0,qty=2,buyout=3}}
    finish(e) eq(e.ns.Scanner.result,"invalidRows") eq(current(e),old)
end)

test("a smaller observation replaces prices, counts and date without a browse request",function()
    local e,old=seed()
    again(e)
    e.rows={row(42,10),row(7,14,2),row(8,24,3)}
    finish(e)
    local s=current(e)
    assert(s.scannedAt>old.scannedAt)
    eq(s.items["42"].at,nil)
    eq(s.items["42"].min,10) eq(s.items["42"].median,10) eq(s.items["42"].max,10)
    eq(s.items["42"].listings,1) eq(s.items["42"].quantity,1)
    eq(s.items["7"].median,7) eq(s.items["8"].median,8)
    eq(s.items["91"],nil) eq(e.browses,0)
    again(e)
    e.rows={row(8,100,5)}
    finish(e)
    eq(current(e).items["42"],nil) eq(current(e).items["8"].median,20)
end)

test("empty fresh response replace earlier data",function()
    local e,old=seed()
    again(e)
    e.rows={}
    finish(e)
    eq(current(e).itemCount,0) eq(e.ns.Scanner.result,"success")
    assert(current(e)~=old)
end)

test("equipment totals are replaced per market and a failed item keeps its whole prior observation", function()
    local e = fixture()
    e.items[77] = {class=2, level=30, bind=2, vendor=10}
    local a, b = "item:77::::::1", "item:77::::::2"
    e.rows = {row(77, 201, 2, a), row(77, 700, 1, b), row(77, 0, 1, b)}
    e:begin() finish(e)
    local first = current(e)
    eq(first.allVariants[77].min, 100.5) eq(first.allVariants[77].listings, 2)

    again(e)
    e.rows = {row(77, 2, 1, b), row(77, 7, 0, a), row(88, 100)}
    finish(e)
    local retained = current(e)
    eq(e.ns.Scanner.result, "readIssues")
    eq(retained.listings, 1)
    eq(retained.allVariants[77].min, 100.5) eq(retained.allVariants[77].listings, 2)
    eq(retained.allVariants[77].at, first.scannedAt)
    eq(retained.items["77/i=30/7=1"].at, first.scannedAt)
    eq(first.allVariants[77].at, nil)
    local tip = e:tooltip(77, b)
    assert(tip:contains("Last scan: 15 min ago") and not tip:contains("just now"))

    again(e)
    e.rows = {row(77, 701, 1, b)}
    finish(e)
    local fresh = current(e)
    eq(fresh.allVariants[77].min, 701) eq(fresh.allVariants[77].listings, 1)
    eq(fresh.allVariants[77].at, nil) eq(fresh.items["77/i=30/7=1"], nil)
    assert(not e:tooltip(77, b):contains("all variants"))
    assert(e:tooltip(77, a):contains("1 listing across all variants"))

    e.npc = "Horde"
    again(e)
    e.rows = {row(77, 11, 1, a)}
    finish(e)
    eq(current(e).allVariants[77].min, 11)
    eq(e.ns.Storage.get("EU/Normal/Alliance").allVariants[77].min, 701)
    again(e)
    e.rows = {row(88, 90)}
    finish(e)
    eq(current(e).allVariants[77], nil)
    eq(e.browses, 0)
end)

test("region, ruleset, neutral house and schema migration isolate observations",function()
    local e,old=seed()
    e:event("AUCTION_HOUSE_CLOSED")
    e.npc=nil e:event("AUCTION_HOUSE_SHOW") eq(e.ns.Scanner.market,"EU/Normal/Neutral")
    e:event("AUCTION_HOUSE_CLOSED") eq(e.ns.Scanner.market,"EU/Normal/Neutral")
    e.rules[1],e.rules[2],e.region,e.faction=true,true,"US","Horde"
    e:event("PLAYER_ENTERING_WORLD") eq(e.ns.Scanner.market,"US/RP-PvP/Horde")
    eq(current(e),nil)
    local saved={schemaVersion=1,markets={["EU/Normal/Alliance"]=old,bad={}},lastManualRequestAt=1}
    local reload=fixture(nil,saved)
    eq(saved.schemaVersion,2) eq(saved.markets.bad,nil) eq(current(reload),old)
    eq(saved.lastManualRequestAt,nil)
    local future={schemaVersion=8,extra=true}
    local f=fixture(nil,future)
    f:event("AUCTION_HOUSE_SHOW") eq(f.ns.Scanner.blocker(),"schema") eq(MarketSenseDB,future)
end)

test("diagnostics are opt-in, bounded and recoverable after reload",function()
    local e=fixture()
    e:begin() eq(MarketSenseDB.diagnostic,nil)
    e:tick(901)
    SlashCmdList.MARKETSENSE("debug")
    e.rows={row(3,6)}
    assert(e.ns.Scanner.start())
    e:deliver()
    for _=1,1000 do e:event("REPLICATE_ITEM_LIST_UPDATE") end
    e:tick() e:drain()
    local report=MarketSenseDB.diagnostic
    for _, fragment in ipairs({"ReplicateItems manual","evidence=changed-buffer","events=1001",
        "read=1","elapsed=","sentAt=","firstEventAt=","bufferConfirmedAt=","dispatchToEvent=",
        "waitLimit=900s","preparing=","dispatching=","waiting=","reading=","calculating=","publishing="}) do
        assert(report:find(fragment,1,true),fragment)
    end
    assert(#report<6000)
    local reload=fixture(nil,MarketSenseDB)
    eq(reload.ns.Diagnostics.enabled,false) eq(MarketSenseDB.diagnostic,report)
end)

test("reports distinguish a silent wait, a late notification, and a concurrent native error", function()
    local e=fixture()
    SlashCmdList.MARKETSENSE("debug")
    e:begin()
    e:event("AUCTION_HOUSE_SHOW_ERROR",13)
    e:tick(900)
    eq(e.ns.Scanner.result,"noResponse")
    local report=MarketSenseDB.diagnostic
    for _,field in ipairs({"phase=waiting","total=unknown","firstEventAt=none","globalHouseError=13"}) do
        assert(report:find(field,1,true))
    end
    e.rows={row(4,42)}
    e:reply()
    assert(MarketSenseDB.diagnostic:find("unattributed replication event after noResponse",1,true))
    eq(current(e),nil)
    assert(e.ns.Scanner.start())
    e:event("AUCTION_HOUSE_SHOW_ERROR",13)
    e.rows={row(7,28)} finish(e)
    eq(e.ns.Scanner.result,"success") eq(e.calls,2)
    local expired=fixture()
    expired:begin()
    expired.now, expired.uptime=expired.now+901, expired.uptime+901
    expired.rows={row(6,11)} expired:reply()
    eq(expired.ns.Scanner.result,"lateResponse") eq(current(expired),nil)
end)

test("an interrupted call and a second addon in a new visit remain unattributed", function()
    local e=fixture()
    e:begin() e:event("AUCTION_HOUSE_CLOSED")
    e:event("AUCTION_HOUSE_SHOW")
    C_AuctionHouse.ReplicateItems()
    e.rows={row(66,32)} e:reply()
    eq(e.ns.Scanner.blocker(),"pendingGuard") eq(e.ns.Scanner.start(),false)
    eq(e.calls,2) eq(current(e),nil)
    e:tick(901)
    assert(e.ns.Scanner.start())
    e.rows={row(67,41)} finish(e)
    eq(current(e).items["66"],nil) eq(current(e).items["67"].median,41)
end)

test("300k and 500k lots with a hot item, many IDs and late missing variants",function()
    for _, size in ipairs({300000,500000}) do
        local e=fixture()
        local common=row(42,5,2)
        e.items[42]={commodity=true}
        local bulk=size-1001
        for i=1,bulk do e.rows[i]=common end
        for i=1,1000 do
            local id=1000+i
            e.rows[bulk+i]=row(id,i)
        end
        e.rows[size]={id=7,qty=1,buyout=87}
        e:begin() e:reply()
        local job=e.ns.Scanner.job
        assert(job.read>0 and job.read<size)
        while job.phase=="reading" do
            e:event("REPLICATE_ITEM_LIST_UPDATE")
            e:tick(4)
        end
        assert(GetTime()-job.start>120)
        eq(job.read,size) eq(job.pendingIDs,1) eq(job.loads,1)
        e.rows[size].link="item:7::::::::::::1:125"
        e:event("ITEM_DATA_LOAD_RESULT",7,true)
        e:drain()
        local s=current(e)
        eq(s.listings,size) eq(s.itemCount,1002) eq(e.ns.Scanner.result,"success")
        eq(s.items["42"].median,2.5) eq(s.items["42"].listings,bulk)
        eq(s.items["7/b=125"].median,87)
    end
end)

test("contested responses are audited once and detect variant swaps outside the sample", function()
    for _, change in ipairs({false,true}) do
        local e,old=seed()
        again(e)
        e.items[77]={class=4,level=30}
        local base=row(77,30,1,"item:77::::::::::::1:12751")
        local n=25000
        e.rows={}
        for i=1,n do e.rows[i]=base end
        e:reply()
        local job=e.ns.Scanner.job
        assert(job.read>1000 and job.read<n)
        C_AuctionHouse.ReplicateItems()
        if change then e.buffer[211]=row(77,30,1,"item:77::::::::::::1:12752") end
        e:event("REPLICATE_ITEM_LIST_UPDATE")
        e:drain()
        if change then
            eq(e.ns.Scanner.result,"changed") eq(current(e),old)
        else
            eq(e.ns.Scanner.result,"success")
            eq(job.auditRows,n) eq(current(e).items["77/i=30/b=12751"].listings,n)
            eq(current(e).allVariants[77].listings,n)
        end
    end
end)

test("early duplicate cache success leaves time for the actual variant link to arrive",function()
    local e=fixture()
    e.rows={{id=1,buyout=20,qty=2}}
    e:begin() e:reply()
    for _=1,5 do e:event("ITEM_DATA_LOAD_RESULT",1,true) e:tick(1) end
    eq(e.loads[1],1) eq(e.ns.Scanner.job.pendingIDs,1)
    e.rows[1].link="item:1::::::::::::1:42"
    e:tick(4) e:drain()
    eq(e.loads[1],1) eq(current(e).items["1/b=42"].median,10)
end)

test("late commodity confirmation resolves all cold rows without instance links",function()
    local e=fixture()
    e.rows={{id=3,buyout=1,qty=2},{id=3,buyout=3,qty=2}}
    e:begin() e:reply()
    e.items[3]={commodity=true,bind=0,vendor=10}
    e:event("ITEM_DATA_LOAD_RESULT",3,true) e:drain()
    eq(e.loads[3],1) eq(current(e).items["3"].median,1)
    assert(e:tooltip(3,nil):contains("Median"))
end)

test("unready or unreadable API cannot dispatch and a baseline error cannot start a guard",function()
    local e=fixture()
    e:event("AUCTION_HOUSE_SHOW")
    C_AuctionHouse.IsThrottledMessageSystemReady=function() error("unavailable") end
    eq(e.ns.Scanner.blocker(),"readinessUnknown") eq(e.ns.Scanner.start(),false)
    C_AuctionHouse.IsThrottledMessageSystemReady=function() return true end
    C_AuctionHouse.GetNumReplicateItems=function() error("unavailable") end
    eq(e.ns.Scanner.start(),false) eq(e.ns.Scanner.result,"readError")
    eq(e.calls,0) eq(MarketSenseDB.pendingAt,nil) eq(MarketSenseDB.lastResponseAt,nil)
end)

test("many variants on the same ID, one incomplete sheet and a bounded number of inflight loads", function()
    local e=fixture()
    e.items[7]={class=4,level=64}
    for i=1,4000 do
        e.rows[i]=row(7,i,1,"item:7::::::::::::1:"..i)
        e.rows[i].pending=true
    end
    for i=1,40 do
        local id=100+i
        e.rows[#e.rows+1]={id=id,qty=1,buyout=id}
    end
    e:begin() e:reply()
    while e.ns.Scanner.job and e.ns.Scanner.job.phase=="reading" do e:tick() end
    local job=e.ns.Scanner.job
    for _=1,100 do
        local n=0
        for id in pairs(job.active or {}) do
            n=n+1
            e.rows[4000+id-100].link="item:"..id
            e:event("ITEM_DATA_LOAD_RESULT",id,true)
        end
        assert(n<=16)
        if not e.ns.Scanner.job then break end
        e:tick()
    end
    e:drain()
    eq(current(e).items["7/i=64/b=4000"].median,4000)
    eq(current(e).allVariants[7].min,1) eq(current(e).allVariants[7].listings,4000)
    eq(current(e).listings,4040) eq(current(e).itemCount,41) eq(job.loads,40)
end)

test("local retry of unresolved identities uses the original response and date",function()
    local e=fixture()
    e.rows={{id=7,qty=2,buyout=5},row(22,8)}
    e:begin() finish(e)
    local old=current(e)
    eq(e.ns.Scanner.result,"readIssues") eq(old.items["7"],nil)
    local calls=e.calls
    e.rows[1].link="item:7::::::::::::1:88"
    eq(e.ns.Scanner.readyStatus(),"reuseReady")
    assert(e.ns.Scanner.start())
    e:tick() e:drain()
    eq(e.calls,calls) eq(e.ns.Scanner.result,"success") eq(current(e).scannedAt,old.scannedAt)
    eq(current(e).items["7/b=88"].median,2.5)
end)

test("a high resolution frame budget yields before the coarse operation ceiling",function()
    local e=fixture()
    local t=0
    debugprofilestop=function() t=t+0.5 return t end
    local same=row(6,3)
    for i=1,10000 do e.rows[i]=same end
    e:begin() e:reply()
    local count=e.ns.Scanner.job.read
    assert(count>0 and count<1000)
    e:drain()
    eq(current(e).listings,10000)
end)

test("delayed global response from a different house cannot be published under the new market",function()
    local e=fixture()
    e:event("AUCTION_HOUSE_SHOW")
    C_AuctionHouse.ReplicateItems()
    e:event("AUCTION_HOUSE_CLOSED")
    e.npc="Horde"
    e:event("AUCTION_HOUSE_SHOW")
    C_AuctionHouse.ReplicateItems()
    e.rows={row(42,123)}
    e:deliver() e:tick()
    eq(e.ns.Scanner.blocker(),"pendingGuard")
    eq(e.ns.Scanner.start(),false) eq(current(e),nil) eq(e.calls,2)
    e:tick(900)
    assert(e.ns.Scanner.start())
    e.rows={row(55,7)}
    finish(e) eq(current(e).items["42"],nil) eq(current(e).items["55"].median,7)
end)

test("a silent loader cannot serialize hundreds of independent timeouts",function()
    local e=fixture()
    for id=1,200 do
        e.rows[id]={id=id,qty=1,buyout=22}
        e.items[id]={cold=true}
    end
    e.rows[201]=row(601,42)
    e:begin() e:reply()
    local job=e.ns.Scanner.job
    e:drain()
    eq(job.loads,64) eq(job.stalledIDs,168)
    eq(current(e).items["601"].median,42)
    eq(current(e).issues[200],"cacheStalled")
    assert(current(e).duration<60)
end)

test("a wholly unresolved response never advertises a successful price update",function()
    local e,old=seed()
    again(e)
    e.rows={{id=42,qty=1,buyout=3}}
    finish(e)
    eq(e.ns.Scanner.result,"noFreshPrices")
    eq(current(e),old) eq(current(e).items["42"].at,nil)
    eq(e.ns.Scanner.readyStatus(),"reuseReady")
end)

test("missing class and effective level lookups are shared until an item event",function()
    local e=fixture()
    e.items[7],e.items[8]={class=4,cold=true},{class=4,cold=true,level=31}
    local instant, detailed = C_Item.GetItemInfoInstant, C_Item.GetDetailedItemLevelInfo
    local classCalls, levelCalls = 0,0
    C_Item.GetItemInfoInstant=function(id)
        if id==8 then
            classCalls=classCalls+1
            if e.items[8].cold then return end
        end
        return instant(id)
    end
    C_Item.GetDetailedItemLevelInfo=function(link)
        if link=="item:7" then levelCalls=levelCalls+1 end
        return detailed(link)
    end
    for i=1,2000 do e.rows[i]=row(i%2==0 and 7 or 8,55) end
    e:begin() e:reply()
    eq(e.ns.Scanner.job.deferred,2000) eq(classCalls,1) eq(levelCalls,1)
    e.items[8].cold=false e.items[7].level=30
    e:event("ITEM_DATA_LOAD_RESULT",8,true) e:event("ITEM_DATA_LOAD_RESULT",7,true)
    e:drain()
    eq(classCalls,2) eq(levelCalls,2) eq(current(e).listings,2000)
end)
