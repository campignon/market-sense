local _, test, eq = ...
local fixture = dofile("Tests/ClientFixture.lua")

local function close(a,b)
    assert(math.abs(a-b) < 1e-8, tostring(a) .. " differs from " .. tostring(b))
end
local function prices(at, minimum)
    return {scannedAt=at, items={["4306"]={min=minimum, median=minimum, max=minimum, listings=1, quantity=2}},
            itemCount=1, listings=1, duration=1}
end
local function open(e)
    e:event("AUCTION_HOUSE_SHOW")
    LibStub("LibAHTab-1-0"):SetSelected("MarketSenseOpportunities")
    return e.ns.FarmPanel
end
local function silk(e)
    e.items[4306]={name="Silk",quality=1,stack=20,bind=0,vendor=150,icon=123}
end

test("farming commissions, unit rounding, independent ten-percent boundary and unknown merchant", function()
    local f=fixture().ns.Farm
    local price=function(minimum,house,vendor,age)
        return f.price({min=minimum},age or 0,24,house,vendor)
    end
    eq(price(100.5,"Neutral",0),86)
    eq(price(100.5,"Horde",0),96)
    local net,gain,relative=price(115,"Alliance",100)
    eq(net,110) eq(gain,10) close(relative,0.10)
    eq(price(114,"Alliance",100),nil)
    eq(price(115,"Alliance",110),nil)
    eq(price(115,"Alliance",nil),nil)
    local _,_,undefined=price(100.5,"Horde",0) eq(undefined,nil)
    eq(price(115,"Alliance",100,86400),110) eq(price(115,"Alliance",100,86401),nil)
    eq(price(115,"Alliance",100,-1),nil) eq(price(115,"unknown",0),nil)
end)

test("per-corpse estimates include multiple units and naturally rare drops", function()
    local e=fixture()
    local data=e.ns.FarmingData
    data.creatures[1]={"Mob","Mob",1,1,1,300,1}
    data.creatures[2]={"Mob","Mob",1,1,1,15,1}
    data.items[1]={1,3,3,1, 2,3,9,1}
    local cases={
        {1,1,300,3,3,10000,0.60},
        {1,2,15,3,9,1000,3.60},
    }
    for _,c in ipairs(cases) do
        local found
        for _,s in ipairs(e.ns.FarmSources.forItem(c[1],42)) do
            if s.id==c[2] then found=s end
        end
        assert(found)
        close(found.probability,c[4]/c[3])
        close(found.units,c[5]/c[3])
        found.value=found.units*c[6]
        local units,revenue=e.ns.Farm.hourly(found,60)
        close(units,60*found.units)
        close(math.floor(revenue/100+0.5)/100,c[7])
    end
end)

