-- Real profiles, catch flow and journal remote, with no access to Roblox's paid APIs.
local Environment=require("./helpers/server_environment")
local R=require("@lune/roblox")
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local checks=0
local function check(ok,label) checks+=1; assert(ok,label) end
local env=Environment.new()
env:Start()
local player=env:Player(641)
env.Players.PlayerAdded:Fire(player)
local data=env.Profiles.Get(player)
local config=env.Config
local Pass=env.modules.SeasonPass
local function latest()return env:Last(player,"Quests").Pass end
local v=latest()
local tester=env:Player(642,true)
env.Players.PlayerAdded:Fire(tester)
env:Fire(tester,"Pass","Free",v.Day)
local sandbox=env.Profiles.Get(tester)
check(sandbox.Season.DailyFree and sandbox.Season.XP==20 and sandbox.Coins==1000000000,"tester can claim XP at cap")
check(not env.Profiles.Records[tester].Data.Season.DailyFree,"tester grant stays in throwaway profile")
env.Players.PlayerRemoving:Fire(tester)
local full={Coins=1000000000}
local amount,reason=Pass.Claim(full,config,v.Day*86400,"Free",v.Day,false)
check(amount==0 and reason=="Full" and not full.Season.DailyFree,"normal capped wallet preserves claim")
check(v.Total==#config.Fish and v.Caught==0 and not v.Qualified,"unearned finale")
check(v.PaidStatus=="Offline" and v.PrizeStatus=="Offline","disabled configuration")
local ids={}
for _,fish in ipairs(config.Fish)do
    check(not ids[fish.Id],"duplicate "..fish.Id);ids[fish.Id]=true
    local possible=false
    for _,rod in ipairs(config.Rods)do
        for _,island in ipairs(config.Islands)do
            if config.Eligible(fish,island.Id,rod.MaxKg,true,rod.Quality) then possible=true end
        end
    end
    check(possible,"unreachable catalog species: "..fish.Id)
end
env:Fire(player,"Pass","Premium",v.Day)
env:Fire(player,"Pass","Free",v.Day-1)
env:Fire(player,"Pass",{Coins=9999999},v.Day)
check(data.Coins==0,"paid, stale and malformed claims denied")
env:Fire(player,"Pass","Free",v.Day)
check(data.Coins==40 and data.Season.XP==20 and latest().Free.Available==0,"server check-in")
env:Advance(1)
env:Fire(player,"Pass","Free",v.Day)
check(data.Coins==40,"duplicate check-in")
env:Fire(player,"Begin")
local token=env:Last(player,"Stage").Id
env:Advance(.3);env:Fire(player,"Release",token)
for _=1,30 do env:Advance(.5); if env:Last(player,"Stage").Stage=="Bite" then break end end
env:Fire(player,"Hook",token);env.reelResult="caught";env:Advance(.12)
check(data.Season.Catches==1 and data.Season.XP>=25,"won cast progresses missions")
local earnedXP=data.Season.XP
env.Players.PlayerRemoving:Fire(player)
local returning=env:Player(641)
env.Players.PlayerAdded:Fire(returning)
data=env.Profiles.Get(returning)
check(data.Season.DailyFree and data.Season.XP==earnedXP and data.TotalCaught==1,"pending catch recovery counts once")
check(data.Coins==40,"currency and cursor persist together")
local t=1767139200 -- 2025-12-31 UTC
local profile={Coins=0,Bestiary={bogus=true}}
for _,fish in ipairs(config.Fish)do profile.Bestiary[fish.Id]=true end
profile.Bestiary[config.Fish[1].Id]=false
check(not Pass.Snapshot(profile,config,t).Qualified,"unknown ID cannot fill a missing species")
profile.Bestiary[config.Fish[1].Id]=true
check(Pass.Snapshot(profile,config,t).Qualified,"all actual species qualify")
local rare
for _,fish in ipairs(config.Fish) do if fish.Rarity>=2 then rare=fish.Id;break end end
for i=1,6 do Pass.Record(profile,config,{Species=i==1 and rare or config.Fish[1].Id},t) end
local day=math.floor(t/86400)
check(profile.Season.XP==110,"automatic mission bonuses paid once")
check(Pass.Claim(profile,config,t,"Free",day,false)==90,"daily plus tier")
check(Pass.Claim(profile,config,t,"Premium",day,false)==0,"free users cannot claim paid")
check(Pass.Claim(profile,config,t,"Premium",day,true)==180,"late premium retroactive grant")
check(Pass.Claim(profile,config,t,"Premium",day,true)==0,"no paid duplicate")
local nextMonth=Pass.Snapshot(profile,config,t+86400)
check(nextMonth.Key=="2026-01" and nextMonth.XP==0 and nextMonth.Qualified,"month rollover retains finale")
check(Pass.Claim(profile,config,t+86400,"Free",day,true)==0,"delayed claim blocked")
check(Pass.Claim(profile,config,t+86400,"Free",day+1,false)==40,"new check-in")
local tomorrow=Pass.Snapshot(profile,config,t+172800)
check(tomorrow.XP==20 and not tomorrow.Free.CheckedIn and tomorrow.Tasks[1].Progress==0,"daily rollover keeps XP")
local leap=Pass.Snapshot(profile,config,1709164800)
check(leap.Key=="2024-02" and leap.EndsAt==1709251200,"UTC leap day")
local raw={Key=leap.Key,Day=leap.Day,XP=0/0,Species={bogus=true},Catches=-2,Free=1e9}
local cleaned=Pass.Clean(raw,config,1709164800)
check(cleaned.XP==0 and cleaned.Free==0 and cleaned.Catches==0 and next(cleaned.Species)==nil,"sanitize old records")

-- Exercise actual Marketplace event wiring with controlled results, never a live purchase.
local function signal()
    return {Connect=function(self,callback)self.fire=callback end}
end
local market={PromptGamePassPurchaseFinished=signal(),PromptPurchaseFinished=signal(),
    paid=false,hasItem=false,price=0,stock=1,offers=0,purchases=0}
function market:UserOwnsGamePassAsync(id,pass) assert(id==641 and pass==88);return self.paid end
function market:PromptGamePassPurchase(who,pass)assert(who==returning and pass==88);self.purchases+=1 end
function market:PlayerOwnsAssetAsync(who,asset)assert(who==returning and asset==77);return self.hasItem end
function market:GetProductInfoAsync(id,kind)
    assert(id==77 and kind==R.Enum.InfoType.Asset)
    return {AssetId=77,IsForSale=true,Remaining=self.stock,PriceInRobux=self.price}
end
function market:PromptPurchase(who,id)assert(who==returning and id==77);self.offers+=1 end
local settings={PassIds={["2026-01"]=88},SahurAssetId=77,UniverseId=31}
local game={GameId=31,GetService=function(_,name)if name=="RunService" then return env.RunService end;return market end}
local Service=luau.load(fs.readFile("src/server/SeasonService.luau"),{environment={
    game=game,Enum=R.Enum,script={Parent=env.server},task={spawn=function(fn)fn()end},
    require=function(obj)if obj.Name=="SeasonPass"then return Pass end;assert(obj.Name=="SeasonSettings");return settings end}})()
local service=Service.new(config,env.Profiles,function()end,function()end)
local now=t+86400
local function view()return service:Snapshot(returning,data,now)end
local function request(action) service:Request(returning,action,day+1,now);now+=6 end
check(view().PaidStatus=="Buy","offer enabled only on matching universe")
request("Buy");check(market.purchases==1,"correct offer")
market.PromptGamePassPurchaseFinished.fire(returning,88,true)
check(view().PaidStatus=="Retry","event alone is not an entitlement")
market.paid=true;market.PromptGamePassPurchaseFinished.fire(returning,89,true)
check(view().PaidStatus=="Retry","foreign offer ignored")
market.PromptGamePassPurchaseFinished.fire(returning,88,true)
check(view().PaidStatus=="Active","ownership independently verified")
request("Avatar");check(market.offers==0,"incomplete inventory locked")
for _,fish in ipairs(config.Fish)do data.Bestiary[fish.Id]=true end
market.price=10;request("Avatar");market.price=0;market.stock=0;request("Avatar")
check(market.offers==0,"paid and sold-out item never prompted")
market.stock=1;request("Avatar")
request("Avatar")
check(market.offers==1,"official prompt after all species")
market.PromptPurchaseFinished.fire(returning,77,true)
check(view().PrizeStatus~="Owned","purchase event cannot forge inventory")
market.hasItem=true;request("Avatar")
check(view().PrizeStatus=="Owned" and market.offers==1,"inventory ownership stops repeat offers")
check(service:Snapshot(returning,data,now+32*86400).PaidStatus=="Offline","previous pass cannot unlock next month")
env.Players.PlayerRemoving:Fire(returning)
local again=env:Player(641)
env.Players.PlayerAdded:Fire(again)
check(env.Profiles.Get(again).SahurQualified,"permanent milestone survives rejoin")
print("PASS Cove Pass",checks,"checks,",#config.Fish,"reachable species")
