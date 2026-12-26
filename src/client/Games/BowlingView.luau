--!strict
-- Bowling. Press near the foul line (slide sideways to pick your spot) and swipe up:
-- the swipe's slant aims the ball and a curve in it adds spin. The fall is worked out
-- with the server's own physics, so it is drawn at once. Each player has a lane of
-- their own; only the other side's card is shown.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Replay = require(script.Parent.Replay)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.Bowling.Physics)
local Rules = require(ReplicatedStorage.Shared.Games.Bowling.Rules)
local Types = require(ReplicatedStorage.Shared.Types)
local Watch = require(ReplicatedStorage.Shared.Watch)

local ROW = 34 -- one player's card
local GAIN = 0.2 -- how much of the swipe's slant the ball takes
local CURVE = 8 -- spin for the bulge of a swipe
local SAMPLE = 8 * Physics.STEP -- between the physics' pictures

-- The lane is seen from behind and above: it narrows towards the pins, and the deck
-- is given more height than its length so the rows of pins stand apart. These must
-- match docs/art/icons/play-bowling.js.
local HALF = 30 -- inches from the middle to the edge of the picture
local DECK = 330 -- where the deck begins
local NEAR, FAR = -30, 418

local function down(y: number): number
	if y < DECK then
		return 0.98 - (y - NEAR) / (DECK - NEAR) * 0.62
	end
	return 0.36 - (y - DECK) / (FAR - DECK) * 0.28
end

local function narrow(y: number): number
	return 0.64 + 0.36 * (down(y) - 0.08) / 0.9
end

local function across(x: number, y: number): number
	return 0.5 + x * narrow(y) / (2 * HALF)
end

type Shade = () -> Color3
type Pin = { root: Frame, up: GuiObject, flat: GuiObject, shadow: GuiObject }

local View = {}

local function dark(): Color3
	return Theme.color(if Theme.name == "dark" then "bg" else "text")
end

local function mix(token: Theme.Token, amount: number): Shade
	return function()
		return Theme.color(token):Lerp(dark(), amount)
	end
end

