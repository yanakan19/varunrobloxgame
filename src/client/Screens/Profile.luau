--!strict
-- A player's level, records and matches. Your own also holds the settings.
local Players = game:GetService("Players")

local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Bests = require(script.Parent.Parent.Core.Bests)
local Games = require(script.Parent.Parent.Core.Games)
local Net = require(script.Parent.Parent.Core.Net)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local PAGE = 10
local RESULT = { win = "Won", loss = "Lost", draw = "Draw" }

local Profile = {}

-- Catalog order first, so lists do not jump around.
local function ids(map: { [string]: any }): { string }
	local out = {}
	for id in map do
		table.insert(out, id)
	end
	table.sort(out, function(a, b)
		return Games.name(a) < Games.name(b)
	end)
	return out
end

local function row(parent: Instance, height: number, order: number): Frame
	return Kit.group({ Size = UDim2.new(1, 0, 0, height), LayoutOrder = order, Parent = parent })
end

local function twoLines(parent: Instance, x: number, right: number, title: string, detail: string)
	Kit.text(title, 16, {
		Position = UDim2.fromOffset(x, 4),
		Size = UDim2.new(1, -x - right, 0, 22),
		FontFace = Theme.Bold,
		Parent = parent,
	})
	Kit.text(detail, 13, {
		Position = UDim2.fromOffset(x, 28),
		Size = UDim2.new(1, -x - right, 0, 18),
		Theme = { TextColor3 = "quiet" },
		Parent = parent,
	})
end

local function stats(parent: Instance, profile: Types.Profile)
	local total = profile.total
	local played = Common.played(total)
	local grid = Kit.group({
		Size = UDim2.new(1, 0, 0, 152),
		LayoutOrder = 3,
		Parent = parent,
	}, {
		Kit.new(
			"UIGridLayout",
			{ CellSize = UDim2.new(0.5, -6, 0, 70), CellPadding = UDim2.fromOffset(12, 12) }
		),
	})
	local values = {
		{ "Matches", tostring(profile.played) },
		{ "Win rate", if played > 0 then `{math.round(total.w / played * 100)}%` else "-" },
		{ "Record", `{total.w}-{total.l}-{total.d}` },
		{ "Favourite", if profile.favourite then Games.name(profile.favourite) else "-" },
	}
	for i, value in values do
		local tile = Common.card({ LayoutOrder = i, AutomaticSize = Enum.AutomaticSize.None, Parent = grid })
		Kit.text(value[2], 20, {
			Position = UDim2.fromOffset(14, 12),
			Size = UDim2.new(1, -20, 0, 26),
			Parent = tile,
		})
		Kit.text(value[1], 13, {
			Position = UDim2.fromOffset(14, 42),
			Size = UDim2.new(1, -20, 0, 18),
			Theme = { TextColor3 = "quiet" },
			Parent = tile,
		})
	end
end

local function settingsPanel(app: any, column: Frame, order: number)
	Common.section(column, "Settings", order)
	local panel = Common.panel(column, 4, order + 1)
	local function change(key: string, value: any)
		local settings = table.clone(Store.get("settings") :: any)
		settings[key] = value
		app.saveSettings(settings)
	end
	local settings: Types.Settings = Store.get("settings")
	Common.lines("Theme", 13, "quiet", { LayoutOrder = 1, Parent = panel })
	Common.segmented(panel, { "Light", "Dark" }, if settings.theme == "light" then 1 else 2, function(i)
		change("theme", if i == 1 then "light" else "dark")
	end, 2)
	Common.switch(panel, "Sound", settings.sound, function(value)
		change("sound", value)
	end, 3)
	Common.switch(panel, "Haptics", settings.haptics, function(value)
		change("haptics", value)
	end, 4)
end

