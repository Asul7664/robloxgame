-- luau scripts waiting on absent siblings can hang indefinitely even after a successful Rojo build.
-- lune run tests/runtime_modules.luau [path to a built rbxlx or rbxl]
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local process = require("@lune/process")
local path = process.args[1]
local temporary = not path
if temporary then
    local temp = process.env.TEMP or process.env.TMPDIR or "/tmp"
    path = temp.."/quiet-cove-modules-"..os.time()..".rbxlx"
    local result = process.exec(process.env.ROJO or "rojo", {"build","default.project.json","-o",path})
    assert(result.ok, result.stderr)
end
local bytes = fs.readFile(path)
if temporary then fs.removeFile(path) end
local place = roblox.deserializePlace((bytes:gsub("^<%?xml.-%?>%s*", "")))
local scripts, imports = 0, 0
for _,o in place:GetDescendants() do
    if not o:IsA("LuaSourceContainer") then continue end
    luau.compile(o.Source)
    scripts += 1
    for name in o.Source:gmatch([[require%s*%(%s*shared:WaitForChild%(%s*["']([%w_]+)["']%s*%)]]) do
        local child = place.ReplicatedStorage.QuietCove:FindFirstChild(name)
        assert(child and child:IsA("ModuleScript"),o:GetFullName().." needs shared module "..name)
        imports += 1
    end
    for name in o.Source:gmatch([[require%s*%(%s*script%.Parent:WaitForChild%(%s*["']([%w_]+)["']%s*%)]]) do
        local child = o.Parent:FindFirstChild(name)
        assert(child and child:IsA("ModuleScript"),o:GetFullName().." needs sibling module "..name)
        imports += 1
    end
end
assert(imports>0, "No local imports checked")
local server = place.ServerScriptService.QuietCove
local client = place.StarterPlayer.StarterPlayerScripts
for _,name in {"CreatureViewport","WaterJump","ModelPreview","SahurSprite","SeasonPanel","SeasonArt"} do
    assert(client:FindFirstChild(name) and client[name]:IsA("ModuleScript"), "Missing "..name)
end
assert(not client:FindFirstChild("TesterAccess") and not place.ReplicatedStorage:FindFirstChild("TesterAccess",true))
local access = luau.load(server.TesterAccess.Source, {environment={game={GetService=function()return {}end}}})()
assert(not access.Sandbox({Name="Player1",DisplayName=access.Username,UserId=1},{}))
assert(not access.Sandbox({Name=access.Username,UserId=-1},{}))
local saved = {Coins=1, Bag={{Weight=4}}}
local tester = access.Sandbox({Name=access.Username,UserId=1},saved)
if tester then
    tester.Bag[1].Weight=100
    assert(tester.TestMode and saved.Bag[1].Weight==4 and saved.Coins==1 and not saved.TestMode)
end
print("PASS runtime modules:",scripts,"scripts,",imports,"local/shared imports and isolated tester data")
