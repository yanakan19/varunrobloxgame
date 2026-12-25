--!strict
-- Home: greeting, two ways in, and the games by category.
local Players = game:GetService("Players")

local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Games = require(script.Parent.Parent.Core.Games)
local Layout = require(script.Parent.Parent.Core.Layout)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)

local CATEGORIES = { { "board", "Board" }, { "brain", "Brain" }, { "arcade", "Arcade" } }
local CARD_HEIGHT = 194

local Play = {}

local function countText(counts: any, id: string): (string, Theme.Token)
	-- One card for every way of playing the game.
	local playing, waiting = 0, 0
	for _, way in Games.family(id) do
		local count = counts and counts[way]
		if count then
			playing += count.playing
			waiting += count.waiting
		end
	end
	if waiting > 0 then
		return `{waiting} waiting: play instantly`, "good"
	elseif playing > 0 then
		return `{playing} playing`, "quiet"
	end
	return "", "quiet"
end

function Play.build(parent: Frame, app: any, maid: Maid.Maid)
	local column = Common.page(parent, Layout.COLUMN, 12)

	local top = Kit.group({ Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 1, Parent = column })
	local hello = Kit.text("", 28, { Size = UDim2.new(1, -96, 1, 0), Parent = top })
	local chip = Kit.new("TextButton", {
		Name = "LevelChip",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(84, 44),
		Corner = 1,
		Theme = { BackgroundColor3 = "card" },
		Parent = top,
	})
	local level = Kit.text("", 16, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Bold,
		Parent = chip,
	})
	Common.tappable(chip, function()
		app.tab("Profile")
	end)
	maid:add(Store.watch("profile", function(profile)
		local name = if profile then profile.name else Players.LocalPlayer.DisplayName
		hello.Text = "Hi, " .. name
		level.Text = "Level " .. (if profile then profile.level else 1)
	end))

	local row = Kit.group({ Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 2, Parent = column })
	Common.button("Quick match", "primary", function()
		app.quickPicker()
	end, { Name = "QuickMatch", Size = UDim2.new(0.5, -6, 1, 0), Parent = row })
	Common.button("Join with code", "soft", function()
		app.joinScreen()
	end, {
		Name = "JoinCode",
		Position = UDim2.new(0.5, 6, 0, 0),
		Size = UDim2.new(0.5, -6, 1, 0),
		Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
		Parent = row,
	})

	local games = Games.listed()
	local grids: { UIGridLayout } = {}
	local counters: { [string]: TextLabel } = {}
	local order = 3
	for _, category in CATEGORIES do
		local list = {}
		for _, game in games do
			if game.category == category[1] then
				table.insert(list, game)
			end
		end
		if #list == 0 then
			continue
		end
		Common.section(column, category[2], order)
		local grid = Kit.new("UIGridLayout", { CellPadding = UDim2.fromOffset(12, 12) })
		table.insert(grids, grid)
		Kit.group({
			Name = category[2],
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order + 1,
			Parent = column,
		}, { grid })
		order += 2
		for i, game in list do
			local card = Kit.new("TextButton", {
				Name = game.id,
				LayoutOrder = i,
				Corner = 18,
				Theme = { BackgroundColor3 = "card" },
				Parent = grid.Parent,
			})
			local stroke = Kit.new("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Thickness = 1.5,
				Transparency = 1,
				Theme = { Color = "line" },
				Parent = card,
			})
			Icons.draw(game.id, 84, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 14),
				Parent = card,
			})
			local function line(text: string, size: number, y: number, props: Kit.Props): TextLabel
				props.Position = UDim2.fromOffset(10, y)
				props.Size = UDim2.new(1, -20, 0, math.ceil(size * 1.3))
				props.TextXAlignment = Enum.TextXAlignment.Center
				props.Parent = card
				return Kit.text(text, size, props)
			end
			line(game.name, 17, 108, { FontFace = Theme.Bold })
			-- Two lines where the card is too narrow for one.
			local blurb = line(game.blurb, 13, 131, {
				Theme = { TextColor3 = "quiet" },
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
			})
			blurb.Size = UDim2.new(1, -20, 0, 34)
			counters[game.id] = line("", 13, 169, { FontFace = Theme.Bold, Name = "Count" })
			Common.tappable(card, function()
				app.openGame(game.id, card)
			end)
			card.MouseEnter:Connect(function()
				stroke.Transparency = 0
			end)
			card.MouseLeave:Connect(function()
				stroke.Transparency = 1
			end)
		end
	end
	if #games == 0 then
		Common.empty(column, "No games yet", "Check back in a moment.", 3)
	end

	maid:add(Store.watch("counts", function(counts)
		for id, label in counters do
			local text, token = countText(counts, id)
			label.Text = text
			Theme.bind(label, { TextColor3 = token })
		end
	end))

	maid:add(Layout.watch(function()
		local width = math.min(Layout.size().X, Layout.COLUMN) - 32
		local columns = if width >= 760 then 4 elseif width >= 540 then 3 else 2
		for _, grid in grids do
			grid.CellSize = UDim2.fromOffset((width - 12 * (columns - 1)) // columns, CARD_HEIGHT)
		end
	end))
end

return Play
