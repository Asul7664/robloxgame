-- SERVER ONLY. Not in ReplicatedStorage. No remote can edit this allowlist.
-- ASUL7664 is a Roblox username, never a DisplayName. Studio Player1 is NOT allowed.
local Players = game:GetService("Players")
local Access = {}
Access.Enabled = true
Access.Username = "ASUL7664"
Access.PinnedUserId = 0 -- Optional: set a verified numeric UserId to survive username changes.
Access.VirtualCoins = 1000000000
Access.VirtualXP = 99999900 -- finite; level 1,000,000 with 100 XP/level
local resolvedId = nil
function Access.IsTester(player)
    if not Access.Enabled or not player or type(player.UserId) ~= "number" or player.UserId <= 0 then return false end
    if Access.PinnedUserId > 0 then return player.UserId == Access.PinnedUserId end
    if resolvedId then return player.UserId == resolvedId end
    -- Name comes from the server's authenticated Player, not from the client.
    return type(player.Name) == "string" and string.lower(player.Name) == string.lower(Access.Username)
end
function Access.Resolve()
    if not Access.Enabled or Access.PinnedUserId > 0 then return end
    local ok, id = pcall(function() return Players:GetUserIdFromNameAsync(Access.Username) end)
    if ok and type(id) == "number" and id > 0 then resolvedId = id end
    -- Service unavailable: exact server username remains a valid fallback.
end
local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}; for k, v in pairs(value) do out[k] = copy(v) end; return out
end
function Access.Sandbox(player, saved)
    if not Access.IsTester(player) then return nil end
    local data = copy(saved)
    data.TestMode = true
    data.Coins = Access.VirtualCoins
    data.XP = Access.VirtualXP
    return data
end
function Access.Refresh(data)
    data.TestMode = true
    data.Coins = Access.VirtualCoins
    data.XP = Access.VirtualXP
    return data
end
return Access
