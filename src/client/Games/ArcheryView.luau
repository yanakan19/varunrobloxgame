--!strict
-- Archery. Pull down anywhere on the field: the bowstring draws back and the sight
-- rises up the target, swaying while you hold; let go to shoot. The landing is
-- worked out with the server's own rules, so it is drawn at once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.Archery.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local HEAD = 58
local PILL = 44 -- room for the wind over the target
local GAIN = 1.6 -- how far the sight moves for each pixel pulled
local LOW = -1.25 -- where the sight is with nothing pulled
local CANCEL = 14 -- a smaller pull than this is not a shot
local FLIGHT = 0.45
local FACE = 400 / 440 -- the scoring face, as a share of the target's width

type Shade = () -> Color3

local View = {}

local function dark(): Color3
	return Theme.color(if Theme.name == "dark" then "bg" else "text")
end

local function white(): Color3
	return Theme.color(if Theme.name == "dark" then "text" else "card")
end

local function mix(token: Theme.Token, amount: number): Shade
	return function()
		return Theme.color(token):Lerp(dark(), amount)
	end
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local alive = true
	local pictures = Pictures.has("play-archery")
	local mine = false -- may shoot
	local sent = 0 -- the arrow shot here and already drawn
	local flying = false
	local cleared = false -- the last turn's arrows taken out to start mine
	local run = 0

	local root = maid:add(Kit.group({ Name = "Archery", Parent = ctx.parent }))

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

	-- A straight bar from one point to another, in pixels.
	local function between(frame: Frame, from: Vector2, to: Vector2, thick: number)
		local d = to - from
		frame.Position = UDim2.fromOffset((from.X + to.X) / 2, (from.Y + to.Y) / 2)
		frame.Size = UDim2.fromOffset(d.Magnitude + thick / 2, thick)
		frame.Rotation = math.deg(math.atan2(d.Y, d.X))
	end

	-- This turn's arrows -------------------------------------------------------

	local head = Kit.group({ Name = "Head", Size = UDim2.new(1, 0, 0, HEAD), Parent = root })
	local slots: { TextLabel } = {}
	for i = 1, Rules.ARROWS do
		local slot = label(head, "Slot" .. i, Theme.Size.Heading, 2)
		slot.AnchorPoint = Vector2.new(0.5, 0)
		slot.Position = UDim2.new(0.5, (i - 2) * 56, 0, 0)
		slot.Size = UDim2.fromOffset(50, 32)
		slot.BackgroundTransparency = 0
		paint(slot, "BackgroundColor3", function()
			return Theme.color("well")
		end)
		Kit.new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = slot })
		slots[i] = slot
	end
	local hint = label(head, "Hint", Theme.Size.Label, 2)
	hint.FontFace = Theme.Bold
	hint.Position = UDim2.fromOffset(0, 36)
	hint.Size = UDim2.new(1, 0, 0, 20)
	paint(hint, "TextColor3", function()
		return Theme.color("text")
	end)

	-- The field ------------------------------------------------------------------

	local field = Kit.new("Frame", {
		Name = "Field",
		Position = UDim2.fromOffset(0, HEAD),
		Size = UDim2.new(1, 0, 1, -HEAD),
		ClipsDescendants = true,
		Corner = Theme.Corner.button,
		Parent = root,
	})
	paint(field, "BackgroundColor3", mix("good", 0.15))

	local target =
		Kit.group({ Name = "Target", AnchorPoint = Vector2.new(0.5, 0), ZIndex = 3, Parent = field })
	-- the scoring face: arrows and the sight are placed on it
	local face = Kit.group({ Name = "Face", AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Parent = field })
	local horizon: Frame? = nil
	if pictures then
		Pictures.new("archeryField", { Name = "Art", ZIndex = 1, Parent = field })
		Pictures.new("archeryTarget", { Name = "Art", ZIndex = 3, Parent = target })
	else
		local sky = box(field, "Sky", 1, function()
			return Theme.color("you")
				:Lerp(white(), 0.55)
				:Lerp(dark(), if Theme.name == "dark" then 0.45 else 0)
		end)
		sky.AnchorPoint = Vector2.zero
		horizon = sky
		for side = -1, 1, 2 do
			local leg = box(target, "Leg", 2, mix("near", 0.3), 3)
			place(leg, 0.5 + side * 0.27, 0.8, 0.07, 0.4)
			leg.Rotation = -side * 14
		end
		local straw = box(target, "Straw", 3, mix("accent", 0.3), 1)
		place(straw, 0.5, 220 / 520, 1, 440 / 520)
		local colours: { Shade } = { white, mix("edge", 0.6), mix("you", 0), mix("opp", 0), mix("accent", 0) }
		for ring = 10, 1, -1 do
			local shade = colours[math.ceil((11 - ring) / 2)]
			local d = FACE * ring / 10
			local disc = box(target, "Ring" .. ring, 14 - ring, shade, 1)
			place(disc, 0.5, 220 / 520, d, d * 440 / 520)
			local line = Kit.new("UIStroke", { Thickness = 1, Transparency = 0.5, Parent = disc })
			paint(line, "Color", if ring == 8 then white else dark)
		end
		target.ZIndex = 3
	end

	-- An arrow seen end on, stuck in the target: yours round and blue, theirs
	-- square and coral, so colour is not the only difference.
	local function marker(name: string, z: number): (Frame, (owner: number) -> ())
		local frame = Kit.group({
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = z,
			Visible = false,
			Parent = face,
		})
		local show: (number) -> ()
		if pictures then
			local art = Pictures.new("archeryYou", { Name = "Art", ZIndex = z, Parent = frame })
			show = function(owner: number)
				Pictures.show(art, if owner == seat then "archeryYou" else "archeryOpp")
			end
		else
			local function body(part: string, shade: Shade, corner: number?): Frame
				local p = box(frame, part, z, shade, corner)
				place(p, 0.5, 0.5, 0.82, 0.82)
				Kit.new("UIStroke", { Thickness = 2, Color = Color3.new(1, 1, 1), Parent = p })
				return p
			end
			local round = body("Round", mix("you", 0), 1)
			local square = body("Square", mix("opp", 0), 2)
			local nock = box(frame, "Nock", z + 1, dark, 1)
			place(nock, 0.5, 0.5, 0.25, 0.25)
			show = function(owner: number)
				round.Visible = owner == seat
				square.Visible = owner ~= seat
			end
		end
		return frame, show
	end

	local stuck: { Frame } = {}
	local owners: { (number) -> () } = {}
	for i = 1, Rules.ARROWS do
		stuck[i], owners[i] = marker("Stuck" .. i, 20 + i * 2)
	end
	local flyer, flyerOwner = marker("Flying", 30)

	local sight = box(face, "Sight", 34)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = sight })
	paint(Kit.new("UIStroke", { Thickness = 4, Parent = sight }), "Color", dark)
	local inner = box(sight, "Inner", 35)
	place(inner, 0.5, 0.5, 1, 1)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = inner })
	paint(Kit.new("UIStroke", { Thickness = 2, Parent = inner }), "Color", white)
	for i, at in { { 0, 0.5 }, { 1, 0.5 }, { 0.5, 0 }, { 0.5, 1 } } do
		local tick = box(sight, "Tick", 36, dark)
		tick.Position = UDim2.fromScale(at[1], at[2])
		tick.Size = if i <= 2 then UDim2.fromOffset(12, 3) else UDim2.fromOffset(3, 12)
	end
	local dot = box(sight, "Dot", 36, white, 1)
	dot.Position, dot.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(5, 5)
	paint(Kit.new("UIStroke", { Thickness = 1, Parent = dot }), "Color", dark)
	sight.Visible = false

	-- Wind: its strength, and an arrow pointing the way it pushes.
	local wind = Kit.new("Frame", {
		Name = "Wind",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(168, 32),
		ZIndex = 40,
		Corner = 1,
		Parent = field,
	})
	paint(wind, "BackgroundColor3", function()
		return Theme.color("card")
	end)
	local windText = label(wind, "Text", Theme.Size.Heading, 41)
	windText.Size = UDim2.new(0, 84, 1, 0)
	windText.Position = UDim2.fromOffset(6, 0)
	paint(windText, "TextColor3", function()
		return Theme.color("text")
	end)
	local shaft = box(wind, "Shaft", 41, function()
		return Theme.color("text")
	end, 2)
	local barbs: { Frame } = {}
	for i = 1, 2 do
		barbs[i] = box(wind, "Barb", 41, function()
			return Theme.color("text")
		end, 2)
	end

	-- The bow, seen from behind, with an arrow on the string.
	local bow = Kit.group({ Name = "Bow", AnchorPoint = Vector2.new(0.5, 1), ZIndex = 45, Parent = field })
	local strings: { Frame } = {}
	for i = 1, 2 do
		strings[i] = box(bow, "String", 46, white)
		paint(Kit.new("UIStroke", { Thickness = 1, Transparency = 0.4, Parent = strings[i] }), "Color", dark)
	end
	local limbs: { Frame } = {}
	if pictures then
		Pictures.new("archeryBow", { Name = "Art", ZIndex = 47, Parent = bow })
	else
		for i = 1, 5 do
			limbs[i] = box(bow, "Limb", 47, mix("near", if i == 3 then 0.6 else 0.15), 1)
			paint(Kit.new("UIStroke", { Thickness = 1.5, Parent = limbs[i] }), "Color", dark)
		end
	end
	local nocked =
		Kit.group({ Name = "Nocked", AnchorPoint = Vector2.new(0.5, 1), ZIndex = 48, Parent = bow })
	if pictures then
		Pictures.new("archeryArrow", { Name = "Art", ZIndex = 48, Parent = nocked })
	else
		local function part(x: number, y: number, w: number, h: number, shade: Shade, corner: number?): Frame
			local p = box(nocked, "Part", 48, shade, corner)
			place(p, x, y, w, h)
			Kit.new(
				"UIStroke",
				{ Thickness = 1, Color = Color3.new(0, 0, 0), Transparency = 0.3, Parent = p }
			)
			return p
		end
		part(0.5, 0.52, 0.22, 0.9, white, 2)
		part(0.5, 0.06, 0.6, 0.09, mix("quiet", 0.4), 1)
		for side = -1, 1, 2 do
			part(0.5 + side * 0.28, 0.86, 0.3, 0.18, mix("you", 0), 3).Rotation = side * 8
		end
	end

	local banner = label(field, "Banner", Theme.Size.Title, 60)
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.BackgroundTransparency = 0
	banner.TextTruncate = Enum.TextTruncate.None
	paint(banner, "BackgroundColor3", function()
		return Theme.color("card")
	end)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = banner })
	banner.Visible = false

	local zone = Kit.new("TextButton", {
		Name = "Zone",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, HEAD),
		Size = UDim2.new(1, 0, 1, -HEAD),
		ZIndex = 100,
		Parent = root,
	})

	-- Painting ---------------------------------------------------------------

	local hold: InputObject? = nil
	local press = Vector2.zero
	local bowW, bowH = 0, 0

	local function spot(x: number, y: number): UDim2
		return UDim2.fromScale(0.5 + x / 2, 0.5 - y / 2)
	end

	-- The bow and string, drawn back by `pull` from 0 to 1.
	local function drawBow(pull: number)
		local tipL, tipR = Vector2.new(bowW * 0.03, bowH * 0.82), Vector2.new(bowW * 0.97, bowH * 0.82)
		local nock = Vector2.new(bowW / 2, bowH * (0.82 + 0.16 * pull))
		between(strings[1], tipL, nock, 2)
		between(strings[2], nock, tipR, 2)
		nocked.Position = UDim2.fromOffset(nock.X, nock.Y + 4)
	end

	local function shape()
		local points =
			{ { 0.03, 0.82 }, { 0.17, 0.46 }, { 0.4, 0.34 }, { 0.6, 0.34 }, { 0.83, 0.46 }, { 0.97, 0.82 } }
		for i, limb in limbs do
			local a, b = points[i], points[i + 1]
			local thick = bowH * (if i == 3 then 0.17 elseif i == 2 or i == 4 then 0.12 else 0.08)
			between(limb, Vector2.new(a[1] * bowW, a[2] * bowH), Vector2.new(b[1] * bowW, b[2] * bowH), thick)
		end
		nocked.Size = UDim2.fromOffset(math.max(10, bowH * 0.13), bowH * 0.95)
		drawBow(0)
	end

	local function canShoot(): boolean
		return mine and not flying and not state.done and state.turn == seat and sent <= state.count
	end

	local function shown(): ({ any }, number)
		local owner: number = state.turn
		local shots = state.shots[owner]
		local n = #shots % Rules.ARROWS
		if n == 0 or state.done then
			if cleared and not state.done then
				return {}, owner
			end
			owner = state.lastBy
			shots = state.shots[owner] or {}
			n = math.min(#shots, Rules.ARROWS)
		end
		local out = {}
		for i = #shots - n + 1, #shots do
			table.insert(out, shots[i])
		end
		return out, owner
	end

	local function status()
		if state.done then
			hint.Text = ""
		elseif state.turn ~= seat then
			hint.Text = "Their shot"
		elseif hold then
			hint.Text = "Let go to shoot"
		elseif Motion.reduced() then
			hint.Text = "Pull down. Steady sight, stronger wind"
		else
			local n = math.min(state.arrows, #state.shots[seat] + 1)
			hint.Text = `Arrow {n} of {state.arrows}: pull down, let go`
		end
	end

	local function breeze()
		local strength: number = state.wind
		wind.Visible = strength ~= 0 and not state.done
		windText.Text = "Wind " .. math.abs(strength)
		local way = if strength >= 0 then 1 else -1
		local length = 16 + math.abs(strength) * 8
		local tail, tip = Vector2.new(124 - way * length / 2, 16), Vector2.new(124 + way * length / 2, 16)
		between(shaft, tail, tip, 4)
		for i, barb in barbs do
			between(barb, tip - Vector2.new(way * 8, if i == 1 then 8 else -8), tip, 4)
		end
	end

	-- `hidden` leaves the newest arrow out while it is still in the air.
	local function draw(hidden: boolean?)
		local shots, owner = shown()
		local count = #shots - (if hidden then 1 else 0)
		for i = 1, Rules.ARROWS do
			local each = shots[i]
			local there = each ~= nil and i <= count
			stuck[i].Visible = there and not each.pass
			slots[i].Text = if not there then "-" elseif each.pass then "x" else tostring(each.points)
			slots[i].TextColor3 =
				Theme.color(if not there then "quiet" elseif owner == seat then "you" else "opp")
			if there then
				stuck[i].Position = spot(each.x, each.y)
				owners[i](owner)
			end
		end
		nocked.Visible = canShoot()
		if not hold then
			drawBow(0)
		end
		breeze()
		status()
	end

	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
		draw()
	end)

	-- Shooting ---------------------------------------------------------------

	local function say(text: string, token: Theme.Token)
		run += 1
		local this = run
		banner.Text = text
		banner.TextColor3 = Theme.color(token)
		banner.Size = UDim2.fromOffset(math.min(field.AbsoluteSize.X - 8, banner.TextBounds.X + 40), 40)
		-- in the half of the target the newest arrow is not in
		local shots = shown()
		local newest = shots[#shots]
		local half = face.Size.Y.Offset / 2
		local y = face.Position.Y.Offset + (if newest and newest.y < 0 then -0.5 else 0.5) * half
		banner.Position = UDim2.new(0.5, 0, 0, y)
		banner.Visible = true
		Motion.pop(banner, 0.7)
		task.delay(1.1, function()
			if alive and run == this then
				banner.Visible = false
			end
		end)
	end

	-- The arrow going to the target, the wind bending it. Yields.
	local function fly(x: number, y: number, push: number, owner: number)
		flying = true
		nocked.Visible = false
		drawBow(0)
		if not Motion.reduced() then
			local side = math.max(1, face.AbsoluteSize.X)
			local hand = bow.AbsolutePosition + bow.AbsoluteSize * Vector2.new(0.5, 0.4)
			local from = (hand - face.AbsolutePosition) / side
			local goal = Vector2.new(0.5 + x / 2, 0.5 - y / 2)
			local drift = Vector2.new(push / 2, 0)
			flyerOwner(owner)
			flyer.Visible = true
			local started = os.clock()
			while alive and flying do
				local t = math.min(1, (os.clock() - started) / FLIGHT)
				local p = from:Lerp(goal - drift, t) + drift * (t * t)
				local size = 0.115 * (3 - 2 * t)
				flyer.Position = UDim2.fromScale(p.X, p.Y - math.sin(math.pi * t) * 0.15)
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
		local token: Theme.Token = if event.seat == seat then "you" else "opp"
		if event.points == 10 then
			Sound.play("good")
			say("Bullseye! 10", token)
		elseif event.points == 0 then
			say("Missed", token)
		else
			say("+" .. event.points, token)
		end
	end

	-- Where the sight is for a finger at `point`.
	local function aim(point: Vector2): (number, number)
		local unit = math.max(130, face.AbsoluteSize.X / 2)
		local pull = point - press
		local x = -pull.X * GAIN / unit
		local y = LOW + math.max(0, pull.Y) * GAIN / unit
		return math.clamp(x, -Rules.REACH, Rules.REACH), math.clamp(y, -Rules.REACH, Rules.REACH)
	end

	local function paintSight(point: Vector2)
		local x, y = aim(point)
		if not Motion.reduced() then
			local sx, sy = Rules.sway(state.sway, math.max(0, ctx.now()))
			x, y = x + sx, y + sy
		end
		sight.Position = spot(x, y)
		local pulled = point.Y - press.Y
		sight.Visible = pulled >= CANCEL
		drawBow(math.clamp(pulled / 160, 0, 1))
	end

	local function drop()
		hold = nil
		sight.Visible = false
		drawBow(0)
	end

	local function shoot(point: Vector2)
		local x, y = aim(point)
		local at = math.max(0, ctx.now())
		local steady = Motion.reduced()
		local action =
			{ arrow = state.count + 1, x = x, y = y, at = at, steady = if steady then true else nil }
		local lx, ly = Rules.land(state.sway, state.wind, x, y, at, steady)
		local push = state.wind * Rules.PUSH
		sent = action.arrow
		local slot = #state.shots[seat] % Rules.ARROWS + 1
		flying = true
		task.spawn(function()
			fly(lx, ly, push, seat)
			-- the server's answer may already be drawn
			if alive and state.count < action.arrow then
				stuck[slot].Position = spot(lx, ly)
				owners[slot](seat)
				stuck[slot].Visible = true
				slots[slot].Text = tostring(Rules.points(lx, ly))
				slots[slot].TextColor3 = Theme.color("you")
			end
		end)
		status()
		ctx.act(action)
	end

	local last = Vector2.zero
	local function release(point: Vector2)
		drop()
		if canShoot() and point.Y - press.Y >= CANCEL then
			shoot(point)
		else
			status()
		end
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if hold or not canShoot() then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		hold = input
		press = Vector2.new(input.Position.X, input.Position.Y)
		last = press
		if #state.shots[seat] % Rules.ARROWS == 0 then
			cleared = true
			draw()
		end
		banner.Visible = false
		status()
		local this = input
		-- the sight keeps swaying while the finger rests
		task.spawn(function()
			while alive and hold == this do
				paintSight(last)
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
			paintSight(last)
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
		if size.X < 1 or size.Y <= HEAD then
			return
		end
		local w, h = size.X, size.Y - HEAD
		local side = math.floor(math.min(w - 20, h - PILL - math.max(64, h * 0.17), 430))
		local top = PILL + math.floor(math.clamp((h - PILL - side - 120) * 0.4, 0, 60))
		target.Position = UDim2.fromOffset(w / 2, top)
		target.Size = UDim2.fromOffset(side, side * 520 / 440)
		face.Position = UDim2.fromOffset(w / 2, top + side / 2)
		face.Size = UDim2.fromOffset(side * FACE, side * FACE)
		local sky = horizon
		if sky then
			sky.Size = UDim2.fromOffset(w, top + side * 0.62)
		end
		bowH = math.floor(math.clamp(h - top - side + 8, 64, 140))
		bowW = math.floor(math.min(w - 12, bowH * 3.6))
		bow.Position = UDim2.fromOffset(w / 2, h)
		bow.Size = UDim2.fromOffset(bowW, bowH)
		shape()
		for i = 1, Rules.ARROWS do
			stuck[i].Size = UDim2.fromScale(0.115, 0.115)
		end
		local ring = math.max(26, side * 0.12)
		sight.Size = UDim2.fromOffset(ring, ring)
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
			local e: any = event
			if e.kind == "arrow" then
				if e.n == sent then
					while alive and flying do
						task.wait()
					end
				else
					drop()
					draw(true)
					fly(e.x, e.y, e.wind, e.seat)
				end
				if alive then
					draw()
					landed(e)
				end
				return
			elseif e.kind == "pass" then
				drop()
				say("Out of time", if e.seat == seat then "you" else "opp")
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

return View
