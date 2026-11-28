local _, test, eq = ...
local fixture = dofile("Tests/ClientFixture.lua")
local function row(id, price, qty, link)
    return {id=id, qty=qty or 1, buyout=price, link=link or "item:"..id}
end
local function catalog(id, qty) return {itemKey={itemID=id}, totalQuantity=qty} end
local function current(e) return e.ns.Storage.get(e.ns.Scanner.market) end
local function finish(e) e:reply() e:drain() end
local function seed()
    local e = fixture()
    e.rows, e.catalog = {row(42,12,3),row(43,0,2)}, {catalog(42,3),catalog(43,2)}
    e:begin()
    finish(e)
    eq(e.ns.Scanner.result, "success")
    return e, current(e)
end
local function again(e)
    e:tick(901)
    assert(e.ns.Scanner.start())
end

test("installation, reload, idle events and opening the auction house never scan", function()
    for _, saved in ipairs({{}, {schemaVersion=1, markets={}, lastRequestAt=1700000000, lastManualRequestAt=1700000000}}) do
        local e = fixture("frFR",saved)
        e:event("AUCTION_HOUSE_SHOW")
        e:event("REPLICATE_ITEM_LIST_UPDATE")
        e:tick(400)
        eq(e.calls,0) eq(e.browses,0)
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
    eq(why,"pendingGuard") eq(delay,50)
    reload:tick(50)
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
    e.rows,e.catalog={row(8,24,3)}, {catalog(8,3)}
    e:begin()
    eq(e.calls,1)
    finish(e)
    eq(current(e).items["8"].median,8)
    eq(e.browses,1)
end)

test("witnessed external response is reusable only in the same visit at original time", function()
    local e = fixture()
    C_AuctionHouse.ReplicateItems() -- An earlier AUCTION_HOUSE_SHOW handler.
    e:event("AUCTION_HOUSE_SHOW")
    e.rows,e.catalog={row(9,90)}, {catalog(9,1)}
    local at = GetServerTime()
    e:deliver() e:tick(1)
    eq(current(e),nil) eq(e.browses,0)
    e:tick(25)
    e:begin()
    e:tick() e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") e:drain()
    eq(current(e).scannedAt,at)
    eq(e.calls,1)
    e:event("AUCTION_HOUSE_CLOSED") e:event("AUCTION_HOUSE_SHOW")
    eq(e.ns.Scanner.blocker(),"localCooldown")
end)

test("overlap during wait and cache-update storms during reading count each index once", function()
    local e = fixture()
    e:begin()
    C_AuctionHouse.ReplicateItems()
    e.rows,e.catalog={row(42,9,3),row(42,21,3)}, {catalog(42,6)}
    e:deliver()
    for _=1,100 do e:event("REPLICATE_ITEM_LIST_UPDATE") end
    e:tick()
    C_AuctionHouse.ReplicateItems()
    for _=1,150 do e:event("REPLICATE_ITEM_LIST_UPDATE") end
    e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") e:drain()
    local r = current(e).items["42"]
    eq(r.listings,2) eq(r.quantity,6) eq(r.median,5)
    eq(e.calls,3) eq(e.browses,1)
end)

test("unchanged buffer and unsolicited cache updates never timestamp old observations", function()
    local e,old=seed()
    again(e)
    e:event("REPLICATE_ITEM_LIST_UPDATE") e:tick(1)
    eq(e.ns.Scanner.job.phase,"waiting")
    e:tick(120)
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
    e:tick(119) eq(e.ns.Scanner.result,"noResponse")
    eq(e.ns.Scanner.blocker(),nil) eq(MarketSenseDB.lastResponseAt,nil)
    assert(e.ns.Scanner.start())
    e:event("AUCTION_HOUSE_DISABLED")
    eq(e.ns.Scanner.result,"apiDisabled") eq(e.ns.Scanner.blocker(),"apiDisabled")
    eq(e.calls,3)
end)

