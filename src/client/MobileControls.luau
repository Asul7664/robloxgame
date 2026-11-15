local UIS = game:GetService("UserInputService")
local TouchButton = require(script.Parent:WaitForChild("TouchButton"))
local Actions = require(script.Parent:WaitForChild("ClientActions"))
local Mobile = {}
Mobile.__index = Mobile

function Mobile.IsTouch()
    return UIS.TouchEnabled and UIS.PreferredInput == Enum.PreferredInput.Touch
end
function Mobile.FishingCaption(stage)
    return ({Idle="CAST", Request="CAST\nHOLD", Charging="CAST\nRELEASE", Casting="CASTING…",
        Waiting="ATTRACT", Bite="HOOK!", Reeling="REEL\nHOLD / RELEASE", Landing="LANDING…"})[stage] or "CAST"
end
function Mobile.new(gui, colors, callbacks)
    local self = setmetatable({Callbacks=callbacks, Bindings={}, Context=nil}, Mobile)
    local host = Instance.new("Frame")
    host.Name="MobileControls"; host.Size=UDim2.fromScale(1,1)
    host.BackgroundTransparency=1; host.Visible=false; host.Active=false; host.Parent=gui
    self.Host=host
    local function button(name, caption, color)
        local b=Instance.new("TextButton")
        b.Name=name; b.Text=caption; b.AnchorPoint=Vector2.new(1,1)
        b.BackgroundColor3=color; b.TextColor3=colors.Bg; b.BorderSizePixel=0
        b.Font=Enum.Font.GothamBold; b.TextSize=14; b.TextWrapped=true
        b.Active=true; b.Parent=host
        Instance.new("UICorner",b).CornerRadius=UDim.new(0.5,0)
        return b
    end
    self.Primary=button("PrimaryAction","CAST",colors.Aqua)
    self.Left=button("DodgeLeft","◀\nDODGE",colors.Gold)
    self.Right=button("DodgeRight","▶\nDODGE",colors.Gold)
    self.CancelButton=button("CancelFishing","CANCEL",colors.Panel)
    self.CancelButton.TextColor3=colors.Ink; self.CancelButton.TextSize=11
    local function bind(b, down, up)
        table.insert(self.Bindings,TouchButton.Bind(b,function(input)
            if self.Host.Visible and b.Visible then down(input) end
        end,up))
    end
    bind(self.Primary,function(input)
        local state=callbacks.State()
        if state.Blocked or state.Driving then return end
        if Actions.Combat and Actions.Combat.State().Kind then
            Actions.Combat.Press()
        else callbacks.Press(input) end
    end,function(input) callbacks.Release(input) end)
    bind(self.Left,function() callbacks.Dodge("Left") end)
    bind(self.Right,function() callbacks.Dodge("Right") end)
    bind(self.CancelButton,function() callbacks.Cancel() end)
    return self
end
function Mobile:Cancel()
    for _, binding in ipairs(self.Bindings) do binding.Cancel() end
end
function Mobile:Step(size)
    local state=self.Callbacks.State()
    local combat=Actions.Combat and Actions.Combat.State() or {}
    local context=state.Tool
    local visible=Mobile.IsTouch() and not state.Blocked and not state.Driving and state.Alive
    if not visible or context~=self.Context then self:Cancel() end
    self.Context=context
    self.Host.Visible=visible
    local bottom=math.min(180, math.max(124, size.Y-148))
    self.Primary.Size=UDim2.fromOffset(80,80)
    self.Primary.Position=UDim2.new(1,-12,1,-bottom)
    for index,b in ipairs({self.Left,self.Right}) do
        b.Size=UDim2.fromOffset(48,48)
        b.Position=UDim2.new(1,-210+(index-1)*54,1,-bottom)
        b.Visible=state.Stage=="Idle"
        b.BackgroundTransparency=state.DodgeReady and 0 or 0.5
    end
    self.CancelButton.Size=UDim2.fromOffset(62,44)
    self.CancelButton.Position=UDim2.new(1,-100,1,-bottom)
    self.CancelButton.Visible=not combat.Kind and state.Stage~="Idle" and state.Stage~="Request" and state.Stage~="Landing"
    if combat.Kind then
        self.Primary.Text=combat.Kind=="Musket" and (combat.Reload>0 and string.format("RELOAD\n%.1f s",combat.Reload) or "FIRE")
            or (combat.Busy and "ATTACK\nCOMBO "..combat.Combo or "ATTACK")
        self.Primary.BackgroundTransparency=(combat.Busy or (combat.Kind=="Musket" and combat.Reload>0)) and 0.35 or 0
    else
        self.Primary.Text=Mobile.FishingCaption(state.Stage)
        self.Primary.BackgroundTransparency=0
    end
end
function Mobile:Destroy()
    for _, binding in ipairs(self.Bindings) do binding.Destroy() end
    self.Host:Destroy()
end
return Mobile
