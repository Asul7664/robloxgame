-- NPC assignments stay read-only. Pass buttons request server-side claims.
local QuestUI = {}
QuestUI.__index = QuestUI
local SeasonPanel = require(script.Parent:WaitForChild("SeasonPanel"))

local C = require(game:GetService("ReplicatedStorage"):WaitForChild("QuietCove"):WaitForChild("VisualTheme")).UI
local function make(class, props, parent)
    local obj = Instance.new(class)
    for key, value in pairs(props) do obj[key] = value end
    obj.Parent = parent
    return obj
end
local function corner(obj, radius)
    make("UICorner", {CornerRadius = UDim.new(0, radius or 10)}, obj)
end
local function label(parent, content, size, position, fontSize, color)
    return make("TextLabel", {Text = content, Size = size, Position = position,
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = fontSize or 14,
        TextColor3 = color or C.Ink, TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = true}, parent)
end
local function button(parent, content, size, position, color)
    local obj = make("TextButton", {Text = content, Size = size, Position = position,
        BackgroundColor3 = color or C.Aqua, TextColor3 = C.Bg, BorderSizePixel = 0,
        Font = Enum.Font.GothamBold, TextSize = 12, TextWrapped = true,
        AutoButtonColor = true}, parent)
    corner(obj)
    return obj
end
local function countdown(seconds)
    if seconds <= 0 then return "Refreshing quests…" end
    local minutes = math.ceil(seconds / 60)
    local days = math.floor(minutes / 1440)
    local hours = math.floor(minutes / 60) % 24
    local rest = minutes % 60
    if days > 0 then return string.format("Resets in %dd %dh %dm", days, hours, rest) end
    if hours > 0 then return string.format("Resets in %dh %dm", hours, rest) end
    return string.format("Resets in %dm", rest)
end
local function resetText(periodKind, seconds)
    return countdown(seconds) .. (periodKind == "Daily" and "\nDaily reset: 00:00 UTC" or
        "\nWeekly reset: Monday at 00:00 UTC")
end
local function amount(value, quest)
    if quest.Unit == "seconds" or quest.Kind == "activity" then
        return string.format("%d:%02d", math.floor(value / 60), math.floor(value) % 60)
    end
    return tostring(math.floor(value))
end

function QuestUI:IsOpen()
    return self.Host.Visible
end
function QuestUI:Close()
    local wasOpen = self.Host.Visible
    self.Host.Visible = false
    self.ShowPass = false
    self.Pass:Close()
    if wasOpen and self.Callbacks.OnClose then self.Callbacks.OnClose() end
end
function QuestUI:Toggle(showPass)
    if self:IsOpen() then self:Close(); return end
    if self.Callbacks.CanOpen and not self.Callbacks.CanOpen() then return end
    if self.Callbacks.OnOpen then self.Callbacks.OnOpen() end
    self.ShowPass = showPass == true
    self.Journal.Visible = not self.ShowPass
    self.Pass:Layout()
    self.Host.Visible = true
    if self.ShowPass then
        self.Pass.First = nil
        self.Pass.Jobs = false
        self.Pass:Draw()
    else
        self:_render()
    end
end
function QuestUI:_serverNow()
    return self.ServerAt + (os.clock() - self.ReceivedAt)
end
function QuestUI:_badge()
    local ready = 0
    if self.Data then
        for _, periodKind in ipairs({"Daily", "Weekly"}) do
            local period = self.Data[periodKind]
            if period and self:_serverNow() < period.ResetAt then
                for _, quest in ipairs(period.Tasks or {}) do
                    if quest.Accepted~=false and not quest.Claimed and (quest.Progress or 0) >= (quest.Target or 1) then ready += 1 end
                end
            end
        end
    end
    for _,coins in pairs(self.Data and self.Data.PendingRewards or {}) do
        if type(coins)=="number" and coins>0 then ready+=1 end
    end
    self.Button.Text = ready > 0 and ("QUESTS · " .. ready) or "QUESTS"
    self.Button.BackgroundColor3 = ready > 0 and C.Gold or C.Panel
    self.Button.TextColor3 = ready > 0 and C.Bg or C.Aqua
end
function QuestUI:_clock(period)
    self.Countdown.Text = resetText(self.Period, period.ResetAt-self:_serverNow())
