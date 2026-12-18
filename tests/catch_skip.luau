-- The published client may have no permission to create EditableImages.
local Env = require("./helpers/combat_environment")
local R = require("@lune/roblox")
local fs = require("@lune/fs")
local env = Env.new()
local parent = env.ClientScript.Parent
local function module(name, value)
    env:Node("ModuleScript", name, parent)
    env.Modules[name] = value
end
env.Globals.Instance.new = function(class)
    local obj=env:Node(class)
    if class=="TextButton" then obj.Activated=Env.Signal() end
    return obj
end
env.Globals.ColorSequenceKeypoint=R.ColorSequenceKeypoint
env.Globals.task.wait=function() end
local attempts=0
env.Services.AssetService={CreateEditableImage=function()
    attempts+=1
    error("EditableImage is not accessible")
end}
module("CatchArtCatalog",{
    Get=function(id) return env:Execute("src/client/CatchArtData/"..id..".luau") end,
    Has=function() return true end,
})
module("CreatureViewport",{})
module("CompactCatchCard",{})
module("CatchSprite",env:Execute("src/client/CatchSprite.luau"))
local Reveal=env:Execute("src/client/CatchReveal.luau")
local gui=env:Node("ScreenGui","QuietCoveUI")
gui.AbsoluteSize=R.Vector2.new(1920,1009)
local config={
    ById={capybara={Id="capybara",Name="Capybara",Rarity=1},floppa={Id="floppa",Rarity=1}},
    CatchVisuals={PortraitSizes={capybara=260}},
    Rarities={{Color={220,220,220}}},
}
local skips,closed=0,0
local view=Reveal.new(gui,config,{OnClose=function()closed+=1 end})
view.OnSkip=function(phase,id)
    assert(phase=="Landing" and id=="won")
    skips+=1
end
view:Prepare("capybara")
assert(not view:IsVisible() and view.Sprite.Ready and view.Sprite.Mode=="PortablePicture")
local picture=view.Sprite.Root.PortablePicture
assert(picture:GetAttribute("Resolution")==260)
assert(picture:GetAttribute("StripCount")>0 and picture:GetAttribute("StripCount")<=260*3)
view:StepSkip("won")
view.Skip.Activated:Fire()
assert(skips==0 and not view.Skip.Visible)
env:Advance(.7)
view:StepSkip("won")
assert(view.Skip.Visible and view.Skip.Caption.Text=="Skip Animation")
view.Skip.Activated:Fire()
view:StepSkip("won")
view.Skip.Activated:Fire()
assert(skips==1 and not view.Skip.Visible)
local record={Species="capybara",Kg=.28,Value=16}
view:Show(record,{XP=24})
view:StepSkip()
assert(view.Sprite.Root.PortablePicture==picture and not view.Skip.Visible)
assert(not view.Card:FindFirstChild("DismissPortrait") and not view.Card:FindFirstChild("CloseHint"))
env:Advance(.7)
view:StepSkip()
assert(view:IsVisible() and view.Skip.Visible)
view.Skip.Activated:Fire()
env:Advance(.3)
view:StepSkip()
assert(not view.Skip.Visible and not view:IsVisible() and closed==1)
view:Prepare("floppa")
assert(view.Sprite.Root.PortablePicture:GetAttribute("Resolution")==292 and attempts==1)
view:Show(record,{XP=24})
env:Advance(4.6)
assert(not view:IsVisible() and closed==2)
local client=fs.readFile("src/client/QuietCoveClient.client.luau")
local input=assert(client:match("UIS.InputBegan:Connect(.-)UIS.InputEnded:Connect"))
assert(not input:find("SkipLanding") and not input:find("IsSkipInput"))
assert(not client:find("catchReveal:Hide(false)",1,true))
view.Host:Destroy()
assert(view.Skip.Destroyed)
print("PASS catch skip: real capybara fallback, guarded button, single skip, timeout and cleanup")
