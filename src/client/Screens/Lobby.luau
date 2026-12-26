--!strict
-- The party lobby: waiting, choosing games, the score between games and at the end.
-- The server decides everything; this draws the lobby it sends.
local Players = game:GetService("Players")

local Common = require(script.Parent.Common)
local GamePage = require(script.Parent.GamePage)
local Icons = require(script.Parent.Icons)
local QuickMatch = require(script.Parent.QuickMatch)
local Room = require(script.Parent.Room)
local Sheets = require(script.Parent.Sheets)
local Friends = require(script.Parent.Parent.Core.Friends)
local Games = require(script.Parent.Parent.Core.Games)
local Layout = require(script.Parent.Parent.Core.Layout)
local Listing = require(script.Parent.Parent.Core.Listing)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Shop = require(game:GetService("ReplicatedStorage").Shared.Shop)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local LEAST, MOST = 2, 10

local Lobby = {}

export type LobbyScreen = {
	screen: Router.Screen,
	update: (Types.Room) -> (),
	react: (userId: number, emoji: number) -> (),
}

local function count(n: number): string
	return `{n} {if n == 1 then "game" else "games"}`
end

-- The score in games won: mine, theirs.
function Lobby.score(lobby: Types.Lobby, myId: number): (number, number)
	local mine, theirs = 0, 0
	for _, game in lobby.results do
		if game.winner == myId then
			mine += 1
		elseif game.winner ~= 0 then
			theirs += 1
		end
	end
	return mine, theirs
end

-- How a game of the run ended, for me.
function Lobby.outcome(game: Types.LobbyGame, myId: number, them: string): string
	local won = game.winner == myId
	if game.how == "skipped" then
		return "Game skipped"
	elseif game.how == "forfeit" then
		return if won then `{them} forfeited. You win!` else "You forfeited"
	elseif game.how == "timeout" then
		return if won then `{them} ran out of time. You win!` else "You ran out of time"
	elseif game.how == "lost" then
		return if won then `{them} lost connection. You win!` else "You lost connection"
	end
	return if game.winner == 0 then "Draw" elseif won then "You won!" else `{them} won`
end

-- The picker: Quick Match's tiles, sent to the server as they are tapped. Returns
-- a way to take up what the server has, after Surprise Me.
local function picker(app: any, current: () -> Types.Room): () -> ()
	local sync: (() -> ())? = nil
	Router.push("LobbyPicker", "side", function(screen)
		local holder = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Parent = screen.frame,
		})
		local head = Common.titleBar(holder, "Pick Games", screen.close, nil, 126)
		head.Position = UDim2.fromOffset(0, 8)
		local title = head:FindFirstChildOfClass("TextLabel") :: TextLabel
		local scroll = Kit.new("ScrollingFrame", {
			Position = UDim2.fromOffset(0, 64),
			Size = UDim2.new(1, 0, 1, -148),
			Parent = holder,
		})
		local layout = Kit.new("UIGridLayout", { CellPadding = UDim2.fromOffset(12, 12) })
		local grid = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = scroll,
		}, { layout, Kit.pad(0, Theme.Gap.s) })

		local lobby = current().lobby
		local chosen: { string } = if lobby then table.clone(lobby.picks) else {}
		local sending, again = false, false
		local rings: { [string]: { UIStroke | Frame } } = {}
		local done: TextButton

		local function at(base: string): number?
			for i, id in chosen do
				if Games.base(id) == base then
					return i
				end
			end
			return nil
		end
		local function paint()
			for id, parts in rings do
				local on = at(id) ~= nil
				(parts[1] :: UIStroke).Transparency = if on then 0 else 1
				(parts[2] :: Frame).Visible = on
			end
			local n = #chosen
			done.Text = if n < LEAST then `Pick at least {LEAST} games` else `Done · {count(n)}`
			done.Interactable = n >= LEAST
			done.BackgroundTransparency = if n >= LEAST then 0 else 0.6
		end
		-- One request at a time, always with the newest list.
		local function send()
			if sending then
				again = true
				return
			end
			sending = true
			task.spawn(function()
				repeat
					again = false
					app.lobbyCall("LobbySet", { play = "mix", picks = table.clone(chosen) })
				until not again
				sending = false
			end)
		end

		done = Common.button("", "main", screen.close, {
			Name = "Done",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -16),
			Parent = holder,
		})
		screen.primary = screen.close
		Common.button("Surprise Me", "plain", function()
			task.spawn(app.lobbyCall, "LobbySurprise", {})
		end, {
			Name = "Surprise",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -3, 0, 2),
			Size = UDim2.fromOffset(118, 44),
			TextSize = 16,
			Parent = head,
		})

		QuickMatch.tiles(
			screen.maid,
			holder,
			grid,
			layout,
			Listing.popular(),
			function(id)
				return at(id) ~= nil
			end,
			function(id)
				local index = at(id)
				if index then
					table.remove(chosen, index)
				elseif #chosen >= MOST then
					app.toast(`Up to {MOST} games`)
					return
				else
					table.insert(chosen, Sheets.variant(id))
				end
				paint()
				send()
			end,
			rings,
			paint,
			function(width, wide)
				local tight = width < 350
				title.TextSize = if tight then Theme.Size.Heading else Theme.Size.Title
				done.Size = UDim2.fromOffset(if wide then 400 else width - 6, 52)
			end
		)
		paint()

		function sync()
			local now = current().lobby
			if not sending and now then
				chosen = table.clone(now.picks)
				paint()
			end
		end
	end)
	return function()
		if sync then
			sync()
		end
	end
