--!strict
-- Higher or Lower: the thing with its number, the thing without, and two keys.
-- Everything is drawn from state; the same instances serve every round.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.HigherLower.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local NAMES = { "Higher", "Lower" }
local KEYS = { Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.One, Enum.KeyCode.Two }

local View = {}

type Card = { frame: Frame, name: TextLabel, value: TextLabel, caption: TextLabel }
type Choice = {
	button: TextButton,
	label: TextLabel,
	stroke: UIStroke,
	arrow: { Frame },
	dot: Frame,
}

local function line(parent: Instance, y: number, height: number, size: number, order: string): TextLabel
	return Kit.text("", size, {
		Name = order,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, y, 0),
		Size = UDim2.new(1, -20, height, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = parent,
	})
end

-- Name, number and what the number is, in thirds of whatever height there is.
local function card(parent: Instance, name: string): Card
	local frame = Kit.new("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 0.5, -4),
		Corner = Theme.Corner.key,
		Theme = { BackgroundColor3 = "card" },
		Parent = parent,
	})
	Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "edge" }, Parent = frame })
	-- Kept together in the middle of a tall card.
	local words = Kit.group({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = frame,
	}, { Kit.new("UISizeConstraint", { MaxSize = Vector2.new(math.huge, 128) }) })
	local title = line(words, 0.2, 0.28, 17, "Name")
	title.FontFace = Theme.Title
	local value = line(words, 0.53, 0.4, 28, "Value")
	value.FontFace = Theme.Bold
	local caption = line(words, 0.84, 0.2, 13, "Caption")
	Theme.bind(caption, { TextColor3 = "quiet" })
	return { frame = frame, name = title, value = value, caption = caption }
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local state: any = ctx.state
	local active = false
	local shownRound = 0
	local revealed = 0
	local picked = 0
	local solo: boolean = state.solo == true

	local root = maid:add(Kit.group({ Name = "HigherLower", Parent = ctx.parent }))

	local dots = Kit.group({ Size = UDim2.new(1, 0, 0, 8), Parent = root }, {
		Kit.stack("x", if state.rounds > 10 then 4 else 6, Enum.HorizontalAlignment.Center),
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
		Position = UDim2.fromOffset(0, 16),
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

	local heading = Kit.text("", 15, {
		Name = "Category",
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 0, 20),
		FontFace = Theme.Title,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = root,
	})

	-- The two cards share what is left between the heading and the keys.
	local area = Kit.group({
		Position = UDim2.fromOffset(2, 54),
		Size = UDim2.new(1, -4, 1, -(54 + 28 + 62)),
		Parent = root,
	})
	local known = card(area, "Known")
	local hidden = card(area, "Hidden")
	hidden.frame.Position = UDim2.new(0, 0, 0.5, 4)
	known.frame.ZIndex = 2

	local status = Kit.group({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -64),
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
		Name = "Note",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 18),
		LayoutOrder = 1,
		Theme = { TextColor3 = "quiet" },
		Parent = status,
	})
	if solo then
		marker:Destroy()
	end

	local choices: { Choice } = {}

	local function paint(choice: Choice, fill: Theme.Token, ink: Theme.Token)
		Theme.glide(choice.button, { BackgroundColor3 = fill }, 0.1)
		Theme.bind(choice.label, { TextColor3 = ink })
		for _, part in choice.arrow do
			Theme.bind(part, { BackgroundColor3 = ink })
		end
	end

	local function choose(i: number)
		if not active or picked ~= 0 or state.phase ~= "ask" or state.done then
			return
		end
		picked = i
		Sound.play("tap")
		paint(choices[i], "youSoft", "text")
		Theme.bind(choices[i].stroke, { Color = "you" })
		choices[i].stroke.Thickness = 3
		Motion.pop(choices[i].button, 0.94, 0.2)
		choices[3 - i].label.TextTransparency = 0.5
		note.Text = "Locked in"
		ctx.act({ round = state.round, choice = i })
	end

	for i = 1, 2 do
		local slot = Kit.group({
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new((i - 1) / 2, (i - 1) * 4, 1, -2),
			Size = UDim2.new(0.5, -4, 0, 58),
			Parent = root,
		})
		local button = Kit.new("TextButton", {
			Name = NAMES[i],
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Corner = Theme.Corner.key,
			Theme = { BackgroundColor3 = "card" },
			Parent = slot,
		})
		local stroke = Kit.key(button)
		Motion.press(button)
		-- An arrowhead of two bars and a stem, pointing up or down.
		local arrow: { Frame } = {}
		local up = i == 1
		for j, part in
			{
				{ -5, if up then -4 else 4, 14, if up then -45 else 45 },
				{ 5, if up then -4 else 4, 14, if up then 45 else -45 },
				{ 0, 0, 18, 90 },
			}
		do
			arrow[j] = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, -40 + part[1], 0.5, part[2]),
				Size = UDim2.fromOffset(part[3], 3),
				Rotation = part[4],
				Corner = 1,
				Theme = { BackgroundColor3 = "text" },
				Parent = button,
			})
		end
		local label = Kit.text(NAMES[i], 18, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 12, 0.5, 0),
			Size = UDim2.fromOffset(70, 24),
			FontFace = Theme.Title,
			TextXAlignment = Enum.TextXAlignment.Center,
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
		if solo then
			dot:Destroy()
		end
		choices[i] = { button = button, label = label, stroke = stroke, arrow = arrow, dot = dot }
		button.Activated:Connect(function()
			choose(i)
		end)
	end

	-- One label each for the points, used again every round.
	local function points(token: Theme.Token): TextLabel
		local text = Kit.text("", 20, {
			Name = "Points",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(60, 26),
			TextXAlignment = Enum.TextXAlignment.Center,
			Visible = false,
			ZIndex = 5,
			Theme = { TextColor3 = token },
			Parent = hidden.frame,
		})
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "card" }, Parent = text })
		return text
	end
	local gained = { points("you"), points("opp") }

	local function float(text: TextLabel, gain: number, side: number)
		text.Text = "+" .. gain
		text.Position = UDim2.fromScale(side, 0.6)
		text.Visible = gain > 0
		Motion.to(text, 1.1, { Position = UDim2.fromScale(side, 0.4) }, Enum.EasingStyle.Sine)
	end

	local function newRound(animate: boolean)
		local slide = animate and state.round == shownRound + 1 and known.caption.Text == state.caption
		-- The same run carries the hidden one up to be the one to beat.
		slide = slide and hidden.name.Text == state.from.name
		shownRound = state.round
		picked = 0
		heading.Text = state.title .. ": higher or lower?"
		known.name.Text = state.from.name
		known.value.Text = state.from.text
		known.caption.Text = state.caption
		hidden.name.Text = state.to.name
		hidden.value.Text = "?"
		hidden.caption.Text = state.caption
		Theme.bind(hidden.value, { TextColor3 = "quiet" })
		if slide and not Motion.reduced() then
			known.frame.Position = hidden.frame.Position
			Motion.to(known.frame, 0.35, { Position = UDim2.new() })
		else
			known.frame.Position = UDim2.new()
		end
		for _, choice in choices do
			choice.label.TextTransparency = 0
			paint(choice, "card", "text")
			Theme.bind(choice.stroke, { Color = "edge" })
			choice.stroke.Thickness = 1.5
			if not solo then
				choice.dot.Visible = false
			end
		end
		for _, text in gained do
			text.Visible = false
		end
		note.Text = if solo then `Question {state.round} of {state.rounds}` else ""
	end

	local function showReveal(animate: boolean)
		revealed = state.round
		local answer, picks, gains = state.reveal.answer, state.reveal.picks, state.reveal.gains
		local mine, theirs = picks[ctx.seat], picks[3 - ctx.seat]
		hidden.value.Text = state.reveal.text
		Theme.bind(hidden.value, { TextColor3 = "text" })
		for i, choice in choices do
			local token: Theme.Token? = if i == answer then "good" elseif i == mine then "bad" else nil
			paint(choice, token or "card", if token then "onColor" else "text")
			choice.label.TextTransparency = if token then 0 else 0.55
			-- Your outline stays on your key, right or wrong.
			Theme.bind(choice.stroke, { Color = if i == mine then "you" else "edge" })
			choice.stroke.Thickness = if i == mine then 3 else 1.5
			if not solo then
				choice.dot.Visible = i == theirs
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
		note.Text ..= " · " .. NAMES[answer]
		if not animate then
			return
		end
		Sound.play(if mine == answer then "good" else "bad")
		Motion.pop(hidden.value, 0.7, 0.25)
		-- Beside the number: yours on the left, theirs on the right.
		float(gained[1], gains[ctx.seat], 0.12)
		if not solo then
			float(gained[2], gains[3 - ctx.seat], 0.88)
		end
	end

	local function render(animate: boolean)
		if state.round ~= shownRound then
			newRound(animate)
		end
		if picked == 0 and state.pick ~= 0 then
			picked = state.pick
			paint(choices[picked], "youSoft", "text")
			Theme.bind(choices[picked].stroke, { Color = "you" })
			choices[picked].stroke.Thickness = 3
		end
		if not solo then
			marker.Visible = state.opponentPicked and state.phase == "ask"
			if marker.Visible then
				note.Text = if picked ~= 0 then "Both locked in" else "Opponent has answered"
			end
		end
		if state.phase == "reveal" and state.reveal and revealed ~= state.round then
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
		local left = math.clamp(1 - (ctx.now() - state.phaseAt) / Rules.ASK, 0, 1)
		bar.Size = UDim2.fromScale(left, 1)
		local low = left < 0.25
		if low ~= warned then
			warned = low
			Theme.glide(bar, { BackgroundColor3 = if low then "near" else "ink" })
		end
	end))

	Keys.bind(maid, KEYS, function(code)
		choose(((table.find(KEYS, code) :: number) - 1) % 2 + 1)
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
