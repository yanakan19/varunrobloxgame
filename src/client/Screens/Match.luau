--!strict
-- The frame around a game: who is who, whose turn, the clock, and the way out.
-- The board gets the whole space between the two bars and sits in the middle of it.
local RunService = game:GetService("RunService")

local Common = require(script.Parent.Common)
local Confetti = require(script.Parent.Confetti)
local HowTo = require(script.Parent.HowTo)
local MatchBars = require(script.Parent.MatchBars)
local MatchText = require(script.Parent.MatchText)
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
local Shared = game:GetService("ReplicatedStorage").Shared
local Untimed = require(Shared.Untimed)
local TwentyOne = require(Shared.Games.TwentyOne.Rules)
local Shop = require(game:GetService("ReplicatedStorage").Shared.Shop)
local Types = require(Shared.Types)

local ROUND_CARD = 1.5 -- seconds
-- What the line under a name says, for games whose score is not rounds.
local PENALTY_DECIDE = 10 -- Penalty Shootout's time to choose
local COUNTS: { [string]: string } = {
	Filler = "Tiles",
	TwentyOne = "Points",
	MiniGolf = "Strokes",
	PenaltyShootout = "Goals",
	Bowling = "Points",
}
local LEVELS = { easy = "Easy", medium = "Medium", hard = "Hard" }

local Match = {}

export type Controller = {
	screen: Router.Screen,
	session: any,
	over: () -> boolean,
	roomChanged: (Types.Room?) -> (),
	react: (userId: number, emoji: number) -> (),
	away: (away: boolean, untilTime: number?) -> (),
	showResult: () -> (),
	-- The invite strip; returns what takes it away.
	invite: (Types.Invite, accept: () -> (), later: () -> ()) -> () -> (),
	warmup: string?,
	close: () -> (),
}

-- Where everything goes for a screen of this size.
export type Spots = {
	side: boolean, -- landscape: the status stands at the left of the board
	bar: number, -- height of a player bar
	width: number, -- of the bars
	margin: number,
	top: number, -- bottom edge of the top bar
	bottom: number, -- top edge of my bar
	area: Rect,
	pill: number, -- width of the status card when `side`
}

-- `extra`: room kept under the top bar, for the lobby's line.
function Match.frame(size: Vector2, extra: number?): Spots
	local landscape = size.X >= Layout.WIDE and size.X >= size.Y
	local short = size.Y < 600
	local margin = if short then 8 else 16
	local bar = if short then 56 else 64
	local top, bottom = bar + (extra or 0), size.Y - margin - bar
	-- Room for the pill above the board, clear of the bar and the board, and the
	-- same below so the board stays in the middle.
	local keep = if landscape then 8 elseif short then 50 else 60
	local pill = if size.X >= 1280 then 240 else 160
	local width = if landscape
		then math.min(size.X - 2 * (pill + 48), 1400)
		else math.min(size.X - 2 * margin, 720)
	local left = (size.X - width) // 2
	return {
		side = landscape,
		bar = bar,
		margin = margin,
		width = if landscape then 640 else math.min(size.X - 2 * margin, 720),
		top = top,
		bottom = bottom,
		area = Rect.new(left, top + keep, left + width, bottom - keep),
		pill = pill,
	}
end

-- On its side, as a ship can be: its position and size are given as if it were not.
local function turned(object: GuiObject): boolean
	return math.abs(math.round(object.Rotation)) % 180 == 90
end

