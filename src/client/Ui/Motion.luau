--!strict
-- All movement goes through here so Roblox's reduced motion setting is respected.
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local Motion = {}

-- The player's own "Less movement" switch, on top of Roblox's setting.
Motion.less = false

function Motion.reduced(): boolean
	return Motion.less or GuiService.ReducedMotionEnabled
end

-- Tween to `goal`. Default is a quick, soft landing. With reduced motion it is near instant.
function Motion.to(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
	delay: number?
): Tween
	local info = TweenInfo.new(
		if Motion.reduced() then math.min(seconds, 0.08) else seconds,
		style or Enum.EasingStyle.Quint,
		direction or Enum.EasingDirection.Out,
		0,
		false,
		delay or 0
	)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

-- Like task.wait, for spacing out animation steps.
function Motion.wait(seconds: number)
	task.wait(if Motion.reduced() then math.min(seconds, 0.1) else seconds)
end

local function scaleOf(object: GuiObject): UIScale
	local scale = object:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = object
	end
	return scale :: UIScale
end

-- Grow in from nothing (or `from`) with a small overshoot.
function Motion.pop(object: GuiObject, from: number?, seconds: number?)
	local scale = scaleOf(object)
	if Motion.reduced() then
		scale.Scale = 1
		return
	end
	scale.Scale = from or 0
	Motion.to(scale, seconds or 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Swell and settle, `times` times. Does not yield.
function Motion.pulse(object: GuiObject, times: number?, peak: number?)
	local scale = scaleOf(object)
	if Motion.reduced() then
		return
	end
	local tween = TweenService:Create(
		scale,
		TweenInfo.new(0.22, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, (times or 2) - 1, true),
		{ Scale = peak or 1.12 }
	)
	tween.Completed:Once(function()
		scale.Scale = 1
	end)
	tween:Play()
end

-- Side-to-side "no". Does not yield.
function Motion.shake(object: GuiObject)
	if Motion.reduced() then
		return
	end
	local home = object.Position
	task.spawn(function()
		for _, offset in { 8, -7, 5, -3, 0 } do
			local tween = TweenService:Create(
				object,
				TweenInfo.new(0.05, Enum.EasingStyle.Sine),
				{ Position = home + UDim2.fromOffset(offset, 0) }
			)
			tween:Play()
			task.wait(0.05)
		end
		object.Position = home
	end)
end

-- Shrink while held. Returns nothing; lives as long as the button.
function Motion.press(button: GuiButton)
	local scale = scaleOf(button)
	button.MouseButton1Down:Connect(function()
		Motion.to(scale, 0.1, { Scale = 0.97 })
	end)
	local function release()
		Motion.to(scale, 0.15, { Scale = 1 })
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
end

-- Counts a label from one number to another. Does not yield.
function Motion.count(
	label: TextLabel,
	from: number,
	to: number,
	seconds: number,
	format: ((number) -> string)?
)
	local write = format or function(n: number): string
		return tostring(n)
	end
	if Motion.reduced() or from == to then
		label.Text = write(to)
		return
	end
	task.spawn(function()
		local started = os.clock()
		while label.Parent do
			local alpha = math.min(1, (os.clock() - started) / seconds)
			label.Text = write(math.round(from + (to - from) * alpha))
			if alpha >= 1 then
				break
			end
			task.wait()
		end
	end)
end

return Motion
