local _, test, eq = ...
local fixture = dofile("Tests/ClientFixture.lua")

test("an explicit tab selection can wait for Blizzard initialization only within its visit", function()
    for _,closeFirst in ipairs({true,false}) do
        local e=fixture()
        local house=AuctionHouseFrame
        AuctionHouseFrame=nil
        e:event("AUCTION_HOUSE_SHOW")
        SlashCmdList.MARKETSENSE("")
        if closeFirst then e:event("AUCTION_HOUSE_CLOSED") end
        AuctionHouseFrame=house
        if closeFirst then e:event("AUCTION_HOUSE_SHOW") end
        e:tick()
        eq(e.ns.Panel.frame.shown,not closeFirst) eq(e.calls,0)
    end
end)

test("the load-on-demand native house gains one unselected tab across repeated visits", function()
    local e = fixture()
    local house = AuctionHouseFrame
    AuctionHouseFrame=nil
    e:event("AUCTION_HOUSE_SHOW") e:tick()
    eq(e.ns.Panel.frame,nil)
    AuctionHouseFrame=house
    house:SetDisplayMode({1})
    e:tick()
    local page, tab = e.ns.Panel.frame, e.ns.AuctionHouseTab.button
    eq(page.parent,house) eq(tab.text,"MarketSense")
    eq(tab.template,"AuctionHouseFrameDisplayModeTabTemplate")
    eq(page.shown,false) eq(house.Tabs[1].selected,true)
    local count=#e.frames
    for i=1,3 do
        e:event("AUCTION_HOUSE_CLOSED") e:event("AUCTION_HOUSE_SHOW")
        eq(page.shown,false) eq(e.ns.Panel.frame,page) eq(e.ns.AuctionHouseTab.button,tab)
        SlashCmdList.MARKETSENSE("")
        eq(tab.selected,true) eq(page:IsVisible(),true)
        house:SetDisplayMode({2})
        eq(page.shown,false) eq(house.Tabs[2].selected,true)
    end
    eq(#e.frames,count) eq(#house.Tabs,3) eq(e.calls,0) eq(e.browses,0)
    eq(house.w,nil) eq(house.h,nil)
end)

test("native search and addon tabs in either load order leave the manual job running", function()
    for _,otherFirst in ipairs({true,false}) do
        local e=fixture()
        local library=LibStub("LibAHTab-1-0")
        local other=CreateFrame("Frame",nil,AuctionHouseFrame)
        if otherFirst then library:CreateTab("other",other,"Other") end
        e:event("AUCTION_HOUSE_SHOW")
        if not otherFirst then library:CreateTab("other",other,"Other") end
        local page=e.ns.Panel.frame
        library:SetSelected("other")
        eq(other.shown,true) eq(page.shown,false)
        e:begin()
        local job=e.ns.Scanner.job
        eq(other.shown,false) eq(page.button.enabled,false) eq(page.spinner.shown,true)
        eq(page.animation.playing,true) eq(page.progress.shown,false)
        library:SetSelected("other")
        eq(page.shown,false) eq(page.animation.playing,false)
        AuctionHouseFrame:SetDisplayMode({1})
        C_AuctionHouse.SendBrowseQuery({})
        e:event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        e:tick(125)
        eq(e.ns.Scanner.job,job) eq(job.phase,"waiting")
        SlashCmdList.MARKETSENSE("")
        eq(page.status.text,e.ns.L.slowWaiting) eq(page.animation.playing,true)
        local row={id=8,qty=3,buyout=15,link="item:8"}
        for i=1,25000 do e.rows[i]=row end
        e:reply()
        eq(page.progress.shown,true) eq(page.spinner.shown,false)
        eq(page.progress.high,25000) eq(page.progress.value,job.read)
        AuctionHouseFrame:SetDisplayMode({2})
        e:drain()
        e.ns.AuctionHouseTab.select()
        eq(page.progress.shown,false) eq(page.spinner.shown,false)
        eq(page.details.text,e.ns.L.observedRows:format(25000))
        assert(page.status.text:find(e.ns.L.success,1,true))
        eq(page.button.enabled,false)
        e:tick(901)
        eq(page.button.enabled,true) eq(e.calls,1) eq(e.browses,1)
    end
end)

test("English and French history follow the market, outcome and original observation date", function()
    for _,locale in ipairs({"enUS","frFR"}) do
        local e=fixture(locale)
        e:event("AUCTION_HOUSE_SHOW")
        e.ns.AuctionHouseTab.select()
        local L, page = e.ns.L, e.ns.Panel.frame
        eq(page.heading.text,locale=="enUS" and "Market analysis" or "Analyse du marché")
        eq(page.button.text,locale=="enUS" and "Scan Auction House" or "Scanner l'hôtel des ventes")
        eq(page.last.text,L.never)
        e:begin()
        e.rows={{id=8,qty=3,buyout=15,link="item:8"},{id=9,qty=1,buyout=0}}
        e:reply()
        local snapshot=e.ns.Storage.get(e.ns.Scanner.market)
        eq(snapshot.listings,1) eq(page.details.text,L.observedRows:format(2))
        local dateLine=page.last.text
        local summary=snapshot.lastSuccess
        snapshot.lastSuccess=nil
        e.ns.Panel.refresh()
        eq(page.details.text,L.pricedListings:format(1))
        snapshot.lastSuccess=summary
        e:tick(901)
        e:begin() e:tick(900)
        eq(page.last.text,dateLine) eq(page.button.enabled,true)
        assert(page.status.text:find(L.noResponse,1,true))
        e:begin() e:event("AUCTION_HOUSE_CLOSED")
        e:event("AUCTION_HOUSE_SHOW") e.ns.AuctionHouseTab.select()
        assert(page.status.text:find(L.interrupted,1,true))
        eq(page.button.enabled,false) eq(page.last.text,dateLine)
        e.npc="Horde" e:tick()
        eq(page.last.text,L.never) eq(page.details.text,"")
        eq(page.market.text,L.currentMarket:format("EU",L.Normal,L.Horde))
        e.npc="Alliance" e:tick()
        eq(page.last.text,dateLine)
        e:tick(901)
        e:begin()
        e.rows={{id=99,qty=1,buyout=9},{id=8,qty=1,buyout=12,link="item:8"}}
        e:reply() e:drain()
        eq(e.ns.Scanner.result,"readIssues") eq(page.last.text,dateLine)
        eq(page.details.text,L.observedRows:format(2))
        local reload=fixture(locale,MarketSenseDB)
        reload:event("AUCTION_HOUSE_SHOW") reload.ns.AuctionHouseTab.select()
        eq(reload.ns.Panel.frame.last.text,dateLine)
        snapshot.lastSuccess=nil
        local legacy=reload.ns.Storage.lastSuccess(snapshot)
        eq(legacy.rows,nil) eq(legacy.buyouts,1)
    end
end)

test("the loading bar counts deferred rows and an active market change interrupts the scan", function()
    local e=fixture("frFR")
    local L=e.ns.L
    e.rows={{id=6,qty=1,buyout=8},{id=6,qty=2,buyout=20},{id=7,qty=1,buyout=9}}
    e:begin() e:reply()
    local page=e.ns.Panel.frame
    eq(e.ns.Scanner.job.phase,"loading")
    eq(page.progress.high,3) eq(page.progress.value,0)
    eq(page.spinner.shown,false)
    e.rows[3].link="item:7"
    e:event("ITEM_DATA_LOAD_RESULT",7,true) e:tick()
    eq(page.progress.value,1)
    assert(page.status.text:find("1 objet distinct",1,true))
    assert(page.status.text:find("2 annonces",1,true))
    e.npc="Horde" e:tick()
    eq(e.ns.Scanner.result,"marketChanged") eq(page.last.text,L.never)
    eq(page.progress.shown,false) eq(page.spinner.shown,false)
    assert(page.status.text:find(L.marketChanged,1,true))
    eq(e.calls,1)
end)
