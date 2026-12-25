--!strict
-- A light buzz on devices that can. Silently does nothing elsewhere.
local Store = require(script.Parent.Store)

local Haptics = {}

local effect: any = nil

function Haptics.buzz()
	local settings = Store.get("settings")
	if settings and not settings.haptics then
		return
	end
	pcall(function()
		if not effect then
			local made: any = Instance.new("HapticEffect")
			made.Type = Enum.HapticEffectType.UINotification
			made.Parent = workspace
			effect = made
		end
		effect:Play()
	end)
end

return Haptics
