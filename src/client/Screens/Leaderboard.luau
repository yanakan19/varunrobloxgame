--!strict
-- Friends or everyone, today, this week or all time, all games or one.
local Players = game:GetService("Players")

local Common = require(script.Parent.Common)
local Friends = require(script.Parent.Parent.Core.Friends)
local Games = require(script.Parent.Parent.Core.Games)
local Net = require(script.Parent.Parent.Core.Net)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local KEEP = 60 -- seconds a reply is kept
local ROW = 56
local CHUNK = 20
local WIDTH = 560
local BETWEEN = Common.apart(Theme.Gap.s) -- between rows, 8 showing
local SCOPES = { "friends", "everyone" }
local PERIODS = { "today", "week", "all" }

local Screen = {}

local scope, period, board = 1, 2, "all"
local cache: { [string]: { at: number, data: Types.Leaderboard } } = {}
local friendIds: { at: number, ids: { number } }? = nil

-- Settings changes who is listed, so what was kept is out of date.
function Screen.forget()
	table.clear(cache)
end

-- Every friend, or those online when Roblox will not list them all. Yields.
local function friends(): { number }
	if friendIds and os.clock() - friendIds.at < KEEP then
		return friendIds.ids
	end
	local ids: { number } = {}
	local ok = pcall(function()
		local pages = Players:GetFriendsAsync(Players.LocalPlayer.UserId)
		while #ids < 200 do
			for _, item in pages:GetCurrentPage() do
				if #ids < 200 then
					table.insert(ids, (item :: any).Id)
				end
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	if not ok then
		ids = {}
		for _, friend in Friends.online() or {} do
			table.insert(ids, friend.userId)
		end
	end
	friendIds = { at = os.clock(), ids = ids }
	return ids
end

local function unit(data: Types.Leaderboard, value: number): string
	if data.kind == "xp" then
		return "XP"
	elseif data.kind == "wins" then
		return if value == 1 then "win" else "wins"
	end
	local info = Games.info(data.board)
	local word = Common.amount(value, info and info.unit)
	return string.match(word, "%a+$") or "points"
end

local function row(
	parent: Instance,
	app: any,
	data: Types.Leaderboard,
	entry: any, -- a row of the reply, or your own with no rank
	mine: boolean
): TextButton
	local button = Kit.new("TextButton", {
		Name = if mine then "MyRow" else "Row",
		Size = UDim2.new(1, 0, 0, ROW),
		Corner = Theme.Corner.button,
		Theme = { BackgroundColor3 = "card" },
		Parent = parent,
	})
	Kit.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = Theme.Outline,
		Theme = { Color = if mine then "you" else "edge" },
		Parent = button,
	})
	Kit.text(if entry.rank then tostring(entry.rank) else "-", Theme.Size.Heading, {
		Name = "Rank",
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(0, 36, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = button,
	})
	Kit.avatar(entry.userId, 40, { Position = UDim2.fromOffset(44, 8), Parent = button })
	Common.nameTag(button, if mine then "You" else entry.name, entry.flairs, {
		Position = UDim2.fromOffset(92, 16),
		Size = UDim2.new(1, -184, 0, 24),
	}, Theme.Size.Body)
	local value = entry.value
	Kit.text(if value then Common.number(value) else "-", Theme.Size.Heading, {
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 6),
		Size = UDim2.fromOffset(76, 26),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = button,
	})
	Kit.text(if value then unit(data, value) else "", Theme.Size.Tag, {
		Name = "Unit",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 34),
		Size = UDim2.fromOffset(76, 16),
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "quiet" },
		Parent = button,
	})
	Common.tappable(button, function()
		app.showProfile(entry.userId, entry.name)
	end)
	return button
end

local function pickGame(chosen: (string) -> ())
	Common.popup("Boards", "Choose a game", function(content, sheet)
		local function add(order: number, id: string, label: string)
			Common.button(label, if id == board then "main" else "plain", function()
				sheet.close()
				chosen(id)
			end, {
				Name = "Board_" .. id,
				LayoutOrder = order,
				TextSize = Theme.Size.Body,
				Size = UDim2.new(1, -8, 0, 48),
				Parent = content,
			})
		end
		add(1, "all", "All games")
		for i, game in Games.available() do
			add(i + 1, game.id, Games.title(game.id))
		end
	end)
end

