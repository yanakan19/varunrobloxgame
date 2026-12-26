--!strict
-- 21 Race: their hand on top, the round in the middle, yours below, then Draw and
-- Stop. Cards are white, a rank and one of four shapes; their first is face down.
-- Points are shown by the player bars, the clock by the match's pill.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.TwentyOne.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local SIDE_BUTTONS = 200 -- Draw and Stop beside the table on a wide screen

-- A playing card is white in both themes, like the real thing.
local PAPER = Color3.fromHex("FFFDF6")
local INK = { circle = "1D5CC0", square = "1D5CC0", triangle = "C9382C", hexagon = "C9382C" }
local FILL = { circle = "2F7BEA", square = "2F7BEA", triangle = "F0574A", hexagon = "F0574A" }
local BACK = Color3.fromHex("6D45D8")
local BACK_LINE = Color3.fromHex("CDBBFF")

local View = {}

type Card = { holder: Frame, face: Frame, value: number, gold: boolean }
type Side = {
	mine: boolean,
	head: Frame,
	total: TextLabel,
	note: TextLabel,
	row: Frame,
	cards: { Card },
}

-- Cards. The shapes are smooth: a round frame, a rounded square, a triangle
-- from the font, and three turned bars that make a hexagon.
local function mark(kind: string, size: number, at: Vector2, turn: number, parent: Instance)
	local colour = Color3.fromHex(FILL[kind])
	local props: Kit.Props = {
		Name = "Shape",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(at.X, at.Y),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = colour,
		ZIndex = 2,
		Parent = parent,
	}
	if kind == "circle" then
		props.Corner = 1
		Kit.new("Frame", props)
	elseif kind == "square" then
		props.Corner = math.max(1, math.floor(size * 0.18))
		props.Size = UDim2.fromOffset(size * 0.9, size * 0.9)
		Kit.new("Frame", props)
	elseif kind == "triangle" then
		props.BackgroundColor3 = nil
		props.Size = UDim2.fromOffset(size * 1.4, size * 1.4)
		props.Text = "▲"
		props.TextSize = math.floor(size * 1.25)
		props.TextColor3 = colour
		props.Rotation = turn
		Kit.new("TextLabel", props)
	else
		for _, angle in { 0, 60, 120 } do
			local bar = table.clone(props)
			bar.Size = UDim2.fromOffset(math.round(size * 0.55), math.round(size * 0.95))
			bar.Rotation = angle
			Kit.new("Frame", bar)
		end
	end
end

