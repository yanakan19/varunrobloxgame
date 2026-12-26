--!strict
-- Flags: the flag, four names, a round timer. Everything is drawn from state.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Flag = require(script.Parent.Parent.Ui.Flag)
local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.Flags.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

-- The number row and the number pad both pick an answer.
local KEYS = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.KeypadOne,
	Enum.KeyCode.KeypadTwo,
	Enum.KeyCode.KeypadThree,
	Enum.KeyCode.KeypadFour,
}

local View = {}

type Choice = {
	button: TextButton,
	label: TextLabel,
	stroke: UIStroke,
	icon: Frame,
	dot: Frame,
}

-- A tick or a cross out of two bars, so no font has to have the glyph.
local function icon(parent: Instance, kind: "tick" | "cross")
	local bars = if kind == "tick"
		then { { 0.3, 0.62, 0.36, 45 }, { 0.62, 0.5, 0.68, -50 } }
		else { { 0.5, 0.5, 0.8, 45 }, { 0.5, 0.5, 0.8, -45 } }
	for _, bar in bars do
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(bar[1], bar[2]),
			Size = UDim2.new(bar[3], 0, 0, 3),
			Rotation = bar[4],
			Corner = 1,
			Theme = { BackgroundColor3 = "onColor" },
			Parent = parent,
		})
	end
end

-- The outline of the answer you chose takes your colour.
local function markChoice(stroke: UIStroke, mine: boolean)
	Theme.bind(stroke, { Color = if mine then "you" else "edge" })
end

-- What a picture quiz puts above the four names. Country Shapes passes its own.
export type Kind = {
	name: string,
	noun: string, -- "Flag 3 of 10"
	flag: boolean, -- an edge around the picture
	named: boolean, -- say the right name again under the picture
	-- Draws this round into `cloth` and returns the drawing and its width over height.
	show: (cloth: GuiObject, state: any) -> (GuiObject, number),
	-- The text size of one answer, where some are too long for the usual one.
	answerSize: ((name: string) -> number)?,
	-- Seconds on the timer bar, where not Flags' own.
	ask: number?,
	-- Adds to the picture once the answer is out.
	revealed: ((cloth: GuiObject, state: any) -> ())?,
}

local FLAGS: Kind = {
	name = "Flags",
	noun = "Flag",
	flag = true,
	named = false,
	show = function(cloth: GuiObject, state: any): (GuiObject, number)
		local spec = state.flag
		return Flag.draw(cloth, spec), spec.w / spec.h
	end,
}

