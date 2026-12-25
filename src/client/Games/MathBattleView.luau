--!strict
-- Math Battle: a big sum, a number pad and a tug-of-war between the two scores.
-- An entry that equals the answer goes in by itself (so a right answer needs no
-- extra tap and typos can be deleted); anything else is sent with the tick or Enter.
-- In practice a score and a run of right answers stand where the rope was.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.MathBattle.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

-- A little over the server's limits, so that uneven delivery does not get a move refused.
local SEND_GAP = Rules.MIN_GAP + 0.05
local LOCK = Rules.LOCKOUT + 0.1
local SLIDE = 0.16

local DIGIT_KEYS: { [Enum.KeyCode]: number } = {}
for digit, name in { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" } do
	DIGIT_KEYS[(Enum.KeyCode :: any)[name]] = digit
	DIGIT_KEYS[(Enum.KeyCode :: any)["Keypad" .. name]] = digit
end
DIGIT_KEYS[Enum.KeyCode.Zero] = 0
DIGIT_KEYS[Enum.KeyCode.KeypadZero] = 0

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local me, them = ctx.seat, 3 - ctx.seat
	local state: any = ctx.state

	local active = false
	local entry = ""
	local shown: number = state.index -- the question I am on, ahead of the server by `pending`
	local onCard = 0 -- the question drawn on the card
	local questions: { [number]: Rules.Question } = {}
	local pending: { { index: number, right: boolean } } = {}
	local lockedUntil = 0
	local nextSend = 0
	local generation = 0 -- bumps to drop delayed work after a resync
	local split = 0.5

	local root = maid:add(Kit.group({ Name = "MathBattle", Parent = ctx.parent }))

	-- Tug of war: the knot moves towards whoever is behind.
	local rope = Kit.new("Frame", {
		Name = "Rope",
		Size = UDim2.new(1, -20, 0, 12),
		Position = UDim2.fromOffset(10, 6),
		Corner = 1,
		Theme = { BackgroundColor3 = "opp" },
		Parent = root,
	})
	local mineFill = Kit.new("Frame", {
		Size = UDim2.fromScale(0.5, 1),
		Corner = 1,
		Theme = { BackgroundColor3 = "you" },
		Parent = rope,
	})
	local knot = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(20, 20),
		Corner = 1,
		ZIndex = 2,
		Theme = { BackgroundColor3 = "card" },
		Parent = rope,
	})
	Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "ink" }, Parent = knot })

	local solo: boolean = state.solo == true
	rope.Visible = not solo

	-- A caption with its number beside it, hard against one side.
	local function stat(name: string, right: boolean): TextLabel
		local group = Kit.group({
			Name = name .. "Stat",
			AnchorPoint = Vector2.new(if right then 1 else 0, 0),
			Position = UDim2.new(if right then 1 else 0, if right then -8 else 8, 0, 0),
			Size = UDim2.fromOffset(110, 28),
			Visible = solo,
			Parent = root,
		}, {
			Kit.stack(
				"x",
				6,
				if right then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
			),
		})
		Kit.text(name, 13, {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 18),
			LayoutOrder = 1,
			Theme = { TextColor3 = "quiet" },
			Parent = group,
		})
		return Kit.text("0", 20, {
			Name = name,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 26),
			LayoutOrder = 2,
			Parent = group,
		})
	end
	local scoreText = stat("Score", false)
	local streakText = stat("Streak", true)
	-- Five dots fill with the run, and turn gold once it is a good one.
	local dots = Kit.group({
		Name = "Run",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 9),
		Size = UDim2.fromOffset(80, 10),
		Visible = solo,
		Parent = root,
	})
	local pips: { Frame } = {}
	for i = 1, 5 do
		pips[i] = Kit.new("Frame", {
			Position = UDim2.fromOffset((i - 1) * 17 + 1, 0),
			Size = UDim2.fromOffset(10, 10),
			Corner = 1,
			Theme = { BackgroundColor3 = "line" },
			Parent = dots,
		})
	end

	local card = Kit.new("Frame", {
		Name = "Card",
		ClipsDescendants = true,
		Corner = 18,
		Theme = { BackgroundColor3 = "card" },
		Parent = root,
	})
	Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "line" }, Parent = card })

	local box = Kit.new("Frame", {
		Name = "Entry",
		AnchorPoint = Vector2.new(0.5, 0),
		Corner = 14,
		Theme = { BackgroundColor3 = "well" },
		Parent = root,
	})
	local typed = Kit.text("?", 28, {
		Name = "Typed",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = box,
	})

	local pad = Kit.group({ Name = "Pad", AnchorPoint = Vector2.new(0.5, 1), Parent = root })
	local keys: { TextButton } = {}

	local function showEntry()
		typed.Text = if entry == "" then "?" else entry
		Theme.bind(typed, { TextColor3 = if entry == "" then "quiet" else "text" })
		Theme.bind(box, { BackgroundColor3 = "well" })
	end

	local function setLit(lit: boolean)
		for _, key in keys do
			Motion.to(key, 0.12, { TextTransparency = if lit then 0 else 0.6 })
		end
	end

	local function sum(text: string): TextLabel
		return Kit.text(text, 44, {
			Name = "Question",
			Size = UDim2.fromScale(1, 1),
			TextSize = if card.Size.Y.Offset < 60
				then 28
				else math.clamp(math.floor(card.Size.Y.Offset * 0.42), 40, 68),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = card,
		})
	end

	-- Draws question `shown`, the old one leaving upwards.
	local function showQuestion(animate: boolean)
		local q = questions[shown]
		if not q then
			return -- the update that brings it is on its way
		end
		onCard = shown
		for _, child in card:GetChildren() do
			if child:IsA("TextLabel") then
				if animate then
					child.Name = "Leaving"
					Motion.to(child, SLIDE, { Position = UDim2.fromScale(0, -0.6), TextTransparency = 1 })
					task.delay(SLIDE, child.Destroy, child)
				else
					child:Destroy()
				end
			end
		end
		local label = sum(Rules.text(q))
		if animate then
			label.Position = UDim2.fromScale(0, 0.6)
			label.TextTransparency = 1
			Motion.to(label, SLIDE, { Position = UDim2.new(), TextTransparency = 0 })
		end
	end

	local function drawScores(animate: boolean)
		local mine = state.score[me]
		local run = state.streak or 0
		for _, answer in pending do
			mine = math.max(0, mine + (if answer.right then 1 else -1))
			run = if answer.right then run + 1 else 0
		end
		if solo then
			if animate and scoreText.Text ~= tostring(mine) then
				Motion.pulse(scoreText, 1, 1.2)
			end
			scoreText.Text = tostring(mine)
			streakText.Text = tostring(run)
			for i, pip in pips do
				local token: Theme.Token = if run >= 5 then "near" elseif i <= run then "good" else "line"
				Theme.bind(pip, { BackgroundColor3 = token })
			end
			return
		end
		local target = 0.5 + math.clamp((mine - state.score[them]) / 16, -0.42, 0.42)
		if target == split and animate then
			return
		end
		split = target
		local seconds = if animate then 0.3 else 0
		Motion.to(mineFill, seconds, { Size = UDim2.fromScale(split, 1) }, Enum.EasingStyle.Back)
		Motion.to(knot, seconds, { Position = UDim2.fromScale(split, 0.5) }, Enum.EasingStyle.Back)
		if animate then
			Motion.pulse(knot, 1, 1.3)
		end
	end

	local function submit()
		if not active or entry == "" or ctx.now() < lockedUntil or onCard ~= shown then
			return
		end
		local q = questions[shown]
		local answer = tonumber(entry) :: number
		local right = answer == Rules.solve(q)
		local index = shown
		local born = generation

		local now = ctx.now()
		local sendAt = math.max(now, nextSend)
		nextSend = sendAt + (if right then SEND_GAP else LOCK)
		local function send()
			if born == generation then
				ctx.act({ index = index, answer = answer })
			end
		end
		if sendAt > now then
			task.delay(sendAt - now, send)
		else
			send()
		end

		table.insert(pending, { index = index, right = right })
		shown += 1
		entry = ""
		drawScores(true)

		if right then
			Sound.play("good")
			showEntry()
			Theme.bind(box, { BackgroundColor3 = "good" })
			Theme.glide(box, { BackgroundColor3 = "well" }, 0.35)
			showQuestion(true)
		else
			-- Show what it should have been while the lockout runs.
			Sound.play("bad")
			lockedUntil = sendAt + LOCK
			typed.Text = `{answer} is wrong: {Rules.solve(q)}`
			Theme.bind(typed, { TextColor3 = "onColor" })
			Theme.bind(box, { BackgroundColor3 = "bad" })
			Motion.shake(card)
			Motion.shake(box)
			setLit(false)
			task.delay(lockedUntil - now, function()
				if born == generation then
					showEntry()
					showQuestion(true)
					setLit(active)
				end
			end)
		end
	end

	local function press(key: string | number)
		if not active or ctx.now() < lockedUntil or onCard ~= shown then
			return
		end
		if key == "enter" then
			submit()
			return
		elseif key == "delete" then
			entry = string.sub(entry, 1, -2)
		elseif type(key) == "number" then
			if #entry >= 3 then
				return
			end
			entry = if entry == "0" then tostring(key) else entry .. key
		end
		Sound.play("tap")
		showEntry()
		if entry ~= "" and tonumber(entry) == Rules.solve(questions[shown]) then
			submit()
		end
	end

	local layout: { string | number } = { 1, 2, 3, 4, 5, 6, 7, 8, 9, "delete", 0, "enter" }
	for i, value in layout do
		local column, row = (i - 1) % 3, (i - 1) // 3
		local key = Kit.new("TextButton", {
			Name = if type(value) == "number"
				then "Key" .. value
				elseif value == "enter" then "Enter"
				else "Delete",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new((column + 0.5) / 3, 0, (row + 0.5) / 4, 0),
			Size = UDim2.new(1 / 3, -8, 1 / 4, -8),
			Text = if type(value) == "number" then tostring(value) elseif value == "delete" then "←" else "",
			TextSize = 26,
			FontFace = Theme.Title,
			Corner = Theme.Corner.key,
			Theme = if value == "enter"
				then { BackgroundColor3 = "ink", TextColor3 = "onInk" }
				else { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = pad,
		})
		if value == "enter" then
			for _, stroke in { { -8, 3, 12, 45 }, { 4, -1, 22, -50 } } do
				Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, stroke[1], 0.5, stroke[2]),
					Size = UDim2.fromOffset(stroke[3], 4),
					Rotation = stroke[4],
					Corner = 1,
					Theme = { BackgroundColor3 = "onInk" },
					Parent = key,
				})
			end
		end
		Kit.key(key)
		Motion.press(key)
		key.Activated:Connect(function()
			press(value)
		end)
		table.insert(keys, key)
	end

	-- Keys want to be at least 56 px tall; the sum gets whatever is left.
	local function arrange()
		local width, height = root.AbsoluteSize.X, root.AbsoluteSize.Y
		if width <= 0 or height <= 0 then
			return
		end
		-- on a tall wide screen the sum and the pad grow with it
		local roomy = width >= 560 and height > 500
		local padHeight = math.clamp(math.floor(height * 0.6), 200, if roomy then 360 else 288)
		if height < 330 then
			-- the smallest phones: the sum and the answer share a row
			local half = (width - 8) // 2
			local padTop = 34 + 48 + 6
			card.Position = UDim2.fromOffset(2, 34)
			card.Size = UDim2.fromOffset(half, 48)
			box.Position = UDim2.fromOffset(width - 2 - half // 2, 34)
			box.Size = UDim2.fromOffset(half, 48)
			pad.Position = UDim2.new(0.5, 0, 1, 0)
			pad.Size = UDim2.fromOffset(math.min(width, 384), height - padTop)
			for _, child in card:GetChildren() do
				if child:IsA("TextLabel") then
					child.TextSize = 28
				end
			end
			return
		end
		local top = 34
		local boxHeight = 48
		local cardHeight =
			math.clamp(height - padHeight - boxHeight - top - 14, 60, if roomy then 280 else 220)
		local spare = math.max(0, height - (top + cardHeight + 8 + boxHeight + 6 + padHeight))
		card.Position = UDim2.fromOffset(2, top + spare // 2)
		card.Size = UDim2.new(1, -4, 0, cardHeight)
		box.Position = UDim2.new(0.5, 0, 0, top + spare // 2 + cardHeight + 8)
		box.Size = UDim2.fromOffset(math.min(width - 8, 260), boxHeight)
		pad.Position = UDim2.new(0.5, 0, 1, 0)
		pad.Size = UDim2.fromOffset(math.min(width, if roomy then 480 else 384), padHeight)
		for _, child in card:GetChildren() do
			if child:IsA("TextLabel") then
				child.TextSize = math.clamp(math.floor(cardHeight * 0.42), 40, 68)
			end
		end
	end

	local function take(newState: any)
		state = newState
		questions[state.index] = state.question
		questions[state.index + 1] = state.next
		while pending[1] and pending[1].index < state.index do
			table.remove(pending, 1)
		end
		shown = math.max(shown, state.index)
	end

	local function reset(newState: any)
		generation += 1
		table.clear(pending)
		table.clear(questions)
		shown = newState.index
		entry = ""
		nextSend = 0
		take(newState)
		lockedUntil = state.lockedUntil + (if state.lockedUntil > 0 then 0.1 else 0)
		showEntry()
		showQuestion(false)
		drawScores(false)
		local wait = lockedUntil - ctx.now()
		setLit(active and wait <= 0)
		if wait > 0 then
			local born = generation
			task.delay(wait, function()
				if born == generation then
					setLit(active)
				end
			end)
		end
	end

	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange))
	arrange()
	reset(state)

	local typing = { Enum.KeyCode.Backspace, Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter }
	for code in DIGIT_KEYS do
		table.insert(typing, code)
	end
	Keys.bind(maid, typing, function(code)
		local digit = DIGIT_KEYS[code]
		press(if digit then digit elseif code == Enum.KeyCode.Backspace then "delete" else "enter")
	end)
	maid:add(function()
		generation += 1
	end)

	return {
		update = function(newState: any, events: { Types.Event })
			for _, event in events do
				if event.kind == "resync" then
					reset(newState)
					return
				end
			end
			take(newState)
			drawScores(true)
			-- Catch up if the card was waiting for this question (not during a wrong-answer pause).
			if onCard ~= shown and ctx.now() >= lockedUntil then
				showQuestion(true)
			end
		end,
		setTurn = function(value: boolean)
			active = value
			setLit(value and ctx.now() >= lockedUntil)
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
