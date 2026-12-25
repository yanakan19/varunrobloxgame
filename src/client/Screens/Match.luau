--!strict
-- The frame around a game: who is who, whose turn, the clock, and the way out.
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local Confetti = require(script.Parent.Confetti)
local Result = require(script.Parent.Result)
local Score = require(script.Parent.Score)
local Sheets = require(script.Parent.Sheets)
local Bests = require(script.Parent.Parent.Core.Bests)
local Games = require(script.Parent.Parent.Core.Games)
local Haptics = require(script.Parent.Parent.Core.Haptics)
local Layout = require(script.Parent.Parent.Core.Layout)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local EMOJI = { "👍", "😂", "😮", "😅", "🔥", "👏" }
local BAR, CUE, GAP, SIDE = 64, 44, 6, 264

local Match = {}

export type Controller = {
	screen: Router.Screen,
	session: any,
	over: () -> boolean,
	roomChanged: (Types.Room?) -> (),
	react: (userId: number, emoji: number) -> (),
	away: (away: boolean, untilTime: number?) -> (),
	showResult: () -> (),
	warmup: string?,
	close: () -> (),
}

type Bar = {
	frame: Frame,
	card: Frame,
	name: TextLabel,
	sub: TextLabel,
	score: TextLabel,
	timer: Frame,
	fill: Frame,
}

local function playerBar(parent: Instance, player: Types.PlayerInfo, mine: boolean): Bar
	local frame = Kit.group({ Name = if mine then "You" else "Opponent", Parent = parent })
	local card = Kit.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		Corner = 16,
		ClipsDescendants = true,
		Theme = { BackgroundColor3 = "card" },
		Parent = frame,
	})
	Kit.avatar(player.userId, 44, {
		Position = UDim2.fromOffset(10, 10),
		Theme = { BackgroundColor3 = if mine then "youSoft" else "oppSoft" },
		Parent = card,
	})
	local name = Kit.text(if mine then "You" else player.name, 17, {
		Position = UDim2.fromOffset(64, 11),
		Size = UDim2.new(1, -136, 0, 22),
		FontFace = Theme.Bold,
		Parent = card,
	})
	local sub = if player.cpu
		then ({ easy = "Easy", medium = "Medium", hard = "Hard" })[player.cpu]
		else "Level " .. player.level
	local below = Kit.text(sub, 13, {
		Position = UDim2.fromOffset(64, 34),
		Size = UDim2.new(1, -136, 0, 18),
		Theme = { TextColor3 = "quiet" },
		Parent = card,
	})
	-- The player's colour, so the score and pieces read as theirs.
	local score = Kit.text("", 28, {
		Name = "Score",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(64, 36),
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = if mine then "you" else "opp" },
		Parent = card,
	})
	local timer = Kit.new("Frame", {
		Name = "Timer",
		Position = UDim2.new(0, 12, 1, -6),
		Size = UDim2.new(1, -24, 0, 4),
		Corner = 1,
		Visible = false,
		Theme = { BackgroundColor3 = "well" },
		Parent = card,
	})
	local fill = Kit.new("Frame", {
		Corner = 1,
		Theme = { BackgroundColor3 = if mine then "you" else "opp" },
		Parent = timer,
	})
	return {
		frame = frame,
		card = card,
		name = name,
		sub = below,
		score = score,
		timer = timer,
		fill = fill,
	}
end

