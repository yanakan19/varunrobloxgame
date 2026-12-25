--!strict
-- The lobby: the code, who to invite, and the moment your friend arrives.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Friends = require(script.Parent.Parent.Core.Friends)
local Games = require(script.Parent.Parent.Core.Games)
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

local function playerCard(parent: Instance, player: Types.PlayerInfo?, mine: boolean, props: Kit.Props): Frame
	props.Corner = 18
	props.Theme = {
		BackgroundColor3 = if not player then "card" elseif mine then "youSoft" else "oppSoft",
	}
	props.Parent = parent
	local card = Kit.new("Frame", props)
	if player then
		Kit.avatar(player.userId, 56, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 14),
			Parent = card,
		})
		Common.centered(if mine then "You" else player.name, 16, nil, {
			Position = UDim2.fromOffset(6, 78),
			Size = UDim2.new(1, -12, 0, 22),
			AutomaticSize = Enum.AutomaticSize.None,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			FontFace = Theme.Bold,
			Parent = card,
		})
		Common.centered("Level " .. player.level, 13, "quiet", {
			Position = UDim2.fromOffset(0, 101),
			Parent = card,
		})
	else
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "line" }, Parent = card })
		Common.centered("Waiting for\na friend", 16, "quiet", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Parent = card,
		})
	end
	return card
end

function Room.open(app: any, first: Types.Room): RoomScreen
	local myId = Players.LocalPlayer.UserId
	local room = first
	local render: () -> ()

	local screen = Router.push("Room", "side", function(screen)
		screen.back = function()
			app.confirmLeaveRoom()
		end
		local column = Common.page(screen.frame, 520, 12)
		Common.header(column, "Your room", screen.back :: any, 1)

		local codeCard = Common.panel(column, 8, 2)
		Common.centered("Room code", 13, "quiet", { LayoutOrder = 1, Parent = codeCard })
		local codeRow = Kit.group({ Size = UDim2.new(1, 0, 0, 60), LayoutOrder = 2, Parent = codeCard }, {
			Kit.stack("x", 8, Enum.HorizontalAlignment.Center),
		})
		for i = 1, #room.code do
			local tile = Kit.new("Frame", {
				Size = UDim2.fromOffset(48, 60),
				LayoutOrder = i,
				Corner = 12,
				Theme = { BackgroundColor3 = "well" },
				Parent = codeRow,
			})
			Kit.text(string.sub(room.code, i, i), 44, {
				Name = "Code" .. i,
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.None,
				Parent = tile,
			})
		end

		local gameRow = Common.card({
			Size = UDim2.new(1, 0, 0, 72),
			AutomaticSize = Enum.AutomaticSize.None,
			LayoutOrder = 3,
			Parent = column,
		})
		local players = Kit.group({ Size = UDim2.new(1, 0, 0, 132), LayoutOrder = 4, Parent = column })
		local note = Common.centered("", 16, "quiet", { LayoutOrder = 5, Parent = column })
		local action = Common.button("", "primary", function()
			if room.phase == "after" and #room.members == 2 then
				app.rematch()
			else
				app.playCpu(room.gameId, "medium", "room")
			end
		end, { Name = "RoomAction", LayoutOrder = 6, Parent = column })

		local inviteHead = Common.section(column, "Invite a friend", 7)
		local list = Common.panel(column, 4, 8)
		local more = Common.button("Invite more", "soft", function()
			if not Friends.prompt(room.code) then
				app.toast("Roblox invites are not available here. Share the code instead.")
			end
		end, { LayoutOrder = 9, Parent = column })
		Common.button("Leave room", "plain", screen.back :: any, { LayoutOrder = 10, Parent = column })

		local friends: { Friends.Friend }? = nil
		local loaded = false
		local prompted: { [number]: boolean } = {} -- invited through Roblox; the server cannot see these
		local rowMaid = screen.maid:add(Maid.new())

		local function drawInvites()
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
				message("No friends online. Share the code, or invite more.")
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
				Kit.text(detail, 13, {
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
							TextSize = 15,
							Parent = row,
						}
					)
				end
			end
		end

		local gameMaid = screen.maid:add(Maid.new())
		local playerMaid = screen.maid:add(Maid.new())
		local meeting = screen.maid:add(Maid.new())
		local meetingShown = false
		local shownGame = ""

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
				Position = UDim2.new(0, 0, 0.5, -96),
				Parent = overlay,
			})
			local mine, theirs = room.members[1], room.members[2]
			if theirs.userId == myId then
				mine, theirs = theirs, mine
			end
			for i, player in { mine, theirs } do
				local side = if i == 1 then -1 else 1
				local card = playerCard(overlay, player, i == 1, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, side * 700, 0.5, 0),
					Size = UDim2.fromOffset(132, 132),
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
			local count = Common.centered("", 44, nil, {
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
			if shownGame ~= room.gameId then
				shownGame = room.gameId
				gameMaid:clean()
				gameMaid:add(
					Icons.draw(room.gameId, 48, { Position = UDim2.fromOffset(14, 12), Parent = gameRow })
				)
				gameMaid:add(Kit.text(Games.name(room.gameId), 20, {
					Position = UDim2.fromOffset(74, 0),
					Size = UDim2.new(1, -180, 1, 0),
					Parent = gameRow,
				}))
				gameMaid:add(Common.button("Change", "soft", app.changeGame, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -12, 0.5, 0),
					Size = UDim2.fromOffset(92, 44),
					TextSize = 15,
					Parent = gameRow,
				}))
			end

			playerMaid:clean()
			local mine: Types.PlayerInfo?, theirs: Types.PlayerInfo? = nil, nil
			for _, member in room.members do
				if member.userId == myId then
					mine = member
				else
					theirs = member
				end
			end
			playerMaid:add(playerCard(players, mine, true, { Size = UDim2.new(0.5, -6, 1, 0) }))
			playerMaid:add(playerCard(players, theirs, false, {
				Position = UDim2.new(0.5, 6, 0, 0),
				Size = UDim2.new(0.5, -6, 1, 0),
			}))

			local asked = theirs and table.find(room.rematch, theirs.userId)
			local waiting = table.find(room.rematch, myId)
			if room.phase == "after" and theirs then
				note.Text = if asked then `{theirs.name} wants to play` else "Ready when you both are."
				action.Text = if waiting then "Waiting for them..." else "Play"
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
			inviteHead.Visible, list.Visible, more.Visible = alone, alone, alone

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

		task.spawn(function()
			local found = Friends.online()
			if screen.alive then
				friends, loaded = found, true
				drawInvites()
			end
		end)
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
