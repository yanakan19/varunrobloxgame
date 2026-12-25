--!strict
-- The bottom sheets: one game, pick games for quick match, pick a game, confirm.
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Bests = require(script.Parent.Parent.Core.Bests)
local Games = require(script.Parent.Parent.Core.Games)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)

local LEVELS = { "Easy", "Medium", "Hard" }

local Sheets = {}

-- The way of playing last chosen for each game with more than one.
local remembered: { [string]: string } = {}

local function variantOf(gameId: string): string
	local base = Games.base(gameId)
	return remembered[base] or base
end

-- What each way of playing is called, in the order of Games.family.
local function variants(family: { string }): { string }
	local labels = {}
	for i, id in family do
		local info = Games.info(id)
		labels[i] = (info and info.variant) or Games.name(id)
	end
	return labels
end

-- One game: record, the three ways to play and how to play. With `change` it is
-- the "Change opponent" sheet after a match, on the game just played.
function Sheets.game(app: any, gameId: string, from: GuiObject?, change: boolean?)
	local family = Games.family(gameId)
	local base = family[1]
	local info = Games.info(base)
	if not info then
		return
	end
	local chosen = if change then gameId else variantOf(gameId)
	remembered[base] = chosen
	Router.sheet(if change then "Opponent" else "Game", function(content, sheet)
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end
		if change then
			Common.centered("Change opponent", 28, nil, { LayoutOrder = nextOrder(), Parent = content })
			Common.centered(info.name, 16, "quiet", { LayoutOrder = nextOrder(), Parent = content })
		else
			Icons.draw(base, 72, { LayoutOrder = nextOrder(), Parent = content })
			Common.centered(info.name, 28, nil, { LayoutOrder = nextOrder(), Parent = content })
		end

		local body = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 100,
			Parent = content,
		}, { Kit.stack("y", 12, Enum.HorizontalAlignment.Center) })
		local drawn = sheet.maid:add(Maid.new())

		-- Everything below follows the chosen way of playing.
		local function draw()
			drawn:clean()
			local id = chosen
			local now = Games.info(id) :: any
			local function add<T>(instance: T): T
				drawn:add(instance :: any)
				return instance
			end

			if not change then
				local profile = Store.get("profile")
				local record = profile and profile.games[id]
				add(
					Common.centered(
						if record then "You: " .. Common.record(record) else "No games against people yet",
						16,
						"quiet",
						{ LayoutOrder = 1, Parent = body }
					)
				)
			end

			local function friend()
				app.play("friend", id)
			end
			sheet.primary = friend
			add(Common.button("Play a friend", "primary", friend, { LayoutOrder = 2, Parent = body }))

			local find = add(Common.button("", "soft", function()
				app.play("find", id)
			end, { Name = "FindOpponent", LayoutOrder = 3, Parent = body }))
			local label = Kit.text("Find an opponent", 17, {
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				FontFace = Theme.Bold,
				Parent = find,
			})
			local count = Kit.text("", 13, {
				Position = UDim2.fromOffset(0, 29),
				Size = UDim2.new(1, 0, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Center,
				Theme = { TextColor3 = "quiet" },
				Parent = find,
			})
			drawn:add(Store.watch("counts", function(counts)
				local entry = counts and counts[id]
				local text = if entry and entry.waiting > 0
					then `{entry.waiting} waiting: play instantly`
					elseif entry and entry.playing > 0 then `{entry.playing} playing now`
					else ""
				count.Text = text
				label.Size = UDim2.new(1, 0, 1, if text == "" then 0 else -16)
			end))

			if Games.solo(id) then
				add(Common.button("Practice", "soft", function()
					app.play("practice", id)
				end, { Name = "Practice", LayoutOrder = 4, Parent = body }))
				local today, all = Bests.score(Store.get("profile"), id)
				local line = Common.bests("score", today, all)
				if now.daily then
					line = if line == "" then "Same for everyone today" else "Daily · " .. line
				end
				if line ~= "" then
					add(Common.centered(line, 13, "quiet", { LayoutOrder = 5, Parent = body }))
				end
			elseif Games.hasCpu(id) then
				add(Common.lines("Play the CPU", 13, "quiet", { LayoutOrder = 4, Parent = body }))
				local row = add(Kit.group({ Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 5, Parent = body }))
				Common.segmented(row, LEVELS, nil, function(index)
					app.play("cpu", id, string.lower(LEVELS[index]))
				end)
			end

			local how = add(Common.card({
				LayoutOrder = 6,
				Theme = { BackgroundColor3 = "bg" },
				Parent = body,
			}, { Kit.stack("y", 6), Kit.pad(14) }))
			Common.lines("How to play", 16, nil, { FontFace = Theme.Bold, LayoutOrder = 0, Parent = how })
			for i, line in now.howTo do
				Common.lines(line, 16, "quiet", { LayoutOrder = i, Parent = how })
			end
		end

		if #family > 1 then
			Common.segmented(content, variants(family), table.find(family, chosen), function(index)
				chosen = family[index]
				remembered[base] = chosen
				draw()
			end, nextOrder())
		end
		draw()
	end, from)
