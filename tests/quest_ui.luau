-- Run from the repository root: lune run tests/quest_ui.luau
-- Execute the production UI with GUI-event doubles; retain real Roblox layout types.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local R = require('@lune/roblox')
local source = fs.readFile('src/client/QuestUI.luau')
local theme = luau.load(fs.readFile('src/shared/VisualTheme.luau'), {environment={Color3=R.Color3}})()
local now = 0
local checks = 0
local function check(ok, message) checks += 1; assert(ok, message) end
local function signal()
    local callbacks = {}
    return {Connect = function(_, callback)
        table.insert(callbacks, callback)
        return {Disconnect = function() table.clear(callbacks) end}
    end, Fire = function() for _, callback in ipairs(table.clone(callbacks)) do callback() end end}
end
local Methods = {}
local function new(class)
    local props = {ClassName = class, Name = class, Children = {}, Visible = true,
        Activated = signal(), CanvasPosition = R.Vector2.zero}
    return setmetatable({}, {
        __index = function(_, key) return Methods[key] or props[key] end,
        __newindex = function(self, key, value)
            if key == 'Parent' then
                if props.Parent then
                    for i, child in ipairs(props.Parent.Children) do
                        if child == self then table.remove(props.Parent.Children, i); break end
                    end
                end
                props.Parent = value
                if value then table.insert(value.Children, self) end
            else props[key] = value end
        end,
    })
end
function Methods:IsA(class) return self.ClassName == class end
function Methods:GetChildren() return table.clone(self.Children) end
function Methods:FindFirstChild(name) for _, child in ipairs(self.Children) do if child.Name == name then return child end end end
function Methods:Destroy() for _, child in ipairs(self:GetChildren()) do child:Destroy() end; self.Parent = nil end
local UI = luau.load(source, {environment = {
    game={GetService=function() return {WaitForChild=function() return {WaitForChild=function() return 'VisualTheme' end} end} end},
    script={Parent={WaitForChild=function(_,name)return name end}},
    require=function(name)
        if name=="SeasonPanel" then
            local env={UDim2=R.UDim2,UDim=R.UDim,Vector2=R.Vector2,Color3=R.Color3,
                Instance={new=new},Enum=R.Enum,ColorSequence=R.ColorSequence,
                script={Parent={WaitForChild=function(_,id)return id end}}}
            env.require=function(id)
                assert(id=="SeasonArt")
                return luau.load(fs.readFile("src/client/SeasonArt.luau"), {environment=env})()
            end
            return luau.load(fs.readFile("src/client/SeasonPanel.luau"), {environment=env})()
        end
        assert(name=='VisualTheme'); return theme
    end,
    Instance = {new = new}, Color3 = R.Color3, UDim = R.UDim, UDim2 = R.UDim2, Vector2 = R.Vector2,
    Enum = R.Enum, workspace = {GetServerTimeNow = function() return 1000 + now end}, os = {clock = function() return now end},
}})()
local gui = new('ScreenGui')
local header = new('Frame'); header.Name = 'Header'; header.Parent = gui
gui.AbsoluteSize=R.Vector2.new(1050,650);gui.AbsolutePosition=R.Vector2.zero
header.AbsoluteSize=R.Vector2.new(282,82);header.AbsolutePosition=R.Vector2.new(760,4)
local calls, opens, closes, allowed = {}, 0, 0, true
local ui = UI.new(gui, {}, function(kind, id) table.insert(calls, {kind, id}) end, {
    CanOpen = function() return allowed end,
    OnOpen = function() opens += 1 end, OnClose = function() closes += 1 end,
})
local function snapshot(claimed)
    return {ServerNow = 1000 + now,PendingRewards={}, Daily = {Key = 'd:1', ResetAt = 1060, Tasks = {
        {Id = 'd:1:a', Title = 'Catch 10 Brr Brr Patapim', Progress = 9, Target = 10, Reward = 600, Claimed = false,Accepted=true,Giver='merchant',GiverName='Mara'},
        {Id = 'd:1:b', Title = 'Catch 20 creatures', Progress = 20, Target = 20, Reward = 300, Claimed = claimed or false,Accepted=true,Giver='merchant',GiverName='Mara'},
        {Id = 'd:1:fishing_time', Kind = 'activity', Unit = 'seconds', Title = 'Fish actively for 20 minutes', Progress = 73, Target = 1200, Reward = 900, Claimed = false,Accepted=false,Giver='rodsmith',GiverName='Lev'},
    }}, Weekly = {Key = 'w:1', ResetAt = 1000 + 604800, Tasks = {
        {Id = 'w:1:a', Title = 'Catch 300 creatures', Progress = 300, Target = 300, Reward = 6000, Claimed = false,Accepted=true,Giver='captain',GiverName='Captain Miron'},
    }}}
