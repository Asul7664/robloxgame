-- One supplied portrait per mount. No reward remotes; no external asset IDs needed.
-- Native: EditableImage. Portable fallback: size-matched UIGradient strips.
-- The owner limits the cache to two portraits, including their native images.
local AssetService = game:GetService("AssetService")
local Catalog = require(script.Parent:WaitForChild("CatchArtCatalog"))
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
            assert(byte == 61, "Invalid embedded portrait base64")
        end
    end
    return output, count
end
function Sprite.Decode(data)
    assert(type(data) == "table" and data.Width > 0 and data.Height > 0, "Invalid portrait size")
    local runs, length = decodeBase64(data.Pixels)
    assert(length % 2 == 0, "Incomplete portrait run")
    local total, pixel = data.Width * data.Height, 0
    local pixels = buffer.create(total * 4)
    for offset = 0, length - 1, 2 do
        local count = buffer.readu8(runs, offset)
        local color = data.Palette[buffer.readu8(runs, offset + 1) + 1]
        assert(count > 0 and color ~= nil and pixel + count <= total, "Corrupt portrait color run")
        for _ = 1, count do buffer.writeu32(pixels, pixel * 4, color); pixel = pixel + 1 end
    end
    assert(pixel == total, "Incorrect portrait pixel count")
    if data.Alphas then
        local alphaRuns, alphaLength = decodeBase64(data.Alphas)
        assert(alphaLength % 2 == 0, "Incomplete portrait alpha run")
        pixel = 0
        for offset = 0, alphaLength - 1, 2 do
            local count = buffer.readu8(alphaRuns, offset)
            local alpha = buffer.readu8(alphaRuns, offset + 1)
            assert(count > 0 and pixel + count <= total, "Corrupt portrait alpha")
            for _ = 1, count do buffer.writeu8(pixels, pixel * 4 + 3, alpha); pixel = pixel + 1 end
        end
        assert(pixel == total, "Incorrect portrait alpha count")
    end
    return pixels
end
-- Remember an explicit permissions failure for this client only. A temporary
-- allocation failure is different: the memory budget may recover on eviction.
local denied = false
function Sprite.CreateImage(size)
    if denied then return nil end
    local ok, image = pcall(function()
        return AssetService:CreateEditableImage({Size=size})
    end)
    if ok then return image end
    local message = string.lower(tostring(image))
    denied = message:find("not accessible", 1, true) ~= nil or message:find("permission", 1, true) ~= nil
    return nil
end

-- Filter in premultiplied alpha so clear pixels don't add a dark outline.
-- The two small lookup tables are shared across all strips of one portrait.
local function axis(source, size)
    local samples = table.create(size)
    for i = 1, size do
        local pos = math.clamp((i - .5) * source / size - .5, 0, source - 1)
        local lo = math.floor(pos)
        samples[i] = {lo, math.min(source - 1, lo + 1), pos - lo}
    end
    return samples
end
local clear = Color3.new(0,0,0)
local function sample(pixels, stride, x, y)
    local a = (y[1]*stride + x[1])*4
    local b = (y[1]*stride + x[2])*4
    local c = (y[2]*stride + x[1])*4
    local d = (y[2]*stride + x[2])*4
    local u,v = x[3],y[3]
    local wa = (1-u)*(1-v)*buffer.readu8(pixels,a+3)
    local wb = u*(1-v)*buffer.readu8(pixels,b+3)
    local wc = (1-u)*v*buffer.readu8(pixels,c+3)
    local wd = u*v*buffer.readu8(pixels,d+3)
    local alpha = wa+wb+wc+wd
    if alpha < .5 then return clear,1 end
    local function channel(k)
        return (wa*buffer.readu8(pixels,a+k)+wb*buffer.readu8(pixels,b+k)
            +wc*buffer.readu8(pixels,c+k)+wd*buffer.readu8(pixels,d+k))/(255*alpha)
    end
    return Color3.new(channel(0),channel(1),channel(2)), math.max(0,1-alpha/255)