end
function QuestUI:_render()
    self.Footer.Text = "Accept quests from an NPC, then return to collect your rewards. Track your progress here."
    local scrollPosition = self.List.CanvasPosition
    for _, child in ipairs(self.List:GetChildren()) do
        if not child:IsA("UIListLayout") then child:Destroy() end
    end
    for name, tab in pairs(self.Tabs) do
        tab.BackgroundColor3 = name == self.Period and C.Aqua or C.Panel
        tab.TextColor3 = name == self.Period and C.Bg or C.Muted
    end
    local period = self.Data and self.Data[self.Period]
    if not period then
        label(self.List, "Loading quests…", UDim2.new(1, -8, 0, 66), UDim2.new(), 15, C.Muted)
        self.Countdown.Text = "Your progress is saved between visits"
        return
    end
    self:_clock(period)
    local names={merchant="Mara",rodsmith="Lev",captain="Captain Miron"}
    local outstanding={}
    for _,giver in ipairs({"merchant","rodsmith","captain"}) do
        local coins=self.Data.PendingRewards and self.Data.PendingRewards[giver]
        if type(coins)=="number" and coins>0 then
            table.insert(outstanding,names[giver]..": +"..math.floor(coins).." coins")
        end
    end
    if #outstanding>0 then
        local note=label(self.List,"Unclaimed rewards from past quests:\n"..table.concat(outstanding," · "),
            UDim2.new(1,-8,0,70),UDim2.new(),13,C.Gold)
        note.Name="OutstandingRewards";note.LayoutOrder=0
    end
    if #(period.Tasks or {}) == 0 then
        label(self.List, "Quests will appear once your profile loads.", UDim2.new(1, -8, 0, 66), UDim2.new(), 14, C.Muted)
    end
    for index, quest in ipairs(period.Tasks or {}) do
        local row = make("Frame", {Name = "Quest_" .. tostring(quest.Id), LayoutOrder = index,
            Size = UDim2.new(1, -8, 0, 166), BackgroundColor3 = C.Panel, BorderSizePixel = 0}, self.List)
        corner(row)
        local title = label(row, quest.Title or "Fishing Quest", UDim2.new(1, -24, 0, 48),
            UDim2.fromOffset(12, 5), 15)
        title.Font = Enum.Font.GothamBold
        local target = math.max(1, quest.Target or 1)
        local progress = math.clamp(quest.Progress or 0, 0, target)
        label(row, amount(progress, quest) .. " / " .. amount(target, quest), UDim2.new(0.42, 0, 0, 24),
            UDim2.fromOffset(12, 59), 14, quest.Claimed and C.Muted or C.Aqua)
        local reward = label(row, string.format("+%d coins", quest.Reward or 0), UDim2.new(0.58, -24, 0, 24),
            UDim2.new(0.42, 0, 0, 59), 14, C.Gold)
        reward.TextXAlignment = Enum.TextXAlignment.Right
        local track = make("Frame", {Size = UDim2.new(1, -24, 0, 10), Position = UDim2.fromOffset(12, 96),
            BackgroundColor3 = C.Bg, BorderSizePixel = 0, ClipsDescendants = true}, row)
        corner(track, 5)
        local fill = make("Frame", {Size = UDim2.fromScale(progress / target, 1),
            BackgroundColor3 = quest.Claimed and C.Muted or C.Aqua, BorderSizePixel = 0}, track)
        corner(fill, 5)
        local expired = self:_serverNow() >= period.ResetAt
        local giver=quest.Giver or "merchant"
        local owner=quest.GiverName or names[giver] or "Islander"
        local at=string.upper(owner)
        local ready=quest.Accepted~=false and not quest.Claimed and progress>=target
        local caption=quest.Claimed and "REWARD CLAIMED" or (expired and "NEW QUESTS AT NPC" or
            (quest.Accepted==false and "ACCEPT FROM "..at or (ready and "TURN IN TO "..at or "IN PROGRESS")))
        local ownerLabel=label(row,"Quest giver: "..owner,UDim2.new(1,self.Callbacks.FindGiver and -140 or -24,0,22),UDim2.fromOffset(12,110),12,C.Muted)
        ownerLabel.Name="Giver"
        local status=label(row,caption,UDim2.new(1,self.Callbacks.FindGiver and -140 or -24,0,26),
            UDim2.fromOffset(12,134),12,ready and C.Gold or C.Aqua)
        status.Name="QuestStatus";status.Font=Enum.Font.GothamBold
        if self.Callbacks.FindGiver and not quest.Claimed then
            local find=button(row,"FIND NPC",UDim2.fromOffset(108,44),UDim2.new(1,-120,0,118),C.Bg)
            find.Name="FindGiver";find.TextColor3=C.Aqua
            find.Activated:Connect(function()self.Callbacks.FindGiver(giver)end)
        end
    end
    self.List.CanvasPosition = scrollPosition
