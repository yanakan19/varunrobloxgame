--!strict
-- A short note near the top that leaves on its own.
local Common = require(script.Parent.Common)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)

local Toast = {}

local current: Frame? = nil

function Toast.show(layer: Instance, text: string)
	if current then
		current:Destroy()
	end
	local toast = Kit.new("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -60),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Corner = 16,
		Theme = { BackgroundColor3 = "ink" },
		Parent = layer,
	}, {
		Kit.new("UISizeConstraint", { MaxSize = Vector2.new(420, math.huge) }),
		Kit.stack("y", 0),
		Kit.pad(16, 12),
	})
	Kit.outline(toast)
	Common.centered(text, 16, "onInk", { Parent = toast })
	current = toast
	Motion.to(toast, 0.25, { Position = UDim2.new(0.5, 0, 0, 8) })
	task.delay(3, function()
		if toast.Parent then
			Motion.to(toast, 0.2, { Position = UDim2.new(0.5, 0, 0, -90) })
			task.delay(0.22, toast.Destroy, toast)
		end
	end)
end

return Toast
