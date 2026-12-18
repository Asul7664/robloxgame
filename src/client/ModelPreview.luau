-- Editable local 3D previews; no external asset IDs required.
local Models=require(game:GetService("ReplicatedStorage"):WaitForChild("QuietCove"):WaitForChild("EquipmentModels"))
local Preview={}
function Preview.Create(parent,kind,definition,size,position)
    local v=Instance.new("ViewportFrame");v.Name="EquipmentPreview";v.Size=size;v.Position=position
    v.BackgroundTransparency=1;v.Ambient=Color3.fromRGB(190,195,204)
    v.LightColor=Color3.fromRGB(255,243,214);v.LightDirection=Vector3.new(-1,-1,-1);v.Parent=parent
    local world=Instance.new("WorldModel");world.Parent=v
    local wrap=Instance.new("Model");wrap.Parent=world
    local item=kind=="rod" and Models.Rod(definition.Id,true) or Models.Boat(definition,true)
    item.Parent=wrap
    local cf,bounds=wrap:GetBoundingBox()
    local extent=math.max(bounds.X,bounds.Y,bounds.Z)
    local camera=Instance.new("Camera");camera.FieldOfView=30
    local distance=extent*1.85
    camera.CFrame=CFrame.lookAt(cf.Position+Vector3.new(distance*0.65,distance*0.3,distance),cf.Position)
    camera.Parent=v;v.CurrentCamera=camera
    return v
end
return Preview