function View.mount(ctx: Types.ViewContext, other: Kind?): Types.GameView
	local kind: Kind = other or FLAGS
	local maid = Maid.new()
	local state: any = ctx.state
	local active = false
	local shownRound = 0
	local revealed = 0 -- last round whose answer has been shown
	local picked = 0 -- my choice this round, as soon as it is tapped
	local solo: boolean = state.solo == true

	local root = maid:add(Kit.group({ Name = kind.name, Parent = ctx.parent }))

	local dots = Kit.group({ Size = UDim2.new(1, 0, 0, 8), Parent = root }, {
		Kit.stack("x", 6, Enum.HorizontalAlignment.Center),
	})
	local dotList: { Frame } = {}
	for i = 1, state.rounds do
		dotList[i] = Kit.new("Frame", {
			Size = UDim2.fromOffset(8, 8),
			LayoutOrder = i,
			Corner = 1,
			Theme = { BackgroundColor3 = "line" },
			Parent = dots,
		})
	end

	local track = Kit.new("Frame", {
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 6),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
		Parent = root,
	})
	local bar = Kit.new("Frame", {
		Name = "Timer",
		Size = UDim2.fromScale(1, 1),
		Corner = 1,
		Theme = { BackgroundColor3 = "ink" },
		Parent = track,
	})

	-- Flag area: between the timer and the status line above the answers.
	local area = Kit.group({
		Position = UDim2.fromOffset(2, 42),
		Size = UDim2.new(1, -4, 1, -(42 + 28 + 124)),
		Parent = root,
	})
	local holder = Kit.new("Frame", {
		Name = kind.noun .. "Holder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = area,
	})
	local ratio = Kit.new("UIAspectRatioConstraint", { AspectRatio = 1.5, Parent = holder })
	if kind.flag then
		Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "line" }, Parent = holder })
	end
	local cloth = Kit.new("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = holder,
	})

	local status = Kit.group({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -128),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = root,
	}, { Kit.stack("x", 6, Enum.HorizontalAlignment.Center) })
	local marker = Kit.new("Frame", {
		Name = "OpponentMarker",
		Size = UDim2.fromOffset(10, 10),
		Corner = 1,
		Visible = false,
		Theme = { BackgroundColor3 = "opp" },
		Parent = status,
	})
	local note = Kit.text("", 13, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 18),
		LayoutOrder = 1,
		Theme = { TextColor3 = "quiet" },
		Parent = status,
	})

	local grid = Kit.group({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 124),
		Parent = root,
	})
	local choices: { Choice } = {}

	local function choose(i: number)
		if not active or picked ~= 0 or state.phase ~= "ask" or state.done then
			return
		end
		picked = i
		Sound.play("tap")
		local chosen = choices[i]
		Theme.glide(chosen.button, { BackgroundColor3 = "youSoft" }, 0.1)
		markChoice(chosen.stroke, true)
		Motion.pop(chosen.button, 0.94, 0.2)
		for j, other in choices do
			if j ~= i then
				Motion.to(other.label, 0.15, { TextTransparency = 0.5 })
			end
		end
		note.Text = "Locked in"
		ctx.act({ round = state.round, choice = i })
	end

	for i = 1, 4 do
		local column, row = (i - 1) % 2, (i - 1) // 2
		local slot = Kit.group({
			Position = UDim2.new(column / 2, column * 4, 0, row * 64),
			Size = UDim2.new(0.5, -4, 0, 60),
			Parent = grid,
		})
		local button = Kit.new("TextButton", {
			Name = "Choice" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Corner = Theme.Corner.key,
			Theme = { BackgroundColor3 = "card" },
			Parent = slot,
		})
		local stroke = Kit.key(button)
		Motion.press(button)
		local label = Kit.text("", 17, {
			Position = UDim2.fromOffset(22, 0),
			Size = UDim2.new(1, -44, 1, 0), -- clear of the tick, and still centred
			TextWrapped = true,
			FontFace = Theme.Title,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = button,
		})
		local mark = Kit.group({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(20, 20),
			Parent = button,
		})
		local dot = Kit.new("Frame", {
			Name = "OpponentChoice",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -7, 0, 7),
			Size = UDim2.fromOffset(10, 10),
			Corner = 1,
			Visible = false,
			Theme = { BackgroundColor3 = "opp" },
			Parent = button,
		})
		Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "card" }, Parent = dot })
		choices[i] = { button = button, label = label, stroke = stroke, icon = mark, dot = dot }
		button.Activated:Connect(function()
			choose(i)
		end)
	end

	local function floatPoints(at: GuiObject, gain: number, token: Theme.Token, side: number)
		local text = Kit.text("+" .. gain, 20, {
			Name = "Points",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(side, 0, 0, 2),
			Size = UDim2.fromOffset(60, 26),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 5,
			Theme = { TextColor3 = token },
			Parent = at,
		})
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "card" }, Parent = text })
		Motion.to(text, 1.1, { Position = UDim2.new(side, 0, 0, -30) }, Enum.EasingStyle.Sine)
		task.delay(0.8, function()
			if text.Parent then
				Motion.to(text, 0.4, { TextTransparency = 1 })
				task.wait(0.4)
				text:Destroy()
			end
		end)
	end

	local function newRound(animate: boolean)
		shownRound = state.round
		picked = 0
		cloth:ClearAllChildren()
		local drawn, shape = kind.show(cloth, state)
		ratio.AspectRatio = shape
		cloth.Size = UDim2.fromScale(1, 1)
		local full = holder.AbsoluteSize
		if animate and not Motion.reduced() and full.X > 0 then
			-- Unfurl from the hoist: the cloth widens while the drawing stays put.
			drawn.Size = UDim2.fromOffset(shape * full.Y, full.Y)
			cloth.Size = UDim2.fromScale(0, 1)
			local tween = Motion.to(cloth, 0.45, { Size = UDim2.fromScale(1, 1) })
			tween.Completed:Once(function()
				if drawn.Parent then
					drawn.Size = UDim2.fromScale(1, 1)
				end
			end)
		end
		for i, choice in choices do
			choice.label.Text = state.choices[i]
			if kind.answerSize then
				choice.label.TextSize = kind.answerSize(state.choices[i])
			end
			choice.label.TextTransparency = 0
			markChoice(choice.stroke, false)
			choice.dot.Visible = false
			choice.icon:ClearAllChildren()
			Theme.bind(choice.label, { TextColor3 = "text" })
			Theme.bind(choice.button, { BackgroundColor3 = "card" })
		end
		-- With nobody to wait for, the line under the flag keeps count instead.
		note.Text = if solo then `{kind.noun} {state.round} of {state.rounds}` else ""
	end

	local function showReveal(animate: boolean)
		revealed = state.round
		local answer, picks, gains = state.reveal.answer, state.reveal.picks, state.reveal.gains
		local mine, theirs = picks[ctx.seat], picks[3 - ctx.seat]
		for i, choice in choices do
			choice.icon:ClearAllChildren()
			markChoice(choice.stroke, i == mine)
			choice.dot.Visible = i == theirs
			local token: Theme.Token? = if i == answer then "good" elseif i == mine then "bad" else nil
			-- Tweened, not set, to replace the fade that a just-made pick may still be running.
			Motion.to(choice.label, 0.1, { TextTransparency = if token then 0 else 0.55 })
			if token then
				Theme.glide(choice.button, { BackgroundColor3 = token }, 0.15)
				Theme.bind(choice.label, { TextColor3 = "onColor" })
				icon(choice.icon, if token == "good" then "tick" else "cross")
			end
		end
		note.Text = if mine == answer then "Correct" elseif mine == 0 then "Time's up" else "Not quite"
		if solo and mine == answer then
			local run = 0
			while state.marks[state.round - run] do
				run += 1
			end
			if run > 1 then
				note.Text = `Correct · {run} in a row`
			end
		end
		if kind.named then
			note.Text ..= " · " .. state.choices[answer]
		end
		if kind.revealed then
			kind.revealed(cloth, state)
		end
		if not animate then
			return
		end
		Motion.pulse(choices[answer].button, 1, 1.05)
		if mine ~= 0 and mine ~= answer then
			Motion.shake(choices[mine].button)
		end
		Sound.play(if mine == answer then "good" else "bad")
		if gains[ctx.seat] > 0 then
			floatPoints(choices[answer].button, gains[ctx.seat], "you", if solo then 0.5 else 0.3)
		end
		if gains[3 - ctx.seat] > 0 then
			floatPoints(choices[answer].button, gains[3 - ctx.seat], "opp", 0.7)
		end
	end

	local function render(animate: boolean)
		if state.round ~= shownRound then
			newRound(animate)
		end
		if picked == 0 and state.pick ~= 0 then
			picked = state.pick
			markChoice(choices[picked].stroke, true)
			Theme.bind(choices[picked].button, { BackgroundColor3 = "youSoft" })
		end
		marker.Visible = state.opponentPicked and state.phase == "ask"
		if state.phase == "ask" then
			if marker.Visible then
				note.Text = if picked ~= 0 then "Both locked in" else "Opponent has answered"
			end
		elseif state.reveal and revealed ~= state.round then
			showReveal(animate)
		end
		for i, dot in dotList do
			local right = state.marks[i]
			local token: Theme.Token = if right == nil
				then (if i == state.round then "ink" else "line")
				else (if right then "good" else "bad")
			Theme.glide(dot, { BackgroundColor3 = token })
			Motion.to(dot, 0.2, { Size = UDim2.fromOffset(if i == state.round then 18 else 8, 8) })
		end
	end

	render(true)

	local warned = false
	maid:add(RunService.Heartbeat:Connect(function()
		if state.phase ~= "ask" then
			return
		end
		local left = math.clamp(1 - (ctx.now() - state.phaseAt) / (kind.ask or Rules.ASK), 0, 1)
		bar.Size = UDim2.fromScale(left, 1)
		local low = left < 0.25
		if low ~= warned then
			warned = low
			Theme.glide(bar, { BackgroundColor3 = if low then "near" else "ink" })
		end
	end))

	Keys.bind(maid, KEYS, function(code)
		choose(((table.find(KEYS, code) :: number) - 1) % 4 + 1)
	end)

	return {
		update = function(newState: any, events: { Types.Event })
			state = newState
			for _, event in events do
				if event.kind == "resync" then
					shownRound, revealed = 0, 0
					render(false)
					return
				end
			end
			render(true)
		end,
		setTurn = function(value: boolean)
			active = value
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return View
