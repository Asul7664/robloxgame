local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")
local UIS = game:GetService("UserInputService")
local ModalController = {}
ModalController.__index = ModalController

function ModalController:Step()
    if self.Dead then return end
    local blocked = GuiService.MenuIsOpen or UIS:GetFocusedTextBox() ~= nil
    for _, window in ipairs(self.Windows) do
        if window.Visible then blocked = true; break end
    end
    if blocked ~= self.Blocked then
        self.Blocked = blocked
        self.OnChanged(blocked)
    end
    -- CoreGui may not be ready during startup; retry without losing its original
    -- enabled state. Never disable TouchGui, PlayerModule, the joystick or jump.
    if blocked then
        if self.Backpack == nil then
            local ok, enabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack)
            if ok then self.Backpack = enabled end
        end
        if self.Backpack ~= nil and not self.BackpackHidden then
            self.BackpackHidden = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false)
        end
    elseif self.Backpack ~= nil then
        local ok = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, self.Backpack)
        if ok then self.Backpack = nil; self.BackpackHidden = false end
    end
end
function ModalController.new(windows, onChanged)
    local self = setmetatable({Windows = windows, OnChanged = onChanged, Connections = {}, Blocked = false}, ModalController)
    for _, window in ipairs(windows) do
        table.insert(self.Connections, window:GetPropertyChangedSignal("Visible"):Connect(function() self:Step() end))
    end
    self:Step()
    return self
end
function ModalController:Destroy()
    self.Dead = true
    for _, connection in ipairs(self.Connections) do connection:Disconnect() end
    if self.Backpack ~= nil then
        pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, self.Backpack)
        self.Backpack = nil
    end
    self.OnChanged(false)
end
return ModalController
