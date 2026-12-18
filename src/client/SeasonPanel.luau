-- One entry on the HUD, sharing the journal's modal guards and server clock.
-- Only visible rewards are drawn. The server still chooses all amounts and tiers.
local Art = require(script.Parent:WaitForChild("SeasonArt"))
local box, edge = Art.box, Art.edge
local Panel = {}
Panel.__index = Panel
local rgb = Color3.fromRGB
local ink, deep, ocean = rgb(7,22,59), rgb(13,39,87), rgb(22,71,138)
local white, ice, aqua = rgb(255,255,255), rgb(186,232,255), rgb(78,248,231)
local lemon, gold, orange = rgb(255,248,131), rgb(255,207,38), rgb(255,142,14)
local lime, green = rgb(174,255,86), rgb(40,202,90)
local violet, grape = rgb(155,101,246), rgb(89,52,174)
local blue, teal = rgb(36,188,242), rgb(13,108,194)
local pale, muted = rgb(94,143,188), rgb(46,85,133)

local function text(p, name, value, x, y, w, h, size, color, display, left)
    local t = box(p, name, x, y, w, h, nil, nil, nil, "TextLabel")
    t.Text = value
    t.Font = display and Enum.Font.FredokaOne or Enum.Font.GothamBold
    t.TextColor3 = color
    t.TextSize = size
    if left then t.TextXAlignment = Enum.TextXAlignment.Left end
    if display and color ~= ink then
        t.TextStrokeColor3 = ink
        t.TextStrokeTransparency = .15
    end
    return t
end

local function button(p, name, x, y, w, h, top, bottom, callback)
    local b = edge(box(p, name, x, y, w, h, top, 10, bottom, "TextButton"), ink, 2)
    b.Text = ""
    b.AutoButtonColor = callback ~= nil
    b.Active = callback ~= nil
    b.Selectable = callback ~= nil
    if callback then b.Activated:Connect(callback) end
    return b
end

local function progress(p, x, y, w, h, ratio)
    local bg = box(p, "Rail", x, y, w, h, ink, h/2)
    if ratio > 0 then
        box(bg, "Fill", 2, 2, math.max(2, math.round((w-4)*ratio)), h-4, lime, h/2, green)
    end
    return bg
end

local function tierProgress(v)
    return v.Tier >= #v.Free.Tiers and 1 or v.XP % v.Step / v.Step
end

function Panel.new(gui, header, ui)
    local self = setmetatable({Gui=gui, Header=header, UI=ui}, Panel)
    local b = button(header, "CovePassButton", 0, 0, 132, 48, lemon, orange, function()
        ui:Toggle(true)
    end)
    b.ZIndex = 14
    Art.ticket(b, 24, 23, .65)
    text(b, "Title", "COVE PASS", 41, 3, 88, 23, 13, ink, true)
    self.Meter = box(b, "Progress", 47, 27, 77, 10, ink, 5)
    self.Fill = box(self.Meter, "Fill", 2, 2, 0, 6, lime, 3, green)
    self.Badge = edge(box(b, "Ready", 119, -9, 23, 23, rgb(255,104,74), 12, rgb(222,35,74)), ink)
    text(self.Badge, "Alert", "!", 0, -1, 23, 23, 18, white, true)
    self.Badge.Visible = false
    self.Button = b
    self.HudScale = Instance.new("UIScale")
    self.HudScale.Parent = b
    return self
end

-- Support both the compact island HUD and the full-width header on older maps.
function Panel:Layout()
    local header, gui = self.Header, self.Gui
    local size, pos = header.AbsoluteSize, header.AbsolutePosition - gui.AbsolutePosition
    if size == self.HeaderSize and pos == self.HeaderPos and self.Size == gui.AbsoluteSize then return end
    self.HeaderSize, self.HeaderPos, self.Size = size, pos, gui.AbsoluteSize
    local wide = pos.X >= 154
    local zoom = wide and 1 or math.clamp((size.X-8)/132, .92, 1)
    self.HudScale.Scale = zoom
    local x = wide and -144 or math.min(size.X-132*zoom, self.Size.X-pos.X-140)
    self.Button.Position = UDim2.fromOffset(math.round(x), wide and 26 or size.Y+20)
    if self.UI.ShowPass and self.UI:IsOpen() then self:Draw() end
end

