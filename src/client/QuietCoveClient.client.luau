-- Cross-device interface. The client only sends button states, never rewards.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local shared = RS:WaitForChild("QuietCove")
local Config = require(shared:WaitForChild("Config"))
local WeaponCatalog = require(shared:WaitForChild("WeaponCatalog"))
local CatchReveal = require(script.Parent:WaitForChild("CatchReveal"))
local WaterJump = require(script.Parent:WaitForChild("WaterJump"))
local VoyageUI = require(script.Parent:WaitForChild("VoyageUI"))
local QuestUI = require(script.Parent:WaitForChild("QuestUI"))
local NPCDialogue = require(script.Parent:WaitForChild("NPCDialogue"))
local MobileControls = require(script.Parent:WaitForChild("MobileControls"))
local ModalController = require(script.Parent:WaitForChild("ModalController"))
local touchMode = MobileControls.IsTouch()
local DodgeSettings = require(shared:WaitForChild("SideDodge"))
local SideDodgeController = require(script.Parent:WaitForChild("SideDodgeController"))
local ModelPreview = require(script.Parent:WaitForChild("ModelPreview"))
local CatchThumbnails = require(script.Parent:WaitForChild("CatchThumbnails"))
local CastEffects = require(script.Parent:WaitForChild("CastEffects"))
local castEffects = CastEffects.new(Config)
local LandingEffects = require(script.Parent:WaitForChild("LandingEffects"))
local landingEffects = LandingEffects.new(Config, castEffects)
local pendingCaught = nil
local landingEndsAt = 0
local skippedLanding
local function landingPlaying()
    -- The server's presentation clock remains a barrier even if a model could
    -- not be mounted. An active local visual must also finish before the card.
    return workspace:GetServerTimeNow() < landingEndsAt or landingEffects:OwnerPlaying()
end
local voyage, quests, dodge, dialogue, mobile, modalController
local function talking()return dialogue~=nil and dialogue:IsOpen()end
local Action, Update = shared:WaitForChild("Action"), shared:WaitForChild("Update")
local C = require(shared:WaitForChild("VisualTheme")).UI
local function create(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props) do obj[k] = v end
    obj.Parent = parent; return obj
end
local function rounded(obj, radius)
    create("UICorner", {CornerRadius = UDim.new(0, radius or 12)}, obj)
end
local function text(parent, content, size, position, fontSize, color)
    return create("TextLabel", {Text = content, Size = size, Position = position,
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = fontSize or 16,
        TextColor3 = color or C.Ink, TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = true, AutoLocalize = true}, parent)
end
local function button(parent, content, size, position, bg)
    local b = create("TextButton", {Text = content, Size = size, Position = position,
        BackgroundColor3 = bg or C.Aqua, TextColor3 = C.Bg, BorderSizePixel = 0,
        Font = Enum.Font.GothamBold, TextSize = 15, TextWrapped = true, AutoButtonColor = true, AutoLocalize = true}, parent)
    rounded(b, 10); return b
end
local gui = create("ScreenGui", {Name = "QuietCoveUI", ResetOnSpawn = false, IgnoreGuiInset = false,
    ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
    DisplayOrder = 10, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, player:WaitForChild("PlayerGui"))
local header = create("Frame", {Name = "Header", Size = UDim2.new(1, -24, 0, 84), Position = UDim2.fromOffset(12, 10),
    BackgroundColor3 = C.Bg, BackgroundTransparency = 0.08, BorderSizePixel = 0}, gui)
rounded(header)
local heading = text(header, Config.Title, UDim2.new(1, -115, 0, 28), UDim2.fromOffset(14, 5), 22)
heading.Font = Enum.Font.GothamBold
heading.Size = UDim2.new(1,-245,0,28);heading.TextSize=20;heading.TextWrapped=false
heading.TextTruncate=Enum.TextTruncate.AtEnd
local statsLabel = text(header, "Loading profile…", UDim2.new(1, -118, 0, 43), UDim2.fromOffset(14, 35), 12, C.Muted)
local bagButton = button(header, "CATCH / BESTIARY", UDim2.fromOffset(116, 40), UDim2.new(1, -126, 0, 10), C.Gold)
bagButton.TextSize = 12
local timeLabel = text(header, "", UDim2.fromOffset(112, 24), UDim2.new(1, -120, 0, 53), 11, C.Muted)
timeLabel.TextXAlignment = Enum.TextXAlignment.Center
local toast = create("Frame", {Name = "Notice", AnchorPoint = Vector2.new(0.5, 0),
    Size = UDim2.new(0.90, 0, 0, 76), Position = UDim2.new(0.5, 0, 0, 106),
    BackgroundColor3 = C.Panel, BorderSizePixel = 0, Visible = false}, gui)
rounded(toast)
create("UISizeConstraint", {MaxSize = Vector2.new(680, 90)}, toast)
local toastText = text(toast, "", UDim2.new(1, -28, 1, -14), UDim2.fromOffset(14, 7), 14)
local toastUntil = 0
local function notify(message, color, duration)
    toastText.Text = message; toastText.TextColor3 = color or C.Ink
    toast.Visible = true; toastUntil = os.clock() + (duration or 4.5)
end
local function blend(a, b, alpha)
    return Color3.new(a.R + (b.R - a.R) * alpha, a.G + (b.G - a.G) * alpha, a.B + (b.B - a.B) * alpha)
end
local reveal = create("Frame", {Name = "CatchReveal", AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.new(0, 430, 0, 300), Position = UDim2.fromScale(0.5, 0.42),
    BackgroundTransparency = 1, Visible = false, ZIndex = 31}, gui)
create("UISizeConstraint", {MaxSize = Vector2.new(430, 300)}, reveal)
local revealScale = create("UIScale", {Scale = 0.84}, reveal)
local revealCircleOuter = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(188, 188), Position = UDim2.fromScale(0.5, 0.42), BackgroundColor3 = C.Gold, BackgroundTransparency = 0.16, BorderSizePixel = 0, ZIndex = 31}, reveal)
rounded(revealCircleOuter, 999)
local revealCircleMid = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(142, 142), Position = UDim2.fromScale(0.5, 0.42), BackgroundColor3 = C.Gold, BackgroundTransparency = 0.28, BorderSizePixel = 0, ZIndex = 32}, reveal)
rounded(revealCircleMid, 999)
local revealCircleInner = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(96, 96), Position = UDim2.fromScale(0.5, 0.42), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 0.36, BorderSizePixel = 0, ZIndex = 33}, reveal)
rounded(revealCircleInner, 999)
local revealSparkleLeft = text(reveal, "✦", UDim2.fromOffset(40, 40), UDim2.new(0.5, -118, 0.5, -102), 28, C.Ink)
revealSparkleLeft.ZIndex = 34; revealSparkleLeft.TextXAlignment = Enum.TextXAlignment.Center
local revealSparkleRight = text(reveal, "✦", UDim2.fromOffset(40, 40), UDim2.new(0.5, 80, 0.5, -80), 22, C.Ink)
revealSparkleRight.ZIndex = 34; revealSparkleRight.TextXAlignment = Enum.TextXAlignment.Center
local revealTitle = text(reveal, "CAUGHT", UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, 162), 15, C.Muted)
revealTitle.TextXAlignment = Enum.TextXAlignment.Center; revealTitle.ZIndex = 34; revealTitle.Font = Enum.Font.GothamBold
local revealName = text(reveal, "", UDim2.new(1, -28, 0, 62), UDim2.fromOffset(14, 184), 28, C.Ink)
revealName.TextXAlignment = Enum.TextXAlignment.Center; revealName.ZIndex = 34; revealName.Font = Enum.Font.GothamBold
local revealNick = text(reveal, "", UDim2.new(1, -28, 0, 28), UDim2.fromOffset(14, 236), 13, C.Muted)
revealNick.TextXAlignment = Enum.TextXAlignment.Center; revealNick.ZIndex = 34
local revealMeta = text(reveal, "", UDim2.new(1, -28, 0, 22), UDim2.fromOffset(14, 258), 12, C.Ink)
revealMeta.TextXAlignment = Enum.TextXAlignment.Center; revealMeta.ZIndex = 34
local revealBadge = text(reveal, "", UDim2.new(1, -28, 0, 22), UDim2.fromOffset(14, 144), 12, C.Ink)
revealBadge.TextXAlignment = Enum.TextXAlignment.Center; revealBadge.ZIndex = 34
local revealUntil, revealToken = 0, 0
local fishColor, fishName
local catchReveal -- initialized after the original HUD widgets exist
local function hideReveal(immediate)
    revealToken = revealToken + 1
    if immediate then reveal.Visible = false; revealScale.Scale = 0.84; return end
    local token = revealToken
    local tween = TweenService:Create(revealScale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.76})
    tween:Play()
    task.delay(0.22, function()
        if revealToken == token then reveal.Visible = false end
    end)
