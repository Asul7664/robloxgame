-- Real touch/modal/fishing/combat/boat handlers with deterministic engine doubles.
local fs=require('@lune/fs')
local luau=require('@lune/luau')
local R=require('@lune/roblox')
local Environment=require('./helpers/combat_environment')
local checks=0
local function check(value,message) checks+=1;assert(value,message)end
local env=Environment.new()
local player=env:AddPlayer(1,true)
local function signal()return env:Node('RemoteEvent').OnClientEvent end
env.UIS.WindowFocusReleased=signal();env.UIS.WindowFocused=signal()
env.UIS.TouchEnabled=true;env.UIS.MouseEnabled=false;env.UIS.PreferredInput=env.Enum.PreferredInput.Touch
env.UIS.IsKeyDown=function()return false end
local newInstance=env.Globals.Instance.new
env.Globals.Instance.new=function(class,parent)
    local obj=newInstance(class,parent)
    if class=='TextButton' then obj.InputBegan=signal();obj.Activated=signal() end
    if class=='Frame' or class=='TextButton' then obj.Visible=true end
    return obj
end
local paths={TouchButton='src/client/TouchButton.luau',MobileControls='src/client/MobileControls.luau',ClientActions='src/client/ClientActions.luau'}
for name in pairs(paths)do
    if not env.ClientScript.Parent:FindFirstChild(name)then env:Node('ModuleScript',name,env.ClientScript.Parent)end
end
env:Node('ModuleScript','ModelPreview',env.ClientScript.Parent)
local originalRequire=env.Globals.require
env.Globals.require=function(module)
    if module.Name=='ModelPreview'then return{Create=function()end}end
    if paths[module.Name]then
        if not env.Modules[module.Name]then env.Modules[module.Name]=env:Execute(paths[module.Name])end
        return env.Modules[module.Name]
    end
    return originalRequire(module)
end
local Mobile=env.Globals.require(env.ClientScript.Parent.MobileControls)
local Actions=env.Globals.require(env.ClientScript.Parent.ClientActions)
local theme=luau.load(fs.readFile('src/shared/VisualTheme.luau'),{environment={Color3=R.Color3}})().UI
local gui=env:Node('ScreenGui','QuietCoveUI',player.PlayerGui)
gui.AbsoluteSize=R.Vector2.new(375,760)
local function finger()
    local input=env:Node('InputObject')
    input.UserInputType=env.Enum.UserInputType.Touch;input.UserInputState=env.Enum.UserInputState.Begin
    return input
end

