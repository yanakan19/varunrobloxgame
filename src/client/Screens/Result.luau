--!strict
-- The popup over a finished board. It always ends the same way: play again,
-- change opponent, or the main menu.
local Common = require(script.Parent.Common)
local MatchText = require(script.Parent.MatchText)
local Games = require(script.Parent.Parent.Core.Games)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local Xp = require(game:GetService("ReplicatedStorage").Shared.Xp)

local Result = {}

local FRESH = { all = "New best!", today = "Best today!" }

-- The headline of a practice popup is simply what you did.
local function practised(session: any): string
	local info = Games.info(session.gameId)
	-- A high-score game that earned nothing still has a score to say: zero.
	local score = session.ended and session.ended.result.score
	local value = session.value or (if info and info.best == "high" and score then score[1] else nil)
	if value then
		return Common.amount(value, info and info.unit)
	end
	-- Solved with a hint: nothing to keep, but it was solved.
	if session.ended and session.ended.result.reason == "solved" then
		return "Solved"
	end
	return if info and (info.unit == "guesses" or info.unit == "seconds") then "Not solved" else "No score"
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
	local head = if best.kind == "streak" then "Best streak" else "Best"
	local numbers: { { string } } = {}
	if best.today and best.today > 0 then
		table.insert(numbers, { "BestToday", `{head} today`, Common.number(best.today) })
	end
	if best.all and best.all > 0 then
		table.insert(numbers, { "BestAll", `{head} all time`, Common.number(best.all) })
	end
	if run == "" and #numbers == 0 then
		return
	end
	local box = Kit.group({
		Name = "Bests",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = content,
	}, { Kit.stack("y", 8, Enum.HorizontalAlignment.Center) })
	if best.fresh then
		local chip = Common.chip(FRESH[best.fresh :: "all" | "today"], {
			Name = "Fresh",
			Size = UDim2.fromOffset(0, 34),
			TextSize = 16,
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
	if #numbers == 0 then
		return
	end
	local row = Kit.group({ Size = UDim2.new(1, 0, 0, 68), LayoutOrder = 3, Parent = box })
	for i, entry in numbers do
		local cell = Kit.new("Frame", {
			Name = entry[1],
			Position = UDim2.new((i - 1) / #numbers, if i > 1 then 4 else 0, 0, 0),
			Size = UDim2.new(1 / #numbers, if #numbers > 1 then -4 else 0, 1, 0),
			Corner = 16,
			Theme = { BackgroundColor3 = "well" },
			Parent = row,
		})
		Common.centered(entry[3], 28, nil, {
			Name = "Value",
			Position = UDim2.fromOffset(0, 8),
			Parent = cell,
		})
		Common.centered(entry[2], 12, "quiet", {
			Name = "Label",
			Position = UDim2.fromOffset(0, 46),
			Parent = cell,
		})
	end
end

-- "Level 12" and "+40 XP · 320 of 400" over a bar that fills once.
local function experience(content: Frame, xp: Types.XpGain, order: number): (boolean) -> ()
	local frame =
		Kit.group({ Name = "Xp", Size = UDim2.new(1, 0, 0, 40), LayoutOrder = order, Parent = content })
	local level = Kit.text("", 14, { Size = UDim2.new(0.4, 0, 0, 20), Parent = frame })
	local amount = Kit.text("", 14, {
		Name = "Gained",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.6, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "quiet" },
		Parent = frame,
	})
	local progress = Kit.progress("brand", {
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 16),
		Parent = frame,
	})
	local from = math.max(0, xp.xp - xp.gained)
	local startLevel, startInto, startNeed = Xp.progress(from)
	local endLevel, into, need = Xp.progress(xp.xp)
	amount.Text = if xp.gained > 0 then `+{xp.gained} XP · {into} of {need}` else "No XP for this one"

	return function(animate: boolean)
		if not animate then
			level.Text = `Level {endLevel}`
			progress.set(into / need)
			return
		end
		level.Text = `Level {startLevel}`
		progress.set(startInto / startNeed)
		task.delay(0.35, function()
			if not frame.Parent then
				return
			end
			if endLevel > startLevel then
				progress.set(1, 0.4)
				task.wait(0.45)
				if not frame.Parent then
					return
				end
				level.Text = `Level {endLevel} reached`
				Motion.pulse(level, 1, 1.18)
				Sound.play("win")
				progress.set(0)
			end
			progress.set(into / need, 0.7)
		end)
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
		local head = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
			Parent = content,
		}, { Kit.stack("y", 4) })
		if session.solo then
			Common.centered(practised(session), 40, nil, { Name = "Title", LayoutOrder = 1, Parent = head })
			Common.centered(
				Games.name(session.gameId) .. " practice",
				14,
				"quiet",
				{ LayoutOrder = 2, Parent = head }
			)
		else
			Common.centered(MatchText.title(ending.outcome, themName), 40, nil, {
				Name = "Title",
				LayoutOrder = 1,
				Theme = {
					TextColor3 = if ending.outcome == "win"
						then "good"
						elseif ending.outcome == "loss" then "opp"
						else "text",
				},
				Parent = head,
			})
			Common.centered(
				`{Games.name(session.gameId)} against {themName}`,
				14,
				"quiet",
				{ Name = "Against", LayoutOrder = 2, Parent = head }
			)
			local why = MatchText.reason(ending.result.reason, ending.outcome, themName)
			if why ~= "" then
				Common.centered(why, 16, nil, { Name = "Reason", LayoutOrder = 3, Parent = head })
			end
		end

		local score = ending.result.score
		if score and not session.solo then
			local row = Kit.group({ Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 3, Parent = content })
			local function side(value: number, x: number, token: Theme.Token)
				Common.centered(tostring(value), 40, token, {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, x, 0, 0),
					Size = UDim2.fromOffset(110, 52),
					AutomaticSize = Enum.AutomaticSize.None,
					Parent = row,
				})
			end
			side(score[seat], -68, "you")
			side(score[3 - seat], 68, "opp")
			Common.centered(":", 28, "quiet", { Position = UDim2.fromOffset(0, 8), Parent = row })
		end

		compare(content, ending.best, 4, sheet)

		local fill = experience(content, ending.xp, 5)
		fill(not context.xpShown)
		context.xpShown = true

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
		local againButton = Common.button("Play Again", "primary", again, {
			Name = if session.online then "Rematch" else "PlayAgain",
			LayoutOrder = 9,
			Parent = content,
		})
		Common.button("Change Opponent", "soft", function()
			app.changeOpponent(session.gameId)
		end, { Name = "ChangeOpponent", LayoutOrder = 10, Parent = content })
		Common.button("Main Menu", "soft", app.mainMenu, {
			Name = "ResultLeave",
			LayoutOrder = 11,
			Parent = content,
		})

		if session.online then
			local change = Common.button("Change Game", "text", app.changeGame, {
				Name = "ChangeGame",
				Size = UDim2.new(1, 0, 0, 44),
				TextSize = 16,
				LayoutOrder = 12,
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
				local text, label = "", "Play Again"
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
	end, nil, true)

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
