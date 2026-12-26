--!strict
-- A score in a player's bar. When it changes it counts to the new number, swells,
-- and the difference floats off it, so you notice the other side scoring too.
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)

local COUNT = 0.4

local Score = {}

-- `frame` is the bar itself: its card clips, and the difference floats out of it.
function Score.new(frame: Frame, label: TextLabel, token: Theme.Token): (value: number?) -> ()
	local target: number? = nil
	local shown = 0
	local run = 0

	local function float(change: number)
		-- Just left of the digits, wherever the bar has put them.
		local right = label.AbsolutePosition.X + label.AbsoluteSize.X - frame.AbsolutePosition.X
		local x = right - math.max(label.TextBounds.X, 20) * 1.35 - 8
		local text = Common.centered(if change > 0 then `+{change}` else tostring(change), 20, token, {
			Name = "ScoreChange",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(0, x, 0.5, 0),
			Size = UDim2.fromOffset(80, 26),
			AutomaticSize = Enum.AutomaticSize.None,
			TextXAlignment = Enum.TextXAlignment.Right,
			FontFace = Theme.Bold,
			ZIndex = 5,
			Parent = frame,
		})
		Motion.pop(text, 0.5, 0.2)
		Motion.to(text, 0.9, {
			Position = text.Position - UDim2.fromOffset(0, 22),
			TextTransparency = 1,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(1, text.Destroy, text)
	end

	return function(value: number?)
		local before = target
		target = value
		run += 1
		if not value then
			label.Text = ""
			return
		elseif value == before then
			-- A second update can arrive mid-count: let it land on the number.
			shown = value
			label.Text = tostring(value)
			return
		elseif not before or Motion.reduced() then
			shown = value
			label.Text = tostring(value)
			return
		end

		Motion.pulse(label, 1, 1.35)
		float(value - before)
		local mine, from, began = run, shown, os.clock()
		if math.abs(value - from) < 2 then
			shown = value
			label.Text = tostring(value)
			return
		end
		task.spawn(function()
			while run == mine and label.Parent do
				local t = math.min(1, (os.clock() - began) / COUNT)
				shown = math.round(from + (value - from) * (1 - (1 - t) ^ 3))
				label.Text = tostring(shown)
				if t >= 1 then
					return
				end
				RunService.Heartbeat:Wait()
			end
		end)
	end
end

return Score