end

function Lobby.open(app: any, first: Types.Room): LobbyScreen
	local myId = Players.LocalPlayer.UserId
	local room = first
	local render: () -> ()
	local pop: (userId: number, emoji: number) -> () = function() end

	local screen = Router.push("Lobby", "side", function(screen)
		screen.back = function()
			app.confirmLeaveRoom()
		end
		local column, scroll = Common.page(screen.frame, 592, 12, 8)
		local limit = column:FindFirstChildOfClass("UISizeConstraint") :: UISizeConstraint
		Common.titleBar(column, "Lobby", screen.back :: any, 1)
		local body = Kit.group({
			Name = "Body",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = column,
		}, { Kit.stack("y", 12) })
		-- The main thing to do stays at the bottom, in reach.
		local footer = Kit.group({
			Name = "Footer",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -12),
			Parent = screen.frame,
		})

		local drawn = screen.maid:add(Maid.new())
		local friends: ((Frame, Maid.Maid) -> () -> ())? = nil -- made when first alone
		local cards: { [number]: GuiObject } = {}
		local syncPicker: (() -> ())? = nil
		local shownStage = ""

		local function send(op: string, payload: any?)
			task.spawn(app.lobbyCall, op, payload or {})
		end

		local function other(): Types.PlayerInfo?
			for _, member in room.members do
				if member.userId ~= myId then
					return member
				end
			end
			return nil
		end

		local function draw(parent: Instance)
			local lobby = room.lobby :: Types.Lobby
			local them = other()
			local themName = if them then them.name else "your friend"
			local host = lobby.hostId == myId
			local ready = table.find(lobby.ready, myId) ~= nil
			local order = 0
			local target = parent
			local function place(object: GuiObject): GuiObject
				order += 1
				object.LayoutOrder = order
				object.Parent = target
				return object
			end
			-- Wide screens: the two of you on the left, the games on the right.
			local halves: { Frame } = {}
			local function half(which: number)
				if not Layout.wide() then
					return
				end
				if #halves == 0 then
					local split = place(Kit.group({
						Name = "Split",
						Size = UDim2.new(1, 0, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
					}))
					for i = 1, 2 do
						halves[i] = Kit.group({
							Name = if i == 1 then "Left" else "Right",
							Position = UDim2.new((i - 1) / 2, (i - 1) * 12, 0, 0),
							Size = UDim2.new(0.5, -12, 0, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							Parent = split,
						}, { Kit.stack("y", 12) })
					end
				end
				target = halves[which]
			end
			local function line(text: string, size: number, token: Theme.Token?, name: string?): TextLabel
				local label = Common.centered(text, size, token, { Name = name or "Line" })
				place(label)
				return label
			end
			local function button(text: string, name: string, run: () -> ())
				place(Common.button(text, "text", run, { Name = name }))
			end

			local away: { userId: number, ["until"]: number }? = nil
			for _, entry in lobby.away do
				if entry.userId ~= myId then
					away = entry
				end
			end

			-- The two of you, with room for quick messages.
			local function players()
				local row = place(Kit.group({ Name = "Players", Size = UDim2.new(1, 0, 0, 208) }))
				table.clear(cards)
				local mine: Types.PlayerInfo? = nil
				for _, member in room.members do
					if member.userId == myId then
						mine = member
					end
				end
				local function status(player: Types.PlayerInfo?): string?
					if not player then
						return nil
					elseif away and away.userId == player.userId then
						return "Away"
					end
					return if table.find(lobby.ready, player.userId) then "Ready" else "Not ready"
				end
				local function card(player: Types.PlayerInfo?, isMine: boolean, x: number)
					local made = Room.playerCard(row, player, isMine, status(player), {
						Name = if isMine then "Mine" else "Theirs",
						Position = UDim2.new(x, x * 16, 0, 0),
						Size = UDim2.new(0.5, -8, 1, 0),
					})
					if player then
						cards[player.userId] = made
					end
				end
				card(mine, true, 0)
				card(them, false, 0.5)
				if them then
					local bar = place(Kit.group({ Name = "Reactions", Size = UDim2.new(1, 0, 0, 48) }, {
						Kit.stack("x", 4, Enum.HorizontalAlignment.Center),
					}))
					local last = 0
					local shop: Types.ShopState? = Store.get("shop")
					local words: Frame? = nil
					if shop and shop.owned.messages then
						words =
							place(Kit.group({ Name = "Messages", Size = UDim2.new(1, 0, 0, 96) })) :: Frame
					end
					for i = 1, #Shop.MESSAGES + (if words then #Shop.PACK else 0) do
						local extra = i - #Shop.MESSAGES - 1
						local tap = Kit.new("TextButton", {
							Name = "Emoji" .. i,
							LayoutOrder = i,
							Position = if extra < 0
								then nil
								else UDim2.new(extra % 3 / 3, 0, 0, extra // 3 * 48),
							Size = if extra < 0 then UDim2.fromOffset(48, 48) else UDim2.new(1 / 3, 0, 0, 48),
							BackgroundTransparency = 1,
							Text = Shop.message(i),
							TextSize = if i <= #Shop.MESSAGES then Theme.Size.Title else Theme.Size.Label,
							FontFace = Theme.Title,
							Theme = { TextColor3 = "text" },
							Parent = if extra < 0 then bar else words :: Frame,
						})
						Common.tappable(tap, function()
							if os.clock() - last >= 1 then
								last = os.clock()
								app.react(i)
								pop(myId, i)
							end
						end)
					end
				end
			end

			local function code()
				local box = place(Common.card({
					Name = "CodeCard",
					Size = UDim2.new(1, 0, 0, 96),
					AutomaticSize = Enum.AutomaticSize.None,
				}))
				Kit.text("Lobby code", 14, {
					Position = UDim2.fromOffset(16, 14),
					Size = UDim2.new(1, -144, 0, 18),
					Theme = { TextColor3 = "quiet" },
					Parent = box,
				})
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
					Parent = box,
				})
				Common.button("Invite", "brand", function()
					if not Friends.prompt(room.code) then
						app.toast("Roblox invites are not available here. Share the code instead.")
					end
				end, {
					Name = "InviteMore",
					Visible = #room.members < 2, -- nobody else fits
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -16, 0.5, 0),
					Size = UDim2.fromOffset(104, 52),
					Parent = box,
				})
			end

			-- What is played. The host taps; the friend watches it change.
			local function options()
				local box = place(Common.card({ Name = "Options" }, { Kit.stack("y", 12), Kit.pad(16) }))
				local n = 0
				local function add(object: GuiObject): GuiObject
					n += 1
					object.LayoutOrder = n
					object.Parent = box
					return object
				end
				local function group(height: number?, name: string): Frame
					local frame = Kit.group({ Name = name, Size = UDim2.new(1, 0, 0, height or 0) })
					if not height then
						frame.AutomaticSize = Enum.AutomaticSize.Y
					end
					add(frame)
					return frame
				end
				local function label(text: string, name: string?)
					add(Kit.text(text, 14, {
						Name = name or "Label",
						Size = UDim2.new(1, 0, 0, 18),
						Theme = { TextColor3 = "quiet" },
					}))
				end
				local function choice(
					name: string,
					labels: { string },
					values: { string },
					value: string,
					key: string
				)
					label(name)
					local row = group(52, name)
					row.Interactable = host
					Common.segmented(row, labels, table.find(values, value), function(i)
						send("LobbySet", { [key] = values[i] })
					end)
				end

				choice("Play", { "One Game", "Game Mix" }, { "one", "mix" }, lobby.play, "play")
				if lobby.play == "mix" then
					label(`Games · {count(#lobby.picks)}`, "Picked")
					local icons = group(nil, "Picks")
					Kit.new("UIGridLayout", {
						CellSize = UDim2.fromOffset(48, 48),
						CellPadding = UDim2.fromOffset(8, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
						Parent = icons,
					})
					for i, id in lobby.picks do
						local cell = Kit.group({ Name = id, LayoutOrder = i, Parent = icons })
						Icons.draw(id, 48, { Parent = cell })
					end
					if host then
						local row = group(52, "PickButtons")
						Common.button("Choose Games", "soft", function()
							syncPicker = picker(app, function()
								return room
							end)
						end, {
							Name = "ChooseGames",
							Size = UDim2.new(0.5, -6, 1, 0),
							TextSize = 16,
							Parent = row,
						})
						Common.button("Surprise Me", "soft", function()
							send("LobbySurprise")
						end, {
							Name = "Surprise",
							Position = UDim2.new(0.5, 6, 0, 0),
							Size = UDim2.new(0.5, -6, 1, 0),
							TextSize = 16,
							Parent = row,
						})
					end
					choice(
						"Order",
						{ "Shuffled", "As picked" },
						{ "shuffled", "picked" },
						lobby.order,
						"order"
					)
					choice("Length", { "Usual", "Short" }, { "usual", "short" }, lobby.length, "length")
					-- One choice for every game of the mix that can do without a clock.
					for _, id in lobby.picks do
						local timing = GamePage.timePicker(
							box,
							id,
							lobby.untimed == true,
							if host
								then function(off: boolean)
									send("LobbySet", { untimed = off })
								end
								else nil,
							n + 1,
							"For games that allow it"
						)
						if timing then
							n += 1
							drawn:add(timing)
							break
						end
					end
				else
					local row = group(56, "Game")
					Icons.draw(lobby.gameId, 56, { Parent = row })
					Kit.text(Games.title(lobby.gameId), 20, {
						Position = UDim2.fromOffset(68, 0),
						Size = UDim2.new(1, if host then -180 else -68, 1, 0),
						FontFace = Theme.Title,
						Parent = row,
					})
					if host then
						Common.button("Change", "plain", function()
							Sheets.pick("Choose a game", function(gameId: string)
								send("LobbySet", { gameId = gameId })
							end)
						end, {
							Name = "ChangeGame",
							AnchorPoint = Vector2.new(1, 0.5),
							Position = UDim2.new(1, -3, 0.5, 0),
							Size = UDim2.fromOffset(100, 44),
							TextSize = 16,
							Parent = row,
						})
					end
					local rounds = GamePage.roundsPicker(
						box,
						lobby.gameId,
						lobby.rounds,
						if host
							then function(value: number)
								send("LobbySet", { rounds = value })
							end
							else nil,
						n + 1
					)
					if rounds then
						drawn:add(rounds)
					end
					local timing = GamePage.timePicker(
						box,
						lobby.gameId,
						lobby.untimed == true,
						if host
							then function(off: boolean)
								send("LobbySet", { untimed = off })
							end
							else nil,
						n + 2
					)
					if timing then
						drawn:add(timing)
					end
				end
			end

			local function score()
				local mine, theirs = Lobby.score(lobby, myId)
				line(`You {mine} : {theirs} {themName}`, 28, nil, "Score")
			end

			-- The footer: the one main thing to do, and up to two smaller ones.
			local small: { { any } } = {}
			local height = 0
			local function main(text: string, name: string, run: () -> (), strong: boolean)
				height = 52
				drawn:add(Common.button(text, if strong then "primary" else "soft", run, {
					Name = name,
					Size = UDim2.new(1, -6, 0, 52),
					Parent = footer,
				}))
				screen.primary = run
			end
			local function toggle()
				main(if ready then "Cancel Ready" else "Ready", "LobbyReady", function()
					send("LobbyReady", { on = not ready, rev = lobby.rev })
				end, not ready)
			end

			local countdown: TextLabel? = nil
			local leaving: TextLabel? = nil
			screen.primary = nil

			if lobby.stage == "setup" then
				local note = lobby.note
				if note then
					local gone = note.name
					if note.kind == "lost" then
						line(`{gone} lost connection`, 20, "opp", "Note")
					else
						if note.midGame then
							line(`{gone} forfeited. You win!`, 20, "good", "Win")
						end
						line(`{gone} left the lobby`, 20, "opp", "Note")
					end
				end
				half(1)
				code()
				players()
				half(2)
				if not them then
					line("Invite a friend, or give them the code.", 16, "quiet")
					local list = place(Common.card({ Name = "Friends" }, { Kit.stack("y", 8), Kit.pad(16) }))
					drawn:add(list)
					local show = friends or Room.friends(app, screen, function()
						return room
					end)
					friends = show
					show(list :: Frame, drawn)
				end
				if away then
					half(1)
					leaving = line("", 16, "opp", "Away")
					half(2)
				end
				options()
				if them then
					if not host then
						line(`{themName} chooses the games.`, 14, "quiet")
					end
					toggle()
				else
					local game = if lobby.play == "mix" then lobby.picks[1] or lobby.gameId else lobby.gameId
					if Games.solo(game) or Games.hasCpu(game) then
						main(
							if Games.solo(game) then "Warm up with practice" else "Warm up against the CPU",
							"Warmup",
							function()
								app.playCpu(game, "medium", "lobby")
							end,
							true
						)
					end
				end
			elseif lobby.stage == "between" then
				local last = lobby.results[#lobby.results]
				line(Lobby.outcome(last, myId, themName), 28, nil, "Headline")
				line(Games.title(last.gameId), 16, "quiet")
				score()
				line(
					`Next: {Games.title(lobby.queue[lobby.at])} · Game {lobby.at} of {#lobby.queue}`,
					16,
					nil,
					"Next"
				)
				if away then
					leaving = line("", 16, "opp", "Away")
				end
				if lobby.nextAt then
					countdown = line("", 20, nil, "Countdown")
				elseif lobby.paused then
					line("Paused. Press Ready to go on.", 16, "quiet", "Waiting")
				else
					line("The next game waits until you both press Ready.", 16, "quiet", "Waiting")
				end
				players()
				toggle()
				if lobby.nextAt then
					table.insert(small, { "Pause", "Pause", "LobbyPause" })
				end
				if host then
					table.insert(small, { "End Mix", "EndMix", "LobbyEnd" })
				end
			else
				local mine, theirs = Lobby.score(lobby, myId)
				line(
					if mine > theirs
						then "You win the lobby!"
						elseif theirs > mine then `{themName} wins the lobby`
						else "It's a draw",
					28,
					if mine > theirs then "good" elseif theirs > mine then "opp" else "text",
					"Headline"
				)
				score()
				half(2)
				local list = place(Common.card({ Name = "Results" }, { Kit.stack("y", 8), Kit.pad(16) }))
				for i, game in lobby.results do
					Common.lines(
						`{i}. {Games.title(game.gameId)}: {Lobby.outcome(game, myId, themName)}`,
						16,
						nil,
						{ Name = "Result" .. i, LayoutOrder = i, Parent = list }
					)
				end
				half(1)
				players()
				half(2)
				local waiting = ready and them ~= nil
				main(if waiting then `Waiting for {themName}...` else "Play Again", "LobbyReady", function()
					send("LobbyReady", { on = not ready })
				end, not waiting)
				table.insert(small, { "Choose Games", "Choose", "LobbyChoose" })
			end

			if host and them then
				button(`Remove {themName}`, "Kick", function()
					Sheets.confirm(
						`Remove {themName}?`,
						"The lobby code changes, so they can't come back with it.",
						"Remove",
						"Keep",
						function()
							send("LobbyKick")
						end
					)
				end)
			end
			button("Leave Lobby", "LeaveLobby", screen.back :: any)

			if #small > 0 then
				local row = drawn:add(Kit.group({
					Position = UDim2.fromOffset(0, height + 12),
					Size = UDim2.new(1, -6, 0, 44),
					Parent = footer,
				}))
				height += 60
				for i, entry in small do
					Common.button(entry[1], "soft", function()
						send(entry[3])
					end, {
						Name = entry[2],
						Position = UDim2.new((i - 1) / #small, if i > 1 then 6 else 0, 0, 0),
						Size = UDim2.new(1 / #small, if #small > 1 then -6 else 0, 1, 0),
						TextSize = 16,
						Parent = row,
					})
				end
			end
			footer.Size = UDim2.fromOffset(math.min(560, Layout.size().X - 32), height)
			scroll.Size = UDim2.new(1, 0, 1, -(height + 28))

			-- Only while something is counting down.
			if countdown or leaving then
				local shown, gone = countdown, leaving
				local function tick()
					local time = workspace:GetServerTimeNow()
					if shown then
						local left = math.clamp(math.ceil((lobby.nextAt or time) - time), 0, 10)
						shown.Text = `Next game in {left}`
					end
					if gone and away then
						local left = away["until"] - time
						gone.Text = if left > 0
							then `{themName} lost connection. {Common.clock(left)}`
							else `{themName} lost connection. Keeping their place.`
					end
				end
				tick()
				drawn:add(task.spawn(function()
					while true do
						task.wait(0.2)
						tick()
					end
				end))
			end
		end

		function render()
			local lobby = room.lobby
			if not lobby then
				return
			end
			local open = Router.find("LobbyPicker")
			if open and (lobby.stage ~= "setup" or lobby.hostId ~= myId) then
				open.close()
			elseif open and syncPicker then
				syncPicker()
			end
			drawn:clean()
			table.clear(cards)
			local wide = Layout.wide() and (lobby.stage == "setup" or lobby.stage == "final")
			limit.MaxSize = Vector2.new(if wide then 1104 else 592, math.huge)
			if lobby.stage ~= shownStage then
				shownStage = lobby.stage
				scroll.CanvasPosition = Vector2.zero
			end
			local content = drawn:add(Kit.group({
				Name = "Stage_" .. lobby.stage,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Parent = body,
			}, { Kit.stack("y", 12) }))
			draw(content)
		end

		function pop(userId: number, emoji: number)
			local card = cards[userId]
			if not card then
				return
			end
			local words = emoji > #Shop.MESSAGES
			local label = Common.centered(Shop.message(emoji), if words then 20 else 40, nil, {
				Name = "Reaction",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.3),
				Size = UDim2.fromOffset(if words then 140 else 60, 60),
				AutomaticSize = Enum.AutomaticSize.None,
				ZIndex = 5,
				Parent = card,
			})
			Motion.pop(label, 0.2)
			task.delay(1.5, label.Destroy, label)
		end

		screen.maid:add(Layout.watch(render))
	end)

	return {
		screen = screen,
		update = function(value: Types.Room)
			room = value
			if screen.alive then
				render()
			end
		end,
		react = function(userId: number, emoji: number)
			pop(userId, emoji)
		end,
	}
end

return Lobby