-- `warmup` is "queue" or "room" when this CPU game is filling a wait.
function Match.open(app: any, session: any, warmup: string?): Controller
	local rules = Games.rules(session.gameId)
	local seat: number = session.seat
	local me: Types.PlayerInfo, them: Types.PlayerInfo = session.players[seat], session.players[3 - seat]
	local ending: Types.MatchEnd? = nil
	local resultContext: any = nil
	local refreshResult: ((Types.Room?) -> ())? = nil
	local controller = {} :: Controller
	local solo: boolean = session.solo
	local view: Types.GameView? = nil

	local screen = Router.push("Match", "up", function(screen)
		local maid = screen.maid
		local page = screen.frame

		local board = Kit.group({ Name = "Board", AnchorPoint = Vector2.new(0.5, 0), Parent = page })
		local column = Kit.group({ Name = "Column", Parent = board })
		-- Practice has no opponent: the board gets that room instead.
		local oppBar = if solo then nil else playerBar(column, them, false)
		local myBar = playerBar(column, me, true)
		local cueRow = Kit.group({ Name = "CueRow", Parent = column })
		local cue = Common.centered("", 17, nil, {
			Name = "Cue",
			Size = UDim2.fromScale(1, 1),
			AutomaticSize = Enum.AutomaticSize.None,
			FontFace = Theme.Bold,
			Parent = cueRow,
		})
		local clockTrack = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(0.5, 0, 0, 4),
			Corner = 1,
			Visible = false,
			Theme = { BackgroundColor3 = "well" },
			Parent = cueRow,
		})
		local clockFill =
			Kit.new("Frame", { Corner = 1, Theme = { BackgroundColor3 = "text" }, Parent = clockTrack })
		local pill = Common.chip("", {
			Name = "Pill",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Visible = false,
			Parent = cueRow,
		})
		local resultButton = Common.button("See result", "soft", function()
			if resultContext then
				refreshResult = Result.show(resultContext)
			end
		end, {
			Name = "SeeResult",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(180, CUE),
			Visible = false,
			ZIndex = 2,
			Parent = cueRow,
		})

		if solo then
			local today, all = Bests.score(Store.get("profile"), session.gameId)
			local line = Common.bests("score", today, all)
			myBar.name.Text = "Practice"
			myBar.sub.Name = "ToBeat"
			myBar.sub.Text = if line == "" then "No best yet" else line
		end

		local area = Kit.group({ Name = "GameArea", Parent = column })
		local holder = Kit.group({ Name = "View", Parent = area })

		-- Leaving.
		local function leave()
			-- A warm-up goes back to the wait it was filling; anything else goes home.
			local back = if warmup and not session.online then app.closeMatch else app.mainMenu
			if ending then
				back()
				return
			end
			Sheets.confirm(
				"Leave this game?",
				if session.online then "It counts as a loss." else "This game will not be saved.",
				if warmup == "room"
					then "Back to room"
					elseif warmup == "queue" then "Back to search"
					else "Main menu",
				"Keep playing",
				back
			)
		end
		screen.back = leave
		Common.backButton(leave, {
			Name = "Leave",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Parent = if oppBar then oppBar.frame else cueRow,
		})
		if oppBar then
			oppBar.card.Position = UDim2.fromOffset(52, 0)
			oppBar.card.Size = UDim2.new(1, -52, 1, 0)
		end

		-- Reactions, against people only.
		local lastReact = 0
		local function popEmoji(mine: boolean, index: number)
			local bar = if mine then myBar else oppBar :: Bar
			local label = Common.centered(EMOJI[index] or "", 44, nil, {
				Name = "Reaction",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.62, 0, 0.5, 0),
				Size = UDim2.fromOffset(60, 60),
				AutomaticSize = Enum.AutomaticSize.None,
				ZIndex = 5,
				Parent = bar.frame,
			})
			Motion.pop(label, 0.2)
			Motion.to(label, 1.4, {
				Position = UDim2.new(0.62, 0, 0.5, if mine then -54 else 54),
				TextTransparency = 1,
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(1.5, label.Destroy, label)
		end
		local tray: Frame? = nil
		local function closeTray()
			if tray then
				tray:Destroy()
				tray = nil
			end
		end
		if session.online then
			myBar.card.Size = UDim2.new(1, -52, 1, 0)
			local react = Kit.new("TextButton", {
				Name = "React",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(44, 44),
				Corner = 1,
				Text = "🙂",
				TextSize = 24,
				Theme = { BackgroundColor3 = "well" },
				Parent = myBar.frame,
			})
			Common.tappable(react, function()
				if tray then
					closeTray()
					return
				end
				local panel = Kit.new("Frame", {
					Name = "Tray",
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.new(1, 0, 0, -4),
					Size = UDim2.fromOffset(6 * 48 + 12, 60),
					Corner = 1,
					ZIndex = 6,
					Theme = { BackgroundColor3 = "card" },
					Parent = myBar.frame,
				}, { Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "line" } }) })
				myBar.frame.ZIndex = 4
				for i, emoji in EMOJI do
					local button = Kit.new("TextButton", {
						Position = UDim2.fromOffset(6 + (i - 1) * 48, 6),
						Size = UDim2.fromOffset(48, 48),
						BackgroundTransparency = 1,
						Text = emoji,
						TextSize = 28,
						Parent = panel,
					})
					Common.tappable(button, function()
						closeTray()
						if os.clock() - lastReact >= 1 then
							lastReact = os.clock()
							app.react(i)
							popEmoji(true, i)
						end
					end)
				end
				Motion.pop(panel, 0.8, 0.18)
				tray = panel
			end)
		end

		-- Wide screens get a side panel.
		local side = Common.card({
			Name = "Side",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Parent = board,
		}, { Kit.stack("y", 8), Kit.pad(18) })
		Common.lines(Games.name(session.gameId), 20, nil, { LayoutOrder = 1, Parent = side })
		local about = Games.info(session.gameId)
		for i, line in if about then about.howTo else {} do
			Common.lines(line, 16, "quiet", { LayoutOrder = 1 + i, Parent = side })
		end
		local profile = Store.get("profile")
		local record = profile and profile.games[session.gameId]
		local history = if record then "Your record: " .. Common.record(record) else ""
		if solo then
			history = Common.bests("score", Bests.score(profile, session.gameId))
		end
		if history ~= "" then
			Common.lines(history, 16, nil, { LayoutOrder = 20, Parent = side })
		end

		local function layout()
			local size = Layout.size()
			local wide = Layout.wide()
			local total = math.min(size.X, Layout.COLUMN)
			local sideWidth = if wide then SIDE + 16 else 0
			local width = math.min(total - sideWidth - 24, 640)
			local fixed = 16 + BAR * (if oppBar then 2 else 1) + CUE + GAP * (if oppBar then 3 else 2)
			local height = math.min(size.Y - fixed, 640)
			local all = fixed + height
			board.Size = UDim2.fromOffset(width + sideWidth, all)
			board.Position = UDim2.new(0.5, 0, 0, math.max(0, (size.Y - all) // 2))
			column.Size = UDim2.fromOffset(width, all)
			local y = 8
			local function row(frame: GuiObject, h: number)
				frame.Position = UDim2.fromOffset(0, y)
				frame.Size = UDim2.new(1, 0, 0, h)
				y += h + GAP
			end
			if oppBar then
				row(oppBar.frame, BAR)
			end
			row(cueRow, CUE)
			row(area, height)
			row(myBar.frame, BAR)
			side.Visible = wide
			side.Size = UDim2.fromOffset(SIDE, 0)
			side.Position = UDim2.new(1, 0, 0, 8)
		end
		maid:add(Layout.watch(layout))

		local setMine = Score.new(myBar.frame, myBar.score, "you")
		local setTheirs = oppBar and Score.new(oppBar.frame, oppBar.score, "opp")
		local function score(state: any)
			local value = state and state.score
			setMine(value and value[seat])
			if setTheirs then
				setTheirs(value and value[3 - seat])
			end
		end

		local function canPlay(): boolean
			return not ending and session.now() >= 0 and (session.turn == 0 or session.turn == seat)
		end

		local wasMine = false
		local function turnChanged()
			local mine = canPlay()
			if view then
				view.setTurn(mine)
			end
			if ending then
				cue.Text = ""
			elseif solo then
				-- Nobody to take turns with; only a shared clock is worth showing.
				if not session.deadline or session.turn ~= 0 then
					cue.Text = ""
				end
				Theme.bind(cue, { TextColor3 = "text" })
			elseif session.turn == seat then
				cue.Text = "Your turn"
				Theme.bind(cue, { TextColor3 = "you" })
				if mine and not wasMine then
					Sound.play("turn")
					Haptics.buzz()
					Motion.pulse(cue, 1, 1.15)
				end
			elseif session.turn ~= 0 then
				cue.Text = if session.online then them.name .. "'s turn" else "CPU's turn"
				Theme.bind(cue, { TextColor3 = "opp" })
			else
				Theme.bind(cue, { TextColor3 = "text" })
				if not session.deadline then
					cue.Text = ""
				end
			end
			wasMine = mine
		end

		view = Games.view(session.gameId).mount({
			parent = holder,
			seat = seat,
			state = session.state,
			act = session.act,
			now = session.now,
		} :: Types.ViewContext)
		local mounted = view :: Types.GameView
		maid:add(function()
			mounted.destroy()
		end)
		score(session.state)

		-- 3, 2, 1, lined up with the server's start time.
		local count: TextLabel? = nil
		if session.now() < 0 then
			local label = Common.centered("", 44, nil, {
				Name = "Countdown",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(112, 112),
				AutomaticSize = Enum.AutomaticSize.None,
				BackgroundTransparency = 0,
				TextSize = 56,
				ZIndex = 4,
				Theme = { TextColor3 = "onInk", BackgroundColor3 = "ink" },
				Parent = area,
			})
			Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = label })
			count = label
		end

		local away: TextLabel? = nil
		local awayUntil = 0
		function controller.away(gone: boolean, untilTime: number?)
			if away then
				away:Destroy()
				away = nil
			end
			if gone and not ending then
				awayUntil = untilTime or workspace:GetServerTimeNow() + 30
				away = Common.chip("", {
					Name = "Away",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 8),
					ZIndex = 5,
					Theme = { TextColor3 = "onInk", BackgroundColor3 = "ink" },
					Parent = area,
				})
			end
		end

		maid:add(RunService.Heartbeat:Connect(function()
			local now = session.now()
			if count then
				if now < 0 then
					local text = tostring(math.clamp(math.ceil(-now), 1, 3))
					if count.Text ~= text then
						count.Text = text
						Motion.pop(count, 0.5)
						Sound.play("tap")
					end
				else
					count:Destroy()
					count = nil
					turnChanged()
				end
			end

			local deadline = session.deadline
			local running = not ending and now >= 0 and deadline ~= nil
			local left = if deadline then math.max(0, deadline - workspace:GetServerTimeNow()) else 0
			local turn = session.turn
			local bars = { { bar = myBar, seat = seat } }
			if oppBar then
				table.insert(bars, { bar = oppBar, seat = 3 - seat })
			end
			for _, entry in bars do
				local on = running and turn == entry.seat and session.turnSeconds ~= nil
				entry.bar.timer.Visible = on
				if on then
					local fraction = math.clamp(left / session.turnSeconds, 0, 1)
					entry.bar.fill.Size = UDim2.fromScale(fraction, 1)
				end
			end
			local shared = running and turn == 0
			clockTrack.Visible = shared and rules.duration ~= nil
			if shared then
				local text = Common.clock(left)
				if cue.Text ~= text then
					cue.Text = text
				end
				if rules.duration then
					clockFill.Size = UDim2.fromScale(math.clamp(left / rules.duration, 0, 1), 1)
				end
			end

			if warmup and not ending then
				pill.Visible = true
				pill.Text = if warmup == "queue"
					then "Searching " .. Common.clock(math.floor(os.clock() - app.searchSince()))
					else "Room " .. (app.roomCode() or "")
				-- Keep the turn text clear of the pill.
				local indent = if solo then 52 else 0
				cue.Position = UDim2.fromOffset(indent, 0)
				cue.Size = UDim2.new(1, -130 - indent, 1, 0)
				cue.TextXAlignment = Enum.TextXAlignment.Left
			else
				pill.Visible = false
			end

			if away then
				local seconds = Common.clock(awayUntil - workspace:GetServerTimeNow())
				away.Text = `{them.name} dropped. Holding their seat {seconds}`
			end
		end))

		-- The result button shows whenever the result sheet has been put away.
		maid:add(RunService.Heartbeat:Connect(function()
			resultButton.Visible = ending ~= nil and Router.sheetName() == nil
		end))

		turnChanged()
		session.run({
			update = function(state: any, events: { Types.Event })
				if session.turn ~= 0 and session.turn ~= seat then
					mounted.setTurn(false)
					wasMine = false
				end
				mounted.update(state, events)
			end,
			applied = function()
				score(session.state)
				turnChanged()
			end,
			ended = function(value: Types.MatchEnd)
				ending = value
				if value.versus then
					app.versus[them.userId] = value.versus
				end
				if session.online then
					Bests.remember(session.gameId, "people", value.best)
				end
				controller.away(false)
				closeTray()
				turnChanged()
				resultContext = {
					app = app,
					session = session,
					ending = value,
					room = function()
						return Store.get("room")
					end,
					xpShown = false,
				}
				task.delay(0.6, function()
					if not screen.alive then
						return
					end
					local fresh = value.best ~= nil and value.best.fresh ~= nil
					Sound.play(
						if value.outcome == "loss" then "lose" elseif solo and not fresh then "good" else "win"
					)
					Haptics.buzz()
					-- Practice has nobody to beat, only your best.
					if value.outcome == "win" or (solo and fresh) then
						Confetti.burst(app.overlay)
					end
					refreshResult = Result.show(resultContext)
				end)
			end,
		})

		function controller.react(userId: number, emoji: number)
			if userId == them.userId then
				popEmoji(false, emoji)
			end
		end
	end)

	screen.maid:add(function()
		session.destroy()
		local open = Router.sheetName()
		if open == "Result" or open == "Confirm" or open == "Opponent" then
			Router.dismiss()
		end
	end)

	controller.screen = screen
	controller.session = session
	controller.warmup = warmup
	function controller.showResult()
		if resultContext and screen.alive then
			refreshResult = Result.show(resultContext)
		end
	end
	function controller.over(): boolean
		return ending ~= nil
	end
	function controller.roomChanged(room: Types.Room?)
		if refreshResult and Router.sheetName() == "Result" then
			refreshResult(room)
		end
	end
	function controller.close()
		screen.close()
	end
	return controller
end

return Match