end
function QuestUI:Update(payload)
    if type(payload) ~= "table" then return end
    self.Data = payload
    self.ServerAt = payload.ServerNow or workspace:GetServerTimeNow()
    self.ReceivedAt = os.clock()
    self:_badge()
    self.Pass:Update(payload.Pass)
    if self:IsOpen() and not self.ShowPass then self:_render() end
end
function QuestUI:Step()
    self.Pass:Layout()
    local now = os.clock()
    if now < self.NextTick then return end
    self.NextTick = now + 1
    local dirty = false
    self:_badge()
    self.Pass:Tick()
    if not self:IsOpen() or self.ShowPass then return end
    local period = self.Data and self.Data[self.Period]
    if period then
        self:_clock(period)
        local expired = self:_serverNow() >= period.ResetAt
        if expired ~= self.Expired then self.Expired = expired; dirty = true end
    end
    if dirty then self:_render() end
end
function QuestUI:Destroy()
    self:Close()
    self.Pass.Button:Destroy()
    self.Button:Destroy()
    self.Host:Destroy()
end
function QuestUI.new(gui, config, _legacyClaimCallback, callbacks)
    local self = setmetatable({Config = config, Callbacks = callbacks or {},
        Period = "Daily", NextTick = 0, ServerAt = 0, ReceivedAt = os.clock()}, QuestUI)
    local header = gui:FindFirstChild("Header")
    self.Button = button(header or gui, "QUESTS", UDim2.fromOffset(106, 26),
        header and UDim2.new(1, -232, 0, 52) or UDim2.new(1, -126, 0, 64), C.Panel)
    self.Button.Name = "QuestButton"
    self.Button.TextColor3 = C.Aqua
    self.Button.ZIndex = 13
    -- Keep one modal root so the camera, backpack and combat controls share their lifecycle.
    self.Host = make("Frame", {Name="QuestWindow", Size=UDim2.fromScale(1,1), Active=true,
        BackgroundColor3=Color3.fromRGB(5,14,39), BackgroundTransparency=.38, BorderSizePixel=0,
        Visible=false, ZIndex=26}, gui)
    self.Pass = SeasonPanel.new(gui, header or gui, self)
    self.Journal = make("Frame", {Name = "Journal", AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.94, 0.84),
        BackgroundColor3 = C.Bg, BorderSizePixel = 0, Active = true, Visible = false, ZIndex = 26}, self.Host)
    corner(self.Journal, 14)
    make("UISizeConstraint", {MaxSize = Vector2.new(560, 620)}, self.Journal)
    local title = label(self.Journal, "QUESTS", UDim2.new(1, -76, 0, 34), UDim2.fromOffset(16, 8), 21)
    title.Font = Enum.Font.GothamBold
    button(self.Journal, "×", UDim2.fromOffset(44, 44), UDim2.new(1, -52, 0, 4), C.Gold).Activated:Connect(function() self:Close() end)
    self.Tabs = {}
    for index, entry in ipairs({{"Daily", "DAILY"}, {"Weekly", "WEEKLY"}}) do
        local name = entry[1]
        local tab = button(self.Journal, entry[2], UDim2.new(.5, -20, 0, 40),
            UDim2.new((index - 1)/2, 16 - (index - 1)*12, 0, 51), C.Panel)
        self.Tabs[name] = tab
        tab.Activated:Connect(function()
            self.Period = name
            self.Expired = nil
            self.List.CanvasPosition = Vector2.zero
            self:_render()
        end)
    end
    self.Countdown = label(self.Journal, "Your progress is saved between visits", UDim2.new(1, -32, 0, 32),
        UDim2.fromOffset(16, 91), 12, C.Muted)
    self.List = make("ScrollingFrame", {Name = "QuestList", Size = UDim2.new(1, -32, 1, -164),
        Position = UDim2.fromOffset(16, 126), BackgroundTransparency = 1, BorderSizePixel = 0,
        CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4, ScrollBarImageColor3 = C.Aqua, ScrollingDirection = Enum.ScrollingDirection.Y}, self.Journal)
    make("UIListLayout", {Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder}, self.List)
    self.Footer = label(self.Journal, "",
        UDim2.new(1, -32, 0, 30), UDim2.new(0, 16, 1, -34), 11, C.Muted)
    self.Button.Activated:Connect(function() self:Toggle() end)
    return self
end
return QuestUI