end
local function showCatchReveal(record, payload)
    if catchReveal and catchReveal:HasPortrait(record.Species) then
        hideReveal(true)
        catchReveal:Show(record, payload, fishName(record))
        return true
    end
    if catchReveal then catchReveal:Hide(true) end
    local fish = Config.ById[record.Species]
    if not fish then return end
    local rarity = Config.Rarities[fish.Rarity]
    local base = fishColor(fish)
    revealCircleOuter.BackgroundColor3 = base
    revealCircleMid.BackgroundColor3 = blend(base, Color3.fromRGB(255, 255, 255), 0.26)
    revealCircleInner.BackgroundColor3 = blend(base, Color3.fromRGB(255, 255, 255), 0.72)
    revealSparkleLeft.TextColor3 = base
    revealSparkleRight.TextColor3 = blend(base, Color3.fromRGB(255, 255, 255), 0.18)
    revealTitle.Text = payload.New and "NEW DISCOVERY" or "CAUGHT"
    revealName.Text = fishName(record)
    revealNick.Text = fish.Nick or rarity.Name
    revealMeta.Text = string.format("%s · %.2f kg · %d coins · +%d XP", rarity.Name, record.Kg, record.Value, payload.XP)
    revealBadge.Text = payload.LevelUp and "LEVEL UP!" or (payload.New and "ADDED TO BESTIARY" or "NICE CATCH")
    revealBadge.TextColor3 = base
    revealScale.Scale = 0.76
    reveal.Visible = true
    revealUntil = os.clock() + 3.2
    revealToken = revealToken + 1
    TweenService:Create(revealScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
end
local panel = create("Frame", {Name = "FishingPanel", AnchorPoint = Vector2.new(0.5, 1),
    Size = UDim2.new(0.93, 0, 0, 222), Position = UDim2.new(0.5, 0, 1, -80),
    BackgroundColor3 = C.Bg, BackgroundTransparency = 0.04, BorderSizePixel = 0}, gui)
rounded(panel, 16)
create("UISizeConstraint", {MaxSize = Vector2.new(680, 222)}, panel)
local panelScale = create("UIScale", {Scale = 1}, panel)
local title = text(panel, "YOUR FIRST CAST", UDim2.new(1, -28, 0, 27), UDim2.fromOffset(14, 9), 18)
title.Font = Enum.Font.GothamBold
local help = text(panel, "Go to the end of the pier. Hold and release LMB.", UDim2.new(1, -28, 0, 37), UDim2.fromOffset(14, 39), 12, C.Muted)
local track = create("Frame", {Name = "ReelTrack", Size = UDim2.new(1, -28, 0, 31),
    Position = UDim2.fromOffset(14, 82), BackgroundColor3 = C.Panel, BorderSizePixel = 0, ClipsDescendants = true}, panel)
rounded(track, 6)
local charge = create("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Gold, BorderSizePixel = 0, Visible = false}, track)
rounded(charge, 6)
local bar = create("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
    Size = UDim2.fromScale(0.30, 1), BackgroundColor3 = C.Aqua, BackgroundTransparency = 0.12,
    BorderSizePixel = 0, Visible = false}, track)
rounded(bar, 5)
local fishMarker = create("Frame", {AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0, 6, 1, 0),
    Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = C.Gold, BorderSizePixel = 0, Visible = false, ZIndex = 3}, track)
local trackText = text(track, "Your next great catch starts here", UDim2.fromScale(1, 1), UDim2.new(), 12, C.Muted)
trackText.TextXAlignment = Enum.TextXAlignment.Center; trackText.ZIndex = 4
local progressBg = create("Frame", {Size = UDim2.new(1, -28, 0, 8), Position = UDim2.fromOffset(14, 122),
    BackgroundColor3 = C.Panel, BorderSizePixel = 0}, panel)
