--!strict
-- Home: the greeting, three ways in, and the games in rows that move sideways.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local GameCard = require(script.Parent.GameCard)
local Layout = require(script.Parent.Parent.Core.Layout)
local Listing = require(script.Parent.Parent.Core.Listing)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Games = require(script.Parent.Parent.Core.Games)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local Xp = require(game:GetService("ReplicatedStorage").Shared.Xp)

local POPULAR = 10 -- the rest are behind See All
local SIDE = 64 -- the margin the arrows live in on wide screens

type Row = { key: string, title: string, frame: Frame, maid: Maid.Maid, drawn: string }

local Play = {}

local function gamesFor(key: string): { Types.GameInfo }
	if key == "favourites" then
		local all = Listing.favouritesFirst()
		local out = {}
		for _, info in all do
			if GameCard.favourite(info.id) then
				table.insert(out, info)
			end
		end
		return out
	end
	local out = {}
	for _, info in Listing.popular() do
		if key == "popular" then
			if #out < POPULAR then
				table.insert(out, info)
			end
		elseif info.category == key then
			table.insert(out, info)
		end
	end
	if key ~= "popular" then
		for _, info in Games.soon() do
			if info.category == key then
				table.insert(out, info)
			end
		end
	end
	return out
end

-- How wide the home page's content is.
local function pageWidth(): number
	local width = Layout.size().X
	return if Layout.wide() then math.min(Layout.PAGE, width - SIDE * 2) else width - Theme.Gap.l * 2
end

-- The width of a card, its picture, and how many fit across.
local function measure(): (number, number, number)
	if not Layout.wide() then
		return 148, 80, 2
	end
	local width = pageWidth()
	local across = math.max(1, (width + Theme.Gap.l) // (200 + Theme.Gap.l))
	local card = (width - Theme.Gap.l * (across - 1)) // across
	return card, if card >= 180 then 112 else 80, across
end

local function arrow(forward: boolean, onClick: () -> (), props: Kit.Props): TextButton
	props.Name = if forward then "Next" else "Previous"
	props.Size = UDim2.fromOffset(44, 44)
	props.Corner = Theme.Corner.button
	props.Text = if forward then "›" else "‹"
	props.TextSize = 28
	props.FontFace = Theme.Title
	props.Theme = { BackgroundColor3 = "card", TextColor3 = "text" }
	local button: TextButton = Kit.new("TextButton", props)
	Kit.outline(button)
	if Icons.centre(button, if forward then "arrowRight" else "arrowLeft", 20, "text") then
		button.Text = ""
	end
	Common.tappable(button, onClick)
	return button
end

local function drawRow(app: any, row: Row)
	local list = gamesFor(row.key)
	local width, icon, across = measure()
	local ids = {}
	for i, info in list do
		ids[i] = info.id
	end
	local wide = Layout.wide()
	local signature = `{width} {icon} {wide} {table.concat(ids, " ")}`
	if signature == row.drawn then
		return
	end
	row.drawn = signature
	row.maid:clean()
	row.frame.Visible = #list > 0
	if #list == 0 then
		return
	end
	local height = GameCard.height(icon)
	row.frame.Size = UDim2.new(1, 0, 0, 44 + height + Theme.Edge + Theme.Gap.xs)

	local head = row.maid:add(Kit.group({ Size = UDim2.new(1, 0, 0, 44), Parent = row.frame }))
	Kit.text(row.title, Theme.Size.Heading, { Size = UDim2.new(1, -96, 1, 0), Parent = head })
	Common.button("See All  ›", "text", function()
		if row.key == "favourites" then
			app.allGames("all", "favourites")
		elseif row.key == "popular" then
			app.allGames("all", "popular")
		else
			app.allGames(row.key, "popular")
		end
	end, {
		Name = "SeeAll",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(88, 44),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "text" },
		Parent = head,
	})

	-- Room round the cards for their outline and bottom edge. On phones the strip
	-- runs to the edge of the screen, so it is clear there is more.
	local spill = if wide then Theme.Gap.xs else Theme.Gap.l
	local strip: ScrollingFrame = row.maid:add(Kit.new("ScrollingFrame", {
		Name = "Strip",
		Position = UDim2.fromOffset(-Theme.Gap.xs, 44 - Theme.Gap.xs),
		Size = UDim2.new(1, Theme.Gap.xs + spill, 0, height + Theme.Edge + Theme.Gap.s),
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		-- With a mouse the arrows move the row, so the wheel stays with the page.
		ScrollingEnabled = not (wide and UserInputService.MouseEnabled),
		Parent = row.frame,
	}, { Kit.stack("x", Theme.Gap.l, nil, Enum.VerticalAlignment.Top), Kit.pad(Theme.Gap.xs) }))
	for i, info in list do
		local card: GuiObject = if Games.has(info.id)
			then GameCard.new(app, info, width, icon, row.maid, strip)
			else row.maid:add(GameCard.soon(info, width, icon, strip))
		card.LayoutOrder = i
	end

	if wide and #list > across then
		local page = across * (width + Theme.Gap.l)
		local last = #list * (width + Theme.Gap.l) - page
		local target = strip.CanvasPosition.X
		local function move(direction: number)
			target = math.clamp(target + direction * page, 0, last)
			Motion.to(strip, 0.25, { CanvasPosition = Vector2.new(target, 0) })
		end
		local middle = 44 + height // 2 - 22
		row.maid:add(arrow(false, function()
			move(-1)
		end, { Position = UDim2.fromOffset(-56, middle), Parent = row.frame }))
		row.maid:add(arrow(true, function()
			move(1)
		end, { Position = UDim2.new(1, 12, 0, middle), Parent = row.frame }))
	end
