--!strict
-- The sheet over a finished board. It always ends the same way: play again,
-- change opponent, or the main menu.
local Common = require(script.Parent.Common)
local Games = require(script.Parent.Parent.Core.Games)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local Result = {}

local TITLES = { win = "You win", loss = "You lose", draw = "Draw" }
local FRESH = { all = "New best!", today = "Best today!" }

-- Reasons that read the same for both players.
local PLAIN = {
	rounds = "Decided on rounds",
	cups = "Every cup cleared",
	limit = "Turn limit reached",
	time = "Time is up",
	points = "Time is up",
	boxes = "All boxes claimed",
	full = "The board is full",
	five = "Five in a row",
	taller = "Tallest tower wins",
	equal = "Both towers are the same height",
	blocks = "Blocks stacked",
	["nobody solved it"] = "Nobody solved it",
	["dead heat"] = "Dead heat",
	fleet = "Fleet sunk",
	strokes = "Fewest strokes wins",
	tiles = "Most tiles wins",
	checkmate = "Checkmate",
	stalemate = "Stalemate: no legal moves",
	repetition = "The same position came up three times",
	["fifty moves"] = "Fifty moves without progress",
	["not enough pieces"] = "Not enough pieces left to win",
}

local function reason(ending: Types.MatchEnd, them: string): string
	local why, outcome = ending.result.reason, ending.outcome
	if why == "timeout" then
		return if outcome == "win" then them .. " ran out of time" else "You ran out of time"
	elseif why == "forfeit" or why == "left" or why == "quit" or why == "disconnect" then
		return if outcome == "win" then them .. " left the game" else "You left the game"
	elseif why == "four" then
		return if outcome == "win" then "You connected four" else them .. " connected four"
	elseif why == "eight" then
		return if outcome == "win" then "You potted the 8" else them .. " potted the 8"
	elseif why == "early8" then
		return if outcome == "win" then them .. " potted the 8 too soon" else "You potted the 8 too soon"
	elseif why == "solved it" then
		return if outcome == "win" then "Only you solved it" else "Only " .. them .. " solved it"
	elseif why == "fewer guesses" then
		return if outcome == "win" then "You used fewer guesses" else them .. " used fewer guesses"
	elseif why == "faster" then
		return if outcome == "win" then "You were faster" else them .. " was faster"
	elseif PLAIN[why] then
		return PLAIN[why]
	elseif outcome == "draw" then
		return "Evenly matched"
	end
	return "Good game"
end

-- The headline of a practice sheet is simply what you did.
local function practised(session: any): string
	local info = Games.info(session.gameId)
	-- A high-score game that earned nothing still has a score to say: zero.
	local score = session.ended and session.ended.result.score
	local value = session.value or (if info and info.best == "high" and score then score[1] else nil)
	if value then
		return Common.amount(value, info and info.unit)
	end
	return if info and info.unit == "guesses" then "Not solved" else "No score"
end

-- How this game compares: a chip when a best was just beaten, then the numbers.
local function compare(content: Frame, best: Types.Best?, order: number, sheet: Router.Screen)
	if not best then
		return
	end
	local run = if best.kind == "streak"
			and best.value
			and best.value > 0
		then `Win streak {Common.number(best.value)}`
		else ""
	local line = Common.bests(best.kind, best.today, best.all)
	if run == "" and line == "" then
		return
	end
	local box = Kit.group({
		Name = "Bests",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = content,
	}, { Kit.stack("y", 6, Enum.HorizontalAlignment.Center) })
	if best.fresh then
		local chip = Common.chip(FRESH[best.fresh :: "all" | "today"], {
			Name = "Fresh",
			Size = UDim2.fromOffset(0, 34),
			TextSize = 17,
			FontFace = Theme.Bold,
			LayoutOrder = 1,
			Theme = { TextColor3 = "onColor", BackgroundColor3 = "near" },
			Parent = box,
		})
		task.delay(0.3, function()
			if sheet.alive then
				Motion.pop(chip, 0.3, 0.35)
			end
		end)
	end
	if run ~= "" then
		Common.centered(run, 16, nil, { FontFace = Theme.Bold, LayoutOrder = 2, Parent = box })
	end
	if line ~= "" then
		Common.centered(line, 13, "quiet", { Name = "BestLine", LayoutOrder = 3, Parent = box })
	end
end

export type Context = {
	app: any,
	session: any,
	ending: Types.MatchEnd,
	room: () -> Types.Room?,
	xpShown: boolean, -- the bar only fills the first time
}

