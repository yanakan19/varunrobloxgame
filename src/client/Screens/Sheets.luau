--!strict
-- The bottom sheets: one game, pick games for quick match, pick a game, confirm.
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Games = require(script.Parent.Parent.Core.Games)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)

local LEVELS = { "Easy", "Medium", "Hard" }

local Sheets = {}

-- Name, record, the three ways to play and how to play.
function Sheets.game(app: any, gameId: string, from: GuiObject?)
	local info = Games.info(gameId)
	if not info then
		return
	end
	Router.sheet("Game", function(content, sheet)
		Icons.draw(gameId, 72, { LayoutOrder = 1, Parent = content })
		Common.centered(info.name, 28, nil, { LayoutOrder = 2, Parent = content })
		local profile = Store.get("profile")
		local record = profile and profile.games[gameId]
		Common.centered(
			if record then "You: " .. Common.record(record) else "No games against people yet",
			16,
			"quiet",
			{ LayoutOrder = 3, Parent = content }
		)

		local function friend()
			app.playFriend(gameId)
		end
		sheet.primary = friend
		Common.button("Play a friend", "primary", friend, { LayoutOrder = 4, Parent = content })

		local find = Common.button("", "soft", function()
			app.quickMatch({ gameId })
		end, { Name = "FindOpponent", LayoutOrder = 5, Parent = content })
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
		sheet.maid:add(Store.watch("counts", function(counts)
			local entry = counts and counts[gameId]
			local text = if entry and entry.waiting > 0
				then `{entry.waiting} waiting: play instantly`
				elseif entry and entry.playing > 0 then `{entry.playing} playing now`
				else ""
			count.Text = text
			label.Size = UDim2.new(1, 0, 1, if text == "" then 0 else -16)
		end))

		if Games.hasCpu(gameId) then
			Common.lines("Play the CPU", 13, "quiet", { LayoutOrder = 6, Parent = content })
			Common.segmented(content, LEVELS, nil, function(index)
				app.playCpu(gameId, string.lower(LEVELS[index]))
			end, 7)
		end

		local how = Common.card({
			LayoutOrder = 8,
			Theme = { BackgroundColor3 = "bg" },
			Parent = content,
		}, { Kit.stack("y", 6), Kit.pad(14) })
		Common.lines("How to play", 16, nil, { FontFace = Theme.Bold, LayoutOrder = 0, Parent = how })
		for i, line in info.howTo do
			Common.lines(line, 16, "quiet", { LayoutOrder = i, Parent = how })
		end
	end, from)
end

-- A grid of game tiles. `toggles` lets several be on at once.
local function tiles(content: Frame, order: number, selected: { [string]: boolean }, onTap: (string) -> ())
	local grid = Kit.group({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = content,
	}, {
		Kit.new("UIGridLayout", {
			CellSize = UDim2.new(1 / 3, -6, 0, 100),
			CellPadding = UDim2.fromOffset(8, 8),
		}),
	})
	local strokes: { [string]: UIStroke } = {}
	for i, info in Games.available() do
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
		Icons.draw(info.id, 56, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 10),
			Parent = tile,
		})
		Kit.text(info.name, 13, {
			Position = UDim2.new(0, 4, 1, -28),
			Size = UDim2.new(1, -8, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Center,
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
		for _, info in Games.available() do
			selected[info.id] = true
		end
		local find: TextButton
		local function chosen(): { string }
			local ids = {}
			for _, info in Games.available() do
				if selected[info.id] then
					table.insert(ids, info.id)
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
		tiles(content, 2, {}, function(id)
			Router.dismiss()
			onPick(id)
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
