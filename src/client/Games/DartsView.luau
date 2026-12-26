--!strict
-- Darts. Drag down from the dart and the aim ring rises up the board; it sways
-- while you hold, and the dart lands on its centre when you let go or flick up.
-- The landing is worked out with the server's own rules, so it is drawn at once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Replay = require(script.Parent.Replay)
local RoundRestart = require(script.Parent.RoundRestart)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.Darts.Rules)
local Types = require(ReplicatedStorage.Shared.Types)
local Watch = require(ReplicatedStorage.Shared.Watch)

local HEAD = 70
local UNIT = 0.8 -- the scoring radius, as a share of half the board's picture
local GAIN = 3 -- how far the ring rises for each pixel pulled
local LOW = -1.35 -- where the ring is with nothing pulled
local CANCEL = 14 -- a smaller pull than this is not a throw
local FLIGHT = 0.3
local TIP = 30 / 200 -- where the tip sits in the picture of a stuck dart

type Shade = () -> Color3
type Sample = { point: Vector2, clock: number, at: number }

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

local function short(dart: any): string
	if dart.number == 25 then
		return if dart.mult == 2 then "Bull" else "25"
	end
	return (if dart.mult == 3 then "T" elseif dart.mult == 2 then "D" else "") .. dart.number
end

local function long(number: number, mult: number): string
	if number == 25 then
		return if mult == 2 then "the bull (50)" else "the outer bull (25)"
	end
	return (if mult == 3 then "treble " elseif mult == 2 then "double " else "") .. number
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local alive = true
	local pictures = Pictures.has("play-darts")
	local mine = false -- may throw
	local sent = 0 -- the dart thrown here and already drawn
	local flying = false
	local cleared = false -- the last turn's darts taken out to start mine
	local run = 0
	local recorder = Watch.recorder("Darts") -- what the other player will see

	local root = maid:add(Kit.group({ Name = "Darts", Parent = ctx.parent }))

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
			ZIndex = z,
			Parent = parent,
		})
	end

	-- What is left, and this turn's darts ------------------------------------

	-- Everything that shows, in one block in the middle of the area.
	local block = Kit.group({
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = root,
	})
	local head = Kit.group({
		Name = "Head",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Parent = block,
	})
	local lefts: { TextLabel } = {}
	for i, token in { "you", "opp" } :: { Theme.Token } do
		local name = label(head, "Side" .. i, Theme.Size.Label, 2)
		name.Text = if i == 1 then "You" else "Them"
		name.FontFace = Theme.Bold
		name.Size = UDim2.fromOffset(64, 16)
		name.AnchorPoint = Vector2.new(i - 1, 0)
		name.Position = UDim2.fromScale(i - 1, 0)
		paint(name, "TextColor3", mix(token, 0))
		local left = label(head, if i == 1 then "MyLeft" else "TheirLeft", Theme.Size.Title, 2)
		left.Size = UDim2.fromOffset(64, 30)
		left.AnchorPoint = Vector2.new(i - 1, 0)
		left.Position = UDim2.new(i - 1, 0, 0, 16)
		paint(left, "TextColor3", mix(token, 0))
		lefts[i] = left
	end
	local slots: { TextLabel } = {}
	for i = 1, Rules.THROWS do
		local slot = label(head, "Slot" .. i, Theme.Size.Heading, 2)
		slot.AnchorPoint = Vector2.new(0.5, 0)
		slot.Position = UDim2.new(0.5, (i - 2) * 52, 0, 8)
		slot.Size = UDim2.fromOffset(46, 34)
		slot.BackgroundTransparency = 0
		paint(slot, "BackgroundColor3", function()
			return Theme.color("well")
		end)
		Kit.new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = slot })
		slots[i] = slot
	end
	local hint = label(head, "Hint", Theme.Size.Label, 2)
	hint.FontFace = Theme.Bold
	hint.Position = UDim2.fromOffset(0, 48)
	hint.Size = UDim2.new(1, 0, 0, 20)
	paint(hint, "TextColor3", function()
		return Theme.color("text")
	end)

	-- The board ----------------------------------------------------------------

	local board = Kit.new("Frame", {
		Name = "Dartboard",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = block,
	})
	local numbers: { TextLabel } = {}
	local function spotScale(x: number, y: number): UDim2
		return UDim2.fromScale(0.5 + x * UNIT / 2, 0.5 - y * UNIT / 2)
	end
	if pictures then
		Pictures.new("dartBoard", { Name = "Art", Parent = board })
	else
		local function disc(radius: number, z: number, shade: Shade)
			local frame = box(board, "Disc", z, shade, 1)
			place(frame, 0.5, 0.5, radius * UNIT, radius * UNIT)
		end
		local black, cream = mix("edge", 0.75), white
		local red, green = mix("opp", 0.15), mix("good", 0.3)
		disc(1.25, 1, black)
		disc(Rules.DOUBLE_OUT, 2, cream)
		-- Part of a bed: a straight strip laid along each of its two edges. No band
		-- is more than twice as far out as it starts, so the pair fills it exactly.
		local function piece(bed: number, low: number, high: number, shade: Shade, z: number)
			local wide = math.min(high * 0.158, low * 0.312)
			for side = -1, 1, 2 do
				local turn = (bed - 1) * 18 + side * 9
				local ux, uy = math.sin(math.rad(turn)), math.cos(math.rad(turn))
				local mid, inward = (low + high) / 2, -side * wide / 2
				local frame = box(board, "Bed", z, shade)
				frame.Position = spotScale(ux * mid + uy * inward, uy * mid - ux * inward)
				frame.Size = UDim2.fromScale(wide * UNIT / 2, (high - low) * UNIT / 2)
				frame.Rotation = turn
			end
		end
		for bed = 1, 20 do
			local odd = bed % 2 == 1
			if odd then
				piece(bed, Rules.OUTER, 0.23, black, 3)
				piece(bed, 0.23, 0.45, black, 3)
				piece(bed, 0.45, Rules.TREBLE_IN, black, 3)
				piece(bed, Rules.TREBLE_OUT, Rules.DOUBLE_IN, black, 3)
			end
			piece(bed, Rules.TREBLE_IN, Rules.TREBLE_OUT, if odd then red else green, 4)
			piece(bed, Rules.DOUBLE_IN, Rules.DOUBLE_OUT, if odd then red else green, 4)
			local number = label(board, "Number", Theme.Size.Label, 5)
			number.Text = tostring(Rules.NUMBERS[bed])
			number.AnchorPoint = Vector2.new(0.5, 0.5)
			number.Position = spotScale(Rules.BEDS[bed][1] * 1.125, Rules.BEDS[bed][2] * 1.125)
			number.Size = UDim2.fromScale(0.1, 0.08)
			paint(number, "TextColor3", cream)
			table.insert(numbers, number)
		end
		disc(Rules.OUTER, 6, green)
		disc(Rules.BULL, 7, red)
	end

	-- A dart in the board, its tip at the frame's anchor. Yours has a round
	-- flight and theirs a square one, so colour is not the only difference.
	local function dart(name: string, z: number): (Frame, (owner: number) -> ())
		local frame = Kit.group({
			Name = name,
			AnchorPoint = Vector2.new(TIP, TIP),
			ZIndex = z,
			Visible = false,
			Parent = board,
		})
		local show: (number) -> ()
		if pictures then
			local art = Pictures.new("dartYou", { Name = "Art", ZIndex = z, Parent = frame })
			show = function(owner: number)
				Pictures.show(art, if owner == seat then "dartYou" else "dartOpp")
			end
		else
			local function part(
				x: number,
				y: number,
				w: number,
				h: number,
				shade: Shade,
				corner: number?
			): Frame
				local p = box(frame, "Part", z, shade, corner)
				place(p, x, y, w, h)
				return p
			end
			part(0.37, 0.37, 0.62, 0.05, white, 1).Rotation = 45
			part(0.4, 0.4, 0.3, 0.11, mix("quiet", 0.3), 1).Rotation = 45
			local round = part(0.68, 0.68, 0.34, 0.34, mix("you", 0), 1)
			local square = part(0.68, 0.68, 0.3, 0.3, mix("opp", 0))
			part(TIP, TIP, 0.08, 0.08, white, 1)
			show = function(owner: number)
				round.Visible = owner == seat
				square.Visible = owner ~= seat
			end
		end
		return frame, show
	end

	local stuck: { Frame } = {}
	local owners: { (number) -> () } = {}
	for i = 1, Rules.THROWS do
		stuck[i], owners[i] = dart("Stuck" .. i, 10 + i)
	end
	local flyer, flyerOwner = dart("Flying", 20)

	local ring = box(board, "Ring", 25)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
	local rim = Kit.new("UIStroke", { Thickness = 3, Parent = ring })
	paint(rim, "Color", mix("accent", 0))
	local edge = box(ring, "Edge", 25)
	place(edge, 0.5, 0.5, 1.35, 1.35)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = edge })
	paint(Kit.new("UIStroke", { Thickness = 1.5, Parent = edge }), "Color", white)
	local centre = box(ring, "Centre", 26, white, 1)
	centre.Position, centre.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(6, 6)
	ring.Visible = false

	local banner = label(board, "Banner", Theme.Size.Title, 40)
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.3)
	banner.BackgroundTransparency = 0
	banner.TextTruncate = Enum.TextTruncate.None
	paint(banner, "BackgroundColor3", function()
		return Theme.color("card")
	end)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = banner })
	banner.Visible = false

	-- The dart in your hand, pointing up.
	local held = Kit.group({
		Name = "Held",
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = 30,
		Parent = block,
	})
	if pictures then
		Pictures.new("heldYou", { Name = "Art", ZIndex = 30, Parent = held })
	else
		local function part(y: number, w: number, h: number, shade: Shade, corner: number?)
			local p = box(held, "Part", 30, shade, corner)
			place(p, 0.5, y, w, h)
			Kit.new("UIStroke", { Thickness = 1, Color = dark(), Parent = p })
		end
		part(0.12, 0.06, 0.2, white, 1)
		part(0.36, 0.2, 0.3, mix("quiet", 0.3), 4)
		part(0.6, 0.08, 0.2, white, 1)
		part(0.82, 0.8, 0.3, mix("you", 0), 12)
	end

	local zone = Kit.new("TextButton", {
		Name = "Zone",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, HEAD),
		Size = UDim2.new(1, 0, 1, -HEAD),
		ZIndex = 50,
		Parent = root,
	})

	-- Painting ---------------------------------------------------------------

	local hold: InputObject? = nil
	local press = Vector2.zero
	local samples: { Sample } = {}

	local function canThrow(): boolean
		return mine and not flying and not state.done and state.turn == seat and sent <= state.count
	end

	local function shown(): ({ any }, number)
		if #state.darts > 0 then
			return state.darts, state.turn
		elseif cleared then
			return {}, state.turn
		end
		return state.last, state.lastBy
	end

	local function status()
		if state.done then
			hint.Text = ""
		elseif state.turn ~= seat then
			hint.Text = "Their throw"
		elseif hold then
			hint.Text = "Let go or flick up to throw"
		else
			local number, mult = Rules.finisher(state.score[seat])
			hint.Text = if number
				then "To finish: hit " .. long(number, mult :: number)
				else "Drag down to aim, then let go"
		end
	end

	-- `hidden` leaves the newest dart out while it is still in the air.
	local function draw(hidden: boolean?)
		local darts, owner = shown()
		local count = #darts - (if hidden then 1 else 0)
		for i = 1, Rules.THROWS do
			local each = darts[i]
			local there = each ~= nil and i <= count
			stuck[i].Visible = there
			slots[i].Text = if there then short(each) else "-"
			slots[i].TextColor3 =
				Theme.color(if not there then "quiet" elseif owner == seat then "you" else "opp")
			if there then
				stuck[i].Position = spotScale(each.x, each.y)
				owners[i](owner)
			end
		end
		lefts[1].Text = tostring(state.score[seat])
		lefts[2].Text = tostring(state.score[3 - seat])
		held.Visible = canThrow()
		status()
	end

	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
		draw()
	end)

	-- Throwing ---------------------------------------------------------------

	local function say(text: string, token: Theme.Token)
		run += 1
		local this = run
		banner.Text = text
		banner.TextColor3 = Theme.color(token)
		banner.Size = UDim2.fromOffset(math.min(board.Size.X.Offset, banner.TextBounds.X + 40), 40)
		-- in the half the newest dart is not in
		local darts = shown()
		local newest = darts[#darts]
		banner.Position = UDim2.fromScale(0.5, if newest and newest.y > 0 then 0.68 else 0.32)
		banner.Visible = true
		Motion.pop(banner, 0.7)
		task.delay(1, function()
			if alive and run == this then
				banner.Visible = false
			end
		end)
	end

	-- The dart crossing to the board. Yields.
	local function fly(x: number, y: number, owner: number)
		flying = true
		held.Visible = false
		if not Motion.reduced() then
			local side = board.Size.X.Offset
			local target = spotScale(x, y)
			local goal = Vector2.new(target.X.Scale, target.Y.Scale)
			local hand = held.AbsolutePosition + held.AbsoluteSize * Vector2.new(0.5, 0.3)
			local from = (hand - board.AbsolutePosition) / math.max(1, side)
			flyerOwner(owner)
			flyer.Visible = true
			local started = os.clock()
			while alive and flying do
				local t = math.min(1, (os.clock() - started) / FLIGHT)
				local p = from:Lerp(goal, t)
				local size = 0.19 * (2.2 - 1.2 * t)
				flyer.Position = UDim2.fromScale(p.X, p.Y - math.sin(math.pi * t) * 0.08)
				flyer.Size = UDim2.fromScale(size, size)
				if t >= 1 then
					break
				end
				task.wait()
			end
		end
		flyer.Visible = false
		flying = false
		if alive then
			Sound.play("place")
		end
	end

	local function landed(event: any)
		local own = event.seat == seat
		local token: Theme.Token = if own then "you" else "opp"
		if event.bust then
			Sound.play("bad")
			say("Bust!", token)
		elseif state.score[event.seat] == 0 then
			Sound.play("good")
			say("Checked out!", token)
		elseif event.points == 0 then
			say("Missed", token)
		else
			say(tostring(event.points), token)
		end
	end

	-- Where the ring is for a finger at `point`.
	local function aim(point: Vector2): (number, number)
		local unit = math.max(1, board.AbsoluteSize.X * UNIT / 2)
		local pull = point - press
		local x = -pull.X * GAIN / unit
		local y = LOW + math.max(0, pull.Y) * GAIN / unit
		return math.clamp(x, -Rules.REACH, Rules.REACH), math.clamp(y, -Rules.REACH, Rules.REACH)
	end

	local function paintRing(point: Vector2)
		local x, y = aim(point)
		local sx, sy = Rules.sway(state.sway, math.max(0, ctx.now()))
		ring.Position = spotScale(x + sx, y + sy)
		ring.Visible = point.Y - press.Y >= CANCEL
		if ring.Visible then
			recorder.add(os.clock(), { (x + sx) * 1000, (y + sy) * 1000 })
		end
	end

	local function drop()
		hold = nil
		ring.Visible = false
		table.clear(samples)
	end

	local function throw(point: Vector2, at: number)
		local x, y = aim(point)
		local action = { dart = state.count + 1, x = x, y = y, at = at }
		local sx, sy = Rules.sway(state.sway, at)
		local lx, ly = x + sx, y + sy
		sent = action.dart
		local slot = #state.darts + 1
		action.watch = recorder.take({ lx * 1000, ly * 1000 })
		flying = true
		task.spawn(function()
			fly(lx, ly, seat)
			-- the server's answer may already be drawn
			if alive and state.count < action.dart and slot <= Rules.THROWS then
				local number, mult, points = Rules.hit(lx, ly)
				stuck[slot].Position = spotScale(lx, ly)
				owners[slot](seat)
				stuck[slot].Visible = true
				slots[slot].Text = short({ number = number, mult = mult, points = points })
				slots[slot].TextColor3 = Theme.color("you")
			end
		end)
		status()
		ctx.act(action)
	end

	local function sample(point: Vector2)
		local now = os.clock()
		table.insert(samples, { point = point, clock = now, at = math.max(0, ctx.now()) })
		while samples[1] and now - samples[1].clock > 0.3 do
			table.remove(samples, 1)
		end
		paintRing(point)
	end

	local last = Vector2.zero
	local function release(point: Vector2)
		-- A flick up throws from the bottom of the pull, as it was when it began.
		local now, at = os.clock(), math.max(0, ctx.now())
		local low: Sample? = nil
		for _, each in samples do
			if now - each.clock <= 0.25 and (not low or each.point.Y >= low.point.Y) then
				low = each
			end
		end
		if low and low.point.Y - point.Y > 24 and low.point.Y - point.Y > 400 * (now - low.clock) then
			point, at = low.point, low.at
		end
		drop()
		if canThrow() and point.Y - press.Y >= CANCEL then
			throw(point, at)
		else
			status()
		end
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if hold or not canThrow() then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		hold = input
		press = Vector2.new(input.Position.X, input.Position.Y)
		last = press
		recorder.clear() -- an aim that was given up is not part of this one
		if #state.darts == 0 then
			cleared = true
			draw()
		end
		status()
		local this = input
		-- the ring keeps swaying while the finger rests
		task.spawn(function()
			while alive and hold == this do
				sample(last)
				task.wait()
			end
		end)
	end))

	local function follows(input: InputObject): boolean
		local current = hold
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
			last = Vector2.new(input.Position.X, input.Position.Y)
			sample(last)
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			release(Vector2.new(input.Position.X, input.Position.Y))
		end
	end))

	-- Size and updates -------------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local side = math.floor(math.min(size.X, size.Y - HEAD))
		local spare = math.floor(size.Y - HEAD - side)
		local width = math.max(side, math.min(size.X, 420))
		block.Size = UDim2.fromOffset(width, HEAD + side + math.min(spare, 90))
		head.Size = UDim2.fromOffset(math.min(width, 460), HEAD)
		board.Size = UDim2.fromOffset(side, side)
		board.Position = UDim2.new(0.5, 0, 0, HEAD)
		local tall = math.clamp(spare, 64, 90)
		held.Size = UDim2.fromOffset(tall / 3, tall)
		-- With no room under the board the dart waits in the empty corner beside it.
		held.Position = if spare >= 56
			then UDim2.new(0.5, 0, 1, 0)
			else UDim2.new(0, math.min(width - tall / 6, (width + side) / 2), 1, 0)
		for i = 1, Rules.THROWS do
			stuck[i].Size = UDim2.fromScale(0.19, 0.19)
		end
		ring.Size = UDim2.fromOffset(side * 0.055, side * 0.055)
		for _, number in numbers do
			number.TextSize = math.max(10, math.floor(side * 0.05))
		end
		draw(flying)
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	task.defer(function()
		if alive then
			layout()
		end
	end)

	local function update(value: any, events: { Types.Event })
		state = value
		ctx.state = value
		cleared = false
		for _, event in events do
			if event.kind == "resync" then
				sent, flying = 0, false
				drop()
				draw()
				return
			end
		end
		for _, event in events do
			if event.kind == "dart" then
				if event.n == sent then
					while alive and flying do
						task.wait()
					end
				else
					drop()
					draw(true)
					local before = run
					hint.Text = "Their aim"
					Replay.play("Darts", events, function()
						return alive and run == before
					end, function(s: { number })
						ring.Position = spotScale(s[1] / 1000, s[2] / 1000)
						ring.Visible = true
					end)
					if not alive then
						return
					end
					ring.Visible = false
					fly((event :: any).x, (event :: any).y, (event :: any).seat)
				end
				if alive then
					draw()
					landed(event)
				end
				return
			elseif event.kind == "pass" then
				drop()
				say("Out of time", if event.seat == seat then "you" else "opp")
			end
		end
		if not flying then
			draw()
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				drop()
			end
			if not flying then
				draw()
			end
		end,
		destroy = function()
			alive = false
			run += 1
			drop()
			maid:clean()
		end,
	}
end

return RoundRestart(View)
