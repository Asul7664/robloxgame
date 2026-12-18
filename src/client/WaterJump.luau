-- Local-character water leap. Space stays with Roblox's normal jump controller.
-- No fishing/reward remotes. The character's simulation owner applies one impulse.
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local WaterJump = {}
WaterJump.__index = WaterJump
local STATES = Enum.HumanoidStateType

function WaterJump:_restoreSwimming()
    if self.SuppressedHumanoid then
        local humanoid = self.SuppressedHumanoid
        if humanoid.Parent then humanoid:SetStateEnabled(STATES.Swimming, self.PreviousSwimming) end
        self.SuppressedHumanoid = nil
    end
    self.Pending = false
end

function WaterJump:_clear()
    self.Generation = self.Generation + 1
    self:_restoreSwimming()
    if self.StateConnection then self.StateConnection:Disconnect(); self.StateConnection = nil end
    self.Character, self.Humanoid, self.Root = nil, nil, nil
    self.LastWaterAt, self.LastJumpAt = -math.huge, -math.huge
end

function WaterJump:_bind(character)
    if self.Dead or character ~= self.Player.Character then return end
    self:_clear()
    local generation = self.Generation
    local humanoid = character:WaitForChild("Humanoid", 10)
    local root = character:WaitForChild("HumanoidRootPart", 10)
    if self.Dead or generation ~= self.Generation or character ~= self.Player.Character
        or not humanoid or not root then return end
    self.Character, self.Humanoid, self.Root = character, humanoid, root
    if humanoid:GetState() == STATES.Swimming then self.LastWaterAt = os.clock() end
    self.StateConnection = humanoid.StateChanged:Connect(function(old, new)
        if self.SuppressedHumanoid then return end
        if old == STATES.Swimming or new == STATES.Swimming then
            self.LastWaterAt = os.clock()
        end
    end)
end

function WaterJump:_valid()
    return not self.Dead and self.Player.Character == self.Character
        and self.Humanoid and self.Humanoid.Parent and self.Humanoid.Health > 0
        and self.Root and self.Root.Parent and not self.Root.Anchored
end

function WaterJump:Request()
    if not self.Settings.Enabled or not self:_valid() or not self.CanJump()
        or UIS:GetFocusedTextBox() then return false end
    local humanoid, root = self.Humanoid, self.Root
    local now = os.clock()
    if self.SuppressedHumanoid or self.Pending or now - self.LastJumpAt < self.Settings.Cooldown then return false end
    if not humanoid:GetStateEnabled(STATES.Jumping) or not humanoid:GetStateEnabled(STATES.Swimming) then return false end
    if (humanoid.UseJumpPower and humanoid.JumpPower <= 0)
        or (not humanoid.UseJumpPower and humanoid.JumpHeight <= 0) then return false end
    local state = humanoid:GetState()
    local justLeftWater = (state == STATES.Jumping or state == STATES.Freefall)
        and now - self.LastWaterAt <= self.Settings.ExitGraceSeconds
    if state ~= STATES.Swimming and not justLeftWater then return false end
    local mass = root.AssemblyMass
    if mass <= 0 or mass == math.huge or mass ~= mass then return false end
    self.LastJumpAt, self.LastWaterAt = now, -math.huge
    self.SuppressedHumanoid = humanoid
    self.PreviousSwimming = humanoid:GetStateEnabled(STATES.Swimming)
    self.RestoreAt = now + self.Settings.SwimReleaseSeconds
    self.Pending = true
    humanoid:SetStateEnabled(STATES.Swimming, false)
    -- Queue the impulse for PreSimulation. It must not fight the stock swim force
    -- or the normal jump impulse applied by the default controls in this frame.
    return true
end

function WaterJump:_step()
    if not self:_valid() then self:_restoreSwimming(); return end
    local humanoid, root = self.Humanoid, self.Root
    local now = os.clock()
    if self.Pending then
        self.Pending = false
        if not self.CanJump() then self:_restoreSwimming(); return end
        local velocity = root.AssemblyLinearVelocity
        local mass = root.AssemblyMass
        if velocity.Y ~= velocity.Y or mass <= 0 or mass == math.huge or mass ~= mass then
            self:_restoreSwimming(); return
        end
        -- Freefall permits a ballistic upward leap without resetting Y velocity
        -- to Humanoid.JumpPower. X/Z velocity and normal air steering are retained.
        humanoid.Jump = false
        humanoid:ChangeState(STATES.Freefall)
        local dy = math.clamp(self.Settings.UpwardSpeed - velocity.Y, 0, self.Settings.UpwardSpeed * 2)
        root:ApplyImpulse(Vector3.new(0, dy * mass, 0))
    end
    if self.SuppressedHumanoid and now >= self.RestoreAt then self:_restoreSwimming() end
    if not self.SuppressedHumanoid and humanoid:GetState() == STATES.Swimming then
        self.LastWaterAt = now
    end
end

function WaterJump.new(player, settings, canJump)
    local self = setmetatable({Player = player, Settings = settings,
        CanJump = canJump or function() return true end,
        Connections = {}, Generation = 0, Dead = false, Pending = false,
        LastWaterAt = -math.huge, LastJumpAt = -math.huge}, WaterJump)
    table.insert(self.Connections, player.CharacterAdded:Connect(function(character)
        task.spawn(function() self:_bind(character) end)
    end))
    table.insert(self.Connections, player.CharacterRemoving:Connect(function(character)
        if character == self.Character then self:_clear() end
    end))
    table.insert(self.Connections, UIS.JumpRequest:Connect(function() self:Request() end))
    table.insert(self.Connections, RunService.PreSimulation:Connect(function() self:_step() end))
    if player.Character then task.spawn(function() self:_bind(player.Character) end) end
    return self
end

function WaterJump:Destroy()
    if self.Dead then return end
    self.Dead = true
    self:_clear()
    for _, connection in ipairs(self.Connections) do connection:Disconnect() end
    self.Connections = {}
end
return WaterJump
