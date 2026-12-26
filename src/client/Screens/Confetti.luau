--!strict
-- A light burst for a win. Skipped with reduced motion.
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)

local TOKENS: { Theme.Token } = { "you", "opp", "good", "near", "youSoft" }

local Confetti = {}

function Confetti.burst(layer: Instance)
	if Motion.reduced() then
		return
	end
	local root = Kit.group({ Name = "Confetti", ZIndex = 5, Parent = layer })
	local random = Random.new()
	for i = 1, 36 do
		local x = random:NextNumber(0.05, 0.95)
		local piece = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, -0.05),
			Size = UDim2.fromOffset(random:NextInteger(7, 11), random:NextInteger(10, 16)),
			Rotation = random:NextInteger(0, 180),
			Corner = 2,
			Theme = { BackgroundColor3 = TOKENS[i % #TOKENS + 1] },
			Parent = root,
		})
		local seconds = random:NextNumber(1.2, 2)
		Motion.to(piece, seconds, {
			Position = UDim2.fromScale(x + random:NextNumber(-0.12, 0.12), random:NextNumber(0.55, 1.05)),
			Rotation = piece.Rotation + random:NextInteger(-360, 360),
			BackgroundTransparency = 1,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.In, random:NextNumber(0, 0.25))
	end
	task.delay(2.4, root.Destroy, root)
end

-- The Shop's win effect: a few amber stars drifting up and fading. Calm, short and
-- only on the winner's own screen.
function Confetti.stars(layer: Instance)
	if Motion.reduced() then
		return
	end
	local root = Kit.group({ Name = "Stars", ZIndex = 5, Parent = layer })
	local random = Random.new()
	for i = 1, 14 do
		-- spread evenly across, so they never bunch over one spot
		local x = (i - 0.5) / 14 + random:NextNumber(-0.02, 0.02)
		local y = random:NextNumber(0.62, 0.95)
		local size = random:NextInteger(20, 34)
		local star = Kit.text("★", size, {
			Name = "Star",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromOffset(size + 8, size + 8),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			Theme = { TextColor3 = "near" },
			Parent = root,
		})
		Motion.to(star, random:NextNumber(1.3, 1.7), {
			Position = UDim2.fromScale(x, y - random:NextNumber(0.25, 0.5)),
			TextTransparency = 1,
		}, Enum.EasingStyle.Sine, Enum.EasingDirection.In, random:NextNumber(0, 0.3))
	end
	task.delay(2.1, root.Destroy, root)
end

return Confetti