local function sameView(a, b)
    if a == b then return true end
    if not a or not b or a.Key~=b.Key or a.Day~=b.Day or a.XP~=b.XP or a.PaidStatus~=b.PaidStatus then return false end
    for _,key in ipairs({"Free","Premium"}) do
        local x,y = a[key],b[key]
        if x.CheckedIn~=y.CheckedIn or x.Claimed~=y.Claimed or x.Available~=y.Available then return false end
    end
    for i,job in ipairs(b.Tasks) do
        if not a.Tasks[i] or a.Tasks[i].Progress~=job.Progress then return false end
    end
    return true
end

function Panel:Update(view)
    local changed = not sameView(self.View, view)
    local reset = view and (not self.View or self.View.Day ~= view.Day)
    self.View = view
    if view then
        self.Fill.Size = UDim2.fromOffset(math.round(tierProgress(view)*73), 6)
    end
    self:Tick()
    if reset then self.First = nil end
    if changed and self.UI.ShowPass and self.UI:IsOpen() then self:Draw() end
end

function Panel:Tick()
    local v = self.View
    if not v then self.Badge.Visible = false; return end
    local now = self.UI:_serverNow()
    self.Badge.Visible = now < v.ResetAt and (v.Free.Available>0 or v.PaidStatus=="Active" and v.Premium.Available>0)
    if not self.UI.ShowPass or not self.UI:IsOpen() or not self.Timer then return end
    local minutes = math.max(0, math.ceil((v.EndsAt-now)/60))
    self.Timer.Text = string.format("Ends in %dd %dh %dm", math.floor(minutes/1440), math.floor(minutes/60)%24, minutes%60)
    if now >= v.ResetAt then self.Timer.Text = "Refreshing season…" end
end

function Panel:Close()
    self.Timer = nil
    if self.Board then self.Board:Destroy(); self.Board = nil end
end

local function actionFor(key, v)
    local track = v[key]
    if key=="Premium" and v.PaidStatus~="Active" then
        local label = ({Offline="Coming soon", Checking="Checking…", Closing="Sales closed",
            Retry="Check access", Buy="Get Premium"})[v.PaidStatus]
        local canBuy = v.PaidStatus=="Buy" or v.PaidStatus=="Retry"
        return label or "Locked", canBuy and "Buy" or nil
    end
    if track.Available>0 then return "Collect +"..track.Available, key end
    return "Collected", nil
end

function Panel:Track(p, key, y, w, h, stacked)
    local v = self.View
    local premium = key=="Premium"
    local tint = premium and gold or aqua
    local t = box(p, key.."Track", 0, y, w, h, premium and grape or teal, 10, deep)
    local action, id = actionFor(key,v)
    local bw = stacked and math.min(152,w*.48) or w-12
    local bh = math.min(48, stacked and h-6 or math.max(44,h*.35))
    local bx, by = w-bw-6, stacked and (h-bh)/2 or h-bh-7
    local tw = stacked and bx or w
    local titleHeight = stacked and h or by
    local detail = titleHeight>=72
    local title = premium and "PREMIUM" or "FREE"
    text(t, "Track", title, 0, detail and -10 or 0, tw, titleHeight,
        math.min(23, math.floor(tw/6.1)), tint, true)
    if detail then
        text(t, "Bonus", v[key].CheckedIn and "Daily claimed" or "Daily +"..v[key].Daily.." coins",
            0, titleHeight/2+6, tw, 22, 12, white)
    end
    local function request()
        if self.UI.Callbacks.PassAction and self.UI:_serverNow()<v.ResetAt then
            self.UI.Callbacks.PassAction(id,v.Day)
        end
    end
    local buy = id=="Buy"
    local b = button(t, id or "Unavailable", bx, by, bw, bh, id and (buy and lemon or lime) or muted,
        id and (buy and orange or green) or deep, id and request or nil)
    text(b, "Caption", action, 0, 0, bw, bh, math.min(17,math.floor(bw/7.7)), id and ink or ice, true)
end

local function reward(p, v, key, tier, x, y, w, h)
    local track = v[key]
    local premium = key=="Premium"
    local gated = premium and v.PaidStatus~="Active"
    local claimed = tier==0 and track.CheckedIn or tier>0 and tier<=track.Claimed
    local ready = not gated and not claimed and tier<=v.Tier
    local final = tier==#track.Tiers
    local top = premium and violet or blue
    local bottom = premium and grape or teal
    local card = box(p, key..tier, x, y, w, h, claimed and muted or top, 10, claimed and deep or bottom)
    edge(card, ready and lime or (final and gold or ink), ready and 3 or 2)
    local amount = tier==0 and track.Daily or track.Tiers[tier]
    local labelHeight = math.clamp(math.floor(h*.24),22,35)
    local cy = (h-labelHeight)/2+1
    local artSize = math.min((w-12)/90, (h-labelHeight-6)/62, 1.48)
    local halo = box(card, "Glow", w/2-29*artSize, cy-29*artSize, 58*artSize, 58*artSize, white, 60)
    halo.BackgroundTransparency = .84
    Art.reward(card, w/2, cy, artSize, tier, premium, final)
    text(card, "Coins", "+"..amount, 0, h-labelHeight-3, w, labelHeight,
        math.min(labelHeight-2, math.floor(w/3.4)), white, true)
    if claimed then
        Art.check(card,w-12,12,.84)
    elseif not ready then
        Art.lock(card,w-12,11,.67)
    else
        box(card,"Ready",6,6,10,10,lime,5)
    end
