--!strict
-- The lobby: the code, who to invite, and the moment your friend arrives.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local GamePage = require(script.Parent.GamePage)
local Icons = require(script.Parent.Icons)
local Friends = require(script.Parent.Parent.Core.Friends)
local Games = require(script.Parent.Parent.Core.Games)
local Layout = require(script.Parent.Parent.Core.Layout)
local Router = require(script.Parent.Parent.Core.Router)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local STATUS = { invited = "Invited", joining = "Joining", declined = "Declined", noanswer = "No answer" }

local Room = {}

export type RoomScreen = { screen: Router.Screen, update: (Types.Room) -> () }

-- One of the two seats. `state` is the line under it: "Ready", "Not ready" or nothing.
function Room.playerCard(
	parent: Instance,
	player: Types.PlayerInfo?,
	mine: boolean,
	state: string?,
	props: Kit.Props
): Frame
	props.Size = props.Size or UDim2.fromOffset(148, 208)
	props.AutomaticSize = Enum.AutomaticSize.None
	props.Parent = parent
	local card = Common.card(props)
	Theme.bind(card:FindFirstChildOfClass("UIStroke") :: UIStroke, { Color = if mine then "you" else "opp" })
	if not player then
		Common.centered("Waiting for\na friend", 16, "quiet", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Parent = card,
		})
		return card
	end
	Kit.avatar(player.userId, 64, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Parent = card,
	})
	local function line(text: string, size: number, y: number, token: Theme.Token, props_: Kit.Props)
		props_.Position = UDim2.fromOffset(Theme.Gap.s, y)
		props_.Size = UDim2.new(1, -Theme.Gap.l, 0, math.ceil(size * 1.3))
		props_.TextXAlignment = Enum.TextXAlignment.Center
		props_.Theme = { TextColor3 = token }
		props_.Parent = card
		Kit.text(text, size, props_)
	end
	line(if mine then "You" else player.name, 20, 92, "text", {})
	line("Level " .. player.level, 14, 122, "quiet", {})
	local flairs = player.flairs or {}
	if #flairs > 0 then
		local row = Kit.group(
			{ Position = UDim2.fromOffset(0, 144), Size = UDim2.new(1, 0, 0, 24), Parent = card },
			{
				Kit.stack("x", 4, Enum.HorizontalAlignment.Center),
			}
		)
		for i = 1, math.min(#flairs, 3) do
			Common.flair(flairs[i], 24, { LayoutOrder = i, Parent = row })
		end
	end
	if state then
		line(state, 14, 176, if state == "Ready" then "good" else "quiet", { Name = "State" })
	end
	return card
end

-- The friends who can be asked into this room, asked for once per open screen. The
-- function returned shows them in `list`, whose rows go with `maid`; it returns a redraw.
function Room.friends(
	app: any,
	screen: Router.Screen,
	current: () -> Types.Room
): (list: Frame, maid: Maid.Maid) -> () -> ()
	local friends: { Friends.Friend }? = nil
	local loaded = false
	local prompted: { [number]: boolean } = {} -- invited through Roblox; the server cannot see these
	local shown: Frame? = nil
	local rowMaid = Maid.new()

	local function drawInvites()
		local list = shown
		if not list then
			return
		end
		local room = current()
		rowMaid:clean()
		local function message(text: string)
			rowMaid:add(Common.centered(text, 16, "quiet", { Parent = list }))
		end
		if not loaded then
			message("Finding your friends...")
			return
		end
		if not friends then
			message("Could not load your friends. Share the code instead.")
			return
		end
		if #friends == 0 then
			message("No friends online. Share the code, or tap Invite.")
			return
		end
		local status: { [number]: Types.InviteStatus } = {}
		for _, invite in room.invites do
			status[invite.userId] = invite.status
		end
		for i, friend in friends do
			if i > 30 then
				break
			end
			local row = rowMaid:add(Kit.group({
				Name = "Friend",
				Size = UDim2.new(1, 0, 0, 52),
				LayoutOrder = i,
				Parent = list,
			}))
			Kit.avatar(friend.userId, 40, { Position = UDim2.fromOffset(0, 6), Parent = row })
			Kit.text(friend.name, 16, {
				Position = UDim2.fromOffset(52, 6),
				Size = UDim2.new(1, -176, 0, 22),
				Parent = row,
			})
			local state = status[friend.userId]
			local detail = if state
				then STATUS[state]
				elseif prompted[friend.userId] then "Invited"
				elseif friend.inGame then "In this game"
				else "Online"
			Kit.text(detail, 14, {
				Name = "Status",
				Position = UDim2.fromOffset(52, 28),
				Size = UDim2.new(1, -176, 0, 18),
				Theme = {
					TextColor3 = if state == "joining"
						then "good"
						elseif state == "declined" or state == "noanswer" then "opp"
						else "quiet",
				},
				Parent = row,
			})
			if state ~= "invited" and state ~= "joining" then
				Common.button(
					if state or prompted[friend.userId] then "Again" else "Invite",
					"soft",
					function()
						if friend.inGame then
							app.roomInvite(friend.userId)
						elseif Friends.prompt(room.code, friend.userId) then
							prompted[friend.userId] = true
							drawInvites()
						else
							app.toast("Roblox invites are not available here. Share the code instead.")
						end
					end,
					{
						Name = "Invite",
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.fromScale(1, 0.5),
						Size = UDim2.fromOffset(92, 44),
						TextSize = 16,
						Parent = row,
					}
				)
			end
		end
	end

	task.spawn(function()
		local found = Friends.online()
		if screen.alive then
			friends, loaded = found, true
			drawInvites()
		end
	end)
	return function(list: Frame, maid: Maid.Maid): () -> ()
		rowMaid = maid:add(Maid.new())
		shown = list
		maid:add(function()
			if shown == list then
				shown = nil
			end
		end)
		drawInvites()
		return drawInvites
	end
end

function Room.open(app: any, first: Types.Room): RoomScreen
	local myId = Players.LocalPlayer.UserId
	local room = first
	local render: () -> ()

	local screen = Router.push("Room", "side", function(screen)
		screen.back = function()
			app.confirmLeaveRoom()
		end
		local column, scroll = Common.page(screen.frame, 592, 16, 8)
		Common.titleBar(column, "Lobby", screen.back :: any, 1)
		Common.centreColumn(column, scroll, screen.maid)

		local function invite()
			if not Friends.prompt(room.code) then
				app.toast("Roblox invites are not available here. Share the code instead.")
			end
		end

		local codeCard = Common.card({
			Size = UDim2.new(1, 0, 0, 96),
			AutomaticSize = Enum.AutomaticSize.None,
			LayoutOrder = 2,
			Parent = column,
		})
		Kit.text("Room code", 14, {
			Position = UDim2.fromOffset(16, 14),
			Size = UDim2.new(1, -144, 0, 18),
			Theme = { TextColor3 = "quiet" },
			Parent = codeCard,
		})
		-- Roblox cannot write to the clipboard, so the code can be selected instead.
		Kit.new("TextBox", {
			Name = "RoomCode",
			Text = room.code,
			TextEditable = false,
			BackgroundTransparency = 1,
			TextSize = 40,
			FontFace = Theme.Title,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(16, 36),
			Size = UDim2.new(1, -144, 0, 48),
			Theme = { TextColor3 = "text" },
			Parent = codeCard,
		})
		Common.button("Invite", "brand", invite, {
			Name = "InviteMore",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -16, 0.5, 0),
			Size = UDim2.fromOffset(104, 52),
			Parent = codeCard,
		})

		local players = Kit.group({ Size = UDim2.new(1, 0, 0, 208), LayoutOrder = 3, Parent = column })
		local gameCard = Common.panel(column, 16, 4)
		local note = Common.centered("", 16, "quiet", { LayoutOrder = 5, Parent = column })
		local action = Common.button("", "main", function()
			if room.phase == "after" and #room.members == 2 then
				app.rematch()
			else
				app.playCpu(room.gameId, "medium", "room")
			end
		end, { Name = "RoomAction", LayoutOrder = 6, Parent = column })

		local inviteHead = Common.section(column, "Invite a friend", 7)
		local list = Common.panel(column, 4, 8)
		local leave =
			Common.button("Leave room", "text", screen.back :: any, { LayoutOrder = 9, Parent = column })

		-- Wide screens: the code, players and start on the left, the game and who to
		-- invite on the right. Phones: one column in LayoutOrder.
		local split = Kit.group({
			Name = "Split",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = column,
		})
		local function side(name: string, x: number): Frame
			return Kit.group({
				Name = name,
				Position = UDim2.new(x, x * Theme.Gap.xl, 0, 0),
				Size = UDim2.new(0.5, -Theme.Gap.xl / 2, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Parent = split,
			}, { Kit.stack("y", 16) })
		end
		local left, right = side("Left", 0), side("Right", 0.5)
		local limit = column:FindFirstChildOfClass("UISizeConstraint") :: UISizeConstraint
		screen.maid:add(Layout.watch(function()
			local wide = Layout.wide()
			limit.MaxSize = Vector2.new(if wide then 1104 else 592, math.huge)
			split.Visible = wide
			for _, part in { codeCard, players, note, action } :: { GuiObject } do
				part.Parent = if wide then left else column
			end
			for _, part in { gameCard, inviteHead, list, leave } :: { GuiObject } do
				part.Parent = if wide then right else column
			end
		end))

		local drawInvites = Room.friends(app, screen, function()
			return room
		end)(list, screen.maid)

		local gameMaid = screen.maid:add(Maid.new())
		local playerMaid = screen.maid:add(Maid.new())
		local meeting = screen.maid:add(Maid.new())
		local meetingShown = false
		local shownGame = ""

		-- The host made the room and chooses how long it lasts.
		local function drawGame()
			local host = room.members[1] ~= nil and room.members[1].userId == myId
			local choosing = host and not room.random and (room.phase == "waiting" or room.phase == "after")
			local signature = `{room.gameId} {room.rounds} {room.untimed} {choosing}`
			if signature == shownGame then
				return
			end
			shownGame = signature
			gameMaid:clean()
			local info = Games.info(room.gameId)
			local top =
				gameMaid:add(Kit.group({ Size = UDim2.new(1, 0, 0, 56), LayoutOrder = 1, Parent = gameCard }))
			Icons.draw(room.gameId, 56, { Parent = top })
			Kit.text(Games.name(room.gameId), 20, {
				Position = UDim2.fromOffset(68, 6),
				Size = UDim2.new(1, -180, 0, 26),
				FontFace = Theme.Title,
				Parent = top,
			})
			Kit.text(if info then info.blurb else "", 14, {
				Position = UDim2.fromOffset(68, 34),
				Size = UDim2.new(1, -180, 0, 18),
				Theme = { TextColor3 = "quiet" },
				Parent = top,
			})
			Common.button("Change", "plain", app.changeGame, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -3, 0.5, 0),
				Size = UDim2.fromOffset(100, 44),
				TextSize = 16,
				Parent = top,
			})
			local gameId = room.gameId
			local rounds = GamePage.roundsPicker(
				gameCard,
				gameId,
				room.rounds,
				if choosing
					then function(value: number)
						app.setRoomRounds(gameId, value)
					end
					else nil,
				2
			)
			if rounds then
				gameMaid:add(rounds)
			end
			-- Quick match is always timed.
			local timing = if room.random
				then nil
				else GamePage.timePicker(
					gameCard,
					gameId,
					room.untimed == true,
					if choosing
						then function(off: boolean)
							app.setRoomTime(gameId, off)
						end
						else nil,
					3
				)
			if timing then
				gameMaid:add(timing)
			end
		end

		-- Two cards slide in from the sides and meet, then 3-2-1.
		local function meet()
			meetingShown = true
			local overlay = meeting:add(Kit.new("TextButton", {
				Name = "Meet",
				Size = UDim2.fromScale(1, 1),
				Selectable = false,
				Theme = { BackgroundColor3 = "bg" },
				Parent = screen.frame,
			}))
			Common.centered(Games.name(room.gameId), 28, nil, {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 0, 0.5, -112),
				Parent = overlay,
			})
			local mine, theirs = room.members[1], room.members[2]
			if theirs.userId == myId then
				mine, theirs = theirs, mine
			end
			for i, player in { mine, theirs } do
				local side = if i == 1 then -1 else 1
				local card = Room.playerCard(overlay, player, i == 1, nil, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, side * 700, 0.5, 0),
					Size = UDim2.fromOffset(148, 176),
				})
				Motion.to(card, 0.6, { Position = UDim2.new(0.5, side * 90, 0.5, 0) }, Enum.EasingStyle.Back)
			end
			local vs = Common.centered("vs", 20, "quiet", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(40, 26),
				Parent = overlay,
			})
			Motion.pop(vs, 0, 0.5)
			local count = Common.centered("", 40, nil, {
				Position = UDim2.new(0, 0, 0.5, 100),
				Parent = overlay,
			})
			Sound.play("good")
			meeting:add(RunService.Heartbeat:Connect(function()
				local left = (room.startsAt or 0) - workspace:GetServerTimeNow()
				local text = if left > 0 then tostring(math.min(3, math.ceil(left))) else "Go"
				if count.Text ~= text then
					count.Text = text
					Motion.pop(count, 0.4)
					Sound.play("tap")
				end
			end))
		end

		function render()
			drawGame()

			playerMaid:clean()
			local mine: Types.PlayerInfo?, theirs: Types.PlayerInfo? = nil, nil
			for _, member in room.members do
				if member.userId == myId then
					mine = member
				else
					theirs = member
				end
			end
			local function state(player: Types.PlayerInfo?): string?
				if not player or room.phase == "waiting" then
					return nil
				end
				if room.phase == "after" and not table.find(room.rematch, player.userId) then
					return "Not ready"
				end
				return "Ready"
			end
			playerMaid:add(
				Room.playerCard(players, mine, true, state(mine), { Size = UDim2.new(0.5, -8, 1, 0) })
			)
			playerMaid:add(Room.playerCard(players, theirs, false, state(theirs), {
				Position = UDim2.new(0.5, 8, 0, 0),
				Size = UDim2.new(0.5, -8, 1, 0),
			}))

			local asked = theirs and table.find(room.rematch, theirs.userId)
			local waiting = table.find(room.rematch, myId)
			if room.phase == "after" and theirs then
				note.Text = if asked then `{theirs.name} wants to play` else "Ready when you both are."
				action.Text = if waiting then "Waiting for them..." else "Ready"
				action.Interactable = not waiting
			else
				note.Text = "The match starts as soon as your friend arrives."
				action.Text = if Games.solo(room.gameId)
					then "Warm up with practice"
					else "Warm up against the CPU"
				action.Interactable = true
			end
			local warm = Games.solo(room.gameId) or Games.hasCpu(room.gameId)
			action.Visible = (room.phase == "after" and theirs ~= nil) or warm
			local alone = theirs == nil
			inviteHead.Visible, list.Visible = alone, alone

			if room.phase == "starting" and #room.members == 2 then
				if not meetingShown then
					meet()
				end
			elseif meetingShown then
				meetingShown = false
				meeting:clean()
			end
			drawInvites()
		end
		render()
	end)

	return {
		screen = screen,
		update = function(value: Types.Room)
			room = value
			if screen.alive then
				render()
			end
		end,
	}
end

return Room
