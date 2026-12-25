--!strict
-- The first moment: the mark, then the app. Offers a retry if the server does not answer.
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)

local Boot = {}

export type Boot = { fail: (message: string, retry: () -> ()) -> (), done: () -> () }

function Boot.open(layer: Instance): Boot
	local maid = Maid.new()
	local root = maid:add(Kit.new("TextButton", {
		Name = "Boot",
		Selectable = false,
		Position = UDim2.fromOffset(-200, -200),
		Size = UDim2.new(1, 400, 1, 400),
		Theme = { BackgroundColor3 = "bg" },
		Parent = layer,
	}))
	local middle = Kit.group({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 260),
		Parent = root,
	})
	-- The two player discs: the whole app is you against them.
	local discs: { Frame } = {}
	for i, token in { "you", "opp" } do
		discs[i] = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, if i == 1 then -22 else 22, 0, 40),
			Size = UDim2.fromOffset(58, 58),
			Corner = 1,
			Theme = { BackgroundColor3 = token :: any },
			Parent = middle,
		})
		Motion.pop(discs[i], 0.2, 0.4)
	end
	Common.centered("Pocket Duels", 44, nil, { Position = UDim2.fromOffset(0, 92), Parent = middle })
	local note =
		Common.centered("Loading", 16, "quiet", { Position = UDim2.fromOffset(0, 152), Parent = middle })
	local button: TextButton? = nil

	local started = os.clock()
	maid:add(RunService.Heartbeat:Connect(function()
		if button or Motion.reduced() then
			return
		end
		local swing = math.sin((os.clock() - started) * 3) * 8
		discs[1].Position = UDim2.new(0.5, -22 - swing, 0, 40)
		discs[2].Position = UDim2.new(0.5, 22 + swing, 0, 40)
	end))

	return {
		fail = function(message: string, retry: () -> ())
			note.Text = message
			button = Common.button("Try again", "primary", function()
				if button then
					button:Destroy()
					button = nil
				end
				note.Text = "Loading"
				retry()
			end, { Position = UDim2.fromOffset(40, 204), Size = UDim2.fromOffset(220, 52), Parent = middle })
		end,
		done = function()
			root.Interactable = false
			root.Active = false
			middle.Visible = false
			Motion.to(root, 0.25, { BackgroundTransparency = 1 })
			task.delay(0.27, function()
				maid:clean()
			end)
		end,
	}
end

return Boot