-- Fills `column` with everything from `profile`, starting at LayoutOrder 2.
local function render(app: any, column: Frame, profile: Types.Profile, mine: boolean, maid: Maid.Maid)
	local head = maid:add(Common.panel(column, 10, 1))
	local who = row(head, 64, 1)
	Kit.avatar(profile.userId, 64, { Parent = who })
	Kit.text(profile.name, 28, {
		Position = UDim2.fromOffset(78, 13),
		Size = UDim2.new(1, -78, 0, 38),
		Parent = who,
	})
	Common.xpBar(head, profile.xp, 2)

	local versus = profile.versus
	if versus and not mine then
		local panel = maid:add(Common.panel(column, 6, 2))
		panel.Name = "HeadToHead"
		Common.lines(
			Common.headline(versus.total, profile.name),
			20,
			nil,
			{ LayoutOrder = 1, Parent = panel }
		)
		for i, id in ids(versus.games) do
			local tally = versus.games[id]
			Common.lines(
				`{Games.name(id)}  {tally.w}-{tally.l}`,
				16,
				"quiet",
				{ LayoutOrder = 1 + i, Parent = panel }
			)
		end
	end

	local holder = maid:add(Kit.group({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Parent = column,
	}, { Kit.stack("y", 10) }))
	stats(holder, profile)

	Common.section(holder, "Records", 4)
	if next(profile.games) == nil then
		Common.empty(holder, "No records yet", "Play someone and it shows up here.", 5)
	else
		local panel = Common.panel(holder, 8, 5)
		for i, id in ids(profile.games) do
			local record = profile.games[id]
			local info = Games.info(id)
			local detail: string
			if info and info.best then
				local today, all = Bests.mark(profile, id)
				detail = Common.bests("score", today, all or record.best)
			else
				local today, all = Bests.mark(profile, id)
				detail = Common.bests("streak", today, all or record.bestStreak)
			end
			local line = row(panel, 48, i)
			Icons.draw(id, 44, { Position = UDim2.fromOffset(0, 2), Parent = line })
			twoLines(line, 56, 0, Games.title(id), if detail == "" then "No best yet" else detail)
			Kit.text(`{record.w}-{record.l}-{record.d}`, 16, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 4),
				Size = UDim2.fromOffset(84, 22),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = line,
			})
		end
	end

	-- Practice is only ever yours to see.
	local practised: { [string]: string } = {}
	if mine then
		for key in (profile :: any).marks or {} do
			local id = string.match(key, "^(%w+)/practice$")
			if id then
				local line = Common.bests("score", Bests.mark(profile, key))
				if line ~= "" then
					practised[id] = line
				end
			end
		end
	end
	if next(practised) ~= nil then
		Common.section(holder, "Practice", 6).Name = "PracticeHead"
		local panel = Common.panel(holder, 8, 7)
		for i, id in ids(practised) do
			local line = row(panel, 48, i)
			Icons.draw(id, 44, { Position = UDim2.fromOffset(0, 2), Parent = line })
			twoLines(line, 56, 0, Games.title(id), practised[id])
		end
	end

	if next(profile.cpu) ~= nil then
		Common.section(holder, "Against the CPU", 8)
		local panel = Common.panel(holder, 8, 9)
		for i, id in ids(profile.cpu) do
			local parts = {}
			for _, level in { "easy", "medium", "hard" } do
				local tally = profile.cpu[id][level]
				if tally then
					local label = string.upper(string.sub(level, 1, 1)) .. string.sub(level, 2)
					table.insert(parts, `{label} {tally.w}-{tally.l}-{tally.d}`)
				end
			end
			local line = row(panel, 48, i)
			Icons.draw(id, 44, { Position = UDim2.fromOffset(0, 2), Parent = line })
			twoLines(line, 56, 0, Games.title(id), table.concat(parts, "   "))
		end
	end

	Common.section(holder, "Recent matches", 10)
	if #profile.history == 0 then
		Common.empty(holder, "No matches yet", "Your last 50 matches will be listed.", 11)
	else
		local panel = Common.panel(holder, 8, 11)
		local shown = 0
		local more: TextButton
		local function add()
			for i = shown + 1, math.min(shown + PAGE, #profile.history) do
				local entry = profile.history[i]
				local line = Kit.new("TextButton", {
					Name = "Match",
					Size = UDim2.new(1, 0, 0, 48),
					BackgroundTransparency = 1,
					LayoutOrder = i,
					Parent = panel,
				})
				Icons.draw(entry.game, 40, { Position = UDim2.fromOffset(0, 4), Parent = line })
				local against = if entry.level then `CPU ({entry.level})` else entry.opponent
				local detail = Games.name(entry.game) .. " · " .. os.date("%d %b", entry.at) :: string
				if entry.score then
					detail ..= ` · {entry.score[1]}:{entry.score[2]}`
				end
				twoLines(line, 52, 64, "vs " .. against, detail)
				Kit.text(RESULT[entry.outcome], 16, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Size = UDim2.fromOffset(60, 22),
					TextXAlignment = Enum.TextXAlignment.Right,
					FontFace = Theme.Bold,
					Theme = {
						TextColor3 = if entry.outcome == "win"
							then "good"
							elseif entry.outcome == "loss" then "opp"
							else "quiet",
					},
					Parent = line,
				})
				if entry.opponentId > 0 then
					Common.tappable(line, function()
						app.showProfile(entry.opponentId, entry.opponent)
					end)
				end
				shown = i
			end
			more.Visible = shown < #profile.history
		end
		more = Common.button("Show more", "soft", function()
			add()
		end, { LayoutOrder = 1000, Parent = panel })
		add()
	end

	if mine then
		settingsPanel(app, column, 10)
	end
end

local function load(app: any, column: Frame, userId: number, maid: Maid.Maid, name: string?)
	local mine = userId == Players.LocalPlayer.UserId
	local content = maid:add(Maid.new())
	local holder = Kit.group({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = column,
	}, { Kit.stack("y", 10) })

	local function show(profile: Types.Profile)
		content:clean()
		local inner = content:add(Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = holder,
		}, { Kit.stack("y", 10) }))
		render(app, inner, profile, mine, content)
	end

	local cached: Types.Profile? = Store.get("profile")
	if mine and cached then
		show(cached)
	else
		content:add(Common.empty(holder, "Loading", name or "One moment."))
	end

	local function fetch()
		local reply = Net.call("Profile", { userId = userId })
		if not holder.Parent then
			return
		end
		if reply.ok and reply.data then
			local profile: Types.Profile = reply.data
			if mine then
				Store.set("profile", profile)
			elseif profile.versus then
				app.versus[userId] = profile.versus
			end
			show(profile)
		elseif not (mine and cached) then
			content:clean()
			local box = content:add(Common.empty(holder, "Nothing to show", reply.err or "Try again."))
			Common.button("Try again", "soft", function()
				task.spawn(fetch)
			end, { LayoutOrder = 3, Parent = box })
		end
	end
	task.spawn(fetch)
end

function Profile.tab(parent: Frame, app: any, maid: Maid.Maid)
	local column = Common.page(parent, 560, 10)
	load(app, column, Players.LocalPlayer.UserId, maid, nil)
end

function Profile.open(app: any, userId: number, name: string?)
	Router.push("Profile" .. userId, "side", function(screen)
		local column = Common.page(screen.frame, 560, 10)
		Common.header(column, "Player", screen.close, 1)
		load(app, column, userId, screen.maid, name)
	end)
end

return Profile