end

-- A grid of game tiles. `selected` lets several be on at once. Four across, so
-- every game and the button under them fit a small phone.
local function tiles(content: Frame, order: number, selected: { [string]: boolean }, onTap: (string) -> ())
	local grid = Kit.group({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = content,
	}, {
		Kit.new("UIGridLayout", {
			CellSize = UDim2.new(1 / 4, -6, 0, 84),
			CellPadding = UDim2.fromOffset(8, 8),
		}),
	})
	local strokes: { [string]: UIStroke } = {}
	for i, info in Games.listed() do
		local tile = Kit.new("TextButton", {
			Name = info.id,
			LayoutOrder = i,
			Corner = 14,
			Theme = { BackgroundColor3 = "bg" },
			Parent = grid,
		})
		strokes[info.id] = Kit.new("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = 2.5,
			Transparency = if selected[info.id] then 0 else 1,
			Theme = { Color = "you" },
			Parent = tile,
		})
		Icons.draw(info.id, 40, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 8),
			Parent = tile,
		})
		Kit.text(info.name, 12, {
			Position = UDim2.new(0, 3, 0, 51),
			Size = UDim2.new(1, -6, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			Parent = tile,
		})
		Common.tappable(tile, function()
			onTap(info.id)
			strokes[info.id].Transparency = if selected[info.id] then 0 else 1
		end)
	end
end

function Sheets.quick(app: any)
	Router.sheet("Quick", function(content, sheet)
		Common.centered("Quick match", 28, nil, { LayoutOrder = 1, Parent = content })
		Common.centered("Pick any games you would play.", 16, "quiet", { LayoutOrder = 2, Parent = content })
		local selected: { [string]: boolean } = {}
		for _, info in Games.listed() do
			selected[info.id] = true
		end
		local find: TextButton
		-- A tile stands for every way of playing its game.
		local function chosen(): { string }
			local ids = {}
			for _, info in Games.listed() do
				if selected[info.id] then
					for _, id in Games.family(info.id) do
						table.insert(ids, id)
					end
				end
			end
			return ids
		end
		tiles(content, 3, selected, function(id)
			selected[id] = not selected[id]
			local any = #chosen() > 0
			find.Text = if any then "Find a match" else "Pick a game first"
			find.Interactable = any
			find.BackgroundTransparency = if any then 0 else 0.6
		end)
		local function go()
			if #chosen() > 0 then
				app.quickMatch(chosen())
			end
		end
		sheet.primary = go
		find = Common.button("Find a match", "primary", go, { LayoutOrder = 4, Parent = content })
	end)
end

function Sheets.pick(title: string, onPick: (string) -> ())
	Router.sheet("Pick", function(content)
		Common.centered(title, 20, nil, { LayoutOrder = 1, Parent = content })
		tiles(content, 2, {}, function(base)
			Router.dismiss()
			local family = Games.family(base)
			if #family == 1 then
				onPick(base)
				return
			end
			Router.sheet("Variant", function(inner)
				Common.centered(Games.name(base), 20, nil, { LayoutOrder = 1, Parent = inner })
				for i, label in variants(family) do
					local id = family[i]
					Common.button(label, if id == variantOf(base) then "primary" else "soft", function()
						remembered[base] = id
						Router.dismiss()
						onPick(id)
					end, { Name = label, LayoutOrder = 1 + i, Parent = inner })
				end
			end)
		end)
	end)
end

function Sheets.confirm(title: string, line: string, yes: string, no: string, onYes: () -> ())
	Router.sheet("Confirm", function(content, sheet)
		Common.centered(title, 20, nil, { LayoutOrder = 1, Parent = content })
		Common.centered(line, 16, "quiet", { LayoutOrder = 2, Parent = content })
		sheet.primary = sheet.close
		Common.button(no, "primary", sheet.close, { LayoutOrder = 3, Parent = content })
		Common.button(yes, "soft", function()
			sheet.close()
			onYes()
		end, { Name = "Confirm", LayoutOrder = 4, Parent = content })
	end)
end

return Sheets