-- Execute the existing fishing actions and actual server Stage event branch.
local source=fs.readFile('src/client/QuietCoveClient.client.luau')
local first=assert(source:find('local function press(',1,true))
local last=assert(source:find('actionButton.InputBegan:Connect',first,true))
local stageMarker='elseif kind == "Stage" then'
local stageStart=assert(source:find(stageMarker,1,true))+#stageMarker
local stageEnd=assert(source:find('elseif kind == "Reel"',stageStart,true))-1
local requests={}
local blocked=false
local fishEnv=table.clone(env.Globals)
fishEnv.player=player;fishEnv.UIS=env.UIS
fishEnv.dodge={IsBusy=function()return false end}
fishEnv.quests={IsOpen=function()return false end}
fishEnv.voyage={IsOpen=function()return false end,IsDriving=function()return false end}
fishEnv.modal={Visible=false};fishEnv.modalController={Blocked=false}
fishEnv.landingPlaying=function()return false end;fishEnv.talking=function()return false end
fishEnv.reveal={Visible=false}
fishEnv.catchReveal={IsVisible=function()return false end,Hide=function()end,Prepare=function()end}
fishEnv.Action={FireServer=function(_,...)table.insert(requests,{...})end}
fishEnv.updateStage=function()end;fishEnv.notify=function()end
local fish=luau.load([[local activeInput,holding,pendingRelease=nil,false,false
local stageName,sessionId='Idle',nil
local data={}
local requestAt,chargeStarted,hookDeadline,hookWindow,landingEndsAt=0,0,0,0,0
local latest,displayBar,displayFish
]]..source:sub(first,last-1)..'\nlocal function stage(payload)\n'..source:sub(stageStart,stageEnd)..[[
end
return {Press=press,Release=release,Stage=stage,State=function()return stageName,holding,pendingRelease end}
]],{environment=fishEnv})()
local dodges={}
local state={Stage='Idle',Alive=true,Blocked=false,Driving=false,DodgeReady=true}
local mobile=Mobile.new(gui,theme,{
    State=function()state.Stage=fish.State();return state end,
    Press=function(input)fish.Press(input,true)end,
    Release=function(input)fish.Release(input,false)end,
    Dodge=function(side)table.insert(dodges,side)end,
    Cancel=function()table.insert(requests,{'Cancel'})end,
})
mobile:Step(gui.AbsoluteSize)
check(mobile.Host.Visible and mobile.Primary.Text=='CAST','touch shows cast action')
local cameraFinger=finger()
env.UIS.InputBegan:Fire(cameraFinger,false);fish.Press(cameraFinger,false)
check(#requests==0,'world/camera touch never begins fishing')
local cast=finger();mobile.Primary.InputBegan:Fire(cast)
check(#requests==1 and requests[1][1]=='Begin','button uses original fishing handler')
env.UIS.InputEnded:Fire(cameraFinger)
check(select(2,fish.State())==true,'camera finger cannot release cast finger')
mobile.Primary.InputBegan:Fire(finger())
check(#requests==1,'second finger cannot duplicate held action')
cast.UserInputState=env.Enum.UserInputState.End
check(select(3,fish.State())==true,'quick release retained before charging reply')
fish.Stage({Stage='Charging',Id='session-1',Started=100})
check(requests[2][1]=='Release' and requests[2][2]=='session-1','delayed reply releases correct session')
env.UIS.InputEnded:Fire(cast);check(#requests==2,'End and InputEnded release once')
fish.Stage({Stage='Bite',Id='session-1',Deadline=105,Duration=2})
local hook=finger();mobile.Primary.InputBegan:Fire(hook)
check(requests[#requests][1]=='Hook','hook uses existing action')
fish.Stage({Stage='Reeling',Id='session-1',Width=.3})
check(requests[#requests][1]=='Input' and requests[#requests][3]==true,'held hook carries into reel')
mobile:Step(gui.AbsoluteSize)
check(mobile.Primary.Text:find('REEL',1,true) and not mobile.Left.Visible,'reeling hides dodge')
env.UIS.InputEnded:Fire(hook)
check(requests[#requests][3]==false,'lifting anywhere stops reeling')
local reel=finger();mobile.Primary.InputBegan:Fire(reel);env.UIS.WindowFocusReleased:Fire()
check(requests[#requests][3]==false,'focus loss releases reel')
env.UIS.InputEnded:Fire(reel)
mobile.Primary.InputBegan:Fire(finger());state.Blocked=true;mobile:Step(gui.AbsoluteSize)
check(not mobile.Host.Visible and requests[#requests][3]==false,'modal releases action and hides controls')
state.Blocked=false;fish.Stage({Stage='Idle'});mobile:Step(gui.AbsoluteSize)
mobile.Left.InputBegan:Fire(finger());mobile.Right.InputBegan:Fire(finger())
check(dodges[1]=='Left' and dodges[2]=='Right','buttons use same dodge callback')
mobile:Cancel()
local cancelled=finger();mobile.Primary.InputBegan:Fire(cancelled)
cancelled.UserInputState=env.Enum.UserInputState.Cancel
check(select(3,fish.State()),'OS cancellation cannot leave cast held')
fish.Stage({Stage='Idle'});mobile:Cancel()

-- Restoration handles nested windows, disabled backpacks and CoreGui retries.
local backpack=true
local writes=0
local failWrite=false
env.Services.StarterGui={GetCoreGuiEnabled=function()return backpack end,
    SetCoreGuiEnabled=function(_,kind,value)
        check(kind==env.Enum.CoreGuiType.Backpack,'only backpack CoreGui changes')
        if failWrite then error('not ready')end
        backpack=value;writes+=1
    end}
local Modal=env:Execute('src/client/ModalController.luau')
local inventory=env:Node('Frame','InventoryAndShop',gui);inventory.Visible=false
local dialogue=env:Node('Frame','NPCConversation',gui);dialogue.Visible=false
local owner=Modal.new({inventory,dialogue},function(value)blocked=value;state.Blocked=value;mobile:Cancel()end)
inventory.Visible=true
check(blocked and not backpack,'opening hides hotbar synchronously')
dialogue.Visible=true;inventory.Visible=false
check(blocked and not backpack,'second window prevents premature restoration')
dialogue.Visible=false;check(not blocked and backpack,'last close restores enabled state')
backpack=false;inventory.Visible=true;inventory.Visible=false
check(not backpack,'originally hidden backpack stays hidden')
backpack=true;failWrite=true;inventory.Visible=true
check(blocked and backpack,'failed CoreGui retains restoration snapshot')
failWrite=false;owner:Step();check(not backpack,'CoreGui hide retries')
local previous=writes;owner:Step();check(writes==previous,'idle frame does not rewrite CoreGui')
inventory.Visible=false;check(backpack,'retry cycle restores backpack')
env.Gui.MenuIsOpen=true;owner:Step();check(blocked and not backpack,'Roblox menu blocks gameplay')
env.Gui.MenuIsOpen=false;owner:Step();check(not blocked and backpack,'menu close restores gameplay')
env.FocusedTextBox={};owner:Step();check(blocked,'chat focus blocks actions')
env.FocusedTextBox=nil;owner:Step()
inventory.Visible=true;owner:Destroy();inventory.Visible=false
check(backpack and not blocked,'teardown restores state and disconnects observers')

-- Actual combat entrypoint: combo, reload, tool swaps, camera swipe and death.
state.Blocked=false
local sword=env:Weapon('Saber',player.Character);env:StartClient()
state.Tool=sword;mobile:Step(gui.AbsoluteSize)
env.UIS.InputBegan:Fire(finger(),false);env:Advance(.3)
check(#env.Requests==0,'camera swipe cannot attack')
for combo=1,3 do
    local tap=finger();mobile.Primary.InputBegan:Fire(tap);tap.UserInputState=env.Enum.UserInputState.End
    env:Advance(.26)
    check(env.Requests[#env.Requests].Remote=='Swing' and env.Requests[#env.Requests].Args[1]==combo,'touch combo '..combo)
    env:Advance(.43)
end
sword.Parent=player.Backpack
local gun=env:Weapon('Musket',player.Character);state.Tool=gun;mobile:Step(gui.AbsoluteSize)
local fire=finger();mobile.Primary.InputBegan:Fire(fire);fire.UserInputState=env.Enum.UserInputState.End
check(env.Requests[#env.Requests].Remote=='Shot','FIRE uses existing handler')
local count=#env.Requests
mobile:Step(gui.AbsoluteSize)
check(mobile.Primary.Text:find('RELOAD',1,true) and Actions.Combat.State().Reload>1,'real reload countdown')
env:Advance(.4);Actions.Combat.Press();check(#env.Requests==count,'repeat fire cannot bypass reload')
gun.Parent=player.Backpack;gun.Parent=player.Character;Actions.Combat.Press()
check(#env.Requests==count,'reequip cannot skip reload')
env:Advance(1.4);mobile:Step(gui.AbsoluteSize);check(mobile.Primary.Text=='FIRE','FIRE returns after reload')
inventory.Visible=true;Actions.Combat.Press();check(#env.Requests==count,'inventory blocks before next frame')
inventory.Visible=false
player.Character.Humanoid.Health=0;player.Character.Humanoid.Died:Fire();Actions.Combat.Press()
check(#env.Requests==count,'death prevents attacks')
local playerScripts=env.ClientScript.Parent
env.ClientScript:Destroy();check(Actions.Combat==nil,'combat registration removed')
env.Globals.script={Parent=playerScripts}
player.Character.Humanoid.Health=100

-- Real responsive layout within usable screen area after notch/top-bar insets.
local layoutFirst=assert(source:find('local headerWidth',1,true))
local layoutLast=assert(source:find('bagButton.Activated:Connect',layoutFirst,true))
local layoutEnv={touchMode=true,UDim2=R.UDim2,Vector2=R.Vector2,Enum=R.Enum,updateStats=function()end,updateStage=function()end}
for _,name in ipairs({'header','heading','statsLabel','timeLabel','bagButton','toast','actionButton','footer','help','panel','title','track','progressBg','modal','toastText','cancelButton'})do layoutEnv[name]={}end
layoutEnv.quests={Button={}};layoutEnv.voyage={MapButton={},Nav={}}
local layout=luau.load(source:sub(layoutFirst,layoutLast-1)..'\nreturn layoutHeader',{environment=layoutEnv})()
local function rect(obj,w,h,x,y)
    local rw=obj.Size.X.Scale*w+obj.Size.X.Offset
    local rh=obj.Size.Y.Scale*h+obj.Size.Y.Offset
    local anchor=obj.AnchorPoint or R.Vector2.zero
    return {x=(x or 0)+obj.Position.X.Scale*w+obj.Position.X.Offset-rw*anchor.X,
        y=(y or 0)+obj.Position.Y.Scale*h+obj.Position.Y.Offset-rh*anchor.Y,w=rw,h=rh}
end
local function overlaps(a,b)return a.x<b.x+b.w and b.x<a.x+a.w and a.y<b.y+b.h and b.y<a.y+a.h end
for _,size in ipairs({{320,510},{375,710},{430,850},{568,260},{724,320},{844,350},{1024,720}})do
    local w,h=size[1],size[2];layout(w,h);mobile:Step(R.Vector2.new(w,h))
    local header=rect(layoutEnv.header,w,h)
    local buttons={}
    for _,b in ipairs({layoutEnv.bagButton,layoutEnv.quests.Button,layoutEnv.voyage.MapButton})do
        local r=rect(b,header.w,header.h,header.x,header.y);table.insert(buttons,r)
        check(r.x>=0 and r.x+r.w<=w and r.y+r.h<=h and r.h>=44,'HUD fits '..w..'x'..h)
    end
    check(not overlaps(buttons[1],buttons[2])and not overlaps(buttons[2],buttons[3]),'header buttons separated')
    local primary=rect(mobile.Primary,w,h)
    check(primary.y>=header.y+header.h and primary.y+primary.h<=h-124,'action clears header and jump reserve')
    local left,right=rect(mobile.Left,w,h),rect(mobile.Right,w,h)
    check(left.x>=0 and not overlaps(left,right)and not overlaps(right,primary),'dodge targets separated')
    local fishing=rect(layoutEnv.panel,w,h)
    check(fishing.w>=200 and not overlaps(fishing,primary) and not overlaps(fishing,left),'meter clears action targets')
    if h<300 then check(fishing.y+fishing.h<=h-140,'short-screen fishing meter clears left joystick area')end
    layoutEnv.modal.AnchorPoint=R.Vector2.new(.5,.5)
    local window=rect(layoutEnv.modal,w,h)
    check(window.x>=0 and window.y>=0 and window.x+window.w<=w and window.y+window.h<=h,'shop fits safe area')
end

-- Boat uses standard VehicleSeat axes and neutralizes them for menus/focus loss.
gui.AbsoluteSize=R.Vector2.new(375,710)
local boat=env:Node('Model','Skiff',env.World)
local seat=env:Node('VehicleSeat','Seat',boat)
seat:SetAttribute('QuietCoveBoatSeat',true);seat:SetAttribute('OwnerUserId',player.UserId)
seat.ThrottleFloat=.8;seat.SteerFloat=-.6;player.Character.Humanoid.SeatPart=seat
local island={Id='Dunes',Name='Dunes',X=0,Z=0,DockX=0,DockZ=0,Level=1,Theme='home',Color={255,255,255},Target='Sail here'}
local config={Islands={island},IslandById={Dunes=island,Cove=island},Ocean={MapSpan=2800},Boats={},Level=function()return 1 end}
local boatRequests={}
local quiet=false
local Voyage=env:Execute('src/client/VoyageUI.luau')
local voyage=Voyage.new(gui,config,{FireServer=function(_,...)table.insert(boatRequests,{...})end},{CanOpen=function()return true end,Quiet=function()return quiet end})
local function boatStep()env.Time+=.11;env.Run.RenderStepped:Fire(.11);return boatRequests[#boatRequests]end
local sent=boatStep()
check(sent[1]=='BoatInput' and sent[3].Throttle==.8 and sent[3].Steer==-.6,'joystick axes reach BoatInput')
check(voyage.Exit.Text=='EXIT\nAT DOCK','exit explains docking')
voyage.Exit.Activated:Fire();check(boatRequests[#boatRequests][1]=='BoatDock','exit preserves dock validation')
voyage:Handle('Notice',{Text='Sail closer to the dock.'});boatStep()
check(voyage.SailHint.Text=='Sail closer to the dock.','dock error has its own sailing HUD space')
quiet=true;sent=boatStep();check(sent[3].Throttle==0 and sent[3].Steer==0,'modal neutralizes boat axes')
quiet=false;env.Gui.MenuIsOpen=true;sent=boatStep();check(sent[3].Throttle==0,'menu stops boat')
env.Gui.MenuIsOpen=false;env.UIS.WindowFocusReleased:Fire();sent=boatStep();check(sent[3].Throttle==0,'backgrounding neutralizes boat')
env.UIS.WindowFocused:Fire();sent=boatStep();check(sent[3].Throttle==.8,'return restores joystick')
voyage:Open('map');sent=boatStep();check(sent[3].Throttle==0 and voyage.Scale.Scale==1,'map stops boat without shrinking text')
voyage:Close();player.Character.Humanoid.SeatPart=nil
count=#boatRequests;boatStep();check(#boatRequests==count,'leaving seat stops requests')
gui.Destroying:Fire();mobile:Destroy()
local function compileTree(path)
    for _,name in ipairs(fs.readDir(path))do
        local full=path..'/'..name
        if fs.isDir(full)then compileTree(full)elseif name:match('%.luau$')then luau.compile(fs.readFile(full))end
    end
end
compileTree('src')
print('PASS mobile: '..checks..' input/modal/combat/layout/boat checks; all source scripts compile')
