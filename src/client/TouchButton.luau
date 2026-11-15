-- Own exactly the finger that began on this button. Camera/joystick fingers
-- cannot start or release it, and lifting outside the button still releases it.
local UIS = game:GetService("UserInputService")
local TouchButton = {}
function TouchButton.Bind(button, began, ended)
    local active, changed
    local connections = {}
    local function release(input)
        if not active or (input and input ~= active) then return end
        local previous = active
        active = nil
        if changed then changed:Disconnect(); changed = nil end
        if ended then ended(previous) end
    end
    table.insert(connections, button.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.Touch or active then return end
        active = input
        changed = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
            if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
                release(input)
            end
        end)
        began(input)
    end))
    table.insert(connections, UIS.InputEnded:Connect(release))
    table.insert(connections, UIS.WindowFocusReleased:Connect(function() release() end))
    return {
        Cancel = function() release() end,
        Destroy = function()
            release()
            for _, connection in ipairs(connections) do connection:Disconnect() end
        end,
    }
end
return TouchButton
