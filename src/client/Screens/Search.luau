--!strict
-- Waiting in the queue, with a way to pass the time.
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Games = require(script.Parent.Parent.Core.Games)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)

local OFFER_AFTER = 20
local SHOWN = 5 -- pictures of the games being searched

local Search = {}

export type Search = { screen: Router.Screen, status: (text: string) -> () }

function Search.open(app: any, gameIds: { string }, since: number): Search
	local title: TextLabel
	-- Over the picker it reads as a popup.
	local over = Router.find("Quick") ~= nil
	local screen = Router.push("Search", if over then "none" else "up", function(screen)
		if over then
			screen.frame.BackgroundTransparency = 0.2
			Theme.bind(screen.frame, { BackgroundColor3 = "edge" })
		end
		local column, scroll = Common.page(screen.frame, 480, 16, 24)
		Common.centreColumn(column, scroll, screen.maid)
		local card = Common.panel(column, 16, 1)

		title = Common.centered("Finding a match", 28, nil, { LayoutOrder = 1, Parent = card })
		local waiting = Common.centered("", 16, "quiet", { LayoutOrder = 2, Parent = card })
		screen.maid:add(Store.watch("counts", function(counts)
			-- One person can wait for several games, so take the longest queue.
			local total = 0
			for _, id in gameIds do
				local entry = counts and counts[id]
				total = math.max(total, if entry then entry.waiting else 0)
			end
			-- You are one of those waiting.
			total -= 1
			waiting.Text = if total > 0
				then `{total} {if total == 1 then "person" else "people"} waiting`
				else "Looking for someone"
		end))

		local row = Kit.group({ Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 3, Parent = card }, {
			Kit.stack("x", 8, Enum.HorizontalAlignment.Center),
		})
		local bases = {}
		for _, id in gameIds do
			local base = Games.base(id)
			if not table.find(bases, base) then
				table.insert(bases, base)
			end
		end
		local fit = if #bases > SHOWN then SHOWN - 1 else #bases
		for i = 1, fit do
			Icons.draw(bases[i], 48, { LayoutOrder = i, Parent = row })
		end
		if #bases > fit then
			Common.chip("+" .. (#bases - fit), { LayoutOrder = SHOWN, Parent = row })
		end

		-- One game: say which, and which way of playing it.
		if #bases == 1 then
			local name = Games.name(if #gameIds == 1 then gameIds[1] else bases[1])
			Common.centered(name, 16, nil, { LayoutOrder = 3, Parent = card })
		end

		local elapsed = Common.centered("0:00", 40, nil, { LayoutOrder = 4, Parent = card })
		-- Fills up to the moment the CPU is offered.
		local bar = Kit.progress("accent", { LayoutOrder = 5, Parent = card })

		local solo = Games.solo(gameIds[1])
		local canWait = solo or Games.hasCpu(gameIds[1])

		local offer = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 6,
			Visible = false,
			Parent = card,
		}, { Kit.stack("y", 8), Kit.pad(Theme.Gap.xs) })
		Common.centered(
			if solo then "Nobody yet. Practise instead?" else "Nobody yet. Play the CPU instead?",
			16,
			nil,
			{ LayoutOrder = 1, Parent = offer }
		)
		Common.button(if solo then "Practise" else "Play the CPU", "plain", function()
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
				"brand",
				warm,
				{ Name = "Warmup", LayoutOrder = 7, Parent = card }
			)
		end
		screen.back = app.cancelQueue
		Common.button("Cancel", "plain", app.cancelQueue, { LayoutOrder = 8, Parent = card })

		local shown = -1
		screen.maid:add(RunService.Heartbeat:Connect(function()
			local waited = os.clock() - since
			if math.floor(waited) == shown then
				return
			end
			shown = math.floor(waited)
			elapsed.Text = Common.clock(shown)
			bar.set(shown / OFFER_AFTER, if Motion.reduced() then nil else 1)
			if waited >= OFFER_AFTER and not offer.Visible and canWait then
				offer.Visible = true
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
