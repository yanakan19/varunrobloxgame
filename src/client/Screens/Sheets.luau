--!strict
-- The bottom sheets: change opponent, pick a game, confirm.
local Common = require(script.Parent.Common)
local HowTo = require(script.Parent.HowTo)
local Icons = require(script.Parent.Icons)
local MatchBars = require(script.Parent.MatchBars)
local Bests = require(script.Parent.Parent.Core.Bests)
local Friends = require(script.Parent.Parent.Core.Friends)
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

function Sheets.variant(gameId: string): string
	return variantOf(gameId)
end

function Sheets.remember(gameId: string)
	remembered[Games.base(gameId)] = gameId
end

Sheets.variants = variants

local FRIENDS = 3 -- shown under "Friends online"

-- A popup's title with a close button at its right.
local function titled(content: Frame, title: string, sheet: Router.Screen)
	local head = Kit.group({ Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 0, Parent = content })
	Kit.text(title, 28, { Size = UDim2.new(1, -52, 1, 0), Parent = head })
	HowTo.close(head, sheet.close)
end

local function friendRow(
	app: any,
	gameId: string,
	friend: Friends.Friend,
	parent: Instance,
	order: number
): Frame
	local row = Kit.new("Frame", {
		Name = "Friend",
		Size = UDim2.new(1, 0, 0, 60),
		Corner = 16,
		LayoutOrder = order,
		Theme = { BackgroundColor3 = "well" },
		Parent = parent,
	})
	MatchBars.mark(false, 32, row).Position = UDim2.fromOffset(12, 14)
	Kit.text(friend.name, 20, {
		Position = UDim2.fromOffset(56, 8),
		Size = UDim2.new(1, -156, 0, 24),
		Parent = row,
	})
	local versus = app.versus[friend.userId]
	local detail = if friend.inGame then "In this game" else "Online"
	if versus and Common.played(versus.total) > 0 then
		detail = `You {versus.total.w} : {versus.total.l} {friend.name}`
	end
	Kit.text(detail, 12, {
		Position = UDim2.fromOffset(56, 34),
		Size = UDim2.new(1, -156, 0, 18),
		Theme = { TextColor3 = "quiet" },
		Parent = row,
	})
	Common.button("Invite", "brand", function()
		app.inviteTo(gameId, friend)
	end, {
		Name = "Invite",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, -2),
		Size = UDim2.fromOffset(88, 44),
		TextSize = 16,
		Parent = row,
	})
	return row
end