end
ui:Update(snapshot())
check(ui.Button.Text == 'QUESTS · 2', 'badge includes ready daily+weekly')
allowed = false; ui:Toggle(); check(not ui:IsOpen() and opens == 0, 'cannot open while fishing')
allowed = true; ui.Button.Activated:Fire(); check(ui:IsOpen() and opens == 1, 'button opens window')
local a = ui.List:FindFirstChild('Quest_d:1:a')
local b = ui.List:FindFirstChild('Quest_d:1:b')
check(a:FindFirstChild('QuestStatus').Text == 'IN PROGRESS', 'accepted task tracks progress')
check(b:FindFirstChild('QuestStatus').Text == 'TURN IN TO MARA', 'completed journal directs player to giver')
check(b:FindFirstChild('Claim')==nil and a:FindFirstChild('Claim')==nil, 'journal has no payout buttons')
check(b:FindFirstChild('Giver').Text=='Quest giver: Mara','giver displayed on completed quest')
now += 9; ui:Step(); check(#calls==0,'read-only journal never invokes legacy payout callback')
ui:Update(snapshot(true)); check(ui.List:FindFirstChild('Quest_d:1:b'):FindFirstChild('QuestStatus').Text == 'REWARD CLAIMED', 'server acknowledges NPC reward')
check(ui.Button.Text == 'QUESTS · 1', 'claimed leaves ready badge')
local times = ui.List:FindFirstChild('Quest_d:1:fishing_time')
local timeLabel
for _, child in ipairs(times:GetChildren()) do if child.ClassName == 'TextLabel' and child.Text == '1:13 / 20:00' then timeLabel = child end end
check(timeLabel ~= nil, 'seconds shown as minutes:seconds')
check(times:FindFirstChild('QuestStatus').Text=='ACCEPT FROM LEV','unaccepted assignment points to rodsmith')
check(string.find(ui.Countdown.Text, '00:00 UTC', 1, true) ~= nil, 'actual reset clock visible')
ui.Tabs.Weekly.Activated:Fire(); check(ui.Period == 'Weekly' and ui.List:FindFirstChild('Quest_w:1:a'), 'weekly tab shows different list')
check(string.find(ui.Countdown.Text, 'Monday', 1, true) ~= nil, 'weekly Monday reset visible')
check(ui.List:FindFirstChild('Quest_w:1:a'):FindFirstChild('QuestStatus').Text=='TURN IN TO CAPTAIN MIRON','weekly assignment points to captain')
ui:Update(snapshot(true)); ui.Tabs.Daily.Activated:Fire()
now = 61; ui:Step()
check(string.find(ui.Countdown.Text, 'Refreshing quests', 1, true) ~= nil, 'zero boundary visible')
check(#calls==0 and ui._claim==nil,'expired period cannot trigger a local payout')
local fresh = snapshot(); fresh.Daily.Key = 'd:2'; fresh.Daily.ResetAt = 2000; fresh.Daily.Tasks = {{Id='d:2:a',Title='New quest',Target=30,Progress=0,Reward=900,Claimed=false}}
ui:Update(fresh); check(ui.List:FindFirstChild('Quest_d:2:a') ~= nil and ui.List:FindFirstChild('Quest_d:1:a') == nil, 'rollover replaces tasks')
fresh.PendingRewards={merchant=300,captain=70};ui:Update(fresh)
check(ui.List:FindFirstChild('OutstandingRewards').Text:find('Mara: +300 coins',1,true)~=nil,'expired completed rewards remain visible')
local preserved = R.Vector2.new(0, 37); ui.List.CanvasPosition = preserved; ui:Update(fresh)
check(ui.List.CanvasPosition == preserved, 'incoming progress preserves scrolling')
ui:Close(); check(not ui:IsOpen() and closes == 1, 'close callback restores other HUD')
ui:Close(); check(closes == 1, 'closing already closed is quiet')
-- Execute the exact production header layout with GUI measurements at representative screens.
local client = fs.readFile('src/client/QuietCoveClient.client.luau')
luau.compile(client)
local first = assert(client:find('local headerWidth', 1, true))
local last = assert(client:find('bagButton.Activated:Connect', first, true))
local props = {header = {}, heading = {}, statsLabel = {}, timeLabel = {}, bagButton = {}, quests = {Button = {}}, voyage = {MapButton = {}, Nav = {}}, toast = {},
    actionButton={},footer={},help={},panel={},title={},track={},progressBg={},modal={},toastText={},cancelButton={}}
local env = table.clone(props); env.UDim2 = R.UDim2; env.Vector2=R.Vector2; env.Enum=R.Enum
env.updateStats=function()end;env.updateStage=function()end
local layout = luau.load(client:sub(first, last - 1) .. '\nreturn layoutHeader', {environment = env})()
local function rect(obj, pw, ph, px, py)
    return {x=px+obj.Position.X.Scale*pw+obj.Position.X.Offset, y=py+obj.Position.Y.Scale*ph+obj.Position.Y.Offset,
        w=obj.Size.X.Scale*pw+obj.Size.X.Offset, h=obj.Size.Y.Scale*ph+obj.Size.Y.Offset}
end
local function overlaps(a,b) return a.x < b.x+b.w and b.x < a.x+a.w and a.y < b.y+b.h and b.y < a.y+a.h end
for _, width in ipairs({320,375,568,580,1280,1920}) do
    layout(width,720)
    local hw, hh = width - 24, props.header.Size.Y.Offset
    local map = rect(props.voyage.MapButton,hw,hh,12,10)
    local quest = rect(props.quests.Button,hw,hh,12,10)
    local bag = rect(props.bagButton,hw,hh,12,10)
    for _, r in ipairs({map,quest,bag}) do
        check(r.x>=12 and r.x+r.w <= width-12 and r.y>=10 and r.y+r.h<=10+hh,'all HUD buttons fit width '..width)
    end
    check(not overlaps(map,quest) and not overlaps(map,bag) and not overlaps(quest,bag),'HUD buttons never overlap at width '..width)
end
local pass = {Day=7, Key="2026-12", ResetAt=3000, EndsAt=1168000, Tier=1, Step=100, XP=160,
    Tasks={{Title="Land 3 catches", Progress=3, Goal=3, XP=30},
        {Title="Catch 2 different species",Progress=1,Goal=2,XP=30},
        {Title="Catch an uncommon or better",Progress=0,Goal=1,XP=20}},
    PaidStatus="Offline",
    Free={Daily=40, Tiers={50,75,100,125,150,175,200,225,250,350}, Claimed=0, Available=90},
    Premium={Daily=80, Tiers={100,150,200,250,300,350,400,450,500,700}, Claimed=0, Available=180}}
local requests={}
ui.Callbacks.PassAction=function(name,day)table.insert(requests,{name,day})end
fresh.Pass=pass
ui:Update(fresh)
local passUI = ui.Pass
local function body() return passUI.Board:FindFirstChild("TrackArea") end
local function foot(name) return passUI.Board:FindFirstChild("Footer"):FindFirstChild(name) end
local function click(track,id) body():FindFirstChild(track.."Track"):FindFirstChild(id).Activated:Fire() end
check(passUI.Button.Parent==header and passUI.Badge.Visible and not ui.Tabs.Pass,"direct HUD entry with claim notification")
allowed=false;passUI.Button.Activated:Fire()
check(not ui:IsOpen(),"pass respects journal guards")
allowed=true;passUI.Button.Activated:Fire()
check(ui:IsOpen() and not ui.Journal.Visible and body():FindFirstChild("Free0"),"pass opens directly")
check(body():FindFirstChild("Free1"):FindFirstChild("Coins").Text=="+50","server tier amount")
check(body():FindFirstChild("Premium1"):FindFirstChild("Lock")~=nil,"premium gated")
check(body():FindFirstChild("Free1"):FindFirstChild("CoinArt")~=nil,"coin illustration")
click("Premium","Unavailable")
check(#requests==0,"unconfigured prompts are inert")
click("Free","Free")
check(#requests==1 and requests[1][1]=="Free" and requests[1][2]==7,"claim waits for server")
foot("Next").Activated:Fire()
check(body():FindFirstChild("Premium10"):FindFirstChild("Coins").Text=="+700","last page accessible")
local cached=passUI.Board
ui:Update(fresh)
check(cached==passUI.Board,"unchanged view keeps page")
foot("Previous").Activated:Fire()
check(body():FindFirstChild("Tier0")~=nil,"back to daily")
for _,size in ipairs({{320,600},{390,772},{480,310},{568,275},{660,335},{812,354},{1000,620},{1920,1080}}) do
    gui.AbsoluteSize=R.Vector2.new(size[1],size[2])
    local portrait = size[1]<size[2]
    header.AbsolutePosition=R.Vector2.new(portrait and 16 or size[1]-248,8)
    header.AbsoluteSize=R.Vector2.new(portrait and 140 or 116,82)
    ui:Step()
    local hud=passUI.Button
    local x=header.AbsolutePosition.X+hud.Position.X.Offset
    local y=header.AbsolutePosition.Y+hud.Position.Y.Offset
    check(x>=0 and x+hud.Size.X.Offset*passUI.HudScale.Scale<=size[1] and
        (y>=102 or x+hud.Size.X.Offset<=header.AbsolutePosition.X),"HUD clear of health and header")
    local board=passUI.Board
    local scale=board:FindFirstChild("UIScale").Scale
    check(board.Size.X.Offset*scale<=size[1] and board.Size.Y.Offset*scale<=size[2],"pass fits usable screen")
    for _,o in ipairs(body():GetChildren()) do
        if o.Name~="Path" then
            check(o.Position.X.Offset>=0 and o.Position.Y.Offset>=0 and o.Position.X.Offset+o.Size.X.Offset<=body().Size.X.Offset+1
                and o.Position.Y.Offset+o.Size.Y.Offset<=body().Size.Y.Offset+1,"track bounds "..o.Name)
        end
    end
    foot("Switch").Activated:Fire()
    check(body():FindFirstChild("Mission3") and not body():FindFirstChild("FreeTrack"),"mission page")
    foot("Switch").Activated:Fire()
end
local active=table.clone(pass)
active.PaidStatus="Active"
fresh.Pass=active;ui:Update(fresh)
click("Premium","Premium")
check(#requests==2 and requests[2][1]=="Premium","active premium claim")
local bought=table.clone(pass)
bought.PaidStatus="Buy"
bought.Free=table.clone(pass.Free)
bought.Free.CheckedIn=true;bought.Free.Claimed=1;bought.Free.Available=0
fresh.Pass=bought;ui:Update(fresh)
check(not passUI.Badge.Visible and body():FindFirstChild("Free1"):FindFirstChild("Collected"),"collected badge and paid track ignored")
click("Premium","Buy")
check(#requests==3 and requests[3][1]=="Buy","purchase request")
now=3001;ui:Step()
click("Premium","Buy")
check(#requests==3,"stale snapshot cannot prompt")
passUI.Board:FindFirstChild("Banner"):FindFirstChild("Close").Activated:Fire()
check(not ui:IsOpen() and not passUI.Board,"pass closes and releases images")
ui.Button.Activated:Fire()
check(ui.Journal.Visible and not ui.ShowPass,"quests open separately")
ui:Destroy(); check(ui.Host.Parent == nil and ui.Button.Parent == nil and passUI.Button.Parent==nil, 'UI cleans up')

print('PASS QuestUI '..checks..' functional/layout checks; production module and client compile')