end

function Panel:Rewards(body, w, h, footer, stacked)
    local v = self.View
    local labelWidth = stacked and 0 or math.clamp(math.floor(w*.21),116,166)
    local trackHeight = stacked and 56 or 0
    local lane = h<220 and 32 or 42
    local count = #v.Free.Tiers
    local slots = math.min(count+1, math.clamp(math.floor((w-labelWidth)/(stacked and 96 or 115)), 3, 6))
    local pitch = (w-labelWidth)/slots
    local row = math.floor((h-lane)/2)-trackHeight
    local bottom = trackHeight+row+lane
    local cardWidth = math.floor(pitch)-12
    self:Track(body,"Premium",0,stacked and w or labelWidth-4,stacked and trackHeight-6 or row,stacked)
    self:Track(body,"Free",bottom,stacked and w or labelWidth-4,stacked and trackHeight-6 or row,stacked)
    local mid = trackHeight+row+lane/2
    local start = self.First
    if not start then
        -- Keep the check-in visible until collected. Then focus on the next unlock.
        start = v.Free.CheckedIn and not (v.PaidStatus=="Active" and not v.Premium.CheckedIn) and math.max(0,v.Tier-1) or 0
    end
    local lastStart = count+1-slots
    start = math.clamp(start,0,lastStart)
    self.First = start
    local span = w-labelWidth
    local rail = box(body,"Path",labelWidth,mid-4,span,8,ink,4)
    local open = math.clamp((v.Tier-start+.5+(v.Tier<count and tierProgress(v) or .5))*pitch,0,span)
    if open>0 then box(rail,"Earned",0,1,open,6,lemon,3,orange) end
    for i=0,slots-1 do
        local tier = i+start
        local cx = math.floor(labelWidth+(i+.5)*pitch)
        local left = cx-math.floor(cardWidth/2)
        reward(body,v,"Premium",tier,left,trackHeight,cardWidth,row)
        reward(body,v,"Free",tier,left,bottom+trackHeight,cardWidth,row)
        local unlocked = tier<=v.Tier
        local tw = tier==0 and 62 or 33
        local th = lane-10
        local mark = edge(box(body,"Tier"..tier,cx-tw/2,mid-th/2,tw,th,
            unlocked and lemon or ocean,th/2,unlocked and orange or deep),ink)
        text(mark,"Level",tier==0 and "DAILY" or tostring(tier),0,0,tw,th,tier==0 and 13 or 17,unlocked and ink or white,true)
    end
    local function arrow(name, x, direction, enabled)
        local b = button(footer,name,x,0,46,44,enabled and blue or muted,enabled and teal or deep,
            enabled and function()
                self.First = math.clamp(start+slots*direction,0,lastStart)
                self:Draw()
            end or nil)
        for _,s in ipairs({-1,1}) do
            box(b,"Chevron",15,19+5*s,16,6,enabled and white or pale,3).Rotation=-s*direction*45
        end
    end
    local length = math.min(w - footer:FindFirstChild("Switch").Size.X.Offset - 12, 232)
    arrow("Previous",w-length,-1,start>0)
    arrow("Next",w-46,1,start<lastStart)
    local range = math.max(1,start).."–"..(start+slots-1)
    text(footer,"Range",(length>=196 and "Tiers " or "")..range,w-length+46,0,length-92,44,14,white)
end