-- "Change Opponent" after a match, on the game just played.
function Sheets.changeOpponent(app: any, gameId: string)
	local family = Games.family(gameId)
	if not Games.info(family[1]) then
		return
	end
	local chosen = gameId
	Sheets.remember(chosen)
	Router.sheet("Opponent", function(content, sheet)
		titled(content, "Change Opponent", sheet)
		local body = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 100,
			Parent = content,
		}, { Kit.stack("y", 12, Enum.HorizontalAlignment.Center) })
		local drawn = sheet.maid:add(Maid.new())
		local online: { Friends.Friend }? = nil
		local asked = false

		-- Everything below follows the chosen way of playing.
		local function draw()
			drawn:clean()
			local id = chosen
			local now = Games.info(id) :: any
			local function add<T>(instance: T): T
				drawn:add(instance :: any)
				return instance
			end

			local function quick()
				app.play("find", id)
			end
			sheet.primary = quick
			local find = add(
				Common.button("", "primary", quick, { Name = "FindOpponent", LayoutOrder = 1, Parent = body })
			)
			local label = Kit.text("Quick Match", 20, {
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				Theme = { TextColor3 = "onAccent" },
				Parent = find,
			})
			local count = Kit.text("", 12, {
				Position = UDim2.fromOffset(0, 30),
				Size = UDim2.new(1, 0, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Center,
				Theme = { TextColor3 = "onAccent" },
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
				end, { Name = "Practice", LayoutOrder = 2, Parent = body }))
				local today, all = Bests.score(Store.get("profile"), id)
				local line = Common.bests("score", today, all)
				if now.daily then
					line = if line == "" then "Same for everyone today" else "Daily · " .. line
				end
				if line ~= "" then
					add(Common.centered(line, 14, "quiet", { LayoutOrder = 3, Parent = body }))
				end
			elseif Games.hasCpu(id) then
				add(Common.lines("Play the CPU", 20, nil, { LayoutOrder = 2, Parent = body }))
				local row = add(Kit.group({ Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 3, Parent = body }))
				Common.segmented(row, LEVELS, nil, function(index)
					app.play("cpu", id, string.lower(LEVELS[index]))
				end)
			end

			add(Common.lines("Friends online", 20, nil, { LayoutOrder = 4, Parent = body }))
			local list = online
			if not asked then
				add(Common.lines("Finding your friends", 14, "quiet", { LayoutOrder = 5, Parent = body }))
			elseif not list or #list == 0 then
				add(Common.lines("No friends online", 14, "quiet", { LayoutOrder = 5, Parent = body }))
			else
				for i, friend in list do
					if i > FRIENDS then
						break
					end
					add(friendRow(app, id, friend, body, 4 + i))
				end
			end
			add(Common.button("Play a Friend", "soft", function()
				app.play("friend", id)
			end, { Name = "Play a friend", LayoutOrder = 20, Parent = body }))
		end

		if #family > 1 then
			Common.segmented(content, variants(family), table.find(family, chosen), function(index)
				chosen = family[index]
				Sheets.remember(chosen)
				draw()
			end, 1)
		end
		draw()
		sheet.maid:add(task.spawn(function()
			online = Friends.online()
			asked = true
			if sheet.alive then
				draw()
			end
		end))
	end, nil, true)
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
			CellSize = UDim2.new(1 / 4, -6, 0, 76),
			CellPadding = UDim2.fromOffset(8, 8),
		}),
	})
	local strokes: { [string]: UIStroke } = {}
	for i, info in Games.listed() do
		local tile = Kit.new("TextButton", {
			Name = info.id,
			LayoutOrder = i,
			Corner = 16,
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
		Icons.draw(info.id, 36, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 6),
			Parent = tile,
		})
		Kit.text(info.name, 12, {
			Position = UDim2.new(0, 3, 0, 44),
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

function Sheets.pick(title: string, onPick: (string) -> ())
	Common.popup("Pick", title, function(content)
		tiles(content, 2, {}, function(base)
			Router.dismiss()
			local family = Games.family(base)
			if #family == 1 then
				onPick(base)
				return
			end
			Common.popup("Variant", Games.name(base), function(inner)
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

export type Choice = { name: string, label: string, run: (() -> ())? }

-- A question with a few answers; the first, which does nothing, is the safe one.
function Sheets.choose(title: string, line: string, choices: { Choice })
	Router.sheet("Confirm", function(content, sheet)
		local head = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
			Parent = content,
		}, { Kit.stack("y", 4) })
		Common.lines(title, 28, nil, { LayoutOrder = 1, Parent = head })
		Common.lines(line, 16, "quiet", { LayoutOrder = 2, Parent = head })
		sheet.primary = sheet.close
		for i, choice in choices do
			local button = Common.button(choice.label, if i == 1 then "primary" else "soft", function()
				sheet.close()
				if choice.run then
					choice.run()
				end
			end, { Name = choice.name, LayoutOrder = 2 + i, Parent = content })
			if i > 1 then
				Theme.bind(button, { TextColor3 = "opp" })
			end
		end
	end, nil, true)
end

-- "Are you sure?": `no` keeps things as they are, `yes` goes ahead.
function Sheets.confirm(title: string, line: string, yes: string, no: string, onYes: () -> ()): Router.Screen
	return Router.sheet("Confirm", function(content, sheet)
		local head = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
			Parent = content,
		}, { Kit.stack("y", 4) })
		Common.lines(title, 28, nil, { LayoutOrder = 1, Parent = head })
		Common.lines(line, 16, "quiet", { LayoutOrder = 2, Parent = head })
		sheet.primary = sheet.close
		Common.button(no, "primary", sheet.close, { Name = "Stay", LayoutOrder = 3, Parent = content })
		local leave = Common.button(yes, "soft", function()
			sheet.close()
			onYes()
		end, { Name = "Confirm", LayoutOrder = 4, Parent = content })
		Theme.bind(leave, { TextColor3 = "opp" })
	end, nil, true)
end

return Sheets
