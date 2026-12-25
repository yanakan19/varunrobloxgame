--!strict
-- The first moment: the mark, then the app. Offers a retry if the server does not answer.
local Common = require(script.Parent.Common)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)

local Boot = {}

export type Boot = { fail: (message: string, retry: () -> ()) -> (), done: () -> () }

function Boot.open(layer: Instance): Boot
	-- Most players have the light theme, which is the default setting. Starting on it
	-- means no change of colour when their settings arrive with the first reply.
	Theme.set("light")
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
		Size = UDim2.fromOffset(300, 320),
		Parent = root,
	})
	-- The two player discs: the whole app is you against them.
	for i, token in { "you", "opp" } do
		local disc = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, if i == 1 then -32 else 32, 0, 56),
			Size = UDim2.fromOffset(88, 88),
			Corner = 1,
			Theme = { BackgroundColor3 = token :: any },
			Parent = middle,
		})
		Kit.outline(disc)
		Motion.pop(disc, 0.2, 0.4)
	end
	Common.centered("Quick Play Games", 28, nil, { Position = UDim2.fromOffset(0, 128), Parent = middle })
	Common.centered(
		"Quick 1v1 minigames",
		16,
		"quiet",
		{ Position = UDim2.fromOffset(0, 184), Parent = middle }
	)
	local bar = Kit.progress(
		"accent",
		{ Position = UDim2.fromOffset(30, 232), Size = UDim2.fromOffset(240, 16), Parent = middle }
	)
	bar.set(0.1)
	bar.set(0.9, 4)
	local note =
		Common.centered("Loading", 12, "quiet", { Position = UDim2.fromOffset(0, 256), Parent = middle })
	local button: TextButton? = nil

	return {
		fail = function(message: string, retry: () -> ())
			note.Text = message
			bar.frame.Visible = false
			button = Common.button("Try again", "primary", function()
				if button then
					button:Destroy()
					button = nil
				end
				note.Text = "Loading"
				bar.frame.Visible = true
				retry()
			end, { Position = UDim2.fromOffset(40, 292), Size = UDim2.fromOffset(220, 52), Parent = middle })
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