end
-- A long column needs fine detail near outlines and eyes, but very few
-- keys over flat colour. Keep splitting the worst linear approximation.
local function keysFor(colors, alphas, first, last)
    local keys = {first}
    if last==first then return keys end
    local errors, splits = {}, {}
    local function measure(lo,hi)
        local left,right = colors[lo],colors[hi]
        local alpha,delta = alphas[lo],alphas[hi]-alphas[lo]
        local peak,at = .003,nil
        for i=lo+1,hi-1 do
            local t=(i-lo)/(hi-lo)
            local c,guess=colors[i],left:Lerp(right,t)
            local score=math.abs(alphas[i]-alpha-delta*t)*2+
                (1-alphas[i])*math.max(math.abs(c.R-guess.R),math.abs(c.G-guess.G),math.abs(c.B-guess.B))
            if score>peak then peak,at=score,i end
        end
        errors[lo],splits[lo]=peak,at
    end
    keys[2]=last
    measure(first,last)
    while #keys<18 do
        local best,slot=0,nil
        for i=1,#keys-1 do
            local start=keys[i]
            if splits[start] and errors[start]>best then best,slot=errors[start],i end
        end
        if not slot then break end
        local lo,hi=keys[slot],keys[slot+1]
        local mid=splits[lo]
        table.insert(keys,slot+1,mid)
        measure(lo,mid)
        measure(mid,hi)
    end
    return keys
end

local function drawStrip(result,colors,alphas,x,first,last,res)
    local height=last-first+1
    local ck={ColorSequenceKeypoint.new(0,colors[first])}
    local ak={NumberSequenceKeypoint.new(0,alphas[first])}
    for _,i in ipairs(keysFor(colors,alphas,first,last)) do
        local t=(i-first+.5)/height
        table.insert(ck,ColorSequenceKeypoint.new(t,colors[i]))
        table.insert(ak,NumberSequenceKeypoint.new(t,alphas[i]))
    end
    table.insert(ck,ColorSequenceKeypoint.new(1,colors[last]))
    table.insert(ak,NumberSequenceKeypoint.new(1,alphas[last]))
    local strip=Instance.new("Frame")
    strip.Name="Strip"; strip.BorderSizePixel=0
    strip.BackgroundColor3=Color3.new(1,1,1); strip.ZIndex=3
    strip.Position=UDim2.fromScale((x-1)/res,(first-1)/res)
    strip.Size=UDim2.fromScale(1/res,height/res)
    local gradient=Instance.new("UIGradient")
    gradient.Rotation=90
    gradient.Color=ColorSequence.new(ck)
    gradient.Transparency=NumberSequence.new(ak)
    gradient.Parent=strip
    strip.Parent=result
end

-- Budget gradients across the entire visible UI. Above the renderer budget
-- Roblox draws white frames. One strip per list column, three per large catch.
function Sprite.DrawPortable(result, res, strips, known, alive, read)
    local colors,alphas=table.create(res),table.create(res)
    local dark=Color3.fromRGB(37,54,65)
    local count,deadline=0,os.clock()+.002
    for x=1,res do
        if not alive() then return false end
        local top,bottom=res+1,0
        for y=1,res do
            local color,alpha=read(x,y)
            colors[y],alphas[y]=known==false and dark or color,alpha
            if alpha<.999 then top=math.min(top,y);bottom=y end
        end
        if bottom>=top then
            local height=bottom-top+1
            local parts=math.min(strips,math.ceil(height/18))
            for i=1,parts do
                local first=top+math.floor((i-1)*height/parts)
                local last=top+math.floor(i*height/parts)-1
                drawStrip(result,colors,alphas,x,first,last,res)
                count+=1
            end
        end
        if os.clock()>=deadline then
            task.wait()
            deadline=os.clock()+.002
        end
    end
    if not alive() then return false end
    result:SetAttribute("Resolution",res)
    result:SetAttribute("StripCount",count)
    return true