function Panel:Missions(body, w, h, stacked)
    local tasks = self.View.Tasks
    local line = math.floor((h-6)/math.max(1,#tasks))
    for i,job in ipairs(tasks) do
        local y = (i-1)*line
        local row = box(body,"Mission"..i,0,y,w,line-6,ocean,11,deep)
        local done = job.Progress>=job.Goal
        local cx = stacked and 24 or 34
        local x = cx*2
        local height = line-6
        local bonus = stacked and 69 or 102
        local right = w-bonus-10
        if done then Art.check(row,cx,height/2,1.05)
        else Art.ticket(row,cx,height/2,stacked and .56 or .7) end
        local titleHeight = math.min(height-18,stacked and 52 or 32)
        local y0 = (height-titleHeight-16)/2
        local label = text(row,"Task",job.Title,x,y0,right-x-4,titleHeight,stacked and 13 or 16,white,false,true)
        label.TextWrapped=true
        local barY = y0+titleHeight
        progress(row,x,barY+4,right-x-46,9,math.clamp(job.Progress/job.Goal,0,1))
        text(row,"Count",job.Progress.."/"..job.Goal,right-46,barY-2,44,20,12,ice)
        local chip = box(row,"XP",right,height/2-17,bonus,34,done and lime or lemon,10,done and green or orange)
        text(chip,"Amount","+"..job.XP.." XP",0,0,bonus,34,stacked and 13 or 17,ink,true)
    end
end

function Panel:Draw()
    self:Close()
    local size = self.Size
    local stacked = size.X<516 and size.Y>=466
    local scale = math.min(1,(size.X-20)/(stacked and 290 or 485),(size.Y-16)/(stacked and 450 or 315))
    if scale<=0 then return end
    local w = math.min(960, math.floor((size.X-20)/scale))
    local h = math.min(stacked and 630 or 530, math.floor((size.Y-16)/scale))
    local short = h<385
    local margin = w<650 and 12 or 20
    local wide = w-2*margin
    local top = stacked and 120 or (short and 65 or 82)
    local foot = short and 60 or 70
    local board = edge(box(self.UI.Host,"CovePass",0,0,w,h,ocean,18,ink),ink,3)
    self.Board = board
    board.AnchorPoint = Vector2.new(.5,.5)
    board.Position = UDim2.fromScale(.5,.5)
    local zoom = Instance.new("UIScale")
    zoom.Scale = scale
    zoom.Parent = board
    local band = box(board,"Banner",0,0,w,top-8,rgb(34,143,218),16,ocean)
    local mid = stacked and 34 or (top-8)/2
    local small = w<660 or short
    Art.ticket(band,margin+25,mid,small and .74 or .94)
    local tx = margin+(small and 54 or 64)
    text(band,"Title","COVE PASS",tx,mid-26,small and 158 or 200,33,small and 23 or 29,gold,true,true)
    self.Timer = text(band,"Countdown","",tx,mid+5,157,19,12,white,false,true)
    local close = button(band,"Close",w-margin-44,mid-22,44,44,rgb(255,110,92),rgb(225,37,76),function() self.UI:Close() end)
    for _,angle in ipairs({45,-45}) do box(close,"Cross",9,19,26,6,white,3).Rotation=angle end
    local v = self.View
    if not v then
        text(board,"Loading","Loading rewards…",0,top,w,64,20,ice,true)
        return
    end
    self:Tick()
    local px = stacked and margin or math.max(tx+(small and 161 or 204),w*.46)
    local pw = stacked and wide or w-margin-66-px
    local py = stacked and 84 or mid
    local maxed = v.Tier==#v.Free.Tiers
    text(band,"Tier","TIER "..v.Tier.." / "..#v.Free.Tiers,px,py-21,pw,20,15,white,true,true)
    local xp = text(band,"XP",maxed and "MAX" or (v.XP%v.Step.." / "..v.Step.." XP"),px,py-21,pw,20,13,white)
    xp.TextXAlignment = Enum.TextXAlignment.Right
    progress(band,px,py+3,pw,14,tierProgress(v))

    local bh = h-top-foot
    local body = box(board,"TrackArea",margin,top,wide,bh)
    local footer = box(board,"Footer",margin,h-foot+(foot-44)/2,wide,44)
    local switchWidth = math.min(166,wide-156)
    local toggle = button(footer,"Switch",0,0,switchWidth,44,lemon,orange,function()
        self.Jobs = not self.Jobs
        self:Draw()
    end)
    text(toggle,"Tab",self.Jobs and "Rewards" or "Missions",0,0,switchWidth,44,18,ink,true)
    if self.Jobs then
        self:Missions(body,wide,bh,stacked)
        local hint = text(footer,"Help","+5 XP per catch  ·  +20 XP on daily Free claim  ·  Resets at 00:00 UTC",
            switchWidth+8,0,wide-switchWidth-8,44,stacked and 11 or 13,ice)
        hint.TextWrapped = true
    else
        self:Rewards(body,wide,bh,footer,stacked)
        if wide>=710 then
            text(footer,"Help","Catch fish to earn XP and unlock tiers",switchWidth+4,0,wide-switchWidth-244,44,13,ice)
        end
    end
end

return Panel
