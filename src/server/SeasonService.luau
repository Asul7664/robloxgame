-- Server-only commerce boundary. No IDs, prices, eligibility or payout amounts from clients.
local Pass = require(script.Parent:WaitForChild("SeasonPass"))
local Settings = require(script.Parent:WaitForChild("SeasonSettings"))
local Service = {}
Service.__index = Service

local function validId(id)
    return type(id)=="number" and id>0 and id<2^53 and id%1==0
end
local function passId(key)
    local id=Settings.PassIds[key]
    if not validId(id) then return nil end
    for other, otherId in pairs(Settings.PassIds) do
        if other ~= key and otherId == id then return nil end
    end
    return id
end
function Service.new(config,profiles,notify,refresh)
    local self=setmetatable({Config=config,Profiles=profiles,Notify=notify,Refresh=refresh,Players={}},Service)
    if validId(Settings.UniverseId) and game.GameId==Settings.UniverseId
        and not game:GetService("RunService"):IsStudio() then
        self.Market=game:GetService("MarketplaceService")
        self.Market.PromptGamePassPurchaseFinished:Connect(function(player,id,purchased)
            local p=self.Players[player]
            if p and p.PassId==id and purchased then self:_ownership(player,p,true) end
        end)
        self.Market.PromptPurchaseFinished:Connect(function(player,id,purchased)
            local p=self.Players[player]
            if p and p.Offered and id==Settings.SahurAssetId then
                p.Offered=nil
                if purchased then self:_avatar(player,p,false) else self.Refresh(player) end
            end
        end)
    end
    return self
end
function Service:Remove(player)
    self.Players[player]=nil
end
function Service:_live(player,p)
    local data=self.Profiles.Get(player)
    return self.Players[player]==p and data and not data.TestMode and data
end
function Service:_ownership(player,p,afterSale)
    if not p.PassId or p.Owned then return end
    if p.Checking then
        if afterSale then p.Recheck=true end
        return
    end
    p.Checking=true
    task.spawn(function()
        local ok,owns=pcall(self.Market.UserOwnsGamePassAsync,self.Market,player.UserId,p.PassId)
        if not self:_live(player,p) then return end
        p.Checking=false
        p.Checked=ok and (not afterSale or owns==true)
        p.Owned=ok and owns==true
        if p.Recheck and not p.Owned then
            p.Recheck=nil
            self:_ownership(player,p,true)
            return
        end
        self.Refresh(player)
    end)
end
function Service:Snapshot(player,data,now)
    local view=Pass.Snapshot(data,self.Config,now)
    local p=self.Players[player]
    if not p or p.Key~=view.Key then
        p={Key=view.Key,Owned=false,NextRequest=0}
        self.Players[player]=p
        if self.Market and not data.TestMode then
            p.PassId=passId(view.Key)
            if p.PassId then self:_ownership(player,p,false) end
        end
    end
    view.PaidStatus=not p.PassId and "Offline" or p.Owned and "Active"
        or p.Checking and "Checking" or not p.Checked and "Retry"
        or view.EndsAt-now <= 86400 and "Closing" or "Buy"
    view.PrizeStatus=(not self.Market or data.TestMode or not validId(Settings.SahurAssetId))
        and "Offline" or p.HasAvatar and "Owned" or p.Busy and "Checking" or "Ready"
    return view
end
function Service:_avatar(player,p,prompt)
    local data=self:_live(player,p)
    local id=Settings.SahurAssetId
    if not data or not validId(id) or not self.Market or p.Busy or p.HasAvatar then return end
    if prompt and p.Offered and os.clock()-p.Offered < 90 then return end
    Pass.Collection(data,self.Config)
    if not data.SahurQualified then return end
    p.Busy=true
    local function done(message)
        p.Busy=false
        if self:_live(player,p) then
            self.Refresh(player)
            if message then self.Notify(player,message) end
        end
    end
    local market=self.Market
    local ok,owns=pcall(market.PlayerOwnsAssetAsync,market,player,id)
    if not self:_live(player,p) then return end
    if not ok then return done("Roblox inventory unavailable. Try again later.") end
    if owns then
        p.HasAvatar=true
        return done("Tung Tung Sahur is in your Roblox inventory!")
    end
    if not prompt then return done("Check your Roblox inventory, then retry if necessary.") end
    local success,info=pcall(market.GetProductInfoAsync,market,id,Enum.InfoType.Asset)
    if not self:_live(player,p) then return end
    -- Reject paid or unknown pricing before opening the native Roblox confirmation.
    if not success or type(info)~="table" or info.AssetId~=id or info.IsForSale~=true
        or info.PriceInRobux~=0 or (type(info.Remaining)=="number" and info.Remaining<=0) then
        return done("Free stock unavailable. Your collection milestone is saved.")
    end
    p.Offered=os.clock()
    local opened=pcall(market.PromptPurchase,market,player,id,false)
    if not opened then p.Offered=nil; return done("Roblox could not open the offer. Try later.") end
    done()
end
function Service:Request(player,action,day,now)
    local data=self.Profiles.Get(player)
    if not data or type(action)~="string" or day~=math.floor(now/86400) then return end
    local p=self.Players[player]
    if not p or not data.Season or data.Season.Day~=day or p.Key~=data.Season.Key then return end
    if action=="Free" or action=="Premium" then
        local amount,reason=Pass.Claim(data,self.Config,now,action,day,p.Owned)
        if amount>0 then
            self.Refresh(player)
            self.Notify(player,data.TestMode and "Cove Pass claimed in tester mode." or "Cove Pass  +"..amount.." coins")
        elseif reason=="Full" then
            self.Notify(player,"Wallet full. Spend coins, then collect before reset.")
        end
        return
    end
    if not self.Market or data.TestMode or p.NextRequest>now then return end
    p.NextRequest=now+5
    if action=="Avatar" then
        self:_avatar(player,p,true)
    elseif action=="Buy" and p.PassId and not p.Owned and not p.Checking then
        if not p.Checked then self:_ownership(player,p,false); return end
        if Pass.Snapshot(data,self.Config,now).EndsAt-now<=86400 then return end
        local ok=pcall(self.Market.PromptGamePassPurchase,self.Market,player,p.PassId)
        if not ok then self.Notify(player,"Roblox purchase unavailable. Try later.") end
    end
end
return Service
