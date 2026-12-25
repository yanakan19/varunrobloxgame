--!strict
-- The sheet over a finished board.
local Common = require(script.Parent.Common)
local Games = require(script.Parent.Parent.Core.Games)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local Result = {}

local TITLES = { win = "You win", loss = "You lose", draw = "Draw" }
local LEVELS = { "easy", "medium", "hard" }

-- Reasons that read the same for both players.
local PLAIN = {
	rounds = "Decided on rounds",
	cups = "Every cup cleared",
	limit = "Turn limit reached",
	time = "Time is up",
	points = "Time is up",
	boxes = "All boxes claimed",
	full = "The board is full",
	["nobody solved it"] = "Nobody solved it",
	["dead heat"] = "Dead heat",
}

local function reason(ending: Types.MatchEnd, them: string): string
	local why, outcome = ending.result.reason, ending.outcome
	if why == "timeout" then
		return if outcome == "win" then them .. " ran out of time" else "You ran out of time"
	elseif why == "forfeit" or why == "left" or why == "quit" or why == "disconnect" then
		return if outcome == "win" then them .. " left the game" else "You left the game"
	elseif why == "four" then
		return if outcome == "win" then "You connected four" else them .. " connected four"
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

		local score = ending.result.score
		if score then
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

		local xp = ending.xp
		local bar = Common.xpBar(content, xp.xp - xp.gained, 4)
		local gained = Common.centered(
			if xp.gained > 0 then `+{xp.gained} XP` else "No XP for this one",
			13,
			"quiet",
			{ LayoutOrder = 5, Parent = content }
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

		if session.online then
			local versus = ending.versus
			if versus then
				Common.centered(Common.headline(versus.total, themName), 16, nil, {
					Name = "Versus",
					LayoutOrder = 6,
					FontFace = Theme.Bold,
					Parent = content,
				})
			end
			local note =
				Common.centered("", 16, "quiet", { Name = "Note", LayoutOrder = 7, Parent = content })
			local again = Common.button("Rematch", "primary", function()
				app.rematch()
			end, { Name = "Rematch", LayoutOrder = 8, Parent = content })
			sheet.primary = app.rematch
			local change =
				Common.button("Change game", "soft", app.changeGame, { LayoutOrder = 9, Parent = content })
			Common.button(
				"Leave",
				"plain",
				app.leaveRoom,
				{ Name = "ResultLeave", LayoutOrder = 10, Parent = content }
			)

			local myId = session.players[seat].userId
			function refresh(room: Types.Room?)
				local here = false
				for _, member in if room then room.members else {} do
					here = here or member.userId == them.userId
				end
				local asked = room ~= nil and table.find(room.rematch, them.userId) ~= nil
				local mine = room ~= nil and table.find(room.rematch, myId) ~= nil
				local text, label = " ", "Rematch"
				if not here then
					text, label = themName .. " has left", "Rematch"
				elseif asked then
					local other = room and room.gameId ~= session.gameId
					text = if other
						then `{themName} wants to play {Games.name((room :: Types.Room).gameId)}`
						else themName .. " wants a rematch"
					label = "Accept rematch"
				end
				if here and mine then
					label = `Waiting for {themName}...`
				end
				note.Text = text
				note.Visible = text ~= " "
				again.Text = label
				again.Interactable = here and not mine
				again.BackgroundTransparency = if here and not mine then 0 else 0.5
				change.Interactable = here
				change.TextTransparency = if here then 0 else 0.5
			end
			refresh(context.room())
		else
			local level = session.level
			local again = function()
				app.playCpu(session.gameId, level, app.warmupKind())
			end
			sheet.primary = again
			Common.button(
				"Play again",
				"primary",
				again,
				{ Name = "PlayAgain", LayoutOrder = 8, Parent = content }
			)
			Common.lines("Difficulty", 13, "quiet", { LayoutOrder = 9, Parent = content })
			Common.segmented(content, { "Easy", "Medium", "Hard" }, table.find(LEVELS, level), function(index)
				app.playCpu(session.gameId, LEVELS[index], app.warmupKind())
			end, 10)
			Common.button(
				"Leave",
				"plain",
				app.closeMatch,
				{ Name = "ResultLeave", LayoutOrder = 11, Parent = content }
			)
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