function Result.show(context: Context): ((Types.Room?) -> ())?
	local app, session, ending = context.app, context.session, context.ending
	local seat = session.seat
	local them: Types.PlayerInfo = session.players[3 - seat]
	local themName = if session.online then them.name else "CPU"
	local refresh: ((Types.Room?) -> ())? = nil

	Router.sheet("Result", function(content, sheet)
		if session.solo then
			Common.centered(
				practised(session),
				44,
				nil,
				{ Name = "Title", LayoutOrder = 1, Parent = content }
			)
			Common.centered(
				Games.name(session.gameId) .. " practice",
				16,
				"quiet",
				{ LayoutOrder = 2, Parent = content }
			)
		else
			Common.centered(TITLES[ending.outcome], 44, nil, {
				Name = "Title",
				LayoutOrder = 1,
				Theme = {
					TextColor3 = if ending.outcome == "win"
						then "you"
						elseif ending.outcome == "loss" then "opp"
						else "text",
				},
				Parent = content,
			})
			Common.centered(reason(ending, themName), 16, "quiet", { LayoutOrder = 2, Parent = content })
		end

		local score = ending.result.score
		if score and not session.solo then
			local row = Kit.group({ Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 3, Parent = content })
			local function side(value: number, x: number, token: Theme.Token)
				Common.centered(tostring(value), 44, token, {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, x, 0, 0),
					Size = UDim2.fromOffset(110, 52),
					AutomaticSize = Enum.AutomaticSize.None,
					Parent = row,
				})
			end
			side(score[seat], -68, "you")
			side(score[3 - seat], 68, "opp")
			Common.centered(":", 28, "quiet", { Position = UDim2.fromOffset(0, 6), Parent = row })
		end

		compare(content, ending.best, 4, sheet)

		local xp = ending.xp
		local bar = Common.xpBar(content, xp.xp - xp.gained, 5)
		local gained = Common.centered(
			if xp.gained > 0 then `+{xp.gained} XP` else "No XP for this one",
			13,
			"quiet",
			{ LayoutOrder = 6, Parent = content }
		)
		gained.Name = "Gained"
		if context.xpShown then
			bar.set(xp.xp)
		else
			context.xpShown = true
			task.delay(0.35, function()
				if sheet.alive then
					bar.fill(xp.xp - xp.gained, xp.xp)
				end
			end)
		end

		local note: TextLabel? = nil
		if session.online then
			local versus = ending.versus
			if versus then
				Common.centered(Common.headline(versus.total, themName), 16, nil, {
					Name = "Versus",
					LayoutOrder = 7,
					FontFace = Theme.Bold,
					Parent = content,
				})
			end
			note = Common.centered("", 16, "quiet", { Name = "Note", LayoutOrder = 8, Parent = content })
		end

		local function again()
			if session.online then
				app.rematch()
			elseif session.solo then
				app.practice(session.gameId, app.warmupKind())
			else
				app.playCpu(session.gameId, session.level, app.warmupKind())
			end
		end
		sheet.primary = again
		local againButton = Common.button("Play again", "primary", again, {
			Name = if session.online then "Rematch" else "PlayAgain",
			LayoutOrder = 9,
			Parent = content,
		})

		local row = Kit.group({ Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 10, Parent = content })
		Common.button("Change opponent", "soft", function()
			app.changeOpponent(session.gameId)
		end, { Name = "ChangeOpponent", Size = UDim2.new(0.5, -5, 1, 0), TextSize = 15, Parent = row })
		Common.button("Main menu", "soft", app.mainMenu, {
			Name = "ResultLeave",
			Position = UDim2.new(0.5, 5, 0, 0),
			Size = UDim2.new(0.5, -5, 1, 0),
			TextSize = 15,
			Parent = row,
		})

		if session.online then
			local change = Common.button("Change game", "plain", app.changeGame, {
				Name = "ChangeGame",
				Size = UDim2.new(1, 0, 0, 44),
				TextSize = 15,
				LayoutOrder = 11,
				Parent = content,
			})

			local myId = session.players[seat].userId
			function refresh(room: Types.Room?)
				local here = false
				for _, member in if room then room.members else {} do
					here = here or member.userId == them.userId
				end
				local asked = room ~= nil and table.find(room.rematch, them.userId) ~= nil
				local mine = room ~= nil and table.find(room.rematch, myId) ~= nil
				local text, label = "", "Play again"
				if not here then
					text = themName .. " has left"
				elseif asked then
					local other = room and room.gameId ~= session.gameId
					text = if other
						then `{themName} wants to play {Games.name((room :: Types.Room).gameId)}`
						else themName .. " wants to play again"
					label = "Accept"
				end
				if here and mine then
					label = `Waiting for {themName}...`
				end
				local shown = note :: TextLabel
				shown.Text = text
				shown.Visible = text ~= ""
				againButton.Text = label
				againButton.Interactable = here and not mine
				againButton.BackgroundTransparency = if here and not mine then 0 else 0.5
				change.Interactable = here
				change.TextTransparency = if here then 0 else 0.5
			end
			refresh(context.room())
		end
	end)

	-- Keeps the Store's level in step with what the server just said.
	local profile = Store.get("profile")
	if profile and session.online and (profile.xp ~= ending.xp.xp) then
		local updated = table.clone(profile)
		updated.xp, updated.level = ending.xp.xp, ending.xp.level
		Store.set("profile", updated)
	end
	return refresh
end

return Result