test("failure after receipt preserves the snapshot and permits manual local reprocessing", function()
    local e,old=seed()
    again(e)
    e.rows,e.catalog={row(8,60,2)}, {catalog(8,2)}
    local original=C_AuctionHouse.GetReplicateItemLink
    C_AuctionHouse.GetReplicateItemLink=function() error("native read error") end
    e:reply()
    eq(e.ns.Scanner.result,"readError") eq(current(e),old)
    local at=MarketSenseDB.lastResponseAt
    eq(at,GetServerTime())
    C_AuctionHouse.GetReplicateItemLink=original
    e:tick(10) assert(e.ns.Scanner.start())
    e:tick() e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") e:drain()
    eq(e.calls,2) eq(current(e).scannedAt,at) eq(current(e).items["8"].median,30)
end)

test("same-size buffer replacement, closing and market changes preserve published data", function()
    for _, mode in ipairs({"replace","close","market","read"}) do
        local e,old=seed()
        again(e)
        e.rows={row(10,8),row(11,20)} e:deliver() e:tick()
        if mode=="replace" then
            e.rows={row(10,7),row(11,20)} e:deliver()
        elseif mode=="close" then e:event("AUCTION_HOUSE_CLOSED")
        elseif mode=="market" then e.npc="Horde"
        else C_AuctionHouse.GetNumReplicateItems=function() error("native count failed") end end
        e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") e:tick(2)
        local expected={replace="changed",close="interrupted",market="marketChanged",read="readError"}
        eq(e.ns.Scanner.result,expected[mode])
        eq(e.ns.Storage.get("EU/Normal/Alliance"),old)
    end
end)

test("commodities and bid-only lots need no link, class, vendor or completed item sheet", function()
    local e=fixture()
    e.items[5]={commodity=true}
    e.rows={{id=5,qty=20,buyout=41,pending=true},{id=8,qty=2,buyout=0,pending=true}}
    e.catalog={catalog(5,20),catalog(8,2)}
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
    e.catalog={catalog(7,3),catalog(8,1),catalog(99,1)}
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
    eq(job.pendingRows,0) eq(job.loads,2)
end)