test("discovery is independent of sample and quantity availability, including at a zero pace", function()
    local e=fixture()
    local data, f=e.ns.FarmingData,e.ns.Farm
    data.items, data.creatures={},{}
    for i, opened in ipairs({1,14,15,15,15,25,25}) do
        data.creatures[i]={"Mob","Mob",1,1,1,opened,1}
    end
    data.items[1]={1,1,1,1, 2,3,4,1, 3,2,9,1, 4,3,false,1, 5,3,3,1}
    data.items[2]={7,1,4,1, 6,1,4,1, 1,1,1,1}
    data.items[3]={1,1,1,1}
    data.items[4]={1,1,1,1}
    data.items[5]={1,2,3,1}
    local snapshot={scannedAt=e.now,items={}}
    for id, price in ipairs({100,200,300,300,400}) do
        snapshot.items[tostring(id)]={min=price,listings=1,quantity=1}
    end
    local rows=f.list(snapshot,"Horde",e.now,24,1,nil,function() return "Item",1,0 end,{},"value")
    eq(#rows,4) eq(rows[1].id,1) eq(rows[2].id,3) eq(rows[3].id,4) eq(rows[4].id,2)
    f.order(rows,"value",true)
    eq(rows[1].id,1) eq(rows[2].id,3) eq(rows[3].id,4) eq(rows[4].id,2)
    eq(rows[4].source.id,6) eq(rows[4].value,nil)
    local mixed=rows[1]
    eq(mixed.source.id,5) eq(#mixed.sources,5)
    for _,s in ipairs(mixed.sources) do
        if s.id~=5 then
            eq(s.units,nil) eq(s.value,nil) eq(f.hourly(s,0),nil)
            eq(s.reason,s.id==4 and "farmNoQuantity" or "farmSmallSample")
            close(s.probability,s.drops/s.opened)
        end
    end
    f.pick(mixed,mixed.sources[2])
    f.order(rows,"value")
    eq(rows[4].id,1) eq(mixed.value,nil) eq(rows[3].source.id,6)
    f.pick(mixed,mixed.sources[1])
    for _,key in ipairs({"gain","net"}) do
        f.order(rows,key) eq(rows[1].id,3) eq(rows[4].id,1)
    end
end)

local function camps(e)
    local data=e.ns.FarmingData
    data.creatures[1]={"Lumberjack","Bûcheron",32,33,1434,36,3}
    data.creatures[2]={"Guard","Garde",30,31,1434,14,1}
    data.creatures[3]={"Scout","Éclaireur",30,31,1434,15,2}
    data.creatures[4]={"Dragon","Dragon",40,42,1445,20,1}
    data.creatures[5]={"Bird","Oiseau",18,19,1433,20,1}
    data.items[4306]={1,13,25,3, 2,2,4,1, 3,3,false,1}
    data.items[4402]={4,6,6,1}
    data.items[6889]={5,10,10,1}
end

test("level and zone filters retain lower-level alternatives; rate entry never changes the resource ranking", function()
    local e=fixture()
    camps(e)
    local f=e.ns.Farm
    local snap=prices(e.now,209)
    snap.items["4402"]={min=2898,listings=2,quantity=3}
    snap.items["6889"]={min=893,listings=1,quantity=1}
    local vendor={[4306]=150,[4402]=250,[6889]=4}
    local function list(level,zone,choices,sort)
        return f.list(snap,"Horde",e.now,24,level,zone,function(id) return "name",1,vendor[id] end,
                      choices or {},sort or "value")
    end
    local rows=list(42)
    eq(#rows,3) eq(rows[1].id,4402) eq(rows[2].id,6889) eq(#rows[3].sources,3)
    eq(#list(19),1) eq(list(19)[1].id,6889)
    local filtered=list(42,1434,{[4306]=2})
    eq(filtered[1].id,4306) eq(filtered[1].source.id,2) eq(filtered[1].value,nil)
    for _,s in ipairs(filtered[1].sources) do eq(s.zone,1434) end
    for _,value in ipairs({""," ","-1","1/2","nan","inf","1e999"}) do eq(f.rate(value),nil) end
    eq(f.rate("0"),0) eq(f.rate("12,5"),12.5) eq(f.rate("2.75"),2.75)
    eq(f.hourly(rows[1].source,nil),nil)
    local units,gold=f.hourly(rows[1].source,0) eq(units,0) eq(gold,0)
    for _,key in ipairs({"net","gain","value"}) do
        local a={{id=1,net=3,gain=2,value=1},{id=2,net=2,gain=1,value=3},{id=3,net=1,gain=3,value=2}}
        f.order(a,key) eq(a[1].id,({net=1,gain=3,value=2})[key])
        f.order(a,key,true) eq(a[1].id,({net=3,gain=2,value=1})[key])
    end
end)

test("only the active resource header shows the native arrow and its direction follows the rows", function()
    for _,locale in ipairs({"frFR","enUS"}) do
        local e=fixture(locale)
        camps(e)
        silk(e)
        e.items[6889]={name="Egg",quality=1,stack=20,bind=0,vendor=4,icon=123}
        local snap=prices(e.now,209)
        snap.items["6889"]={min=893,median=893,max=893,listings=1,quantity=1}
        snap.itemCount,snap.listings=2,2
        assert(e.ns.Storage.replace("EU/Normal/Alliance",snap))
        local ui=open(e)
        local headers,L=ui.items.headers,e.ns.L
        local labels={[2]=L.farmNet,[3]=L.farmGain,[4]=L.farmValue}
        local function check(active,ascending,first)
            eq(ui.rows[1].id,first)
            for i,caption in pairs(labels) do
                local b=headers[i]
                eq(b.textLabel:GetText(),caption)
                eq(b.arrow.atlas,"auctionhouse-ui-sortarrow")
                eq(b.arrow:IsVisible(),i==active)
                local anchor=b.arrow.points.LEFT
                eq(anchor[1],b.textLabel) eq(anchor[2],"RIGHT") eq(anchor[3],3) eq(anchor[4],0)
                eq(b.textLabel.points.RIGHT[1]+anchor[3]+b.arrow:GetWidth(),-2)
                assert(b.arrow:GetHeight()<=b:GetHeight())
            end
            local coords=headers[active].arrow.texCoord
            eq(coords[3],ascending and 1 or 0) eq(coords[4],ascending and 0 or 1)
        end
        eq(headers[1].arrow,nil) eq(headers[5].arrow,nil)
        for _,b in ipairs(ui.sources.headers) do eq(b.arrow,nil) end
        check(4,false,6889)
        for _,i in ipairs({4,2,3}) do
            if i~=4 then headers[i].scripts.OnClick(headers[i]) end
            check(i,false,6889)
            headers[i].scripts.OnClick(headers[i])
            check(i,true,4306)
            ui.frame.level:SetText(tostring(40+i))
            check(i,true,4306)
        end
        headers[3].scripts.OnClick(headers[3])
        check(3,false,6889)
    end
end)

test("two localized native pages coexist; hourly edits and source selection use the cached results", function()
    for _,locale in ipairs({"frFR","enUS"}) do
        local e=fixture(locale)
        camps(e)
        silk(e)
        local key="EU/Normal/Alliance"
        assert(e.ns.Storage.replace(key,prices(e.now,209)))
        local ui=open(e)
        eq(ui.frame:IsVisible(),true) eq(e.ns.Panel.frame:IsVisible(),false)
        eq(LibStub("LibAHTab-1-0"):GetButton("MarketSenseOpportunities").text,
           locale=="frFR" and "Opportunités" or "Opportunities")
        eq(ui.detail.sources[1].name,locale=="frFR" and "Bûcheron" or "Lumberjack")
        eq(e.ns.L.farmRate,locale=="frFR" and "Cadavres fouillés par heure" or "Corpses looted per hour")
        eq(ui.rows[1].id,4306) eq(#ui.detail.sources,3)
        local rows=ui.rows
        eq(ui.items.buttons[1].cells[5].text,"—")
        ui.frame.rate:SetText("60") eq(ui.rows,rows) eq(ui.items.buttons[1].cells[5].text,"[8292 copper]")
        ui.frame.rate:SetText("0") eq(ui.items.buttons[1].cells[5].text,"[0 copper]")
        ui.frame.rate:SetText("bad") eq(ui.items.buttons[1].cells[5].text,"—")
        local alternate=ui.sources.buttons[2]
        alternate.scripts.OnClick(alternate)
        eq(ui.detail.source.id,alternate.data.id) eq(ui.rows,rows)
        ui.frame.rate:SetText("0")
        eq(ui.items.buttons[1].cells[4].text,"—") eq(ui.items.buttons[1].cells[5].text,"—")
        eq(alternate.cells[4].text,"—") eq(alternate.cells[6].text,"—")
        local oldTooltip=GameTooltip
        GameTooltip={SetOwner=function() end,SetText=function() end,SetHyperlink=function() end,
            AddLine=function(self,line) self.last=line end,Show=function() end}
        alternate.scripts.OnEnter(alternate) eq(GameTooltip.last,e.ns.L.farmNoQuantity)
        ui.sources.buttons[3].scripts.OnEnter(ui.sources.buttons[3]) eq(GameTooltip.last,e.ns.L.farmSmallSample)
        ui.items.buttons[1].scripts.OnEnter(ui.items.buttons[1]) eq(GameTooltip.last,e.ns.L.farmNoQuantity)
        ui.frame.rate:SetText("")
        ui.sources.buttons[1].scripts.OnEnter(ui.sources.buttons[1]) eq(GameTooltip.last,e.ns.L.farmNoRate)
        GameTooltip=oldTooltip
        ui.frame.level:SetText("33")
        assert(ui.detail.source.high<=33)
        e.ns.AuctionHouseTab.select() eq(ui.frame:IsVisible(),false)
        eq(e.ns.Panel.frame:IsVisible(),true) eq(e.calls,0) eq(e.browses,0)
    end
end)

test("a long source list reuses visible buttons and keeps the selected camp after scrolling", function()
    local e=fixture()
    silk(e)
    local data=e.ns.FarmingData
    local records={}
    data.items[4306]=records
    for i=1,264 do
        data.creatures[i]={"Creature","Créature",1,2,1434,20,1}
        records[#records+1]=i
        records[#records+1]=3
        records[#records+1]=3
        records[#records+1]=1
    end
    assert(e.ns.Storage.replace("EU/Normal/Alliance",prices(e.now,209)))
    local ui=open(e)
    local g=ui.sources
    g.scroll:SetHeight(84)
    g.scroll:SetVerticalScroll(260*21)
    eq(g.buttons[4].data.id,264) eq(g.visible,4)
    assert(#g.buttons<50)
    g.buttons[4].scripts.OnClick(g.buttons[4])
    eq(ui.detail.source.id,264)
    ui.frame.rate:SetText("60")
    g.scroll:SetVerticalScroll(0)
    eq(g.buttons[1].data.id,1)
    eq(g.buttons[1].cells[7].text,"[1791 copper]")
    eq(ui.detail.source.id,264)
    ui.frame.level:SetText("1") eq(g.visible,0)
end)

test("partial and failed scans preserve complete prices through reload; market switches and expiry clear them", function()
    local e=fixture()
    silk(e)
    local ui=open(e)
    eq(#ui.rows,0)
    local key=e.ns.Scanner.market
    local complete=prices(e.now,209)
    assert(e.ns.Storage.replace(key,complete))
    e:tick() eq(ui.detail.net,199)
    local partial=prices(math.floor(e.now)+10,1000)
    partial.issues={[123]="unresolved"}
    partial.lastSuccess=e.ns.Storage.lastSuccess(complete)
    assert(e.ns.Storage.replace(key,partial))
    e:tick() eq(ui.detail.net,199)
    local saved=e.ns.Storage.db
    e=fixture(nil,saved) silk(e) ui=open(e)
    eq(ui.detail.net,199)
    local bad=prices(e.now,1) bad.itemCount=2
    eq(e.ns.Storage.replace(key,bad),false) e:tick() eq(ui.detail.net,199)
    e.npc="Horde" e:tick() eq(#ui.rows,0)
    e.npc="Alliance" e:tick() eq(ui.detail.net,199)
    e:tick(86401) eq(#ui.rows,0) eq(ui.frame.message.text,e.ns.L.farmScan)
    assert(e.ns.Storage.replace(key,prices(math.floor(e.now),300)))
    e:tick() eq(ui.detail.net,285)
end)

test("cold item requests are deferred, coalesced and isolated from the scanner", function()
    local e=fixture()
    silk(e) e.items[4306].cold=true
    assert(e.ns.Storage.replace("EU/Normal/Alliance",prices(e.now,209)))
    local ui=open(e)
    eq(#ui.rows,0) eq(e.loads[4306],1)
    ui.frame.rate:SetText("15") e:tick() eq(e.loads[4306],1)
    e.items[4306].cold=false
    e:event("ITEM_DATA_LOAD_RESULT",4306,true) e:tick()
    eq(ui.detail.net,199) eq(e.browses,0) eq(e.calls,0)
end)

test("a real scanner publication updates the visible opportunities page and a rejected request preserves it", function()
    local e=fixture()
    silk(e)
    e.items[4306].commodity=true
    e.rows={{id=4306,qty=5,buyout=1045,link="item:4306"}}
    e:begin()
    local ui=open(e)
    eq(#ui.rows,0)
    e:reply() e:drain() e:tick()
    eq(ui.detail.id,4306) eq(ui.detail.net,199) eq(ui.detail.quantity,5)
    local rows=ui.rows
    e:tick(901) e.reject=true
    e.ns.Scanner.start() e:tick()
    eq(e.ns.Scanner.job,nil) eq(ui.rows,rows) eq(ui.detail.net,199)
    eq(e.calls,2) eq(e.browses,0)
end)

test("retained row timestamps expire while the panel stays visible and tooltip sale preferences do not filter farms", function()
    local e=fixture()
    silk(e)
    local prefs=e.ns.Storage.db.preferences
    prefs.enabled,prefs.minGain,prefs.minPercent=false,999999,999999
    local snap=prices(e.now,209)
    snap.items["4306"].at=e.now-86399
    snap.itemCount,snap.listings=0,0
    assert(e.ns.Storage.replace("EU/Normal/Alliance",snap))
    local ui=open(e)
    eq(ui.detail.gain,49)
    e:tick(2)
    eq(#ui.rows,0) eq(ui.frame.message.text,e.ns.L.farmScan)
end)
