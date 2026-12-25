--!strict
-- 21 Race: two rows of cards, each a rank and one of four shapes, with a track between them that races to 21.
-- Yours are solid; theirs are pale with a border, the first one face down.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.TwentyOne.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local HEAD, MID, BUTTONS, GAP = 36, 78, 60, 8
local SCALE = 24 -- the end of the track; 21 sits a little short of it

local View = {}

type Card = { holder: Frame, face: Frame, label: TextLabel, value: number }
type Side = {
	mine: boolean,
	head: Frame,
	total: TextLabel,
	note: TextLabel,
	pips: { Frame },
	row: Frame,
	cards: { Card },
	lane: Frame,
	fill: Frame,
}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local me: number = ctx.seat
	local state: any = ctx.state
	local active = false
	local pending: number? = nil -- cards held when a move was sent, until it shows
	local cardW, cardH = 60, 86

	local root = maid:add(Kit.group({ Name = "TwentyOne", ClipsDescendants = true, Parent = ctx.parent }))
	local column = Kit.group({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = root,
	})

	local middle = Kit.new("Frame", {
		Name = "Middle",
		Corner = 16,
		Theme = { BackgroundColor3 = "card" },
		Parent = column,
	})

	local function side(mine: boolean): Side
		local token: Theme.Token = if mine then "you" else "opp"
		local head = Kit.group({ Name = if mine then "MyHead" else "TheirHead", Parent = column })
		Kit.text(if mine then "You" else "Them", 16, {
			Position = UDim2.fromOffset(4, 0),
			Size = UDim2.new(0, 48, 0, 18),
			FontFace = Theme.Bold,
			Theme = { TextColor3 = token },
			Parent = head,
		})
		local note = Kit.text("", 13, {
			Name = "Note",
			Position = UDim2.fromOffset(52, 1),
			Size = UDim2.new(1, -180, 0, 18),
			Theme = { TextColor3 = "quiet" },
			Parent = head,
		})
		-- Rounds won: round pips for you, square ones for them.
		local pips: { Frame } = {}
		for i = 1, ctx.state.target do
			pips[i] = Kit.new("Frame", {
				Name = "Pip" .. i,
				Position = UDim2.fromOffset(4 + (i - 1) * 18, 21),
				Size = UDim2.fromOffset(13, 13),
				Corner = if mine then 1 else 3,
				Theme = { BackgroundColor3 = "line" },
				Parent = head,
			})
		end
		local total = Kit.text("", 36, {
			Name = "Total",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0),
			Size = UDim2.new(0, 170, 0, HEAD),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = head,
		})
		local row = Kit.group({ Name = if mine then "MyCards" else "TheirCards", Parent = column })
		local lane = Kit.new("Frame", {
			Position = UDim2.new(0, 12, 0, if mine then 56 else 40),
			Size = UDim2.new(1, -44, 0, 10),
			Corner = 1,
			Theme = { BackgroundColor3 = "well" },
			Parent = middle,
		})
		local fill = Kit.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			Corner = 1,
			Theme = { BackgroundColor3 = token },
			Parent = lane,
		})
		return {
			mine = mine,
			head = head,
			total = total,
			note = note,
			pips = pips,
			row = row,
			cards = {},
			lane = lane,
			fill = fill,
		}
	end
	local theirs, mine = side(false), side(true)

	local status = Kit.text("", 17, {
		Name = "Status",
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.new(1, -16, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Bold,
		Parent = middle,
	})
	local clock = Kit.new("Frame", {
		Name = "Clock",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 30),
		Size = UDim2.new(1, -24, 0, 3),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
		Parent = middle,
	})
	local clockFill = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Corner = 1,
		Theme = { BackgroundColor3 = "quiet" },
		Parent = clock,
	})
	-- The finishing line across both lanes.
	local finish =
		Kit.group({ Position = UDim2.fromOffset(12, 36), Size = UDim2.new(1, -44, 0, 34), Parent = middle })
	Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(Rules.TARGET / SCALE, 0),
		Size = UDim2.new(0, 3, 1, 0),
		ZIndex = 3,
		Theme = { BackgroundColor3 = "text" },
		Parent = finish,
	})
	Kit.text("21", 13, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(Rules.TARGET / SCALE, 0, 1, -2),
		Size = UDim2.fromOffset(24, 14),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Bold,
		Parent = finish,
	})

	local controls = Kit.group({ Name = "Controls", Parent = column })
	local draw: () -> ()
	local stop: () -> ()
	local drawButton = Kit.button("Draw", "primary", function()
		draw()
	end, { Name = "Draw", Size = UDim2.new(0.6, -5, 1, 0), TextSize = 22, Parent = controls })
	local stopButton = Kit.button("Stop", "soft", function()
		stop()
	end, {
		Name = "Stop",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.4, -5, 1, 0),
		TextSize = 22,
		Parent = controls,
	})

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

	-- Cards. A shape is drawn with frames: there are no pictures to load.
	local function mark(kind: string, size: number, token: Theme.Token, parent: Instance)
		local box = Kit.group({
			Name = "Shape",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.72),
			Size = UDim2.fromOffset(size, size),
			ZIndex = 2,
			Parent = parent,
		})
		local rows = if kind == "triangle" or kind == "hexagon" then 8 else 1
		for i = 1, rows do
			local at = (i - 0.5) / rows
			local wide = if kind == "triangle"
				then at
				elseif kind == "hexagon" then 1 - math.abs(at - 0.5)
				else 1
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, (i - 1) / rows, 0),
				Size = UDim2.new(wide, 0, 1 / rows, if rows > 1 then 1 else 0),
				Corner = if kind == "circle" then 1 else 0,
				Theme = { BackgroundColor3 = token },
				Parent = box,
			})
		end
	end

	local function paintFace(card: Card, own: boolean, value: number)
		card.value = value
		card.face:ClearAllChildren()
		Kit.new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = card.face })
		-- A page-coloured edge keeps overlapping cards apart.
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "bg" }, Parent = card.face })
		local hidden = value == 0
		local solid = own or hidden
		Theme.bind(
			card.face,
			{ BackgroundColor3 = if own then "you" elseif hidden then "opp" else "oppSoft" }
		)
		local inset = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = if solid then UDim2.new(1, -12, 1, -12) else UDim2.new(1, -4, 1, -4),
			Parent = card.face,
		}, { Kit.new("UICorner", { CornerRadius = UDim.new(0, 8) }) })
		Kit.new("UIStroke", {
			Thickness = if solid then 1.5 else 3,
			Transparency = if solid then 0.45 else 0,
			Theme = { Color = if solid then "onColor" else "opp" },
			Parent = inset,
		})
		card.label =
			Kit.text(if hidden then "?" else Rules.RANKS[Rules.rank(value)], math.floor(cardH * 0.4), {
				Size = UDim2.fromScale(1, if hidden then 1 else 0.6),
				TextXAlignment = Enum.TextXAlignment.Center,
				FontFace = Theme.Bold,
				TextTruncate = Enum.TextTruncate.None, -- the card is edge on halfway through a turn
				ZIndex = 2,
				Theme = { TextColor3 = if solid then "onColor" else "text" },
				Parent = card.face,
			})
		if not hidden then
			mark(Rules.shape(value), math.floor(cardH * 0.2), if solid then "onColor" else "text", card.face)
		end
	end

	local function placeCards(who: Side, animate: boolean)
		local n = #who.cards
		if n == 0 then
			return
		end
		local width = who.row.AbsoluteSize.X
		if width <= 0 then
			width = column.Size.X.Offset
		end
		local step = if n > 1 then math.min(cardW + 8, (width - cardW) / (n - 1)) else 0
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
	local function flip(card: Card, own: boolean, value: number)
		Motion.to(card.face, 0.14, { Size = UDim2.fromScale(0.04, 1) }, Enum.EasingStyle.Sine)
		Motion.wait(0.14)
		if card.face.Parent then
			paintFace(card, own, value)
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
			local card = { holder = holder, face = face, label = nil :: any, value = values[i] }
			paintFace(card, who.mine, values[i])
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
			token, note = "good", if Rules.perfect(values) then "Perfect 21" else "Right on 21"
		elseif state.phase == "play" then
			if who.mine then
				note = if state.stopped then "Stopped" else ""
			else
				note = if state.theyStopped then "Stopped" else ""
			end
		end
		if animate and who.total.Text ~= text then
			Motion.pop(who.total, 0.8)
		end
		who.total.Text = text
		who.note.Text = note
		Theme.bind(who.total, { TextColor3 = token })
		local goal = UDim2.fromScale(math.min(sum, SCALE) / SCALE, 1)
		if animate then
			Motion.to(who.fill, 0.35, { Size = goal })
		else
			who.fill.Size = goal
		end
		local seat = if who.mine then me else 3 - me
		for i, pip in who.pips do
			local won = i <= state.score[seat]
			Theme.bind(
				pip,
				{ BackgroundColor3 = if won then (if who.mine then "you" else "opp") else "line" }
			)
		end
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
		local why = if low > Rules.TARGET then "" else high .. " beats " .. low .. ". "
		if Rules.perfect(if won then state.mine else state.theirs) then
			why = "Perfect 21, 2 points. "
		end
		return why .. (if won then "Your round" else "Their round"), if won then "you" else "opp"
	end

	local function words()
		local text, token = "Round " .. state.round .. ": first to " .. state.target, "text" :: Theme.Token
		if state.phase == "reveal" then
			text, token = verdict()
		end
		status.Text = text
		Theme.bind(status, { TextColor3 = token })
		clock.Visible = state.phase == "play"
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
		buttons()
		if hidden and hidden.value == 0 then
			flip(hidden, false, state.theirs[1])
		end
		Motion.wait(0.25)
		totals(theirs, true)
		words()
		if state.winner ~= 0 then
			local won = if state.winner == me then mine else theirs
			for _, card in won.cards do
				Motion.pulse(card.holder, 1, 1.08)
			end
			local pip = won.pips[math.min(state.score[state.winner], state.target)]
			if pip then
				Motion.pulse(pip, 2, 1.8)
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
		local width = math.min(size.X, 460)
		local fixed = HEAD * 2 + MID + BUTTONS + GAP * 5
		cardH = math.floor(math.clamp((size.Y - fixed) / 2, 56, 132))
		cardW = math.floor(cardH * 0.7)
		column.Size = UDim2.fromOffset(width, fixed + cardH * 2)
		local y = 0
		for _, item in
			{
				{ theirs.head, HEAD },
				{ theirs.row, cardH },
				{ middle, MID },
				{ mine.row, cardH },
				{ mine.head, HEAD },
				{ controls, BUTTONS },
			} :: { { any } }
		do
			local frame: GuiObject, height: number = item[1], item[2]
			frame.Position = UDim2.fromOffset(0, y)
			frame.Size = UDim2.new(1, 0, 0, height)
			y += height + GAP
		end
		for _, who in { mine, theirs } do
			for _, card in who.cards do
				paintFace(card, who.mine, card.value)
			end
			placeCards(who, false)
		end
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	render(false)

	local low = false
	maid:add(RunService.Heartbeat:Connect(function()
		local left = 0
		if state.phase == "play" then
			left = math.clamp((state.endsAt - ctx.now()) / Rules.PLAY, 0, 1)
		end
		clockFill.Size = UDim2.fromScale(left, 1)
		if (left < 0.25) ~= low then
			low = left < 0.25
			Theme.glide(clockFill, { BackgroundColor3 = if low then "near" else "quiet" })
		end
	end))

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