-- The back of a card, on an empty face `cardW` wide. `gold`: the Shop's design.
function View.back(face: Frame, cardW: number, gold: boolean?)
	face.BackgroundColor3 = if gold then Color3.fromHex("14285E") else BACK
	local line = if gold then Color3.fromHex("FFD24A") else BACK_LINE
	local inset = Kit.group({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -cardW // 4, 1, -cardW // 4),
		Parent = face,
	}, { Kit.new("UICorner", { CornerRadius = UDim.new(0, cardW // 12) }) })
	Kit.new("UIStroke", { Thickness = 2, Color = line, Parent = inset })
	if gold then
		for _, size in { 0.42, 0.22 } do
			local diamond = Kit.new("Frame", {
				Name = "Diamond",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(cardW * size, cardW * size),
				Rotation = 45,
				BackgroundColor3 = if size > 0.3 then line else face.BackgroundColor3,
				ZIndex = 2,
				Parent = face,
			})
			diamond.BorderSizePixel = 0
		end
		return
	end
	mark("circle", cardW // 4, Vector2.new(0.36, 0.5), 0, face)
	mark("triangle", cardW // 4, Vector2.new(0.66, 0.5), 0, face)
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local me: number = ctx.seat
	local state: any = ctx.state
	local active = false
	local pending: number? = nil -- cards held when a move was sent, until it shows
	local cardW, cardH = 60, 86
	local against: string = (ctx :: any).opponent or "Them"
	local cpu: boolean = (ctx :: any).cpu == true

	local root = maid:add(Kit.group({ Name = "TwentyOne", ClipsDescendants = true, Parent = ctx.parent }))
	local board = Kit.new("Frame", {
		Name = "Table",
		Corner = 20,
		Theme = { BackgroundColor3 = "well" },
		Parent = root,
	})
	Kit.outline(board)

	local function side(mine: boolean): Side
		local head = Kit.group({ Name = if mine then "MyHead" else "TheirHead", Parent = board }, {
			Kit.stack("x", 12, Enum.HorizontalAlignment.Center),
		})
		local function word(name: string, text: string, size: number, order: number, token: Theme.Token)
			return Kit.text(text, size, {
				Name = name,
				Size = UDim2.new(0, 0, 1, 0),
				AutomaticSize = Enum.AutomaticSize.X,
				TextTruncate = Enum.TextTruncate.None,
				FontFace = Theme.Title,
				LayoutOrder = order,
				Theme = { TextColor3 = token },
				Parent = head,
			})
		end
		word("Who", if mine then "You" else against, 20, 1, if mine then "you" else "opp")
		local total = word("Total", "", 28, 2, "text")
		local note = word("Note", "", 14, 3, "quiet")
		local row = Kit.group({ Name = if mine then "MyCards" else "TheirCards", Parent = board })
		return { mine = mine, head = head, total = total, note = note, row = row, cards = {} }
	end
	local theirs, mine = side(false), side(true)

	local middle = Kit.group({ Name = "Middle", Parent = board })
	local function line(name: string, size: number): TextLabel
		return Kit.text("", size, {
			Name = name,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = middle,
		})
	end
	local banner = Kit.new("Frame", {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Corner = 16,
		Visible = false,
		Theme = { BackgroundColor3 = "accent" },
		Parent = middle,
	})
	local status = line("Status", 20)
	status.ZIndex = 2
	status.FontFace = Theme.Title
	local rule = line("Rule", 14)
	rule.ZIndex = 2

	local controls = Kit.group({ Name = "Controls", Parent = root })
	local draw: () -> ()
	local stop: () -> ()
	local drawButton = Kit.button("Draw", "main", function()
		draw()
	end, { Name = "Draw", Parent = controls })
	local stopButton = Kit.button("Stop", "plain", function()
		stop()
	end, { Name = "Stop", Parent = controls })

	local function open(): boolean
		return active and pending == nil and state.phase == "play" and not state.stopped and not state.done
	end

	local function buttons()
		local can = open()
		for _, button in { drawButton, stopButton } do
			button.Active = can
			button.BackgroundTransparency = if can then 0 else 0.7
			button.TextTransparency = if can then 0 else 0.5
		end
	end

	local function send(move: string)
		if not open() then
			return
		end
		pending = #state.mine
		buttons()
		Sound.play("tap")
		ctx.act({ round = state.round, move = move })
	end
	function draw()
		send("draw")
	end
	function stop()
		send("stop")
	end

	local function crown(parent: Instance)
		local box = Kit.group({
			Name = "Crown",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.3),
			Size = UDim2.fromOffset(cardW * 0.36, cardW * 0.26),
			ZIndex = 2,
			Parent = parent,
		})
		local gold = Color3.fromHex("F2B418")
		for i, x in { 0.14, 0.5, 0.86 } do
			Kit.new("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(x, 0.9),
				Size = UDim2.fromScale(0.5, 1),
				Text = "▲",
				TextSize = math.floor(cardW * (if i == 2 then 0.26 else 0.2)),
				TextColor3 = gold,
				TextYAlignment = Enum.TextYAlignment.Bottom,
				BackgroundTransparency = 1,
				ZIndex = 2,
				Parent = box,
			})
		end
		Kit.new("Frame", {
			Position = UDim2.fromScale(0, 0.72),
			Size = UDim2.fromScale(1, 0.28),
			BackgroundColor3 = gold,
			Corner = 2,
			ZIndex = 3,
			Parent = box,
		})
	end

	local function paintFace(card: Card, value: number)
		card.value = value
		local face = card.face
		face:ClearAllChildren()
		Kit.new("UICorner", { CornerRadius = UDim.new(0, math.max(6, cardW // 7)), Parent = face })
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "edge" }, Parent = face })
		if value == 0 then
			View.back(face, cardW, card.gold)
			return
		end
		face.BackgroundColor3 = PAPER
		local kind = Rules.shape(value)
		local rank = Rules.RANKS[Rules.rank(value)]
		local ink = Color3.fromHex(INK[kind])
		local function number(size: number, x: number, y: number, turn: number)
			Kit.new("TextLabel", {
				Name = "Rank",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(x, y),
				Size = UDim2.fromOffset(size * 1.6, size),
				FontFace = Theme.Title,
				Text = rank,
				TextSize = size,
				TextColor3 = ink,
				BackgroundTransparency = 1,
				Rotation = turn,
				ZIndex = 2,
				Parent = face,
			})
		end
		local corner, small = math.max(11, math.floor(cardW * 0.25)), math.max(7, math.floor(cardW * 0.16))
		number(corner, 0.19, 0.14, 0)
		mark(kind, small, Vector2.new(0.19, 0.29), 0, face)
		number(corner, 0.81, 0.86, 180)
		mark(kind, small, Vector2.new(0.81, 0.71), 180, face)
		if Rules.rank(value) > 10 then
			crown(face)
			number(math.floor(cardW * 0.46), 0.5, 0.58, 0)
		else
			number(math.floor(cardW * 0.5), 0.5, 0.5, 0)
		end
	end

	local function placeCards(who: Side, animate: boolean)
		local n = #who.cards
		if n == 0 then
			return
		end
		local width = who.row.AbsoluteSize.X
		if width <= 0 then
			width = board.Size.X.Offset - 16
		end
		local step = if n > 1 then math.min(cardW + 12, (width - cardW) / (n - 1)) else 0
		local start = (width - (cardW + step * (n - 1))) / 2
		for i, card in who.cards do
			card.holder.Size = UDim2.fromOffset(cardW, cardH)
			card.holder.ZIndex = i
			local goal = UDim2.fromOffset(start + (i - 1) * step, 0)
			if animate then
				Motion.to(card.holder, 0.28, { Position = goal })
			else
				card.holder.Position = goal
			end
		end
	end

	-- Turn a card over: close it edge on, repaint, open it again.
	local function flip(card: Card, value: number)
		Motion.to(card.face, 0.14, { Size = UDim2.fromScale(0.04, 1) }, Enum.EasingStyle.Sine)
		Motion.wait(0.14)
		if card.face.Parent then
			paintFace(card, value)
			Motion.to(card.face, 0.18, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Sine)
		end
	end

	-- Bring a row up to date. New cards slide in from the right and open.
	local function deal(who: Side, values: { number }, animate: boolean)
		if #values < #who.cards then
			who.row:ClearAllChildren()
			who.cards = {}
		end
		local added: { Card } = {}
		for i = #who.cards + 1, #values do
			local holder = Kit.group({
				Name = "Card" .. i,
				Position = UDim2.new(1, 8, 0, 0),
				Size = UDim2.fromOffset(cardW, cardH),
				Parent = who.row,
			})
			local face = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromScale(1, 1),
				Parent = holder,
			})
			local owner = if who.mine then me else 3 - me
			local all = ctx.styles
			local style = if all then all[owner] else nil
			local card = {
				holder = holder,
				face = face,
				value = values[i],
				gold = style ~= nil and style.cards == true,
			}
			paintFace(card, values[i])
			who.cards[i] = card
			table.insert(added, card)
		end
		placeCards(who, animate)
		if animate then
			for _, card in added do
				card.face.Size = UDim2.fromScale(0.04, 1)
				Motion.to(card.face, 0.3, { Size = UDim2.fromScale(1, 1) }, nil, nil, 0.12)
			end
			if #added > 0 then
				Sound.play("place")
			end
		end
	end

	local function totals(who: Side, animate: boolean)
		local values: { number } = if who.mine then state.mine else state.theirs
		local hidden = values[1] == 0
		local sum = Rules.total(values)
		local token: Theme.Token = "text"
		local text = if hidden then sum .. " + ?" else tostring(sum)
		local note = ""
		if not hidden and sum > Rules.TARGET then
			token, note = "bad", "Too many"
		elseif not hidden and sum == Rules.TARGET then
			token = "good"
		elseif state.phase == "play" then
			local stopped = if who.mine then state.stopped else state.theyStopped
			note = if stopped then "Stopped" else ""
		end
		if animate and who.total.Text ~= text then
			Motion.pop(who.total, 0.8)
		end
		who.total.Text = text
		who.note.Text = note
		who.note.Visible = note ~= ""
		Theme.bind(who.total, { TextColor3 = token })
	end

	local function verdict(): (string, Theme.Token)
		local a, b = Rules.total(state.mine), Rules.total(state.theirs)
		if state.winner == 0 then
			return if a > Rules.TARGET and b > Rules.TARGET
				then "Both had too many"
				else "Level at " .. a .. ". No point",
				"text"
		end
		local won = state.winner == me
		local high, low = if won then a else b, if won then b else a
		local who = if won then "You win the round" else against .. " wins the round"
		if low <= Rules.TARGET then
			who = high .. " beats " .. low
		end
		return who, if won then "you" else "opp"
	end

	local function words()
		local text = "Round " .. state.round .. " · first to " .. state.target .. " points"
		local token: Theme.Token = "text"
		local perfect = false
		if state.phase == "reveal" then
			text, token = verdict()
			local hand = if state.winner == me then state.mine else state.theirs
			perfect = state.winner ~= 0 and Rules.perfect(hand)
			if perfect then
				text, token = "Perfect 21, +2", "onAccent"
			end
		end
		banner.Visible = perfect
		status.Text = text
		Theme.bind(status, { TextColor3 = token })
		Theme.bind(rule, { TextColor3 = if perfect then "onAccent" else "quiet" })
		rule.Text = if cpu then "CPU draws to 16 and stops on 17" else ""
		rule.Visible = cpu
	end

	local function render(animate: boolean)
		if pending and (#state.mine ~= pending or state.stopped or state.phase ~= "play") then
			pending = nil
		end
		deal(mine, state.mine, animate)
		deal(theirs, state.theirs, animate)
		totals(mine, animate)
		totals(theirs, animate)
		words()
		buttons()
	end

	local function reveal()
		-- Everything but their first card, then turn that over.
		deal(mine, state.mine, true)
		local hidden = theirs.cards[1]
		deal(theirs, state.theirs, true)
		totals(mine, true)
		status.Text = "Turning over"
		Theme.bind(status, { TextColor3 = "text" })
		buttons()
		if hidden and hidden.value == 0 then
			flip(hidden, state.theirs[1])
		end
		Motion.wait(0.25)
		totals(theirs, true)
		words()
		if state.winner ~= 0 then
			local won = if state.winner == me then mine else theirs
			for _, card in won.cards do
				Motion.pulse(card.holder, 1, 1.08)
			end
			Sound.play(if state.winner == me then "good" else "bad")
		end
		Motion.wait(0.3)
	end

	local function layout()
		local size = root.AbsoluteSize
		if size.X <= 0 then
			return
		end
		local wide = size.X >= 720 and size.X > size.Y * 1.2
		local short = size.Y < 400
		local tight = size.Y < 300 -- the smallest phones
		local BUTTON = if tight then 48 else 56
		local HEAD = if tight then 22 else 28
		local width = if wide
			then math.min(size.X - 2 * (SIDE_BUTTONS + 24), size.Y - 6, 560)
			else math.min(size.X - 6, 440)
		local room = if wide then size.Y - 6 else size.Y - BUTTON - 12 - Theme.Edge
		local pad = if tight then 6 elseif short then 8 else 16
		local gap = if tight then 2 elseif short then 4 else 12
		local mid = if tight then 36 elseif short then 40 else 64
		local fixed = 2 * (pad + HEAD + gap) + mid + if tight then 4 else 8
		local most = if wide then 184 else 116
		cardH = math.floor(math.clamp((room - fixed) / 2, 40, most))
		cardW = math.floor(cardH / 1.44)
		local height = math.min(room, fixed + cardH * 2 + if wide then 160 else 96)
		local used = if wide then height else height + 12 + BUTTON
		local top = math.max(3, (size.Y - used) // 2)
		local x = (size.X - width) // 2
		-- Beside its buttons the table alone is the board in the middle; with the
		-- buttons underneath, the two together are.
		board.Name = if wide then "Board" else "Table"
		board.Position = UDim2.fromOffset(x, top)
		board.Size = UDim2.fromOffset(width, height)
		local function put(object: GuiObject, y: number, h: number)
			object.Position = UDim2.fromOffset(8, y)
			object.Size = UDim2.new(1, -16, 0, h)
		end
		put(theirs.head, pad, HEAD)
		put(theirs.row, pad + HEAD + gap, cardH)
		local above = pad + HEAD + gap + cardH
		local below = height - pad - cardH - gap - HEAD
		put(middle, above, below - above)
		put(mine.head, below, HEAD)
		put(mine.row, height - pad - cardH, cardH)
		local lines = if cpu then (if short then 36 else 50) else 26
		local y = math.max(0, (below - above - lines) // 2)
		status.TextSize = if short then 16 elseif wide or width >= 320 then 20 else 16
		rule.TextSize = if short then 12 else 14
		status.Position = UDim2.fromOffset(0, y)
		status.Size = UDim2.new(1, 0, 0, if short then 20 else 28)
		rule.Position = UDim2.fromOffset(0, y + (if short then 20 else 30))
		rule.Size = UDim2.new(1, 0, 0, 16)
		banner.Size = UDim2.new(1, -24, 0, math.min(below - above, lines + 12))
		if wide then
			controls.Position = UDim2.fromOffset(x + width + 16, top + (height - 2 * BUTTON - 16) // 2)
			controls.Size = UDim2.fromOffset(SIDE_BUTTONS, 2 * BUTTON + 16)
			drawButton.Position = UDim2.fromOffset(0, 0)
			drawButton.Size = UDim2.new(1, 0, 0, BUTTON)
			stopButton.Position = UDim2.fromOffset(0, BUTTON + 16)
			stopButton.Size = UDim2.new(1, 0, 0, BUTTON)
		else
			controls.Position = UDim2.fromOffset(x, top + height + 12)
			controls.Size = UDim2.fromOffset(width, BUTTON)
			drawButton.Position = UDim2.fromOffset(0, 0)
			drawButton.Size = UDim2.new(0.5, -6, 1, 0)
			stopButton.Position = UDim2.new(0.5, 6, 0, 0)
			stopButton.Size = UDim2.new(0.5, -6, 1, 0)
		end
		for _, who in { mine, theirs } do
			for _, card in who.cards do
				paintFace(card, card.value)
			end
			placeCards(who, false)
		end
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	render(false)

	Keys.bind(maid, { Enum.KeyCode.D, Enum.KeyCode.S, Enum.KeyCode.Space }, function(key)
		if key == Enum.KeyCode.S then
			stop()
		else
			draw()
		end
	end)

	return {
		update = function(newState: any, events: { Types.Event })
			local before = state
			state = newState
			for _, event in events do
				if event.kind == "resync" then
					pending = nil
					mine.row:ClearAllChildren()
					theirs.row:ClearAllChildren()
					mine.cards, theirs.cards = {}, {}
					render(false)
					return
				end
			end
			if state.round ~= before.round then
				pending = nil
				mine.row:ClearAllChildren()
				theirs.row:ClearAllChildren()
				mine.cards, theirs.cards = {}, {}
				render(true)
			elseif state.phase == "reveal" and before.phase == "play" then
				pending = nil
				reveal()
			else
				render(true)
			end
		end,
		setTurn = function(value: boolean)
			active = value
			buttons()
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return View
