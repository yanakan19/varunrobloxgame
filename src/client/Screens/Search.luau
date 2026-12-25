--!strict
-- Waiting in the queue, with a way to pass the time.
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local Games = require(script.Parent.Parent.Core.Games)
local Router = require(script.Parent.Parent.Core.Router)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)

local OFFER_AFTER = 20

local Search = {}

export type Search = { screen: Router.Screen, status: (text: string) -> () }

function Search.open(app: any, gameIds: { string }, since: number): Search
	local title: TextLabel
	local screen = Router.push("Search", "up", function(screen)
		local column = Common.page(screen.frame, 420, 14, 40)

		local rings = Kit.group({ Size = UDim2.new(1, 0, 0, 180), LayoutOrder = 1, Parent = column })
		local strokes: { { frame: Frame, stroke: UIStroke } } = {}
		for _ = 1, 3 do
			local frame = Kit.group({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(60, 60),
				Parent = rings,
			})
			Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = frame })
			local stroke = Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "you" }, Parent = frame })
			table.insert(strokes, { frame = frame, stroke = stroke })
		end
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(44, 44),
			Corner = 1,
			Theme = { BackgroundColor3 = "you" },
			Parent = rings,
		})

		title = Common.centered("Looking for someone", 28, nil, { LayoutOrder = 2, Parent = column })
		local elapsed = Common.centered("0:00", 20, "quiet", { LayoutOrder = 3, Parent = column })
		local names = {}
		for _, id in gameIds do
			local name = Games.name(Games.base(id))
			-- Both ways of playing one game read as that game.
			if #gameIds > 1 and not table.find(names, name) then
				table.insert(names, name)
			elseif #gameIds == 1 then
				table.insert(names, Games.name(id))
			end
		end
		local all = #gameIds > 1 and #gameIds == #Games.available()
		local listed = if all then "Any game" else table.concat(names, ", ")
		Common.centered(listed, 16, "quiet", { LayoutOrder = 4, Parent = column })

		local solo = Games.solo(gameIds[1])
		local canWait = solo or Games.hasCpu(gameIds[1])

		local offer = Common.card({ LayoutOrder = 5, Visible = false, Parent = column }, {
			Kit.stack("y", 8),
			Kit.pad(16),
		})
		Common.centered(
			if solo then "Nobody yet. Practise instead?" else "Nobody yet. Play the CPU instead?",
			16,
			nil,
			{ LayoutOrder = 1, Parent = offer }
		)
		Common.button(if solo then "Practice" else "Play the CPU", "soft", function()
			app.cancelQueue()
			app.playCpu(gameIds[1], "medium")
		end, { Name = "PlayCpuInstead", LayoutOrder = 2, Parent = offer })

		if canWait then
			local function warm()
				app.playCpu(gameIds[1], "medium", "queue")
			end
			screen.primary = warm
			Common.button(
				if solo then "Warm up with practice" else "Warm up against the CPU",
				"primary",
				warm,
				{ Name = "Warmup", LayoutOrder = 6, Parent = column }
			)
		end
		screen.back = app.cancelQueue
		Common.button("Cancel", "soft", app.cancelQueue, { LayoutOrder = 7, Parent = column })

		screen.maid:add(RunService.Heartbeat:Connect(function()
			local waited = os.clock() - since
			local text = Common.clock(math.floor(waited))
			if elapsed.Text ~= text then
				elapsed.Text = text
			end
			if waited >= OFFER_AFTER and not offer.Visible and canWait then
				offer.Visible = true
				Motion.pop(offer, 0.9)
			end
			for i, ring in strokes do
				local phase = if Motion.reduced() then i / 3 else (waited / 2 + i / 3) % 1
				local size = 50 + 120 * phase
				ring.frame.Size = UDim2.fromOffset(size, size)
				ring.stroke.Transparency = phase
			end
		end))
	end)
	return {
		screen = screen,
		status = function(text: string)
			title.Text = text
		end,
	}
end

return Search
