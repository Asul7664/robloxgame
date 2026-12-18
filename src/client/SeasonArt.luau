-- Small, resolution-independent Cove Pass illustrations. No uploaded decals needed.
local Art = {}
local rgb = Color3.fromRGB
local ink = rgb(9, 26, 64)
local bronze, orange = rgb(125, 52, 12), rgb(255, 144, 6)
local lemon, light = rgb(255, 225, 53), rgb(255, 253, 178)

function Art.box(parent, name, x, y, w, h, color, radius, bottom, class)
    local o = Instance.new(class or "Frame")
    o.Name = name
    o.Position = UDim2.fromOffset(x, y)
    o.Size = UDim2.fromOffset(w, h)
    o.BorderSizePixel = 0
    if color then o.BackgroundColor3 = color else o.BackgroundTransparency = 1 end
    if radius then
        local round = Instance.new("UICorner")
        round.CornerRadius = UDim.new(0, radius)
        round.Parent = o
    end
    if bottom then
        o.BackgroundColor3 = rgb(255, 255, 255)
        local gradient = Instance.new("UIGradient")
        gradient.Color = ColorSequence.new(color, bottom)
        gradient.Rotation = 90
        gradient.Parent = o
    end
    o.Parent = parent
    return o
end

function Art.edge(o, color, size)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = size or 2
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = o
    return o
end

local box, edge = Art.box, Art.edge
local function canvas(parent, name, cx, cy, scale)
    local art = box(parent, name, cx, cy, 0, 0)
    local zoom = Instance.new("UIScale")
    zoom.Scale = scale
    zoom.Parent = art
    return art
end
function Art.glint(p, cx, cy, r)
    box(p, "Flash", cx-r, cy-1, r*2, 2, light, 1)
    box(p, "Ray", cx-1, cy-r, 2, r*2, light, 1)
    box(p, "Spark", cx-r*.36, cy-r*.36, r*.72, r*.72, light, 1).Rotation = 45
end

-- A stamped fish on a notched boarding ticket.
function Art.ticket(p, x, y, zoom)
    local a = canvas(p, "Ticket", x, y, zoom)
    local t = edge(box(a, "Stub", -28, -19, 56, 38, light, 6, orange), ink, 3)
    t.Rotation = -13
    box(t, "Foil", 3, 3, 50, 29, lemon, 4, rgb(255, 176, 23))
    for i=0,2 do box(t, "Tear", 40, 6+i*9, 2, 5, bronze, 1) end
    for _,dx in ipairs({-5,51}) do box(t, "Cutout", dx, 14, 10, 10, ink, 5) end
    box(t, "Tail", 26, 14, 10, 10, ink, 2).Rotation = 45
    box(t, "Fish", 9, 11, 20, 16, ink, 9)
    box(t, "Eye", 13, 15, 4, 4, light, 2)
    Art.glint(a, 22, -20, 8)
end

function Art.lock(p, cx, cy, scale)
    local a = canvas(p, "Lock", cx, cy, scale)
    edge(box(a, "Shackle", -6, -10, 12, 16, ink, 7), light, 3)
    edge(box(a, "Body", -11, -2, 22, 16, lemon, 4, orange), ink, 2)
    box(a, "Keyhole", -2, 2, 4, 8, bronze, 2)
end

function Art.check(p, x, y, scale)
    local a = canvas(p, "Collected", x, y, scale)
    edge(box(a, "Badge", -13, -13, 26, 26, rgb(128,255,91), 13, rgb(16,184,88)), ink)
    box(a, "Tick", -9, 0, 10, 5, light, 2).Rotation = 45
    box(a, "Tick", -5, -2, 15, 5, light, 2).Rotation = -48
end

local function coin(p, cx, cy, size)
    local face = canvas(p, "Doubloon", cx, cy, size)
    edge(box(face, "Rim", -19, -17, 38, 39, orange, 20, bronze), bronze)
    edge(box(face, "Gold", -19, -20, 38, 38, light, 19, lemon), bronze, 1)
    edge(box(face, "Stamp", -14, -15, 28, 28, orange, 14, lemon), rgb(238,121,0), 2)
    box(face, "GemShadow", -6, -5, 12, 13, bronze, 2).Rotation = 45
    box(face, "Gem", -6, -7, 12, 12, light, 2, lemon).Rotation = 45
end
local function stack(p, cx, base, count)
    local height = 7*count
    edge(box(p, "Stack", cx-18, base-height, 36, height+4, lemon, 6, orange), bronze)
    box(p, "Shine", cx-11, base-height, 5, height, light, 2)
    for i=1,count-1 do box(p, "Ridge", cx-18, base-height+i*7, 36, 2, bronze, 1) end
    edge(box(p, "Top", cx-18, base-height-5, 36, 12, light, 8, lemon), bronze, 1.5)
    box(p, "Mint", cx-12, base-height-2, 24, 6, orange, 3)
end
local function chest(p, royal)
    local lid = royal and rgb(223,132,255) or rgb(255,138,57)
    local wood = royal and rgb(102,43,190) or rgb(162,53,21)
    edge(box(p, "Chest", -31, -22, 62, 44, lid, 9, wood), ink, 3)
    box(p, "Lid", -29, -21, 58, 6, light, 4)
    for _,x in ipairs({-26,18}) do box(p, "Band", x, -22, 8, 44, light, 3, orange) end
    edge(box(p, "Belt", -32, -6, 64, 8, light, 2, orange), bronze, 1)
    edge(box(p, "Clasp", -8, -9, 16, 16, lemon, 3, orange), bronze, 2).Rotation = 45
    box(p, "Jewel", -5, -6, 10, 10, rgb(139,255,252), 1, rgb(0,144,221)).Rotation = 45
    coin(p, 26, 15, .62)
end

function Art.reward(parent, x, y, scale, tier, premium, final)
    local a = canvas(parent, "CoinArt", x, y, scale)
    box(a, "Shadow", -36, 18, 72, 12, ink, 8).BackgroundTransparency = .55
    if final or tier%5 == 0 and tier > 0 then
        chest(a, final)
    elseif tier == 0 then
        coin(a, -8, 1, 1.12)
        coin(a, 15, 11, .7)
    else
        if premium or tier > 3 then stack(a, -17, 13, premium and 5 or 3) end
        stack(a, 13, 15, 2+tier%3)
        coin(a, -9, 6, 1)
    end
    Art.glint(a, -28, -16, 7)
    Art.glint(a, 29, -24, 5)
end
return Art
