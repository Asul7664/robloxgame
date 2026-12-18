-- The approved PNG is embedded as pixel data, not as a placeholder asset ID.
-- Native path: one EditableImage. Fallback: cached, low-resolution UIGradient strips.
-- Both paths work without fetching an external picture. Fallback is less detailed.
local AssetService = game:GetService("AssetService")
local Data = require(script.Parent:WaitForChild("SahurArtData"))
local Sprite = {}

local function decodeBase64(encoded)
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local lookup = {}
    for i = 1, #alphabet do lookup[string.byte(alphabet, i)] = i - 1 end
    local clean = string.gsub(encoded, "%s", "")
    local output = buffer.create(math.floor(#clean * 3 / 4))
    local accumulator, bits, count = 0, 0, 0
    for i = 1, #clean do
        local byte = string.byte(clean, i)
        local value = lookup[byte]
        if value ~= nil then
            accumulator = accumulator * 64 + value; bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local power = 2 ^ bits
                buffer.writeu8(output, count, math.floor(accumulator / power))
                count = count + 1; accumulator = accumulator % power
            end
        else
            assert(byte == 61, "Invalid base64 character in embedded Sahur art")
        end
    end
    return output, count
end

function Sprite.Decode()
    local runs, runLength = decodeBase64(Data.Pixels)
    assert(runLength % 2 == 0, "Incomplete Sahur art run")
    local total = Data.Width * Data.Height
    local pixels = buffer.create(total * 4)
    local pixel = 0
    for offset = 0, runLength - 1, 2 do
        local count = buffer.readu8(runs, offset)
        local color = Data.Palette[buffer.readu8(runs, offset + 1) + 1]
        assert(count > 0 and color ~= nil and pixel + count <= total, "Corrupt Sahur art")
        for _ = 1, count do buffer.writeu32(pixels, pixel * 4, color); pixel = pixel + 1 end
    end
    assert(pixel == total, "Sahur art has an incorrect pixel count")
    return pixels
end

local function sample(pixels, x, y, resolution)
    local sx = math.min(Data.Width - 1, math.floor((x + 0.5) * Data.Width / resolution))
    local sy = math.min(Data.Height - 1, math.floor((y + 0.5) * Data.Height / resolution))
    local offset = (sy * Data.Width + sx) * 4
    return Color3.fromRGB(buffer.readu8(pixels, offset), buffer.readu8(pixels, offset + 1), buffer.readu8(pixels, offset + 2)),
        1 - buffer.readu8(pixels, offset + 3) / 255
end

local function makeFallback(parent, pixels, alive)
    -- At most 20 keypoints per sequence: two end points + up to 18 sample centres.
    -- Strips are built once while hidden and reused on every catch; never per frame.
    local resolution, stripHeight = 128, 18
    local result = Instance.new("Frame")
    result.Name = "PortablePicture"; result.Size = UDim2.fromScale(1, 1)
    result.BackgroundTransparency = 1; result.Visible = false; result.ZIndex = 3
    result.Parent = parent
    local count = 0
    for x = 0, resolution - 1 do
        for y = 0, resolution - 1, stripHeight do
            if not alive() then result:Destroy(); return nil end
            local height = math.min(stripHeight, resolution - y)
            local colors, alphas, visible = {}, {}, false
            for row = 0, height - 1 do
                local color, transparency = sample(pixels, x, y + row, resolution)
                colors[row + 1] = color; alphas[row + 1] = transparency
                if transparency < 0.999 then visible = true end
            end
            if visible then
                local colorKeys = {ColorSequenceKeypoint.new(0, colors[1])}
                local alphaKeys = {NumberSequenceKeypoint.new(0, alphas[1])}
                for row = 1, height do
                    local t = (row - 0.5) / height
                    table.insert(colorKeys, ColorSequenceKeypoint.new(t, colors[row]))
                    table.insert(alphaKeys, NumberSequenceKeypoint.new(t, alphas[row]))
                end
                table.insert(colorKeys, ColorSequenceKeypoint.new(1, colors[height]))
                table.insert(alphaKeys, NumberSequenceKeypoint.new(1, alphas[height]))
                local strip = Instance.new("Frame")
                strip.Name = "Strip"; strip.BorderSizePixel = 0
                strip.BackgroundColor3 = Color3.new(1, 1, 1); strip.ZIndex = 3
                strip.Position = UDim2.fromScale(x / resolution, y / resolution)
                strip.Size = UDim2.fromScale(1 / resolution, height / resolution)
                local gradient = Instance.new("UIGradient")
                gradient.Rotation = 90; gradient.Color = ColorSequence.new(colorKeys)
                gradient.Transparency = NumberSequence.new(alphaKeys)
                gradient.Parent = strip; strip.Parent = result
                count = count + 1
                if count % 48 == 0 then task.wait() end
            end
        end
    end
    result:SetAttribute("StripCount", count)
    result.Visible = true
    return result
end

function Sprite.Mount(parent, forceFallback)
    local state = {Ready = false, Mode = "loading", Dead = false, Image = nil}
    local function alive() return not state.Dead and parent.Parent ~= nil end
    function state:Destroy()
        self.Dead = true
        if self.Image then self.Image:Destroy(); self.Image = nil end
    end
    task.spawn(function()
        local ok, pixels = pcall(Sprite.Decode)
        if not ok then
            state.Mode = "error"; state.Ready = true
            warn("[QuietCove] Cannot decode the Sahur artwork: " .. tostring(pixels)); return
        end
        if not alive() then return end
        local label, editable
        local nativeOK = false
        if not forceFallback then
            nativeOK = pcall(function()
                editable = AssetService:CreateEditableImage({Size = Vector2.new(Data.Width, Data.Height)})
                assert(editable, "EditableImage memory budget exhausted")
                editable:WritePixelsBuffer(Vector2.zero, Vector2.new(Data.Width, Data.Height), pixels)
                label = Instance.new("ImageLabel")
                label.Name = "ApprovedSahurPicture"; label.Size = UDim2.fromScale(1, 1)
                label.BackgroundTransparency = 1; label.ScaleType = Enum.ScaleType.Fit
                label.ImageContent = Content.fromObject(editable)
                label.ZIndex = 3; label.Parent = parent
            end)
        end
        if nativeOK then
            state.Image = editable; state.Mode = "EditableImage"
        else
            if label then label:Destroy() end
            if editable then editable:Destroy() end
            local fallbackOK, fallback = pcall(makeFallback, parent, pixels, alive)
            if not alive() then return end
            if fallbackOK and fallback then
                state.Mode = "PortablePicture"
                print("[QuietCove] Sahur: portable picture renderer (reduced detail).")
            else
                state.Mode = "error"
                warn("[QuietCove] Picture renderer failed: " .. tostring(fallback))
            end
        end
        if alive() then parent:SetAttribute("Renderer", state.Mode); state.Ready = true end
    end)
    return state
end
return Sprite