end

function Play.build(parent: Frame, app: any, maid: Maid.Maid)
	local column = Common.page(parent, Layout.PAGE, 24)
	local limit = column:FindFirstChildOfClass("UISizeConstraint") :: UISizeConstraint

	local head = Kit.group({ Name = "Head", LayoutOrder = 1, Parent = column })
	local who = Kit.group({ Size = UDim2.new(1, 0, 0, 58), Parent = head })
	local named = maid:add(Maid.new())
	local level = Kit.text("", 14, {
		Name = "Level",
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 0, 18),
		Theme = { TextColor3 = "quiet" },
		Parent = who,
	})
	maid:add(Store.watch("profile", function(profile)
		named:clean()
		local name = if profile then profile.name else Players.LocalPlayer.DisplayName
		local row = Common.nameTag(who, "Hi, " .. name, profile and profile.flairs, {
			Size = UDim2.new(1, 0, 0, 36),
		}, Theme.Size.Title)
		named:add(row)
		local n, into, need = Xp.progress(if profile then profile.xp else 0)
		level.Text = `Level {n} · {into} of {need} XP`
	end))

	local quick = Common.button("Quick Match", "main", function()
		app.quickPicker()
	end, { Name = "QuickMatch", Parent = head })
	local party = Common.button("Create Lobby", "soft", function()
		app.createLobby()
	end, { Name = "CreateLobby", Parent = head })
	local join = Common.button("Join with Code", "plain", function()
		app.joinScreen()
	end, { Name = "JoinCode", Parent = head })
	local invite = Common.button("Invite Friends", "brand", function()
		app.inviteFriend(nil)
	end, { Name = "InviteFriends", Parent = head })

	local rows: { Row } = {}
	for i, entry in
		{
			{ "favourites", "Favourites" },
			{ "popular", "Popular" },
			{ "board", "Board" },
			{ "brain", "Brain" },
			{ "arcade", "Arcade" },
		}
	do
		local frame = Kit.group({ Name = entry[2], LayoutOrder = i + 1, Parent = column })
		table.insert(
			rows,
			{ key = entry[1], title = entry[2], frame = frame, maid = maid:add(Maid.new()), drawn = "" }
		)
	end

	local function draw()
		for _, row in rows do
			drawRow(app, row)
		end
	end

	maid:add(Layout.watch(function()
		local wide = Layout.wide()
		limit.MaxSize = Vector2.new(pageWidth() + Theme.Gap.l * 2, math.huge)
		if wide then
			-- Narrower windows put the buttons under the greeting.
			local under = pageWidth() < 1100
			local y = if under then 74 else 0
			local function at(button: GuiObject, x: number, width: number)
				button.Position = if under then UDim2.fromOffset(x, y) else UDim2.new(1, x - 808, 0, 0)
				button.Size = UDim2.fromOffset(width, 52)
			end
			head.Size = UDim2.new(1, 0, 0, y + 58)
			who.Size = UDim2.new(1, if under then 0 else -820, 0, 58)
			at(quick, 0, 240)
			at(party, 252, 176)
			at(join, 440, 176)
			at(invite, 628, 176)
		else
			head.Size = UDim2.new(1, 0, 0, 58 + 16 + 52 * 3 + 16 * 2 + Theme.Edge)
			who.Size = UDim2.new(1, 0, 0, 58)
			quick.Position, quick.Size = UDim2.fromOffset(0, 74), UDim2.new(1, 0, 0, 52)
			party.Position, party.Size = UDim2.fromOffset(0, 142), UDim2.new(1, 0, 0, 52)
			join.Position, join.Size = UDim2.fromOffset(0, 210), UDim2.new(0.5, -6, 0, 52)
			invite.Position, invite.Size = UDim2.new(0.5, 6, 0, 210), UDim2.new(0.5, -6, 0, 52)
		end
		draw()
	end))

	-- Only a changed list redraws a row, so a new profile costs little.
	maid:add(Store.watch("profile", draw))
	maid:add(Store.watch("popular", draw))
end

return Play