test("unresolved or invalid variants quarantine the entire ID and preserve earlier prices and date", function()
    for _,failure in ipairs({"timeout","rejected","invalid"}) do
        local e,old=seed()
        again(e)
        e.rows={row(42,3),{id=42,qty=2,buyout=10},row(55,1)}
        if failure=="invalid" then e.rows[2].link="item:82" end
        e.catalog={catalog(42,3),catalog(55,1)}
        e:begin() e:reply()
        if failure=="rejected" then
            for _=1,2 do e:event("ITEM_DATA_LOAD_RESULT",42,false) e:tick() end
        end
        e:drain()
        local s=current(e)
        eq(e.ns.Scanner.result,"partial") eq(s.items["42"].median,4)
        eq(s.items["42"].at,old.scannedAt) eq(s.items["55"].median,1)
        eq(s.listings,1) eq(s.itemCount,1)
        assert((e.loads[42] or 0)<=2)
        assert(e:tooltip(42,"item:42"):contains("Earlier observation retained"))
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

test("catalog differences qualify only affected IDs and never invent a median",function()
    local e,old=seed()
    again(e)
    e.rows={row(42,10),row(7,14,2),row(8,24,3)}
    e.catalog={catalog(42,6),catalog(7,2),catalog(8,15),catalog(91,20)}
    finish(e)
    local s=current(e)
    eq(s.items["42"].at,old.scannedAt)
    eq(s.items["7"].median,7) eq(s.items["7"].observed,nil)
    eq(s.items["8"].median,8) eq(s.items["8"].quantity,3) eq(s.items["8"].observed,true)
    eq(s.issues[91],"volume") eq(s.items["91"],nil)
    assert(e:tooltip(91,"item:91"):contains("Coverage insufficient"))
    assert(e:tooltip(8,"item:8"):contains("Partial coverage"))
    eq(s.items["43"],nil)
end)

test("empty fresh response and full empty catalog replace earlier data",function()
    local e,old=seed()
    again(e)
    e.rows,e.catalog={},{}
    finish(e)
    eq(current(e).itemCount,0) eq(current(e).partial,false)
    assert(current(e)~=old)
end)

test("filtered, interrupted, failed, malformed and timed-out browse never authorize deletion",function()
    for _, mode in ipairs({"filtered","user","timeout","failed","throw","hole"}) do
        local e,old=seed()
        if mode=="filtered" then C_AuctionHouse.SendBrowseQuery({searchString="ore"}) end
        again(e)
        e.rows,e.catalog={row(2,4)}, {[2]=catalog(2,1)}
        e:deliver() e:tick()
        if mode=="user" then C_AuctionHouse.SendSearchQuery()
        elseif mode=="timeout" then e:tick(31)
        elseif mode=="failed" then e:event("AUCTION_HOUSE_BROWSE_FAILURE")
        elseif mode=="throw" then
            C_AuctionHouse.GetBrowseResults=function() error("catalog read") end
            e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        else e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
        e:drain()
        local s=current(e)
        eq(s.catalogChecked,false) eq(s.items["42"].at,old.scannedAt)
        eq(s.items["2"].observed,true)
        assert(e:tooltip(99,"item:99"):contains("Coverage insufficient"))
    end
end)

test("paginated catalog respects channel readiness and renews only page inactivity",function()
    local e=fixture()
    e:begin()
    e.rows,e.catalog={row(3,4)}, {catalog(3,1)}
    e.ready,e.full=false,false
    e:deliver() e:tick() eq(e.browses,0)
    e.ready=true e:tick() eq(e.browses,1)
    for page=1,3 do
        e:tick(20)
        if page==1 then e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        else e:event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{catalog(page,1)}) end
        e:tick(0.1)
    end
    eq(e.pages,3)
    e.full=true e:event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED") e:drain()
    eq(current(e).partial,false)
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
    e:tick(121)
    SlashCmdList.MARKETSENSE("debug")
    e.rows,e.catalog={row(3,6)}, {catalog(3,2)}
    assert(e.ns.Scanner.start())
    e:deliver()
    for _=1,1000 do e:event("REPLICATE_ITEM_LIST_UPDATE") end
    e:tick() e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") e:drain()
    local report=MarketSenseDB.diagnostic
    for _, fragment in ipairs({"ReplicateItems manual","evidence=changed-buffer","events=1001",
        "replica/catalog 3=1/2","read=1","elapsed="}) do
        assert(report:find(fragment,1,true),fragment)
    end
    assert(#report<6000)
    local reload=fixture(nil,MarketSenseDB)
    eq(reload.ns.Diagnostics.enabled,false) eq(MarketSenseDB.diagnostic,report)
end)

test("300k and 500k lots with a hot item, many IDs and late missing variants",function()
    for _, size in ipairs({300000,500000}) do
        local e=fixture()
        local common=row(42,5,2)
        e.items[42]={commodity=true}
        local bulk=size-1001
        for i=1,bulk do e.rows[i]=common end
        e.catalog={catalog(42,bulk*2),catalog(7,1)}
        for i=1,1000 do
            local id=1000+i
            e.rows[bulk+i]=row(id,i)
            e.catalog[#e.catalog+1]=catalog(id,1)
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
        eq(s.listings,size) eq(s.itemCount,1002) eq(s.partial,false)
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
        e.rows,e.catalog={}, {catalog(77,n)}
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
        end
    end
end)

test("early duplicate cache success leaves time for the actual variant link to arrive",function()
    local e=fixture()
    e.rows,e.catalog={{id=1,buyout=20,qty=2}}, {catalog(1,2)}
    e:begin() e:reply()
    for _=1,5 do e:event("ITEM_DATA_LOAD_RESULT",1,true) e:tick(1) end
    eq(e.loads[1],1) eq(e.ns.Scanner.job.pendingIDs,1)
    e.rows[1].link="item:1::::::::::::1:42"
    e:tick(4) e:drain()
    eq(e.loads[1],1) eq(current(e).items["1/b=42"].median,10)
end)

test("late commodity confirmation resolves all cold rows without instance links",function()
    local e=fixture()
    e.rows,e.catalog={{id=3,buyout=1,qty=2},{id=3,buyout=3,qty=2}}, {catalog(3,4)}
    e:begin() e:reply()
    e.items[3]={commodity=true,bind=0,vendor=10}
    e:event("ITEM_DATA_LOAD_RESULT",3,true) e:drain()
    eq(e.loads[3],1) eq(current(e).items["3"].median,1)
    assert(e:tooltip(3,nil):contains("Median"))
end)

test("partial market never deletes older IDs absent from both collections",function()
    local e,old=seed()
    again(e)
    e.rows,e.catalog={row(2,42)}, {catalog(2,4)}
    finish(e)
    eq(current(e).issues[42],"absenceUncertain")
    eq(current(e).items["42"].at,old.scannedAt)
    eq(current(e).retained,1)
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
    e.catalog={catalog(7,4000)}
    for i=1,40 do
        local id=100+i
        e.rows[#e.rows+1]={id=id,qty=1,buyout=id}
        e.catalog[#e.catalog+1]=catalog(id,1)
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
    eq(current(e).listings,4040) eq(current(e).itemCount,41) eq(job.loads,40)
end)

test("unrelated browse after full event but before comparison invalidates its coverage",function()
    local e,old=seed()
    again(e)
    e.rows,e.catalog={{id=7,qty=2,buyout=5}}, {catalog(7,2)}
    e:reply()
    C_AuctionHouse.SendBrowseQuery({searchString="ore"})
    e.rows[1].link="item:7"
    e:event("ITEM_DATA_LOAD_RESULT",7,true) e:drain()
    eq(current(e).catalogChecked,false) eq(current(e).items["42"].at,old.scannedAt)
end)

test("repeated empty pagination callbacks do not renew a stalled catalog indefinitely",function()
    local e=fixture()
    e.rows,e.catalog={row(5,7)}, {catalog(5,1)}
    e.full=false e:begin() e:reply() e:tick()
    for _=1,10 do
        e:event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{})
        e:tick(4)
    end
    e:drain() eq(e.pages,1)
    eq(current(e).catalogChecked,false) eq(current(e).items["5"].observed,true)
end)

test("local retry of partial identity coverage uses the original response and date",function()
    local e=fixture()
    e.rows,e.catalog={{id=7,qty=2,buyout=5},row(22,8)}, {catalog(7,2),catalog(22,1)}
    e:begin() finish(e)
    local old=current(e)
    eq(old.partial,true) eq(old.items["7"],nil)
    local calls=e.calls
    e.rows[1].link="item:7::::::::::::1:88"
    eq(e.ns.Scanner.readyStatus(),"reuseReady")
    assert(e.ns.Scanner.start())
    e:tick() e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") e:drain()
    eq(e.calls,calls) eq(current(e).partial,false) eq(current(e).scannedAt,old.scannedAt)
    eq(current(e).items["7/b=88"].median,2.5)
end)

test("a high resolution frame budget yields before the coarse operation ceiling",function()
    local e=fixture()
    local t=0
    debugprofilestop=function() t=t+0.5 return t end
    local same=row(6,3)
    for i=1,10000 do e.rows[i]=same end
    e.catalog={catalog(6,10000)}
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
    e:tick(120)
    assert(e.ns.Scanner.start())
    e.rows,e.catalog={row(55,7)}, {catalog(55,1)}
    finish(e) eq(current(e).items["42"],nil) eq(current(e).items["55"].median,7)
end)

test("a silent loader cannot serialize hundreds of independent timeouts",function()
    local e=fixture()
    for id=1,200 do
        e.rows[id]={id=id,qty=1,buyout=22}
        e.catalog[id]=catalog(id,1)
        e.items[id]={cold=true}
    end
    e.rows[201]=row(601,42)
    e.catalog[201]=catalog(601,1)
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
    e.rows,e.catalog={{id=42,qty=1,buyout=3}}, {catalog(42,1)}
    finish(e)
    eq(e.ns.Scanner.result,"noFreshPrices")
    eq(current(e).listings,0) eq(current(e).items["42"].at,old.scannedAt)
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
    e.catalog={catalog(7,1000),catalog(8,1000)}
    e:begin() e:reply()
    eq(e.ns.Scanner.job.deferred,2000) eq(classCalls,1) eq(levelCalls,1)
    e.items[8].cold=false e.items[7].level=30
    e:event("ITEM_DATA_LOAD_RESULT",8,true) e:event("ITEM_DATA_LOAD_RESULT",7,true)
    e:drain()
    eq(classCalls,2) eq(levelCalls,2) eq(current(e).listings,2000)
end)