local function white(): Color3
	return Theme.color(if Theme.name == "dark" then "text" else "card")
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local other = 3 - seat
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local alive = true
	local pictures = Pictures.has("play-bowling")
	local mine = false
	local rolling = false -- from letting go until the deck is ready again
	local flying = false -- the ball and pins are still moving
	local sent = state.balls -- balls of mine already drawn or being drawn
	local generation = 0
	local said = 0
	local recorder = Watch.recorder("Bowling") -- what the other player will see

	local root = maid:add(Kit.group({ Name = "Bowling", Parent = ctx.parent }))

	local paints: { () -> () } = {}
	local function paint(instance: Instance, property: string, shade: Shade)
		local function apply()
			(instance :: any)[property] = shade()
		end
		table.insert(paints, apply)
		apply()
	end

	local function box(parent: Instance, name: string, z: number, shade: Shade?, corner: number?): Frame
		local frame = Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = z,
			Corner = corner,
			Parent = parent,
		})
		if shade then
			paint(frame, "BackgroundColor3", shade)
		else
			frame.BackgroundTransparency = 1
		end
		return frame
	end

	local function place(frame: GuiObject, x: number, y: number, w: number, h: number)
		frame.Position = UDim2.fromScale(x, y)
		frame.Size = UDim2.fromScale(w, h)
	end

	local function label(parent: Instance, name: string, size: number, z: number): TextLabel
		return Kit.text("", size, {
			Name = name,
			FontFace = Theme.Title,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			ZIndex = z,
			Parent = parent,
		})
	end

	-- The cards ----------------------------------------------------------------

	local sheet = Kit.group({ Name = "Cards", AnchorPoint = Vector2.new(0.5, 0), Parent = root })
	type Cell = { box: Frame, marks: TextLabel, total: TextLabel, edge: UIStroke }
	type Line = { seat: number, row: Frame, name: TextLabel, cells: { Cell } }
	local lines: { Line } = {}
	for index, who in (if solo then { seat } else { seat, other }) do
		local token: Theme.Token = if who == seat then "you" else "opp"
		local row = Kit.group({ Name = if who == seat then "Mine" else "Theirs", Parent = sheet })
		row.Position = UDim2.fromOffset(0, (index - 1) * ROW)
		row.Size = UDim2.new(1, 0, 0, ROW - 3)
		-- a round mark for you and a square one for them, so colour is not alone
		local badge = box(row, "Badge", 2, mix(token, 0), if who == seat then 1 else 1.5)
		badge.Position, badge.Size = UDim2.new(0, 5, 0.5, 0), UDim2.fromOffset(8, 8)
		local name = label(row, "Name", Theme.Size.Tag, 2)
		name.Text = if who == seat then "You" else "Them"
		name.FontFace = Theme.Bold
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Position, name.Size = UDim2.fromOffset(12, 0), UDim2.new(0, 34, 1, 0)
		paint(name, "TextColor3", mix(token, 0))
		local cells: { Cell } = {}
		for frame = 1, state.frames do
			local cell = Kit.new("Frame", { Name = "Frame" .. frame, Corner = 6, Parent = row })
			paint(cell, "BackgroundColor3", function()
				return Theme.color("card")
			end)
			local edge = Kit.new("UIStroke", { Thickness = 2, Enabled = false, Parent = cell })
			paint(edge, "Color", mix(token, 0))
			local marks = label(cell, "Marks", Theme.Size.Tag, 2)
			marks.Position, marks.Size = UDim2.fromOffset(0, 1), UDim2.new(1, 0, 0.5, 0)
			paint(marks, "TextColor3", mix(token, 0))
			local total = label(cell, "Total", Theme.Size.Tag, 2)
			total.FontFace = Theme.Bold
			total.Position, total.Size = UDim2.fromScale(0, 0.5), UDim2.fromScale(1, 0.5)
			paint(total, "TextColor3", function()
				return Theme.color("text")
			end)
			cells[frame] = { box = cell, marks = marks, total = total, edge = edge }
		end
		table.insert(lines, { seat = who, row = row, name = name, cells = cells })
	end

	local function paintCards()
		for _, line in lines do
			local card = state.cards[line.seat]
			for frame, cell in line.cells do
				local marks = card.marks[frame]
				cell.marks.Text = if marks then table.concat(marks, " ") else ""
				local total = card.totals[frame]
				cell.total.Text = if total then tostring(total) else ""
				cell.edge.Enabled = not card.done and card.frame == frame
			end
		end
	end

	-- The lane -----------------------------------------------------------------

	local lane = Kit.new("Frame", {
		Name = "Lane",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = root,
	})
	if pictures then
		Pictures.new("laneArt", { Name = "Art", Parent = lane })
	else
		-- level strips, each as wide as the lane is at that height
		local strips = 30
		local wood, gutter = mix("near", 0.05), mix("edge", 0.2)
		local pale = function(): Color3
			return wood():Lerp(white(), 0.5)
		end
		local top, bottom = down(FAR), down(NEAR)
		for i = 1, strips do
			local y = top + (bottom - top) * (i - 0.5) / strips
			local s = 0.64 + 0.36 * (y - 0.08) / 0.9
			local tall = (bottom - top) / strips + 0.004
			local out = box(lane, "Gutter", 1, gutter)
			place(out, 0.5, y, 2 * 28 * s / (2 * HALF), tall)
			local boards = box(lane, "Boards", 2, if y > down(0) then wood else pale)
			place(boards, 0.5, y, 2 * (Physics.HALF + 0.6) * s / (2 * HALF), tall)
		end
		local pit = box(lane, "Pit", 1, mix("edge", 0.5), 6)
		place(pit, 0.5, top - 0.035, 2 * 28 * 0.64 / (2 * HALF), 0.07)
		place(box(lane, "Foul", 3, mix("opp", 0.1)), 0.5, down(0), 2 * 21 * narrow(0) / (2 * HALF), 0.006)
		for _, x in { -14, -7, 0, 7, 14 } do
			local y = 150 - math.abs(x) * 1.5
			local arrow = box(lane, "Arrow", 3, mix("near", 0.45), 2)
			place(arrow, across(x, y), down(y), 0.016, 0.026)
		end
	end

	local pins: { Pin } = {}
	for i = 1, 10 do
		local pin = Kit.group({ Name = "Pin" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Parent = lane })
		-- nearer rows stand in front
		local row = Physics.PINS[i][2]
		local z = 20 - row * 2
		pin.ZIndex = z
		local shadow = box(pin, "Shadow", z, function()
			return Color3.new()
		end, 1)
		shadow.BackgroundTransparency = 0.7
		local up: GuiObject, flat: GuiObject
		if pictures then
			up = Pictures.new("pin", { Name = "Up", ZIndex = z, Parent = pin })
			flat = Pictures.new("pinDown", { Name = "Down", ZIndex = z, Parent = pin })
		else
			up = Kit.group({ Name = "Up", ZIndex = z, Parent = pin })
			flat = Kit.group({ Name = "Down", ZIndex = z, Parent = pin })
			local function part(parent: Instance, x: number, y: number, w: number, h: number, shade: Shade)
				local p = box(parent, "Part", z, shade, 1)
				place(p, x, y, w, h)
				return p
			end
			local rim = mix("edge", 0)
			local body = part(up, 0.5, 0.7, 0.96, 0.58, white)
			paint(Kit.new("UIStroke", { Thickness = 1, Parent = body }), "Color", rim)
			part(up, 0.5, 0.4, 0.42, 0.34, white)
			local head = part(up, 0.5, 0.17, 0.6, 0.3, white)
			paint(Kit.new("UIStroke", { Thickness = 1, Parent = head }), "Color", rim)
			part(up, 0.5, 0.37, 0.5, 0.045, mix("opp", 0))
			part(up, 0.5, 0.44, 0.52, 0.045, mix("opp", 0))
			local long = part(flat, 0.4, 0.5, 0.76, 0.9, white)
			paint(Kit.new("UIStroke", { Thickness = 1, Parent = long }), "Color", rim)
			part(flat, 0.83, 0.5, 0.3, 0.5, white)
			part(flat, 0.72, 0.5, 0.06, 0.52, mix("opp", 0))
		end
		flat.AnchorPoint = Vector2.new(0.5, 0.5)
		pins[i] = { root = pin, up = up, flat = flat, shadow = shadow }
	end

	local ballShadow = box(lane, "BallShadow", 29, function()
		return Color3.new()
	end, 1)
	ballShadow.BackgroundTransparency = 0.65
	local ball = Kit.group({ Name = "Ball", AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 30, Parent = lane })
	-- the finger holes turn as it rolls
	local face: GuiObject
	if pictures then
		face = Pictures.new("bowlingBall", { Name = "Art", ZIndex = 30, Parent = ball })
	else
		local body = box(ball, "Art", 30, mix("you", 0), 1)
		place(body, 0.5, 0.5, 1, 1)
		paint(Kit.new("UIStroke", { Thickness = 1.5, Parent = body }), "Color", mix("edge", 0))
		face = body
		for _, at in { { 0.42, 0.28 }, { 0.62, 0.3 }, { 0.52, 0.52 } } do
			local hole = box(body, "Hole", 31, mix("edge", 0), 1)
			place(hole, at[1], at[2], 0.14, 0.14)
		end
	end
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)

	-- a coral ring marks the ball as theirs while it is watched
	local theirRing = box(ball, "TheirRing", 33, nil, 1)
	place(theirRing, 0.5, 0.5, 1.2, 1.2)
	paint(Kit.new("UIStroke", { Thickness = 3, Parent = theirRing }), "Color", mix("opp", 0))
	theirRing.Visible = false

	local dots: { Frame } = {}
	for i = 1, 7 do
		local dot = box(lane, "Aim" .. i, 28, mix("accent", 0), 1)
		paint(Kit.new("UIStroke", { Thickness = 1, Parent = dot }), "Color", mix("edge", 0))
		dot.Size = UDim2.fromOffset(7, 7)
		dot.Visible = false
		dots[i] = dot
	end

	local function pill(name: string, size: number, y: number): TextLabel
		local text = label(lane, name, size, 40)
		text.AnchorPoint = Vector2.new(0.5, 0.5)
		text.Position = UDim2.fromScale(0.5, y)
		text.Size = UDim2.new(0, 0, 0, size + 18)
		text.AutomaticSize = Enum.AutomaticSize.X
		text.BackgroundTransparency = 0
		paint(text, "BackgroundColor3", function()
			return Theme.color("card")
		end)
		paint(text, "TextColor3", function()
			return Theme.color("text")
		end)
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = text })
		Kit.pad(12, 0).Parent = text
		text.Visible = false
		return text
	end
	local hint = pill("Hint", Theme.Size.Label, 0.76)
	local banner = pill("Banner", Theme.Size.Title, 0.52)

	local zone = Kit.new("TextButton", {
		Name = "Zone",
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = root,
	})

	-- Painting -----------------------------------------------------------------

	local wide = 1 -- the lane's width in pixels
	local at = 0 -- where my ball waits, in inches across

	local function setPin(i: number, x: number, y: number, fallen: boolean)
		local pin = pins[i]
		local size = 6.6 * narrow(y) / (2 * HALF) * wide
		pin.root.Visible = y <= Physics.PIT
		pin.root.Position = UDim2.fromScale(across(x, y), down(y))
		pin.root.Size = UDim2.fromOffset(size, size)
		-- a standing pin rises from its spot
		pin.up.Position, pin.up.Size = UDim2.fromScale(0, -1.55), UDim2.fromScale(1, 2.25)
		pin.up.Visible = not fallen
		place(pin.shadow, 0.6, 0.6, 1, 0.55)
		pin.shadow.Visible = not fallen
		pin.flat.Visible = fallen
		pin.flat.Position, pin.flat.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(2.2, 1)
		if fallen then
			-- it lies the way it was knocked
			local sx, sy = Physics.spot(i)
			local dx, dy = x - sx, y - sy
			pin.flat.Rotation = if dx * dx + dy * dy > 0.01 then math.deg(math.atan2(-dy, dx)) else -90
		end
	end

	local function setBall(x: number, y: number, turn: number)
		local size = 2 * Physics.BALL * narrow(y) / (2 * HALF) * wide
		ball.Position = UDim2.fromScale(across(x, y), down(y))
		ball.Size = UDim2.fromOffset(size, size)
		face.Size = UDim2.fromScale(1, 1)
		face.Rotation = turn
		ballShadow.Position = UDim2.new(across(x, y), size * 0.12, down(y), size * 0.16)
		ballShadow.Size = UDim2.fromOffset(size, size)
	end

	local function rack(standing: { number })
		for i = 1, 10 do
			if table.find(standing, i) then
				local x, y = Physics.spot(i)
				setPin(i, x, y, false)
			else
				pins[i].root.Visible = false
			end
		end
	end

	local function canBowl(): boolean
		return mine and not rolling and not state.over and not state.done[seat] and state.balls >= sent
	end

	local held: InputObject? = nil
	local path: { Vector2 } = {}

	-- the deck, the ball waiting at the foul line, and what to do now
	local function settle()
		if rolling then
			return
		end
		rack(state.standing[seat])
		theirRing.Visible = false
		ball.Visible = not state.done[seat] and not state.over
		ballShadow.Visible = ball.Visible
		setBall(at, 0, 0)
		hint.Text = if state.done[seat]
			then (if solo or state.done[other] then "" else "Waiting for them to finish")
			else "Swipe up to bowl"
		hint.Visible = hint.Text ~= "" and not held and not banner.Visible and not state.over
		paintCards()
	end

	local function say(text: string, token: Theme.Token?)
		said += 1
		local this = said
		banner.Text = text
		banner.TextColor3 = Theme.color(token or "text")
		banner.Visible = true
		hint.Visible = false
		Motion.pop(banner, 0.7)
		task.delay(1.1, function()
			if alive and said == this then
				banner.Visible = false
				settle()
			end
		end)
	end

	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
		settle()
	end)

	local function word(event: any): string
		if event.strike then
			return "Strike!"
		elseif event.spare then
			return "Spare!"
		elseif event.gutter then
			return "Gutter"
		elseif event.down == 0 then
			return "Missed"
		end
		return event.down .. (if event.down == 1 then " pin" else " pins")
	end

	-- A ball from letting go to the deck being ready again: mine, or theirs watched.
	local function bowl(standing: { number }, x: number, dir: number, spin: number, theirs: boolean?)
		local run = generation
		local flight = Physics.roll(standing, x, dir, spin, true)
		local frames = flight.frames :: { Physics.Frame }
		rolling, flying = true, true
		said += 1
		banner.Visible, hint.Visible = false, false
		theirRing.Visible = theirs == true
		rack(standing)
		ball.Visible, ballShadow.Visible = true, true
		Sound.play("tap")
		local started = os.clock()
		local knocked = false
		local function show(index: number, t: number)
			local a, b = frames[index], frames[math.min(index + 1, #frames)]
			local f = math.clamp(t / SAMPLE - (index - 1), 0, 1)
			local bx, by = a.bx + (b.bx - a.bx) * f, a.by + (b.by - a.by) * f
			local seen = by <= Physics.PIT
			ball.Visible, ballShadow.Visible = seen, seen
			setBall(bx, by, (t * 900 + spin * t * 200) % 360)
			for _, i in standing do
				setPin(i, a.x[i] + (b.x[i] - a.x[i]) * f, a.y[i] + (b.y[i] - a.y[i]) * f, a.down[i])
			end
		end
		if not Motion.reduced() then
			while alive and generation == run do
				local t = os.clock() - started
				if t >= flight.time then
					break
				end
				show(math.min(#frames, math.floor(t / SAMPLE) + 1), t)
				if not knocked and flight.hit > 0 and t >= flight.hit then
					knocked = true
					Sound.play("place")
				end
				task.wait()
			end
		end
		if not alive or generation ~= run then
			return
		end
		show(#frames, flight.time)
		flying = false
		local down_ = #flight.fallen
		local strike = down_ == 10
		local spare = #standing < 10 and down_ == #standing
		say(
			word({ strike = strike, spare = spare, gutter = flight.gutter, down = down_ }),
			if theirs then "opp" elseif strike or spare then "you" else nil
		)
		Sound.play(if strike or spare then "good" elseif down_ == 0 then "bad" else "place")
		paintCards()
		-- the server takes the next ball once its own has had the same time
		local left = flight.time + Rules.SETTLE - 0.2 - (os.clock() - started)
		task.wait(math.max(0.2, left))
		if alive and generation == run then
			rolling = false
			banner.Visible = false
			settle()
		end
	end

	local function aimDots(x: number, dir: number?)
		for i, dot in dots do
			dot.Visible = dir ~= nil
			if dir then
				local y = i * 24
				dot.Position = UDim2.fromScale(across(x + dir * y, y), down(y))
			end
		end
	end

	-- Once my own game is over: their aim and ball, on the lane.
	local function watchThem(event: any, events: { Types.Event })
		local run = generation
		local function current(): boolean
			return alive and generation == run
		end
		rolling = true
		said += 1
		banner.Visible = false
		hint.Text, hint.Visible = "Their ball", true
		rack(event.pins)
		ball.Visible, ballShadow.Visible = true, true
		theirRing.Visible = true
		Replay.play("Bowling", events, current, function(s: { number })
			local x = s[1] / 20
			setBall(x, 0, 0)
			aimDots(x, if s[3] > 0.5 then s[2] / 1000 else nil)
		end)
		if not current() then
			return
		end
		aimDots(0, nil)
		bowl(event.pins, event.x, event.dir, event.spin, true)
	end

	-- Input --------------------------------------------------------------------

	local function inches(x: number): number
		local share = (x - lane.AbsolutePosition.X) / math.max(1, wide)
		return math.clamp((share - 0.5) * 2 * HALF / narrow(0), -Physics.SPOT, Physics.SPOT)
	end

	-- The throw a swipe means: where it starts from (the last of its lowest points,
	-- so a slide sideways first picks the spot), the slant, and the bulge.
	local function reading(): (number, number?, number)
		local low = 1
		local deepest = path[1].Y
		for i, p in path do
			deepest = math.max(deepest, p.Y)
			if p.Y >= deepest - 8 then
				low = i
			end
		end
		local from, to = path[low], path[#path]
		local rise = from.Y - to.Y
		if rise < math.max(36, lane.AbsoluteSize.Y * 0.09) then
			return inches(to.X), nil, 0
		end
		local dir = math.clamp((to.X - from.X) / rise * GAIN, -Physics.ANGLE, Physics.ANGLE)
		-- how far the middle of the swipe stands off the straight line
		local bulge, nearest = 0, math.huge
		for i = low, #path do
			local p = path[i]
			local off = math.abs(p.Y - (from.Y - rise / 2))
			if off < nearest then
				nearest = off
				bulge = (p.X - (from.X + (to.X - from.X) * (from.Y - p.Y) / rise)) / rise
			end
		end
		local spin = if math.abs(bulge) < 0.03 then 0 else math.clamp(-bulge * CURVE, -1, 1)
		return inches(from.X), dir, spin
	end

	local function aim()
		local x, dir = reading()
		at = x
		setBall(at, 0, 0)
		aimDots(x, dir)
		recorder.add(os.clock(), { x * 20, (dir or 0) * 1000, if dir then 1 else 0 })
	end

	local function drop()
		held = nil
		table.clear(path)
		for _, dot in dots do
			dot.Visible = false
		end
	end

	local function release()
		local x, dir, spin = reading()
		drop()
		if not dir or not canBowl() then
			settle()
			return
		end
		at = x
		local standing = table.clone(state.standing[seat])
		sent = state.balls + 1
		local action = {
			n = sent,
			x = x,
			dir = dir,
			spin = spin,
			watch = recorder.take({ x * 20, dir * 1000, 1 }),
		}
		-- Start our ball before sending: the reply may be immediate.
		task.spawn(bowl, standing, x, dir, spin)
		ctx.act(action)
	end

	local function add(input: InputObject)
		local point = Vector2.new(input.Position.X, input.Position.Y)
		if #path >= 240 then
			table.remove(path, 1)
		end
		table.insert(path, point)
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if held or not canBowl() then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		held = input
		recorder.clear()
		add(input)
		banner.Visible, hint.Visible = false, false
		aim()
	end))

	local function follows(input: InputObject): boolean
		local current = held
		if not current then
			return false
		end
		if current.UserInputType == Enum.UserInputType.Touch then
			return input == current
		end
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if follows(input) then
			add(input)
			aim()
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			add(input)
			release()
		end
	end))

	-- Size and updates ---------------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local cards = #lines * ROW
		local room = size.Y - cards - 4
		local height = math.floor(math.min(room, size.X / 0.625))
		wide = math.floor(math.min(size.X - 4, height * 0.82))
		local top = math.max(0, (room - height) // 2)
		local across_ = math.min(size.X - 6, math.max(wide, 420))
		sheet.Size = UDim2.fromOffset(across_, cards)
		sheet.Position = UDim2.new(0.5, 0, 0, top)
		for _, line in lines do
			-- the last frame holds three balls
			local unit = (across_ - 46) / (state.frames + 0.5)
			for frame, cell in line.cells do
				cell.box.Position = UDim2.fromOffset(46 + (frame - 1) * unit, 0)
				cell.box.Size = UDim2.new(0, unit * (if frame == state.frames then 1.5 else 1) - 3, 1, 0)
				local tight = unit < 32
				cell.marks.TextSize = if tight then 10 else Theme.Size.Label
				cell.total.TextSize = if tight then 10 else Theme.Size.Tag
			end
		end
		lane.Size = UDim2.fromOffset(wide, height)
		lane.Position = UDim2.new(0.5, 0, 0, top + cards + 4)
		zone.Position = UDim2.fromOffset(0, top + cards + 4)
		zone.Size = UDim2.new(1, 0, 0, height)
		drop()
		if not flying then
			settle()
		end
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	task.defer(function()
		if alive then
			layout()
		end
	end)
	settle()

	local function update(value: any, events: { Types.Event })
		local before = state
		state = value
		ctx.state = value
		for _, event in events do
			if event.kind == "resync" then
				generation += 1
				said += 1
				rolling, flying = false, false
				sent = state.balls
				banner.Visible = false
				drop()
				-- wait out a deck the server is still clearing
				local left = state.restAt - ctx.now()
				if left > 0.3 and not state.done[seat] then
					local run = generation
					settle()
					rolling = true
					task.delay(left - 0.3, function()
						if alive and generation == run then
							rolling = false
							settle()
						end
					end)
				else
					settle()
				end
				return
			end
		end
		for _, event in events do
			if event.kind == "ball" then
				if event.seat == seat then
					if (event :: any).n > sent then
						-- not thrown here: draw it now
						sent = (event :: any).n
						local e = event :: any
						task.spawn(bowl, e.pins, e.x, e.dir, e.spin)
					end
					-- the score waits for the pins
					local deadline = os.clock() + 7.5
					while alive and flying and os.clock() < deadline do
						task.wait()
					end
				elseif not solo then
					local line = lines[2]
					line.name.Text = "Them"
					local e = event :: any
					Motion.pulse(line.row, 1, 1.04)
					if state.done[seat] and not state.over and not rolling then
						task.spawn(watchThem, e, events)
					elseif not rolling and not held and (e.strike or e.spare) then
						say("They got a " .. (if e.strike then "strike" else "spare"), "opp")
					end
				end
			end
		end
		if not alive then
			return
		end
		if state.over and not before.over then
			generation += 1
			rolling, flying = false, false
			drop()
			settle()
			say("Time!")
			return
		end
		if flying then
			-- their card is up to date even while my ball is on its way
			local line = lines[2]
			if line then
				local card = state.cards[other]
				for frame, cell in line.cells do
					local marks = card.marks[frame]
					cell.marks.Text = if marks then table.concat(marks, " ") else ""
					local total = card.totals[frame]
					cell.total.Text = if total then tostring(total) else ""
				end
			end
		elseif not rolling then
			settle()
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				drop()
				if not rolling then
					settle()
				end
			end
		end,
		destroy = function()
			alive = false
			generation += 1
			said += 1
			drop()
			maid:clean()
		end,
	}
end

return View
