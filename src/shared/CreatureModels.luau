-- The imported place can contain both an empty Rojo folder and a designer's
-- populated CreatureAssets folder. Resolve each species at use time so late
-- replication and studio replacements work without moving any templates.
local shared = game:GetService("ReplicatedStorage"):WaitForChild("QuietCove")
local Models = {}

local function template(id)
    if type(id) ~= "string" then return nil end
    for _, folder in ipairs(shared:GetChildren()) do
        if folder.Name == "CreatureAssets" and folder:IsA("Folder") then
            local model = folder:FindFirstChild(id)
            if model and model:IsA("Model") and model:FindFirstChildWhichIsA("BasePart", true) then
                return model
            end
        end
    end
    return nil
end

function Models.Has(id)
    return template(id) ~= nil
end

function Models.Create(id, parent, mutation)
    local source = template(id)
    if not source then return nil end
    local model = source:Clone()
    model.Name = "Caught_" .. id
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored = true
            part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
        end
    end
    if mutation == "gold" or mutation == "glow" then
        local light = Instance.new("Highlight")
        light.Name, light.Adornee = "MutationAccent", model
        light.FillColor = mutation == "gold" and Color3.fromRGB(255,211,77) or Color3.fromRGB(148,249,236)
        light.FillTransparency, light.OutlineColor, light.OutlineTransparency = .76, light.FillColor, .35
        light.Parent = model
    end
    model.Parent = parent
    return model
end

-- Keep the original template animations. Static groups already move with the
-- model pivot and need no second transform on each frame.
local motion = {
    Tail = function(t) return CFrame.Angles(0, math.sin(t*7.5)*.17, 0) end,
    FinL = function(t) return CFrame.Angles(0, 0, math.sin(t*5)*.10) end,
    FinR = function(t) return CFrame.Angles(0, 0, -math.sin(t*5)*.10) end,
    Orbit = function(t) return CFrame.Angles(.28, t*.75, .15) end,
    Prop = function(t) return CFrame.Angles(0, 0, t*19) end,
}

function Models.Bind(model)
    local binding = {Parts={}, Groups={}}
    local origin = model:GetPivot()
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            table.insert(binding.Parts, {Part=part, Alpha=part.Transparency})
        end
    end
    for _, group in ipairs(model:GetChildren()) do
        local move = motion[group.Name] or (group.Name:sub(1,4) == "Prop" and motion.Prop)
        if move and group:IsA("Model") then
            table.insert(binding.Groups, {Model=group, Move=move, Base=origin:ToObjectSpace(group:GetPivot())})
        end
    end
    return binding
end

function Models.Animate(model, binding, frame, time, fade)
    model:PivotTo(frame)
    for _, group in ipairs(binding.Groups) do
        group.Model:PivotTo(frame * group.Base * group.Move(time))
    end
    fade = math.clamp(fade or 0, 0, 1)
    if binding.LastFade ~= fade then
        for _, entry in ipairs(binding.Parts) do
            entry.Part.Transparency = entry.Alpha + (1-entry.Alpha)*fade
        end
        binding.LastFade = fade
    end
end

return Models