rounded(progressBg, 4)
local progress = create("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Aqua, BorderSizePixel = 0}, progressBg)
rounded(progress, 4)
local actionButton = button(panel, "HOLD TO CAST", UDim2.new(0.74, -16, 0, 53), UDim2.fromOffset(14, 143))
local cancelButton = button(panel, "CANCEL", UDim2.new(0.26, -12, 0, 53), UDim2.new(0.74, 3, 0, 143), C.Panel)
cancelButton.TextColor3 = C.Muted; cancelButton.TextSize = 11
local footer = text(panel, "LMB — fish · SPACE — jump · Q — cancel · E — NPCs", UDim2.new(1, -20, 0, 17), UDim2.fromOffset(10, 199), 10, C.Muted)
footer.TextXAlignment = Enum.TextXAlignment.Center
local modal = create("Frame", {Name = "InventoryAndShop", AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.new(0.94, 0, 0.65, 0), Position = UDim2.fromScale(0.5, 0.46),
    BackgroundColor3 = C.Bg, BorderSizePixel = 0, Visible = false, Active = true, ZIndex = 20}, gui)
rounded(modal, 16)
create("UISizeConstraint", {MaxSize = Vector2.new(660, 510)}, modal)
local modalTitle = text(modal, "CATCH", UDim2.new(1, -80, 0, 42), UDim2.fromOffset(14, 5), 20)
modalTitle.Font = Enum.Font.GothamBold
local closeButton = button(modal, "×", UDim2.fromOffset(40, 34), UDim2.new(1, -50, 0, 10), C.Panel)
closeButton.Size = UDim2.fromOffset(44, 44); closeButton.Position = UDim2.new(1, -50, 0, 4)
closeButton.TextColor3 = C.Ink; closeButton.TextSize = 25
local bagTab = button(modal, "CATCH", UDim2.new(0.5, -17, 0, 30), UDim2.fromOffset(12, 51), C.Aqua)
local bookTab = button(modal, "BESTIARY", UDim2.new(0.5, -17, 0, 30), UDim2.new(0.5, 5, 0, 51), C.Panel)
bookTab.TextColor3 = C.Ink
local scroll = create("ScrollingFrame", {Size = UDim2.new(1, -24, 1, -101), Position = UDim2.fromOffset(12, 91),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
    CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y}, modal)
create("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, scroll)
local modalNotice = text(modal, "", UDim2.new(1,-24,0,38), UDim2.new(0,12,1,-42), 12, C.Gold)
local data = nil
local stageName, sessionId, chargeStarted, hookDeadline, hookWindow = "Idle", nil, 0, 0, Config.HookWindow
local activeInput, holding, pendingRelease = nil, false, false
local requestAt, resendAt = 0, 0
local shownMode, memoryOnly = "bag", true
local weaponShopFamily = "Saber"
local latest = {Bar = 0.5, Fish = 0.5, Width = 0.30, Progress = 0.34, Inside = true}
local displayBar, displayFish = 0.5, 0.5
fishColor = function(fish)
    local rgb = Config.Rarities[fish.Rarity].Color; return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end
fishName = function(record)
    local fish = Config.ById[record.Species]
    local prefix = record.Mutation == "gold" and "Golden · " or (record.Mutation == "glow" and "Glowing · " or "")
    return prefix .. fish.Name
end
catchReveal = CatchReveal.new(gui, Config, {
    OnOpen = function()
        if voyage then voyage:Close() end
        panel.Visible = false; header.Visible = false; toast.Visible = false
    end,
    OnClose = function()
        header.Visible = true; panel.Visible = not modal.Visible
    end,
})
local thumbnails = CatchThumbnails.new(scroll, Config, function() return modal.Visible end)
local function renderModal()
    thumbnails:Clear()
    for _, child in ipairs(scroll:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
    if not data then return end
    modalTitle.TextSize = 20
    local shopMode = shownMode == "shop" or shownMode == "weapons"
    bagTab.Visible = not shopMode; bookTab.Visible = not shopMode
    scroll.Position = UDim2.fromOffset(12, shopMode and 55 or 91)
    scroll.Size = UDim2.new(1, -24, 1, shopMode and -101 or -137)
    local function row(content, color, height)
        local r = create("Frame", {Size = UDim2.new(1, -8, 0, height or 62), BackgroundColor3 = C.Panel, BorderSizePixel = 0}, scroll)
        rounded(r, 8)
        text(r, content, UDim2.new(1, -24, 1, -10), UDim2.fromOffset(12, 5), 13, color)
        return r
    end
    local function fishRow(fish, record, known)
        local color = fishColor(fish)
        local height = record and 96 or 108
        local r = create("Frame", {Name="FishRow_"..fish.Id, Size=UDim2.new(1,-8,0,height),
            BackgroundColor3=C.Panel, BorderSizePixel=0}, scroll)
        rounded(r,10)
        thumbnails:Add(r,fish,known)
        local nameLabel=text(r, known and (record and fishName(record) or fish.Name) or "??? · not discovered yet",
            UDim2.new(1,-112,0,24),UDim2.fromOffset(100,10),15,known and C.Ink or C.Muted)
        nameLabel.Name="FishName";nameLabel.Font=Enum.Font.GothamBold
        nameLabel.TextWrapped=false;nameLabel.TextTruncate=Enum.TextTruncate.AtEnd
        text(r, Config.Rarities[fish.Rarity].Name .. (fish.Night and " · night only" or ""),
            UDim2.new(1,-112,0,20),UDim2.fromOffset(100,34),12,color)
        if record then
            text(r,string.format("%.2f kg   ·   %d coins",record.Kg,record.Value),
                UDim2.new(1,-112,0,23),UDim2.fromOffset(100,60),13,C.Ink)
        else
            text(r,Config.HabitatText(fish),UDim2.new(1,-112,0,42),UDim2.fromOffset(100,56),12,C.Muted)
        end
        return r
    end
    if shownMode == "bag" then
        local sum = 0; for _, record in ipairs(data.Bag) do sum = sum + record.Value end
        modalTitle.Text = string.format("CATCH %d/%d · %d coins", #data.Bag, Config.BagCapacity, sum)
        if #data.Bag == 0 then row("Your bag is empty. Catch your first brainrot at the end of the pier!", C.Muted, 80) end
        for i = #data.Bag, 1, -1 do
            local record = data.Bag[i]; local fish = Config.ById[record.Species]
            if fish then
                fishRow(fish,record,true)
            else
                -- Historical bag values remain sellable; a retired species
                -- no longer has an active definition or a fish thumbnail.
                row(string.format("Unlisted catch\n%.2f kg · %d coins",record.Kg,record.Value),C.Muted,80)
            end
        end
        row("To sell, visit Mara near the start of the pier and press E. Your whole catch is sold; bestiary discoveries stay unlocked.", C.Muted, 78)
    elseif shownMode == "book" then
        local count = 0
        for id,known in pairs(data.Bestiary) do
            if known==true and Config.ById[id] then count=count+1 end
        end
        modalTitle.Text = string.format("BRAINROT BESTIARY · %d/%d", count, #Config.Fish)
        if count == #Config.Fish then row("Collection complete!", C.Gold, 44) end
        for _, fish in ipairs(Config.Fish) do
            local known = data.Bestiary[fish.Id]
            fishRow(fish,nil,known==true)
        end
    elseif shownMode == "weapons" then
        local level = Config.Level(data.XP)
        local family = weaponShopFamily == "Musket" and "Musket" or "Saber"
        modalTitle.Text = (family == "Saber" and "SWORD SHOP" or "GUN SHOP") .. " · "
            .. (data.TestMode and "TESTER" or "LV " .. level .. " · " .. data.Coins .. " coins")
        modalTitle.TextSize = 18
        local ownedWeapons = data.OwnedWeapons or {}
        local equippedWeapons = data.EquippedWeapons or {}
        local order = 0
        do
            local accent = family == "Saber" and C.Gold or C.Aqua
            local count = 0
            for _, weapon in ipairs(WeaponCatalog.List) do if weapon.Kind == family then count += 1 end end
            order += 1
            local heading = row((family == "Saber" and "SWORDS" or "GUNS") .. " · " .. count .. " TIERS", accent, 40)
            heading.Name = "WeaponFamily_" .. family; heading.LayoutOrder = order
            for _, weapon in ipairs(WeaponCatalog.List) do
                if weapon.Kind ~= family then continue end
                local owned = ownedWeapons[weapon.Id] == true
                local selected = owned and equippedWeapons[family] == weapon.Id
                local levelAllowed = data.TestMode or owned or level >= weapon.Level
                local affordable = data.TestMode or owned or data.Coins >= weapon.Price
                local available = levelAllowed and affordable
                order += 1
                local r = create("Frame", {Name = "WeaponRow_" .. weapon.Id, LayoutOrder = order,
                    Size = UDim2.new(1, -8, 0, 184), BackgroundColor3 = C.Panel, BorderSizePixel = 0}, scroll)
                rounded(r, 8)
                local nameLabel = text(r, weapon.Name, UDim2.new(1, -24, 0, 40),
                    UDim2.fromOffset(12, 7), 15, accent)
                nameLabel.Name = "WeaponName"; nameLabel.Font = Enum.Font.GothamBold
                local requirement = "Level " .. weapon.Level .. " · tier " .. weapon.Tier .. "/" .. count
                if selected then requirement ..= "\nIN LOADOUT" end
                local requirementLabel = text(r, requirement, UDim2.new(1, -124, 0, 36),
                    UDim2.fromOffset(12, 48), 11, levelAllowed and (selected and accent or C.Muted) or C.Gold)
                requirementLabel.Name = "WeaponRequirement"
                local stats = family == "Saber"
                    and string.format("Damage: %d · combo: %d", weapon.Damage, weapon.ComboDamage)
                    or string.format("Damage: %d\nReload: %.1f s\nRange: %d", weapon.Damage, weapon.Reload, weapon.Range)
                local statsLabel = text(r, stats, UDim2.new(1, -124, 0, 46), UDim2.fromOffset(12, 86), 11, C.Ink)
                statsLabel.Name = "WeaponStats"
                text(r, weapon.Description, UDim2.new(1, -24, 0, 38), UDim2.fromOffset(12, 138), 11, C.Muted)
                local caption = owned and "EQUIP" or (weapon.Price == 0 and "FREE\nEQUIP" or weapon.Price .. "\nBUY")
                if data.TestMode and not owned then caption = "TESTER\nEQUIP" end
                if not levelAllowed then caption = "REQUIRES\nLV " .. weapon.Level
                elseif not affordable then caption = weapon.Price .. " coins\nNOT ENOUGH" end
                local b = button(r, caption, UDim2.fromOffset(92, 62), UDim2.new(1, -102, 0, 54),
                    available and accent or C.Bg)
                b.Name = "WeaponBuy_" .. weapon.Id
                b.TextSize = 12; b.Active = available; b.AutoButtonColor = available
                if not available then b.TextColor3 = C.Muted end
                if available then
                    b.Activated:Connect(function() Action:FireServer("WeaponBuy", "", weapon.Id) end)
                end
            end
        end
        local note = row("EQUIP selects a weapon from this shop and puts it in your hands. Purchases are permanent, including earlier tiers. Level up by fishing to unlock better gear.", C.Muted, 100)
        note.Name = "WeaponProgressionNote"; note.LayoutOrder = order + 1
    else
        modalTitle.Text = "ROD SHOP · " .. (data.TestMode and "∞ coins · TESTER" or data.Coins .. " coins")
        for index, rod in ipairs(Config.Rods) do
            local r = create("Frame", {Size = UDim2.new(1, -8, 0, touchMode and 192 or 105), BackgroundColor3 = C.Panel, BorderSizePixel = 0}, scroll)
            rounded(r, 8)
            ModelPreview.Create(r,"rod",rod,UDim2.fromOffset(83,96),UDim2.fromOffset(0,3))
            text(r, rod.Name .. "\nControl: " .. math.floor(rod.Width * 100) .. "% · luck ×" .. rod.Luck .. "\nMax weight: " .. rod.MaxKg .. " kg\n" .. Config.RodLooks[rod.Id], UDim2.new(1, touchMode and -102 or -209, 0, touchMode and 126 or 93), UDim2.fromOffset(90, 6), 12)
            local owned = index <= data.Rod
            local caption = index == data.Rod and "EQUIPPED" or (owned and "OWNED" or (index == data.Rod + 1 and rod.Price .. "\nBUY" or "BUY PREVIOUS\nTIER FIRST"))
            local b = button(r, caption, UDim2.fromOffset(92, 62), UDim2.new(1, -102, 0.5, -31), owned and C.Panel or C.Gold)
            if touchMode then b.Size=UDim2.new(1,-24,0,48); b.Position=UDim2.new(0,12,1,-56) end
            b.TextSize = 12; if owned then b.TextColor3 = C.Muted end
            if data.TestMode and index ~= data.Rod then
                b.Text="TESTER\nEQUIP";b.BackgroundColor3=C.Gold;b.TextColor3=C.Bg
            end
            if (data.TestMode and index ~= data.Rod) or index == data.Rod + 1 then
                b.Activated:Connect(function() Action:FireServer("Buy", "", index) end)
            end
        end
        row("Better rods attract catches faster and make reeling easier. Earn coins by selling your catch.", C.Muted, 85)
    end
end
local function updateStats()
    if not data then return end
    statsLabel.Text = string.format("%d coins · Level %d · Catch %d/%d\n%s · %s", data.Coins, Config.Level(data.XP), #data.Bag, Config.BagCapacity,
        Config.Rods[data.Rod].Name, memoryOnly and "SESSION ONLY" or "Progress saved")
    if data.TestMode then
        statsLabel.Text="∞ coins · ∞ XP · ALL LEVELS\n"..Config.Rods[data.Rod].Name.." · TESTER ASUL7664"
    end
    if touchMode then
        statsLabel.Text = data.TestMode and "∞ coins · TESTER" or string.format("%d coins · LV %d", data.Coins, Config.Level(data.XP))
    end
    if modal.Visible then renderModal() end
end
local function updateStage()
    charge.Visible = stageName == "Charging" or stageName == "Bite"
    bar.Visible = stageName == "Reeling"; fishMarker.Visible = stageName == "Reeling"
    trackText.Visible = stageName ~= "Reeling"
    cancelButton.Visible = stageName ~= "Idle" and stageName ~= "Request" and stageName ~= "Landing"
    progress.Size = UDim2.fromScale(stageName == "Reeling" and latest.Progress or 0, 1)
    actionButton.BackgroundColor3 = stageName == "Bite" and C.Gold or C.Aqua
    if stageName == "Idle" then
        title.Text = "TIME TO FISH"
        help.Text = "Stand at the end of the pier. Hold and release LMB. SPACE — jump."
        actionButton.Text = "HOLD TO CAST"; trackText.Text = "A fuller bar casts farther"
    elseif stageName == "Request" then
        title.Text = "GETTING READY…"; actionButton.Text = "KEEP HOLDING"; trackText.Text = "Checking your fishing spot"
    elseif stageName == "Charging" then
        title.Text = "WINDUP"; help.Text = "Let the power bar fill, then release."
        actionButton.Text = "RELEASE TO CAST"; charge.BackgroundColor3 = C.Gold
    elseif stageName == "Casting" then
        title.Text="CAST!";help.Text="Your bobber is flying. Watch for a bite after it splashes down."
        actionButton.Text="CASTING…";trackText.Text="Windup → cast → splash"
    elseif stageName == "Landing" then
        title.Text="HOOKED!";help.Text="Bringing your catch out of the water…"
        actionButton.Text="LANDING…";trackText.Text=""
    elseif stageName == "Waiting" then
        title.Text = "WAITING FOR A BITE"; help.Text = "Tap to attract a catch, or wait for a bite."
        actionButton.Text = "ATTRACT A CATCH"; trackText.Text = "Your bobber is in the water…"
    elseif stageName == "Bite" then
        title.Text = "BITE!"; help.Text = "Press LMB before the hook timer runs out!"
        actionButton.Text = "HOOK!"; charge.BackgroundColor3 = C.Red
    elseif stageName == "Reeling" then
        title.Text = "REELING"; help.Text = "Keep the marker inside the blue bar. Hold LMB →, release ←. No time limit."
        actionButton.Text = "HOLD: →   RELEASE: ←"
    end
end
local function openModal(mode)
    if catchReveal:IsVisible() or reveal.Visible or landingPlaying() then return end
    if dodge and dodge:IsBusy() then return end
    if stageName ~= "Idle" then notify("Finish or cancel fishing first."); return end
    if voyage then voyage:Close() end
    if quests then quests:Close() end
    if dialogue then dialogue:Close() end
    shownMode = mode; modalNotice.Text = ""; modal.Visible = true; panel.Visible = false; renderModal()
end
local function closeModal() modal.Visible = false; panel.Visible = true end
voyage = VoyageUI.new(gui,Config,Action,{
    CanOpen=function()return stageName=="Idle" and not catchReveal:IsVisible() and not (dodge and dodge:IsBusy())end,
    OnOpen=function()if quests then quests:Close()end;if dialogue then dialogue:Close()end;modal.Visible=false;panel.Visible=false end,
    OnClose=function()panel.Visible=not modal.Visible and not catchReveal:IsVisible() and not (quests and quests:IsOpen())end,
    Quiet=function()return modal.Visible or catchReveal:IsVisible() or (quests and quests:IsOpen()) or talking()end,
    Notice=function()return toast.Visible end,
})
quests = QuestUI.new(gui, Config, function(periodKind, taskId)
    notify("Visit an NPC to accept quests and collect rewards. Your journal tracks progress.")
end, {
    PassAction = function(action, day) Action:FireServer("Pass", action, day) end,
    CanOpen = function()
        if dodge and dodge:IsBusy() then return false end
        if stageName ~= "Idle" or landingPlaying() or catchReveal:IsVisible() then
            notify("Finish fishing and close the catch card first."); return false
        end
        if voyage:IsDriving() then notify("Leave the boat first."); return false end
        return true
    end,
    OnOpen = function() voyage:Close(); if dialogue then dialogue:Close()end; modal.Visible = false; panel.Visible = false end,
    OnClose = function() panel.Visible = not modal.Visible and not catchReveal:IsVisible() and not voyage:IsOpen() end,
    FindGiver = function(giver)
        quests:Close()
        local locations={merchant="Mara is under the golden canopy in the cove. Island buyers also handle her quests.",
            rodsmith="Lev is under the turquoise canopy on the starting island.",
            captain="Captain Miron is at the cove shipyard to the south. Other dock captains also handle these quests."}
        notify(locations[giver] or "Visit the NPC named in your quest.",C.Gold,8)
    end,
})
dialogue=NPCDialogue.new(gui,function(id,session,choice)
    Action:FireServer("NPCChoice",id,{Session=session,Choice=choice})
end,{
    CanOpen=function()return data~=nil and stageName=="Idle" and not landingPlaying()
        and not catchReveal:IsVisible() and not (dodge and dodge:IsBusy()) and not voyage:IsDriving()end,
    OnOpen=function()voyage:Close();quests:Close();modal.Visible=false;panel.Visible=false end,
    OnClose=function()panel.Visible=not modal.Visible and not quests:IsOpen() and not voyage:IsOpen() and not catchReveal:IsVisible()end,
})
-- The map, bag and quest buttons share a separate row on narrow phone screens.
local headerWidth, headerHeight, lastTouch
local function layoutHeader(width, height)
    if headerWidth == width and headerHeight == height and lastTouch == touchMode then return end
    headerWidth, headerHeight, lastTouch = width, height, touchMode
    local compact = width < 580
    heading.Visible = not touchMode; timeLabel.Visible = not touchMode
    actionButton.Visible = not touchMode; footer.Visible = not touchMode
    help.Visible = not touchMode
    voyage.MapButton.Parent = header
    if touchMode then
        local portrait = height > width
        local short = not portrait and height < 300
        local headerSize = portrait and 82 or 48
        header.Size = UDim2.new(1,-16,0,headerSize); header.Position = UDim2.fromOffset(8,4)
        statsLabel.Position=UDim2.fromOffset(10,2)
        statsLabel.Size=portrait and UDim2.new(1,-20,0,26) or UDim2.new(1,-250,1,-4)
        statsLabel.TextSize=12
        bagButton.Text="COLLECTION"; bagButton.TextSize=11
        voyage.MapButton.Text="MAP"
        for index,b in ipairs({bagButton,quests.Button,voyage.MapButton}) do
            b.Size=portrait and UDim2.new(1/3,-10,0,44) or UDim2.fromOffset(74,44)
            b.Position=portrait and UDim2.new((index-1)/3,6,0,32) or UDim2.new(1,-242+(index-1)*80,0,2)
        end
        panel.AnchorPoint=Vector2.zero; panel.Position=UDim2.fromOffset(12,headerSize+12)
        panel.Size=UDim2.fromOffset(portrait and width-24 or math.min(440,width-286),short and 60 or 86)
        title.Position=UDim2.fromOffset(10,4); title.Size=UDim2.new(1,-20,0,short and 18 or 22); title.TextSize=13
        title.TextWrapped=false; title.TextTruncate=Enum.TextTruncate.AtEnd
        track.Position=UDim2.fromOffset(10,short and 24 or 30); track.Size=UDim2.new(1,-20,0,short and 24 or 28)
        progressBg.Position=UDim2.fromOffset(10,short and 52 or 68); progressBg.Size=UDim2.new(1,-20,0,short and 4 or 8)
        cancelButton.Visible=false
        toast.Size=UDim2.new(0.90,0,0,52); toast.Position=UDim2.new(0.5,0,0,headerSize+12)
        toastText.TextSize=12
        modal.Position=UDim2.fromScale(0.5,0.5); modal.Size=UDim2.new(0.96,0,1,-16)
        voyage.Nav.Position=UDim2.fromOffset(18,headerSize+10)
        updateStats()
        return
    end
    header.Position=UDim2.fromOffset(12,10)
    statsLabel.Position=UDim2.fromOffset(14,35)
    bagButton.Text="CATCH / BESTIARY"; bagButton.TextSize=12; voyage.MapButton.Text="M · MAP"
    panel.AnchorPoint=Vector2.new(0.5,1); panel.Position=UDim2.new(0.5,0,1,-80); panel.Size=UDim2.new(0.93,0,0,222)
    title.Position=UDim2.fromOffset(14,9); title.Size=UDim2.new(1,-28,0,27); title.TextSize=18
    title.TextWrapped=true; title.TextTruncate=Enum.TextTruncate.None
    help.Visible=true
    track.Position=UDim2.fromOffset(14,82); track.Size=UDim2.new(1,-28,0,31)
    progressBg.Position=UDim2.fromOffset(14,122); progressBg.Size=UDim2.new(1,-28,0,8)
    modal.Position=UDim2.fromScale(0.5,0.46); modal.Size=UDim2.new(0.94,0,0.65,0)
    toast.Size=UDim2.new(0.90,0,0,76); toastText.TextSize=14
    header.Size = UDim2.new(1, -24, 0, compact and 128 or 84)
    heading.Size = UDim2.new(1, compact and -138 or -256, 0, 28)
    statsLabel.Size = UDim2.new(1, compact and -28 or -256, 0, 43)
    timeLabel.Position = compact and UDim2.new(1, -124, 0, 5) or UDim2.new(1, -120, 0, 53)
    bagButton.Size = compact and UDim2.new(1/3, -16, 0, 34) or UDim2.fromOffset(116, 40)
    bagButton.Position = compact and UDim2.new(2/3, 4, 0, 86) or UDim2.new(1, -126, 0, 10)
    quests.Button.Size = compact and UDim2.new(1/3, -16, 0, 34) or UDim2.fromOffset(106, 26)
    quests.Button.Position = compact and UDim2.new(1/3, 8, 0, 86) or UDim2.new(1, -232, 0, 52)
    voyage.MapButton.Size = compact and UDim2.new(1/3, -24, 0, 34) or UDim2.fromOffset(106, 40)
    voyage.MapButton.Position = compact and UDim2.fromOffset(12, 86) or UDim2.new(1, -256, 0, 10)
    toast.Position = UDim2.new(0.5, 0, 0, compact and 150 or 106)
    voyage.Nav.Position = UDim2.fromOffset(18, compact and 148 or 102)
    updateStats(); updateStage()
end
bagButton.Activated:Connect(function() if modal.Visible then closeModal() else openModal("bag") end end)
closeButton.Activated:Connect(closeModal)
bagTab.Activated:Connect(function() shownMode = "bag"; renderModal() end)
bookTab.Activated:Connect(function() shownMode = "book"; renderModal() end)
cancelButton.Activated:Connect(function() if sessionId then Action:FireServer("Cancel", sessionId) end end)
local function press(input, fromTouchButton)
    if dodge and dodge:IsBusy() then return end
    local character = player.Character
    local equippedTool = character and character:FindFirstChildOfClass("Tool")
    if equippedTool and equippedTool:GetAttribute("WeaponType") then return end
    if not input or not (input.UserInputType == Enum.UserInputType.MouseButton1
        or (fromTouchButton and input.UserInputType == Enum.UserInputType.Touch)) then return end
    if stageName=="Landing" or landingPlaying() then return end
    if catchReveal:IsVisible() or reveal.Visible then return end
    if modalController and modalController.Blocked then return end
    if talking() or modal.Visible or quests:IsOpen() or (voyage and (voyage:IsOpen() or voyage:IsDriving())) or activeInput or UIS:GetFocusedTextBox() then return end
    if not data then notify("Your profile is still loading."); return end
    activeInput = input; holding = true
    if stageName == "Idle" then
        pendingRelease = false; stageName = "Request"; requestAt = os.clock(); updateStage()
        Action:FireServer("Begin")
    elseif stageName == "Waiting" then Action:FireServer("Shake", sessionId)
    elseif stageName == "Bite" then Action:FireServer("Hook", sessionId)
    elseif stageName == "Reeling" then Action:FireServer("Input", sessionId, true) end
end
local function release(input, force)
    if not activeInput and not holding then return end
    if not force and input ~= activeInput then return end
    activeInput = nil; holding = false
    if stageName == "Request" then pendingRelease = true
    elseif stageName == "Charging" then Action:FireServer("Release", sessionId)
    elseif stageName == "Reeling" then Action:FireServer("Input", sessionId, false) end
end
actionButton.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then press(input) end
end)
-- Command Bar API uses the live presentation objects, with no reward remotes.
local studioPreview
if RunService:IsStudio() then
    local StudioPreview=require(shared:WaitForChild("StudioPreview"))
    studioPreview=StudioPreview
    StudioPreview.Attach({Config=Config,Gui=gui,
        Alive=function()return gui.Parent~=nil end,
        CanPreview=function()
            return stageName=="Idle" and not modal.Visible and not quests:IsOpen() and not landingPlaying()
                and not (dodge and dodge:IsBusy())
                and (not catchReveal:IsVisible() or catchReveal.Host:GetAttribute("Preview")==true)
                and not (voyage and (voyage:IsOpen() or voyage:IsDriving()))
        end,
        HidePortrait=function()
            if catchReveal.Host:GetAttribute("Preview")==true then catchReveal:Hide(true);hideReveal(true)end
        end,
        ClearPreviews=function()landingEffects:ClearPreviews();castEffects:ClearPreviewPoses()end,
        Rod=function(stage,seconds)return castEffects:PreviewPose(stage,seconds)end,
        World=function(id,mutation)return landingEffects:Preview(id,mutation)end,
        WorldPlaying=function()return landingEffects:OwnerPlaying()end,
        Portrait=function(id,mutation)
            local fish=Config.ById[id]
            local kg=math.floor((fish.MinKg+fish.MaxKg)*50)/100
            showCatchReveal({Species=id,Kg=kg,Mutation=mutation,Value=Config.Value(fish,kg,mutation)},
                {XP=fish.XP,Preview=true,New=false,LevelUp=false})
        end,
    })
end
local previewIndex = 0 -- Studio only, presentation without reward remotes
local worldPreviewIndex = 0
dodge = SideDodgeController.new(player, DodgeSettings, function(side, id)
    Action:FireServer("Dodge", side, id)
end, function()
    return data ~= nil and stageName == "Idle" and not modal.Visible and not quests:IsOpen()
        and not (modalController and modalController.Blocked)
        and not talking()
        and not landingPlaying() and not catchReveal:IsVisible()
        and not voyage:IsOpen() and not voyage:IsDriving() and not UIS:GetFocusedTextBox()
        and not (player.Character and player.Character:GetAttribute("CombatAttacking") == true)
end)
mobile = MobileControls.new(gui,C,{
    Press=function(input) press(input,true) end,
    Release=function(input) release(input,false) end,
    Dodge=function(side) dodge:Request(side) end,
    Cancel=function() if sessionId then release(nil,true); Action:FireServer("Cancel",sessionId) end end,
    State=function()
        local character=player.Character
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        return {Stage=stageName, Tool=character and character:FindFirstChildOfClass("Tool"),
            Alive=humanoid~=nil and humanoid.Health>0,
            Blocked=(modalController and modalController.Blocked) or landingPlaying(),
            Driving=voyage:IsDriving(), DodgeReady=not dodge:IsBusy() and os.clock()>=dodge.NextAt}
    end,
})
modalController = ModalController.new({modal,quests.Host,voyage.Host,dialogue.Host,catchReveal.Host,reveal},function(blocked)
    header.Visible=not blocked
    if blocked then mobile:Cancel(); release(nil,true); panel.Visible=false; toast.Visible=false; toastUntil=0 end
    if player.Character then player.Character:SetAttribute("CombatUIBlocked",blocked or stageName~="Idle") end
end)
catchReveal.OnSkip=function(phase,key)
    if phase=="Summary" then
        if reveal.Visible and key==revealToken then hideReveal(true) end
    elseif phase=="Landing" and landingPlaying() then
        if stageName=="Landing" and sessionId and sessionId==key and skippedLanding~=key then
            skippedLanding=key
            landingEndsAt=0
            landingEffects:SkipOwner(key)
            Action:FireServer("SkipLanding",key)
        elseif key==true and studioPreview then
            studioPreview:Stop()
            landingEffects:ClearPreviews()
        end
    end
end
UIS.InputBegan:Connect(function(input, processed)
    if processed or UIS:GetFocusedTextBox() then return end
    if stageName=="Landing" or landingPlaying() then return end
    if (catchReveal:IsVisible() or reveal.Visible)
        and not (RunService:IsStudio() and input.KeyCode==Enum.KeyCode.P) then return end
    if input.KeyCode == Enum.KeyCode[DodgeSettings.LEFT_KEY] then dodge:Request("Left")
    elseif input.KeyCode == Enum.KeyCode[DodgeSettings.RIGHT_KEY] then dodge:Request("Right")
    elseif dodge:IsBusy() then return
    elseif input.KeyCode == Enum.KeyCode.P and RunService:IsStudio() then
        if stageName == "Idle" and not modal.Visible and not quests:IsOpen() and not landingPlaying() then
            previewIndex = previewIndex % #Config.Fish + 1
            local fish = Config.Fish[previewIndex]
            local kg = math.floor((fish.MinKg + fish.MaxKg) * 50) / 100
            local record = {Species = fish.Id, Kg = kg, Mutation = "normal",
                Value = Config.Value(fish, kg, "normal")}
            showCatchReveal(record, {XP = fish.XP, Preview = true, New = false, LevelUp = false})
        end
    elseif input.KeyCode==Enum.KeyCode.O and RunService:IsStudio() then
        if stageName=="Idle" and not modal.Visible and not quests:IsOpen() and not landingPlaying() then
            catchReveal:Hide(true)
            worldPreviewIndex=worldPreviewIndex % #Config.Fish+1
            local f=Config.Fish[worldPreviewIndex]
            if landingEffects:Preview(f.Id) then notify("3D preview: "..f.Name.." · no reward",C.Gold,2)end
        end
    elseif input.UserInputType == Enum.UserInputType.MouseButton1 then press(input)
    elseif input.KeyCode == Enum.KeyCode.B then if modal.Visible then closeModal() else openModal("bag") end
    elseif input.KeyCode == Enum.KeyCode.Q and sessionId then Action:FireServer("Cancel", sessionId) end
end)
UIS.InputEnded:Connect(function(input) release(input, false) end)
UIS.WindowFocusReleased:Connect(function() release(nil, true) end)
-- Space is never bound to fishing. Normal Roblox movement keeps its jump input.
local waterJump = WaterJump.new(player, Config.WaterJump, function()
    return not dodge:IsBusy() and stageName == "Idle" and not modal.Visible and not quests:IsOpen() and not UIS:GetFocusedTextBox()
end)
gui.Destroying:Connect(function()
    mobile:Destroy(); modalController:Destroy()
    dodge:Destroy();quests:Destroy();waterJump:Destroy();thumbnails:Destroy();castEffects:Destroy();landingEffects:Destroy()
    if player.Character then player.Character:SetAttribute("CombatUIBlocked",false) end
end)
player.CharacterRemoving:Connect(function()
    mobile:Cancel(); voyage:Close()
    if dialogue then dialogue:Close(false) end
    if studioPreview then pcall(studioPreview.Stop,studioPreview) end
    landingEffects:Clear();pendingCaught=nil;landingEndsAt=0
    catchReveal:Hide(true)
    quests:Close()
    if sessionId then Action:FireServer("Cancel", sessionId) end
    activeInput = nil; holding = false; stageName = "Idle"; sessionId = nil; closeModal(); updateStage()
end)
Update.OnClientEvent:Connect(function(kind, payload)
    dialogue:Handle(kind,payload)
    dodge:Handle(kind,payload)
    castEffects:Handle(kind,payload)
    landingEffects:Handle(kind,payload)
    if voyage then voyage:Handle(kind,payload) end
    if kind == "Quests" then quests:Update(payload)
    elseif kind == "Profile" then data = payload.Data; memoryOnly = payload.MemoryOnly; updateStats()
    elseif kind == "Notice" then notify(payload.Text)
    elseif kind == "Rejected" then
        activeInput=nil; holding=false; stageName = "Idle"; sessionId = nil; pendingRelease = false; updateStage(); notify(payload.Text, C.Gold)
    elseif kind == "Shop" then openModal("shop")
    elseif kind == "WeaponShop" then
        weaponShopFamily = type(payload) == "table" and payload.Family == "Musket" and "Musket" or "Saber"
        openModal("weapons")
    elseif kind == "Shake" then trackText.Text = "A catch is moving closer…"
    elseif kind == "Stage" then
        stageName = payload.Stage; sessionId = stageName ~= "Idle" and payload.Id or nil
        if stageName == "Charging" then
            catchReveal:Hide(true)
            chargeStarted = payload.Started
            if pendingRelease or not holding then Action:FireServer("Release", sessionId) end
        elseif stageName == "Bite" then hookDeadline = payload.Deadline; hookWindow = payload.Duration or Config.HookWindow
        elseif stageName == "Reeling" then
            latest = {Bar = 0.5, Fish = 0.5, Width = payload.Width, Progress = 0.34, Inside = true}
            displayBar = 0.5; displayFish = 0.5; Action:FireServer("Input", sessionId, holding)
        elseif stageName == "Landing" then
            holding=false;activeInput=nil;catchReveal:Hide(true)
            skippedLanding=nil
            landingEndsAt=payload.Started+payload.Duration
            catchReveal:Prepare(payload.Species)
        elseif stageName == "Idle" then pendingRelease = false; holding = false; activeInput=nil end
        updateStage()
    elseif kind == "Reel" then
        if stageName == "Reeling" and payload.Id == sessionId then latest = payload end
    elseif kind == "Caught" then
        if not payload.Record or not Config.ById[payload.Record.Species] then return end
        if skippedLanding and payload.Token==skippedLanding then
            skippedLanding=nil
            notify(string.format("%s  ·  %.2f kg  ·  +%d XP%s",fishName(payload.Record),payload.Record.Kg,
                payload.XP,payload.LevelUp and "  ·  LEVEL UP!" or ""),fishColor(Config.ById[payload.Record.Species]),2)
            return
        end
        if landingPlaying()then pendingCaught=payload;return end
        local r = payload.Record; local fish = Config.ById[r.Species]
        local suffix = payload.LevelUp and " · LEVEL UP!" or (payload.New and " · New bestiary discovery!" or "")
        local hasPortrait = showCatchReveal(r, payload)
        if not hasPortrait then
            notify(string.format("CAUGHT: %s\n%.2f kg · %d coins · +%d XP%s", fishName(r), r.Kg, r.Value, payload.XP, suffix), fishColor(fish), 5)
        end
    end
end)
RunService.RenderStepped:Connect(function(dt)
    modalController:Step()
    touchMode=MobileControls.IsTouch()
    local safeSize=gui.AbsoluteSize
    layoutHeader(safeSize.X,safeSize.Y)
    mobile:Step(safeSize)
    local landing=landingPlaying()
    local landingKey=landing and (stageName=="Landing" and sessionId or (studioPreview and true))
    catchReveal:StepSkip(landingKey,reveal.Visible and revealToken)
    if pendingCaught and not landing then
        local p=pendingCaught;pendingCaught=nil;showCatchReveal(p.Record,p)
    end
    panel.Visible=stageName~="Landing" and not modalController.Blocked and not landingPlaying() and not voyage:IsDriving()
        and (not touchMode or stageName~="Idle")
    header.Visible=not modalController.Blocked and not landingPlaying()
    cancelButton.Visible=not touchMode and stageName~="Idle" and stageName~="Request" and stageName~="Landing"
    local character = player.Character
    if character then
        local combatBlocked = stageName ~= "Idle" or modalController.Blocked or modal.Visible or quests:IsOpen()
            or talking()
            or landingPlaying() or catchReveal:IsVisible() or voyage:IsOpen() or voyage:IsDriving()
        if character:GetAttribute("CombatUIBlocked") ~= combatBlocked then
            character:SetAttribute("CombatUIBlocked", combatBlocked)
        end
    end
    local equippedTool = character and character:FindFirstChildOfClass("Tool")
    if equippedTool and equippedTool:GetAttribute("WeaponType") then panel.Visible = false end
    quests.Button.Visible = stageName ~= "Landing" and not catchReveal:IsVisible()
    quests:Step()
    dialogue:Step()
    toast.Visible=os.clock()<toastUntil and not modalController.Blocked and not landingPlaying()
        and (not touchMode or (stageName=="Idle" and not voyage:IsDriving()))
    quests.Pass.Button.Visible = stageName=="Idle" and not voyage:IsDriving()
        and not (toast.Visible and (touchMode or quests.Pass.HeaderPos.X<154))
    modalNotice.Text=modal.Visible and os.clock()<toastUntil and toastText.Text or ""
    local camera = workspace.CurrentCamera
    if camera then panelScale.Scale = not touchMode and camera.ViewportSize.Y < 500 and 0.78 or 1 end
    if reveal.Visible and os.clock() > revealUntil then revealUntil = math.huge; hideReveal(false) end
    thumbnails:Update()
    local hour = Lighting.ClockTime
    timeLabel.Text = string.format("%02d:%02d · %s", math.floor(hour), math.floor(hour % 1 * 60), (hour >= 18 or hour < 6) and "NIGHT" or "DAY")
    if stageName == "Request" and os.clock() - requestAt > 5 then
        activeInput=nil; holding=false; stageName = "Idle"; pendingRelease = false; updateStage(); notify("The server did not respond. Please try again.")
    elseif stageName == "Charging" then
        local power = math.clamp((workspace:GetServerTimeNow() - chargeStarted) / Config.ChargeSeconds, 0, 1)
        charge.Size = UDim2.fromScale(power, 1); trackText.Text = "CAST POWER · " .. math.floor(power * 100) .. "%"
    elseif stageName == "Bite" then
        local left = math.max(0, hookDeadline - workspace:GetServerTimeNow())
        charge.Size = UDim2.fromScale(left / hookWindow, 1); trackText.Text = string.format("HOOK NOW! %.1f s", left)
    elseif stageName == "Reeling" then
        local alpha = 1 - math.exp(-22 * dt)
        displayBar = displayBar + (latest.Bar - displayBar) * alpha
        displayFish = displayFish + (latest.Fish - displayFish) * alpha
        bar.Position = UDim2.fromScale(displayBar, 0); bar.Size = UDim2.fromScale(latest.Width, 1)
        bar.BackgroundColor3 = latest.Inside and C.Aqua or C.Red
        fishMarker.Position = UDim2.fromScale(displayFish, 0)
        progress.Size = UDim2.fromScale(latest.Progress, 1)
        title.Text = "REELING · " .. math.floor(latest.Progress * 100) .. "%" .. ((latest.Cue and latest.Cue~="")and " · "..latest.Cue or "")
        if os.clock() >= resendAt then resendAt = os.clock() + 0.18; Action:FireServer("Input", sessionId, holding) end
    end
end)
updateStage()
Action:FireServer("Ready")
task.spawn(function()
    while not data and gui.Parent do task.wait(2); Action:FireServer("Ready") end
end)
notify(touchMode and "Welcome! Fish at the north pier. Hold CAST and release. MAP shows the islands."
    or "Welcome! Fish at the north pier. Find the shipyard to the south. M — map.", C.Gold, 8)