end

local function makeFallback(root, data, pixels, alive, known, compact, portableResolution)
    local resolution = math.min(data.Width, data.Height, portableResolution or (compact and 78 or 292), 300)
    local xs,ys = axis(data.Width,resolution),axis(data.Height,resolution)
    local result = Instance.new("Frame")
    result.Name = "PortablePicture"
    result.AnchorPoint = Vector2.new(.5,.5)
    result.Position = UDim2.fromScale(.5,.5)
    result.Size = UDim2.fromScale(math.min(1, data.Width/data.Height), math.min(1, data.Height/data.Width))
    result.BackgroundTransparency = 1; result.Visible = false; result.ZIndex = 3; result.Parent = root
    local complete=Sprite.DrawPortable(result,resolution,compact and (resolution>78 and 3 or 1) or 3,known,alive,
        function(x,y) return sample(pixels,data.Width,xs[x],ys[y]) end)
    if not complete then result:Destroy();return nil end
    result.Visible=true
    return result
end
function Sprite.Has(species) return Catalog.Has(species) end
function Sprite.Mount(parent, species, forcePortable, known, compact, portableResolution)
    local root = Instance.new("Frame")
    root.Name = "Portrait_" .. species; root.Size = UDim2.fromScale(1,1)
    root.BackgroundTransparency = 1; root.ZIndex = 3; root.Parent = parent
    local state = {Species=species, Root=root, Ready=false, Mode="loading", Dead=false, Image=nil}
    local function alive() return not state.Dead and root.Parent ~= nil end
    function state:SetVisible(value) if not self.Dead then self.Root.Visible = value end end
    function state:Destroy()
        if self.Dead then return end
        self.Dead = true
        if self.Image then self.Image:Destroy(); self.Image = nil end
        if self.Root then self.Root:Destroy() end
    end
    task.spawn(function()
        local ok, data = pcall(Catalog.Get, species)
        local pixels
        if ok then ok, pixels = pcall(Sprite.Decode, data) end
        if not ok then
            if alive() then
                state.Mode = "error"; state.Ready = true
                warn("[QuietCove] Portrait decode failed: " .. species .. ": " .. tostring(pixels or data))
            end
            return
        end
        if not alive() then return end
        local label, editable
        local nativeOK = false
        if not forcePortable then
            nativeOK = pcall(function()
                editable = Sprite.CreateImage(Vector2.new(data.Width,data.Height))
                assert(editable, "EditableImage budget unavailable")
                editable:WritePixelsBuffer(Vector2.zero, Vector2.new(data.Width,data.Height), pixels)
                label = Instance.new("ImageLabel")
                label.Name = "ApprovedCatchPicture"; label.Size = UDim2.fromScale(1,1)
                label.BackgroundTransparency = 1; label.ScaleType = Enum.ScaleType.Fit
                label.ImageColor3 = known==false and Color3.fromRGB(37,54,65) or Color3.new(1,1,1)
                label.ImageContent = Content.fromObject(editable); label.ZIndex = 3; label.Parent = root
            end)
        end
        if nativeOK then
            state.Image = editable; state.Mode = "EditableImage"
        else
            if label then label:Destroy() end
            if editable then editable:Destroy() end
            local fallbackOK, fallback = pcall(makeFallback, root, data, pixels, alive, known, compact, portableResolution)
            if not alive() then return end
            if fallbackOK and fallback then state.Mode = "PortablePicture"
            else
                state.Mode = "error"
                warn("[QuietCove] Portrait fallback failed: " .. species .. ": " .. tostring(fallback))
            end
        end
        if alive() then root:SetAttribute("Renderer",state.Mode); state.Ready=true end
    end)
    return state
end
return Sprite