-- The box round everything a view has drawn inside `area`, in screen pixels.
local function content(holder: GuiObject, area: GuiObject): Rect?
	local from, to = area.AbsolutePosition, area.AbsolutePosition + area.AbsoluteSize
	local low = Vector2.new(math.huge, math.huge)
	local high = -low
	local function visit(parent: Instance)
		for _, child in parent:GetChildren() do
			if not child:IsA("GuiObject") or not child.Visible then
				continue
			end
			local painted = child.BackgroundTransparency < 0.98
				or ((child:IsA("TextLabel") or child:IsA("TextButton")) and (child :: any).Text ~= "")
				or (child:IsA("ImageLabel") and child.Image ~= "")
			if painted then
				local size = child.AbsoluteSize
				local a = child.AbsolutePosition
				if turned(child) then
					a += Vector2.new(size.X - size.Y, size.Y - size.X) / 2
					size = Vector2.new(size.Y, size.X)
				end
				local b = a + size
				if b.X > a.X and b.Y > a.Y then
					low, high = low:Min(a), high:Max(b)
				end
			end
			if not child:IsA("ScrollingFrame") and not turned(child) then
				visit(child)
			end
		end
	end
	visit(holder)
	low, high = low:Max(from), high:Min(to)
	if high.X <= low.X or high.Y <= low.Y then
		return nil
	end
	return Rect.new(low, high)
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
	-- The Shop's game styles, by seat: both players see both.
	local styles: { [number]: { [string]: boolean } } = {}
	if session.online then
		for i, player in session.players :: { Types.PlayerInfo } do
			local on: { [string]: boolean } = {}
			for _, key in player.styles or {} do
				on[key] = true
			end
			styles[i] = on
		end
	else
		local shop: Types.ShopState? = Store.get("shop")
		styles[seat] = if shop then shop.styles else {}
	end
	local view: Types.GameView? = nil

	local joined: Types.Room? = if session.online then Store.get("room") else nil
	local party: Types.Lobby? = if joined then joined.lobby else nil
	local paintLobby: ((Types.Lobby) -> ())? = nil

	local screen = Router.push("Match", "up", function(screen)
		local maid = screen.maid
		local page = screen.frame

		local oppName = if session.online then them.name else "CPU"
		local function sub(player: Types.PlayerInfo): string
			return COUNTS[session.gameId]
				or (if player.cpu then LEVELS[player.cpu] else "Level " .. player.level)
		end
		-- Practice has no opponent: the top bar says what there is to beat.
		local oppBar = if solo then nil else MatchBars.new(page, "Opponent", false, them.name, them.flairs)
		local topBar = if oppBar then oppBar else MatchBars.new(page, "TopBar", nil, "Practice")
		local myBar = MatchBars.new(page, "You", true, "You", me.flairs)
		myBar.sub.Text = sub(me)
		if oppBar then
			oppBar.sub.Text = sub(them)
		else
			local today, all = Bests.score(Store.get("profile"), session.gameId)
			local line = if session.state and session.state.untimed
				then "No time limit"
				else Common.bests("score", today, all)
			topBar.sub.Name = "ToBeat"
			topBar.sub.Text = if line == "" then "No best yet" else line
		end

		local area = Kit.group({ Name = "GameArea", Parent = page })
		local holder = Kit.group({ Name = "View", Parent = area })

		-- Whose turn and how long: a pill over the board, or a card at its left.
		local status = Kit.new("Frame", {
			Name = "Status",
			Corner = 16,
			Visible = false,
			ZIndex = 3,
			Theme = { BackgroundColor3 = "card" },
			Parent = page,
		})
		Kit.outline(status).Thickness = 2
		local statusList = Kit.stack("x", 12, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
		statusList.Parent = status
		local statusPad = Kit.pad(16, 0)
		statusPad.Parent = status
		local function word(name: string, order: number): TextLabel
			return Kit.text("", 20, {
				Name = name,
				Size = UDim2.fromOffset(0, 26),
				AutomaticSize = Enum.AutomaticSize.X,
				TextTruncate = Enum.TextTruncate.None,
				TextXAlignment = Enum.TextXAlignment.Center,
				LayoutOrder = order,
				Parent = status,
			})
		end
		local cue = word("Cue", 1)
		local track = Kit.new("Frame", {
			Name = "Track",
			Size = UDim2.fromOffset(64, 8),
			Corner = 1,
			LayoutOrder = 3,
			Theme = { BackgroundColor3 = "line" },
			Parent = status,
		})
		local trackFill =
			Kit.new("Frame", { Corner = 1, Theme = { BackgroundColor3 = "text" }, Parent = track })
		local clock = word("Clock", 4)

		local pill = Common.chip("", {
			Name = "Pill",
			AnchorPoint = Vector2.new(0.5, 1),
			Visible = false,
			ZIndex = 3,
			Parent = page,
		})
		local resultButton = Common.button("See result", "soft", function()
			if resultContext then
				refreshResult = Result.show(resultContext)
			end
		end, {
			Name = "SeeResult",
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(180, 44),
			TextSize = 16,
			Visible = false,
			ZIndex = 3,
			Parent = page,
		})

		-- Which game of the lobby this is, the score in games, and asking to skip.
		local lobbyBar: Frame? = nil
		if party then
			local bar = Kit.group({ Name = "LobbyBar", ZIndex = 3, Parent = page })
			lobbyBar = bar
			local label = Kit.text("", 16, {
				Name = "LobbyLine",
				Size = UDim2.new(1, -132, 1, 0),
				FontFace = Theme.Bold,
				Parent = bar,
			})
			local asked = false
			local skip = Common.button("Skip Game", "soft", function()
				task.spawn(app.lobbyCall, "LobbySkip", { on = not asked })
			end, {
				Name = "Skip",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -3, 0.5, 0),
				Size = UDim2.fromOffset(124, 44),
				TextSize = 14,
				Parent = bar,
			})
			local function paint(value: Types.Lobby)
				if value.stage ~= "game" then
					skip.Visible = false
					return
				end
				local mine, theirs = 0, 0
				for _, game in value.results do
					if game.winner == me.userId then
						mine += 1
					elseif game.winner ~= 0 then
						theirs += 1
					end
				end
				label.Text = `Game {value.at} of {#value.queue} · {mine} : {theirs}`
				asked = table.find(value.skip, me.userId) ~= nil
				skip.Text = if asked
					then "Skip asked"
					elseif table.find(value.skip, them.userId) then "Skip too?"
					else "Skip Game"
			end
			paint(party)
			paintLobby = paint
		end

		-- No time limit: whose run is over, and when mine would end for not moving.
		local function untimed(): any
			return session.state and session.state.untimed
		end

		-- Leaving.
		local function leave()
			-- A warm-up goes back to the wait it was filling; anything else goes home.
			local back = if warmup and not session.online then app.closeMatch else app.mainMenu
			-- No time limit: with the other run over and beaten, leaving keeps the win.
			local free = untimed()
			local won = session.online and free ~= nil and free.won == true
			if party then
				if ending then
					return -- the lobby is back in a moment
				end
				local waiting = if won
					then "You have already won this game."
					elseif free then `{them.name} is waiting.`
					else `The clock keeps running: {them.name} is waiting.`
				Sheets.choose("Leave the game?", waiting, {
					{ name = "Stay", label = "Keep Playing" },
					{
						name = "LeaveGame",
						label = "Leave Game",
						run = function()
							task.spawn(app.lobbyCall, "LobbyForfeit", {})
						end,
					},
					{
						name = "LeaveLobby",
						label = "Leave Lobby",
						run = function()
							app.leaveLobby()
						end,
					},
				})
				return
			end
			if ending then
				back()
				return
			end
			Sheets.confirm(
				"Leave the match?",
				if won
					then "You have already won, and leaving keeps the win."
					elseif session.online then `It counts as a loss, and {them.name} wins.`
					else "This game will not be saved.",
				if warmup == "room"
					then "Back to Room"
					elseif warmup == "lobby" then "Back to Lobby"
					elseif warmup == "queue" then "Back to Search"
					else "Leave Match",
				"Keep Playing",
				back
			)
		end
		screen.back = leave
		local leaveButton = Common.backButton(leave, { Name = "Leave", Corner = 16, Parent = page })
		local helpButton = Kit.new("TextButton", {
			Name = "Help",
			Size = UDim2.fromOffset(44, 44),
			Corner = 16,
			Text = "?",
			TextSize = 20,
			FontFace = Theme.Title,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = page,
		})
		Kit.outline(helpButton)
		Common.tappable(helpButton, function()
			HowTo.open(session.gameId)
		end)

		-- Reactions, against people only.
		local lastReact = 0
		local function popEmoji(mine: boolean, index: number)
			local settings = Store.get("settings")
			if not mine and settings and settings.quickMessages == false then
				return
			end
			local bar = if mine then myBar else oppBar :: MatchBars.Bar
			local words = index > #Shop.MESSAGES
			local label = Common.centered(Shop.message(index), if words then 20 else 40, nil, {
				Name = "Reaction",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.62, 0, 0.5, 0),
				Size = UDim2.fromOffset(if words then 140 else 60, 60),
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
		local react: TextButton? = nil
		if session.online then
			local button = Kit.new("TextButton", {
				Name = "React",
				Size = UDim2.fromOffset(52, 52),
				Corner = 16,
				Theme = { BackgroundColor3 = "brand" },
				Parent = page,
			})
			react = button
			Kit.outline(button)
			-- A speech bubble.
			local bubble = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, -2),
				Size = UDim2.fromOffset(28, 18),
				Corner = 4,
				Theme = { BackgroundColor3 = "onBrand" },
				Parent = button,
			})
			Kit.new("Frame", {
				Position = UDim2.fromOffset(4, 14),
				Size = UDim2.fromOffset(8, 8),
				Rotation = 45,
				Theme = { BackgroundColor3 = "onBrand" },
				Parent = bubble,
			})
			for i = 1, 3 do
				Kit.new("Frame", {
					Position = UDim2.fromOffset(6 * i - 1, 7),
					Size = UDim2.fromOffset(4, 4),
					Corner = 1,
					ZIndex = 2,
					Theme = { BackgroundColor3 = "brand" },
					Parent = bubble,
				})
			end
			Common.tappable(button, function()
				if tray then
					closeTray()
					return
				end
				local shop: Types.ShopState? = Store.get("shop")
				local pack = shop ~= nil and shop.owned.messages == true
				local panel = Kit.new("Frame", {
					Name = "Tray",
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.new(1, 0, 0, -8),
					Size = UDim2.fromOffset(6 * 48 + 12, if pack then 156 else 60),
					Corner = if pack then 24 else 1,
					ZIndex = 6,
					Theme = { BackgroundColor3 = "card" },
					Parent = myBar.frame,
				}, { Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "line" } }) })
				myBar.frame.ZIndex = 4
				for i = 1, #Shop.MESSAGES + (if pack then #Shop.PACK else 0) do
					local extra = i - #Shop.MESSAGES - 1
					local button = Kit.new("TextButton", {
						Name = "Message" .. i,
						Position = if extra < 0
							then UDim2.fromOffset(6 + (i - 1) * 48, 6)
							else UDim2.fromOffset(6 + extra % 3 * 96, 56 + extra // 3 * 48),
						Size = UDim2.fromOffset(if extra < 0 then 48 else 96, 48),
						BackgroundTransparency = 1,
						Text = Shop.message(i),
						TextSize = if i <= #Shop.MESSAGES then Theme.Size.Title else Theme.Size.Label,
						FontFace = Theme.Title,
						Theme = { TextColor3 = "text" },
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

		-- Layout: the bars at the ends, the board in the middle of what is left.
		local extra = if party then 52 else 0
		local spots = Match.frame(Layout.size(), extra)
		local card: Frame? = nil -- the round card, while one is up

		-- The status keeps just off whatever the game has drawn.
		local function placeStatus()
			local drawn = content(holder, area)
			local origin = page.AbsolutePosition
			local left = if drawn then drawn.Min.X - origin.X else spots.area.Min.X
			local top = if drawn then drawn.Min.Y - origin.Y else spots.area.Min.Y
			local middle = (spots.top + spots.bottom) // 2
			if spots.side then
				local x = left - 24
				status.AnchorPoint = Vector2.new(1, 0.5)
				status.Position = UDim2.fromOffset(x, middle)
				pill.Position = UDim2.fromOffset(x - spots.pill // 2, middle + 112)
				resultButton.Position = UDim2.fromOffset(x - spots.pill // 2, middle + 112)
				resultButton.Size = UDim2.fromOffset(math.min(180, spots.pill), 44)
			else
				local centre = Layout.size().X // 2
				status.AnchorPoint = Vector2.new(0.5, 0)
				local high = status.Size.Y.Offset
				local least = spots.top + (spots.area.Min.Y - spots.top - high) // 2
				status.Position = UDim2.fromOffset(centre, math.max(least, top - high - 14))
				pill.Position = UDim2.fromOffset(centre, spots.bottom - 8)
				resultButton.Position = UDim2.fromOffset(centre, spots.bottom - 2)
				resultButton.Size = UDim2.fromOffset(180, 44)
			end
		end
		-- Again once a view has laid itself out, and once it has stopped moving.
		local function settle()
			for _, after in { 0, 0.1, 0.8 } do
				task.delay(after, function()
					if screen.alive then
						placeStatus()
					end
				end)
			end
		end

		local function layout()
			local size = Layout.size()
			spots = Match.frame(size, extra)
			local x = (size.X - spots.width) // 2
			local bar = spots.bar
			local button = (bar - 44) // 2
			leaveButton.Position = UDim2.fromOffset(x, button)
			helpButton.Position = UDim2.fromOffset(x + spots.width - 44, button)
			topBar.frame.Position = UDim2.fromOffset(x + 52, 0)
			topBar.frame.Size = UDim2.fromOffset(spots.width - 104, bar)
			if lobbyBar then
				lobbyBar.Position = UDim2.fromOffset(x, bar + extra - 44)
				lobbyBar.Size = UDim2.fromOffset(spots.width, 44)
			end
			myBar.frame.Position = UDim2.fromOffset(x, spots.bottom)
			myBar.frame.Size = UDim2.fromOffset(spots.width - (if react then 60 else 0), bar)
			if react then
				react.Position = UDim2.fromOffset(x + spots.width - 52, spots.bottom + (bar - 52) // 2)
			end
			area.Position = UDim2.fromOffset(spots.area.Min.X, spots.area.Min.Y)
			area.Size = UDim2.fromOffset(spots.area.Width, spots.area.Height)

			local tall = spots.side
			statusList.FillDirection = if tall
				then Enum.FillDirection.Vertical
				else Enum.FillDirection.Horizontal
			statusList.Padding = UDim.new(0, if tall then 8 else 12)
			local pad = UDim.new(0, if tall then 16 else 0)
			statusPad.PaddingTop, statusPad.PaddingBottom = pad, pad
			local high = if size.Y < 600 then 30 else 34
			status.Size = if tall then UDim2.fromOffset(spots.pill, 0) else UDim2.fromOffset(0, high)
			status.AutomaticSize = if tall then Enum.AutomaticSize.Y else Enum.AutomaticSize.X
			track.Size = UDim2.fromOffset(if tall then spots.pill - 48 else 64, 8)
			clock.TextSize = if tall then 40 else 20
			clock.Size = UDim2.fromOffset(0, if tall then 48 else 26)
			cue.TextSize = 20
			settle()
		end
		maid:add(Layout.watch(layout))

		local function roundCard(round: MatchText.Round)
			if card then
				card:Destroy()
			end
			local ended = round.winner ~= nil
			local panel = Common.card({
				Name = "RoundCard",
				AnchorPoint = if spots.side
					then Vector2.new(0, 0.5)
					else Vector2.new(0.5, if ended then 0 else 0.5),
				Position = if spots.side
					then UDim2.new(0, 16, 0.5, 0)
					else UDim2.new(0.5, 0, if ended then 0 else 0.5, if ended then spots.top + 8 else 0),
				Size = UDim2.fromOffset(
					math.min(342, if spots.side then spots.pill + 24 else Layout.size().X - 32),
					0
				),
				ZIndex = 6,
				Parent = page,
			}, { Kit.stack("y", 4, Enum.HorizontalAlignment.Center), Kit.pad(16) })
			Common.centered(round.title, if ended then 28 else 40, nil, {
				Name = "RoundTitle",
				LayoutOrder = 1,
				Theme = {
					TextColor3 = if round.winner == seat
						then "you"
						elseif round.winner == 3 - seat then "opp"
						else "text",
				},
				Parent = panel,
			})
			Common.centered(round.sub, 16, "quiet", { LayoutOrder = 3, Parent = panel })
			card = panel
			Motion.pop(panel, 0.9, 0.18)
			status.Visible = false
			task.delay(ROUND_CARD, function()
				panel:Destroy()
				if card == panel then
					card = nil
				end
			end)
		end

		local setMine = Score.new(myBar.frame, myBar.score, "you")
		local setTheirs = oppBar and Score.new(oppBar.frame, oppBar.score, "opp")
		local function score(state: any)
			local value = state and state.score
			local series = state and state.series
			local of = 0
			if series and series.mode == "bestOf" then
				of = series.total // 2 + 1
				value = value or series.wins
			elseif series and (series.mode == "firstTo" or series.mode == "points") then
				of = math.min(series.total, 7)
			end
			setMine(value and value[seat])
			myBar.dots(of, if of > 0 then series.wins[seat] else 0)
			if setTheirs and oppBar then
				setTheirs(value and value[3 - seat])
				oppBar.dots(of, if of > 0 then series.wins[3 - seat] else 0)
			end
		end

		local function canPlay(): boolean
			local free = untimed()
			return not ending
				and session.now() >= 0
				and (session.turn == 0 or session.turn == seat)
				and not (free and free.out)
		end

		local wasMine = false
		-- 21 Race and Penalty Shootout have their own clock in the view's state:
		-- both act at once.
		local function race(): any
			local state = session.state
			local timed = session.gameId == "TwentyOne" or session.gameId == "PenaltyShootout"
			return if timed and not ending then state else nil
		end
		local function says(text: string, token: Theme.Token)
			cue.Text = text
			cue.Visible = text ~= ""
			Theme.bind(cue, { TextColor3 = token })
			Theme.bind(trackFill, { BackgroundColor3 = token })
		end
		local function turnChanged()
			local mine = canPlay()
			if view then
				view.setTurn(mine)
			end
			local playing = not ending and not solo
			myBar.turn(playing and session.turn == seat)
			if oppBar then
				oppBar.turn(playing and session.turn == 3 - seat)
			end
			if ending then
				says(if solo then "" else MatchText.over(ending.outcome, oppName), "text")
				if not solo and ending.outcome ~= "draw" then
					says(cue.Text, if ending.outcome == "win" then "you" else "opp")
				end
			elseif solo then
				-- Nobody to take turns with; only the clock is worth showing.
				says("", "text")
			elseif untimed() then
				-- Nothing to count down; only say when there is nothing left to do.
				says(if untimed().out then "Waiting for " .. oppName else "", "text")
			elseif session.turn == seat then
				says("Your turn", "you")
				if mine and not wasMine then
					Sound.play("turn")
					Haptics.buzz()
					Motion.pulse(cue, 1, 1.06)
				end
			elseif session.turn ~= 0 then
				says(oppName .. "'s turn", "opp")
			else
				says(if session.deadline then "Time left" else "", "text")
			end
			wasMine = mine
			settle()
		end

		local settings = Store.get("settings")
		view = Games.view(session.gameId).mount({
			parent = holder,
			seat = seat,
			state = session.state,
			act = session.act,
			-- Tells the other player that letters are going in; people only.
			typing = if session.online
				then function()
					session.act({ typing = true })
				end
				else nil,
			now = session.now,
			colourBlind = settings ~= nil and settings.colourBlind == true,
			styles = styles,
			cpu = not session.online,
			opponent = oppName,
		} :: any)
		local mounted = view :: Types.GameView
		maid:add(function()
			mounted.destroy()
		end)
		score(session.state)

		-- The first time: read before the start. It never covers a turn that runs.
		local reading: Router.Screen? = nil
		-- After the screen is up, which puts any sheet away.
		task.defer(function()
			if screen.alive and session.now() < 0 then
				reading = HowTo.first(session.gameId)
				if reading then
					session.hold(true)
					reading.maid:add(function()
						reading = nil
						session.hold(false)
					end)
				end
			end
		end)

		-- 3, 2, 1, lined up with the server's start time.
		local count: TextLabel? = nil
		if session.now() < 0 then
			local label = Common.centered("", 40, nil, {
				Name = "Countdown",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(112, 112),
				AutomaticSize = Enum.AutomaticSize.None,
				BackgroundTransparency = 0,
				TextSize = 40,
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
			local line = if lobbyBar then lobbyBar:FindFirstChild("LobbyLine") :: TextLabel else nil
			if line then
				line.Visible = not (gone and not ending)
			end
			if gone and not ending then
				awayUntil = untilTime or workspace:GetServerTimeNow() + 30
				if lobbyBar then
					away = Common.lines("", 14, "opp", {
						Name = "Away",
						Size = UDim2.new(1, -132, 1, 0),
						AutomaticSize = Enum.AutomaticSize.None,
						FontFace = Theme.Bold,
						Parent = lobbyBar,
					})
					return
				end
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

			if reading and canPlay() then
				reading.close()
			end

			local deadline = session.deadline
			local hand = race()
			local penalty = hand ~= nil and session.gameId == "PenaltyShootout"
			if penalty then
				deadline = nil
				if hand.phase == "aim" then
					deadline = workspace:GetServerTimeNow() + hand.endsAt - now
					local mine = hand.shooter == seat
					says(if hand.mine then "Locked in" elseif mine then "Your shot" else "Your save", "you")
				else
					says("", "text")
				end
			elseif hand then
				local playing = hand.phase == "play"
				if playing then
					deadline = workspace:GetServerTimeNow() + hand.endsAt - now
					says(if hand.stopped then "You stopped" else "Draw or stop", "you")
				elseif hand.winner == 0 then
					says("No point", "text")
				elseif hand.winner == seat then
					says("You win the round", "you")
				else
					says(oppName .. " wins the round", "opp")
				end
				if not playing then
					deadline = nil
				end
			end
			-- With no time limit, only the last seconds before an idle run ends show.
			local free = untimed()
			if free then
				deadline = nil
				if not ending and now >= 0 and not solo then
					local left = free.ends and math.ceil(free.ends - now)
					local text = if left and left <= Untimed.WARN
						then `Run ends in {math.max(left, 0)}s`
						elseif free.out then "Waiting for " .. oppName
						else ""
					if cue.Text ~= text then
						says(text, if free.out then "text" else "opp")
					end
				end
			end
			local running = not ending and now >= 0 and deadline ~= nil
			local left = if deadline then math.max(0, deadline - workspace:GetServerTimeNow()) else 0
			local whole = if penalty
				then PENALTY_DECIDE
				elseif hand then TwentyOne.PLAY
				elseif session.turn ~= 0 then session.turnSeconds
				else (session.state and session.state.timeLimit) or rules.duration
			-- Held at the full turn while their aim and shot are still being shown.
			if session.turn ~= 0 and whole then
				left = math.min(left, whole)
			end
			local time = if running then Common.clock(left) else ""
			if clock.Text ~= time then
				clock.Text = time
			end
			clock.Visible = running
			track.Visible = running and whole ~= nil
			if running and whole then
				trackFill.Size = UDim2.fromScale(math.clamp(left / whole, 0, 1), 1)
			end
			status.Visible = card == nil and (cue.Text ~= "" or running)

			if warmup and not ending then
				pill.Visible = true
				pill.Text = if warmup == "queue"
					then "Searching " .. Common.clock(math.floor(os.clock() - app.searchSince()))
					else (if warmup == "lobby" then "Lobby " else "Room ") .. (app.roomCode() or "")
			else
				pill.Visible = false
			end

			if away then
				local seconds = Common.clock(awayUntil - workspace:GetServerTimeNow())
				away.Text = if party
					then `{them.name} lost connection. {seconds}`
					else `{them.name} dropped. Holding their seat {seconds}`
			end
		end))

		-- The result button shows whenever the result sheet has been put away.
		maid:add(RunService.Heartbeat:Connect(function()
			resultButton.Visible = ending ~= nil and not party and Router.sheetName() == nil
		end))

		turnChanged()
		local series = session.state and session.state.series
		session.run({
			update = function(state: any, events: { Types.Event })
				if session.turn ~= 0 and session.turn ~= seat then
					mounted.setTurn(false)
					wasMine = false
				end
				mounted.update(state, events)
			end,
			applied = function()
				local after = session.state and session.state.series
				local round = MatchText.round(series, after, seat, oppName)
				series = after
				if round then
					roundCard(round)
				end
				score(session.state)
				turnChanged()
			end,
			ended = function(value: Types.MatchEnd)
				ending = value
				local tell: (() -> ())? = app.matchEnded
				if tell then
					tell()
				end
				if value.versus then
					app.versus[them.userId] = value.versus
				end
				if session.online then
					Bests.remember(session.gameId, "people", value.best)
				end
				controller.away(false)
				closeTray()
				if reading then
					reading.close()
				end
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
						local shop: Types.ShopState? = Store.get("shop")
						if shop and shop.styles.stars then
							Confetti.stars(app.overlay)
						else
							Confetti.burst(app.overlay)
						end
					end
					if not party then
						refreshResult = Result.show(resultContext)
						return
					end
					-- A lobby shows its own result; only the level needs keeping.
					local profile = Store.get("profile")
					if profile then
						local updated = table.clone(profile)
						updated.xp, updated.level = value.xp.xp, value.xp.level
						Store.set("profile", updated)
					end
				end)
			end,
		})

		-- Over the other player's bar, so it covers no board, clock or control,
		-- and nothing moves under a finger.
		function controller.invite(value: Types.Invite, accept: () -> (), later: () -> ()): () -> ()
			local strip = Kit.new("Frame", {
				Name = "InviteStrip",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromScale(1, 1),
				Corner = 16,
				Active = true,
				ZIndex = 8,
				Theme = { BackgroundColor3 = "card" },
				Parent = topBar.frame,
			}, {
				Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "brand" } }),
			})
			local function words(text: string, size: number, y: number, token: Theme.Token): TextLabel
				return Kit.text(text, size, {
					Position = UDim2.new(0, 8, 0.5, y),
					Size = UDim2.new(1, -138, 0, 18),
					Theme = { TextColor3 = token },
					Parent = strip,
				})
			end
			words(value.from.name, 14, -18, "text").FontFace = Theme.Bold
			words("Invites you", 12, 0, "quiet")
			local function button(
				name: string,
				kind: "primary" | "soft",
				right: number,
				width: number,
				run: () -> ()
			)
				Common.button(name, kind, run, {
					Name = "Invite" .. name,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -right, 0.5, -1),
					Size = UDim2.fromOffset(width, 44),
					TextSize = 14,
					Parent = strip,
				})
			end
			button("Later", "soft", 68, 56, later)
			button("Accept", "primary", 4, 60, accept)
			Motion.pop(strip, 0.9, 0.18)
			Sound.play("turn")
			return function()
				strip:Destroy()
			end
		end

		function controller.react(userId: number, emoji: number)
			if userId == them.userId then
				popEmoji(false, emoji)
			end
		end
	end)

	screen.maid:add(function()
		session.destroy()
		local open = Router.sheetName()
		if open == "Result" or open == "Confirm" or open == "Opponent" or open == "HowTo" then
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
		if paintLobby and room and room.lobby then
			paintLobby(room.lobby)
		end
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