function Screen.build(parent: Frame, app: any, maid: Maid.Maid, oneRow: boolean)
	local column = Kit.group({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Parent = parent,
	}, { Kit.new("UISizeConstraint", { MaxSize = Vector2.new(if oneRow then 800 else WIDTH, math.huge) }) })
	-- Rows of filters, 12 showing between them; or the three side by side.
	local step = 44 + Common.apart(Theme.Gap.m)
	local function place(row: number, from: number, share: number): (UDim2, UDim2)
		if oneRow then
			local inside = 32 + 2 * Common.apart(Theme.Gap.s)
			return UDim2.new(from, 16 + math.round(from * (2 * Common.apart(Theme.Gap.s) - inside)), 0, 3),
				UDim2.new(share, -math.round(share * inside), 0, 44)
		end
		return UDim2.fromOffset(16, 3 + row * step), UDim2.new(1, -32, 0, 44)
	end
	local function controls(row: number, from: number, share: number): Frame
		local position, size = place(row, from, share)
		return Kit.group({ Position = position, Size = size, Parent = column })
	end
	local top = if oneRow then 44 + Common.apart(Theme.Gap.m) else 3 * step
	local list = Kit.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top - ROW - 24),
		Parent = column,
	}, { Kit.stack("y", BETWEEN, Enum.HorizontalAlignment.Center), Kit.pad(16, 4) })
	local pinned = Kit.group({
		Name = "Pinned",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -12),
		Size = UDim2.new(1, -32, 0, ROW),
		Parent = column,
	})

	local shown = maid:add(Maid.new())
	local asked = 0

	local function note(title: string, line: string): Frame
		return shown:add(Common.empty(list, title, line))
	end

	local function draw(data: Types.Leaderboard)
		shown:clean()
		list.CanvasPosition = Vector2.zero
		local me = data.me
		local built = 0
		local function more()
			for i = built + 1, math.min(built + CHUNK, #data.rows) do
				local entry = data.rows[i]
				local made =
					shown:add(row(list, app, data, entry, entry.userId == Players.LocalPlayer.UserId))
				made.LayoutOrder = i
				built = i
			end
		end
		more()
		shown:add(list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			local below = list.AbsoluteCanvasSize.Y - list.CanvasPosition.Y - list.AbsoluteSize.Y
			if built < #data.rows and below < ROW * 4 then
				more()
			end
		end))
		if #data.rows == 0 then
			note("Nobody here yet", "Win a match against someone to get listed.")
		end
		if me.hidden then
			shown:add(
				Common.centered("You are hidden. Switch it on in Settings.", Theme.Size.Label, "quiet", {
					Name = "Hidden",
					Parent = pinned,
				})
			)
		elseif not me.rank or me.rank > list.AbsoluteSize.Y // (ROW + BETWEEN) then
			-- Outside the list, or far enough down to be out of sight.
			local profile: any = require(script.Parent.Parent.Core.Store).get("profile")
			shown:add(row(pinned, app, data, {
				rank = me.rank,
				userId = Players.LocalPlayer.UserId,
				name = "You",
				flairs = profile and profile.flairs or {},
				value = me.value,
			}, true))
		end
	end

	local function load()
		asked += 1
		local mine = asked
		local wanted = { board = board, period = PERIODS[period], scope = SCOPES[scope] }
		local key = `{wanted.board}/{wanted.period}/{wanted.scope}`
		local kept = cache[key]
		if kept and os.clock() - kept.at < KEEP then
			draw(kept.data)
			return
		end
		shown:clean()
		note("Loading", "One moment.")
		maid:add(task.spawn(function()
			local payload: any = table.clone(wanted)
			if wanted.scope == "friends" then
				payload.friends = friends()
			end
			-- Only what is still wanted is asked for.
			if mine ~= asked then
				return
			end
			local reply = Net.call("Leaderboard", payload)
			if reply.ok and reply.data then
				cache[key] = { at = os.clock(), data = reply.data }
			end
			if mine ~= asked or not list.Parent then
				return
			end
			if reply.ok and reply.data then
				draw(reply.data)
				return
			end
			shown:clean()
			local box = note("Could not load", reply.err or "Try again.")
			Common.button("Try again", "plain", load, { Name = "Retry", LayoutOrder = 3, Parent = box })
		end))
	end

	Common.pills(controls(0, 0, 0.3), { "Friends", "Everyone" }, scope, function(i)
		scope = i
		load()
	end)
	Common.pills(controls(1, 0.3, 0.45), { "Today", "This Week", "All Time" }, period, function(i)
		period = i
		load()
	end)
	local function title(): string
		return if board == "all" then "All games" else Games.title(board)
	end
	local choose: TextButton
	local boardPosition, boardSize = place(2, 0.75, 0.25)
	choose = Common.button(title(), "plain", function()
		pickGame(function(id)
			board = id
			choose.Text = title()
			load()
		end)
	end, {
		Name = "Board",
		Position = boardPosition,
		Size = boardSize,
		TextSize = Theme.Size.Body,
		Parent = column,
	})
	-- A small "v" to say there is a list.
	for _, side in { -1, 1 } do
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -24 + side * 4, 0.5, 0),
			Size = UDim2.fromOffset(12, 3),
			Rotation = -side * 45,
			Corner = 1,
			Theme = { BackgroundColor3 = "text" },
			Parent = choose,
		})
	end
	load()
end

return Screen
