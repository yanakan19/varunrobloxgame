--!strict
-- Tank Duel. Drag on the field (or use the two sliders) to set the angle and power,
-- then Fire. Your tank is always drawn on the left, so the second seat sees the
-- field mirrored. The flight is worked out with the server's own physics.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local RoundRestart = require(script.Parent.RoundRestart)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.TankDuel.Physics)
local Rules = require(ReplicatedStorage.Shared.Games.TankDuel.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local TALL = 0.8 -- the field's usual height, as a share of its width
local CONTROLS = 100 -- two sliders side by side, a gap and the Fire button
local TRAIL = 30 -- dots along the other side's last shot
local AIM = 5 -- dots showing where the barrel points

type Shade = () -> Color3
type Slider = { button: TextButton, show: (share: number, text: string) -> () }

local View = {}

local function mix(token: Theme.Token, other: Theme.Token, light: number, dark: number): Shade
	return function()
		return Theme.color(token):Lerp(Theme.color(other), if Theme.name == "dark" then dark else light)
	end
end

local function plain(token: Theme.Token): Shade
	return mix(token, token, 0, 0)
end

local function white(): Color3
	return Theme.color(if Theme.name == "dark" then "text" else "card")
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local alive = true
	local pictures = Pictures.has("play-tanks")
	local mine = false
	local sent = 0 -- the shot fired here and already flown
	local flying = false
	local angle: number, power: number = state.aims[seat][1], state.aims[seat][2]
	local run = 0
	local width, height, unit = 0, 0, 1

	local root = maid:add(Kit.group({ Name = "TankDuel", Parent = ctx.parent }))
	local block = Kit.group({
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = root,
	})
	local scene = Kit.new("Frame", {
		Name = "Field",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		ClipsDescendants = true,
		Corner = 12,
		Parent = block,
	})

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

	local function at(object: GuiObject, x: number, y: number, w: number?, h: number?)
		object.Position = UDim2.fromOffset(x, y)
		if w then
			object.Size = UDim2.fromOffset(w, h or w)
		end
	end

	-- Field units to pixels, seen from this seat.
	local function mirrored(x: number): number
		return if seat == 1 then x else Physics.WIDTH - x
	end
	local function pixel(x: number, y: number): (number, number)
		return mirrored(x) * unit, height - y * unit
	end

	-- The sky and the land ----------------------------------------------------

	paint(scene, "BackgroundColor3", plain("youSoft"))
	local sky: ImageLabel? = nil
	local decor: { { frame: Frame, x: number, y: number, w: number, h: number } } = {}
	if pictures then
		sky = Pictures.new("tankSky", { Name = "Sky", Parent = scene })
		paint(sky :: ImageLabel, "ImageColor3", function()
			return if Theme.name == "dark"
				then Theme.color("quiet"):Lerp(Theme.color("brand"), 0.4)
				else Theme.color("card")
		end)
	else
		local function shape(name: string, shade: Shade, x: number, y: number, w: number, h: number)
			table.insert(decor, { frame = box(scene, name, 1, shade, 1), x = x, y = y, w = w, h = h })
		end
		local cloud = mix("card", "line", 0, 1)
		shape("Sun", plain("accent"), 80, 66, 9, 9)
		for _, c in { { 20, 62 }, { 56, 70 }, { 88, 48 } } do
			shape("Cloud", cloud, c[1], c[2], 14, 5)
			shape("Cloud", cloud, c[1] - 2, c[2] + 2, 7, 6)
		end
	end

	local columns: { Frame } = {}
	local grass: { Frame } = {}
	local earth = mix("near", "edge", 0.15, 0.6)
	local green = mix("good", "edge", 0, 0.3)
	for i = 1, Physics.WIDTH do
		local column = box(scene, "Ground", 3, earth)
		column.AnchorPoint = Vector2.zero
		columns[i] = column
		grass[i] = box(scene, "Grass", 4, green, 1)
	end

	local function drawLand()
		local heights: { number } = state.heights
		for i = 1, Physics.WIDTH do
			local a = heights[if seat == 1 then i else Physics.WIDTH + 2 - i]
			local b = heights[if seat == 1 then i + 1 else Physics.WIDTH + 1 - i]
			local x0, x1 = math.floor((i - 1) * unit), math.floor(i * unit)
			local top = math.floor(height - math.min(a, b) * unit)
			at(columns[i], x0, top, x1 - x0 + 1, math.max(0, height - top))
			-- a strip along the slope, just under it, hides the steps
			local dx, dy = unit, (a - b) * unit
			local long = math.sqrt(dx * dx + dy * dy)
			local thick = math.max(3, unit * 1.5)
			local half = thick / 2
			at(
				grass[i],
				(i - 0.5) * unit - dy / long * half,
				height - (a + b) / 2 * unit + dx / long * half,
				long + thick * 0.7,
				thick
			)
			grass[i].Rotation = math.deg(math.atan2(dy, dx))
		end
	end

	-- Dots, tanks and the shell -------------------------------------------------

	local trail: { Frame } = {}
	for i = 1, TRAIL do
		trail[i] = box(scene, "Trail", 5, plain("opp"), 1)
		trail[i].BackgroundTransparency = 0.45
		trail[i].Visible = false
	end
	local guide: { Frame } = {}
	for i = 1, AIM do
		guide[i] = box(scene, "Guide", 9, plain("you"), 1)
		Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "card" }, Parent = guide[i] })
		guide[i].Visible = false
	end

	-- `side` 1 is yours (left, blue, round turret), 2 theirs (right, coral, square).
	local tanks: { { body: Frame, barrel: GuiObject, bar: Frame, fill: Frame } } = {}
	for side = 1, 2 do
		local token: Theme.Token = if side == 1 then "you" else "opp"
		local barrel: GuiObject
		if pictures then
			barrel = Pictures.new("tankBarrel", { Name = "Barrel" .. side, ZIndex = 6, Parent = scene })
			barrel.AnchorPoint = Vector2.new(0.5, 0.5)
		else
			barrel = box(scene, "Barrel" .. side, 6, mix("quiet", "edge", 0.5, 0.2), 1)
		end
		local body = box(scene, "Tank" .. side, 7)
		body.AnchorPoint = Vector2.new(0.5, 86 / 160)
		if pictures then
			Pictures.new(
				if side == 1 then "tankYou" else "tankOpp",
				{ Name = "Art", ZIndex = 7, Parent = body }
			)
		else
			local function part(x: number, y: number, w: number, h: number, shade: Shade, corner: number?)
				local p = box(body, "Part", 7, shade, corner)
				p.Position, p.Size = UDim2.fromScale(x, y), UDim2.fromScale(w, h)
				Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "edge" }, Parent = p })
				return p
			end
			part(0.5, 0.52, 0.34, 0.45, plain(token), if side == 1 then 1 else 2)
			part(0.5, 0.67, 0.78, 0.22, plain(token), 4)
			part(0.5, 0.82, 0.92, 0.25, mix("edge", "quiet", 0, 0.3), 1)
			for n = -1, 1 do
				part(0.5 + n * 0.27, 0.82, 0.1, 0.14, white, 1)
			end
		end
		local bar = box(scene, "Health" .. side, 12, mix("card", "well", 0, 0), 1)
		Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "edge" }, Parent = bar })
		local fill = box(bar, "Fill", 13, plain(token), 1)
		fill.AnchorPoint = Vector2.zero
		tanks[side] = { body = body, barrel = barrel, bar = bar, fill = fill }
	end

	local shell: GuiObject
	if pictures then
		shell = Pictures.new("tankShell", { Name = "Shell", ZIndex = 15, Parent = scene })
		shell.AnchorPoint = Vector2.new(0.5, 0.5)
	else
		shell = box(scene, "Shell", 15, mix("edge", "text", 0, 1), 1)
		Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "card" }, Parent = shell })
	end
	shell.Visible = false
	local puff: GuiObject
	if pictures then
		puff = Pictures.new("tankPuff", { Name = "Puff", ZIndex = 16, Parent = scene })
		puff.AnchorPoint = Vector2.new(0.5, 0.5)
	else
		puff = box(scene, "Puff", 16, mix("near", "card", 0.6, 0.45), 1)
	end
	puff.Visible = false

	-- Words -----------------------------------------------------------------

	local function pill(name: string, size: number, z: number): TextLabel
		local text = Kit.text("", size, {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			FontFace = Theme.Title,
			TextXAlignment = Enum.TextXAlignment.Center,
			-- sized to their words, so nothing to cut short
			TextTruncate = Enum.TextTruncate.None,
			BackgroundTransparency = 0,
			ZIndex = z,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = scene,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = text })
		return text
	end
	local wind = pill("Wind", Theme.Size.Body, 20)
	local shots = pill("Shots", Theme.Size.Tag, 20)
	local hint = pill("Hint", Theme.Size.Label, 20)
	hint.Text = "Drag to aim, then Fire"
	hint.FontFace = Theme.Bold
	local banner = pill("Banner", Theme.Size.Heading, 25)
	banner.Visible = false

	local function fit(text: TextLabel, tall: number)
		text.Size = UDim2.fromOffset(math.min(width - 8, text.TextBounds.X + 24), tall)
	end

	local zone = Kit.new("TextButton", {
		Name = "AimZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = scene,
	})

	-- Controls ----------------------------------------------------------------

	local controls = Kit.group({
		Name = "Controls",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Parent = block,
	})

	local function slider(name: string, x: number): Slider
		local button = Kit.new("TextButton", {
			Name = name,
			AnchorPoint = Vector2.new(x, 0),
			Position = UDim2.fromScale(x, 0),
			Size = UDim2.new(0.5, -4, 0, 44),
			BackgroundTransparency = 0,
			Corner = 12,
			Theme = { BackgroundColor3 = "well" },
			Parent = controls,
		})
		local reading = Kit.text("", Theme.Size.Label, {
			Name = "Reading",
			Position = UDim2.fromOffset(0, 3),
			Size = UDim2.new(1, 0, 0, 20),
			FontFace = Theme.Bold,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 4,
			Parent = button,
		})
		Kit.new("Frame", {
			Name = "Track",
			Position = UDim2.new(0, 10, 1, -14),
			Size = UDim2.new(1, -20, 0, 6),
			Corner = 1,
			Theme = { BackgroundColor3 = "line" },
			Parent = button,
		})
		local fill = Kit.new("Frame", {
			Name = "Fill",
			Position = UDim2.new(0, 10, 1, -14),
			Corner = 1,
			ZIndex = 2,
			Theme = { BackgroundColor3 = "you" },
			Parent = button,
		})
		local knob = Kit.new("Frame", {
			Name = "Knob",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(16, 16),
			Corner = 1,
			ZIndex = 3,
			Theme = { BackgroundColor3 = "you" },
			Parent = button,
		})
		return {
			button = button,
			show = function(share: number, text: string)
				reading.Text = text
				fill.Size = UDim2.new(share, -20 * share, 0, 6)
				knob.Position = UDim2.new(share, 10 - 20 * share, 1, -11)
			end,
		}
	end
	local angles = slider("AngleSlider", 0)
	local powers = slider("PowerSlider", 1)

	local fire: () -> ()
	local button = Kit.button("Fire", "main", function()
		fire()
	end, {
		Name = "Fire",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 48),
		Parent = controls,
	})

	-- Painting ----------------------------------------------------------------

	local function canFire(): boolean
		return mine and not flying and not state.done and state.turn == seat and sent <= state.count
	end

	local function tankPoint(owner: number): (number, number)
		local x = state.tanks[owner]
		return pixel(x, Physics.height(state.heights, x) + Physics.BODY)
	end

	local function placeBarrel(side: number, degrees: number)
		local px, py = tankPoint(if side == 1 then seat else 3 - seat)
		local turn = if side == 1 then -degrees else degrees - 180
		local barrel = tanks[side].barrel
		barrel.Rotation = turn
		if pictures then
			at(barrel, px, py, unit * Physics.BARREL * 224 / 108, unit * 2)
		else
			local long = unit * Physics.BARREL
			local r = math.rad(turn)
			at(barrel, px + math.cos(r) * long / 2, py + math.sin(r) * long / 2, long, unit * 1.3)
		end
	end

	local function paintAim()
		local ready = canFire()
		placeBarrel(1, angle)
		local px, py = tankPoint(seat)
		local r = math.rad(angle)
		for i, dot in guide do
			dot.Visible = ready
			local d = unit * (Physics.BARREL + 1 + power / 100 * 16 * i / AIM)
			at(dot, px + math.cos(r) * d, py - math.sin(r) * d, math.max(4, unit * (1.4 - i * 0.12)))
		end
		angles.show((angle - 5) / 84, `Angle {angle}°`)
		powers.show((power - 10) / 90, `Power {power}`)
		button.Active = ready
		button.AutoButtonColor = ready
		button.BackgroundTransparency = if ready then 0 else 0.55
		button.TextTransparency = if ready then 0 else 0.4
		-- only until the first shot: after that the land under it matters
		hint.Visible = ready and state.left[seat] == Rules.CAP
		fit(hint, 24)
	end

	local function paintTrail()
		local path: { number } = state.paths[3 - seat]
		local points = #path // 2
		for i, dot in trail do
			local shown = points > 1 and not flying and i <= math.min(TRAIL, points)
			dot.Visible = shown
			if shown then
				local n = 1 + math.floor((i - 1) / math.max(1, math.min(TRAIL, points) - 1) * (points - 1))
				local x, y = pixel(path[n * 2 - 1], path[n * 2])
				at(dot, x, y, math.max(3, unit * 0.8))
			end
		end
	end

	local function draw()
		drawLand()
		for side = 1, 2 do
			local owner = if side == 1 then seat else 3 - seat
			local tank = tanks[side]
			local px, py = tankPoint(owner)
			at(tank.body, px, py, unit * 10, unit * 20 / 3)
			local wide = math.max(30, unit * 10)
			-- on the ground under the tank, clear of the barrel and the aim dots
			at(tank.bar, px, py + unit * 3 + 14, wide, 8)
			tank.fill.Size = UDim2.fromOffset(wide * state.score[owner] / 100, 8)
			tank.fill.Visible = state.score[owner] > 0
		end
		placeBarrel(2, state.aims[3 - seat][1])
		local w: number = if seat == 1 then state.wind else -state.wind
		wind.Text = if w == 0 then "No wind" elseif w > 0 then `Wind {w}  >>` else `<<  Wind {-w}`
		fit(wind, 26)
		local left: number = state.left[seat]
		shots.Text = if left == 1 then "Last shot" else `{left} shots left`
		shots.Visible = not state.done
		fit(shots, 18)
		paintTrail()
		paintAim()
	end

	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
		draw()
	end)

	-- Flying and landing --------------------------------------------------------

	-- The shell along its path, in real time. Yields.
	local function fly(path: { number }, time: number)
		flying = true
		hint.Visible = false
		for _, dot in guide do
			dot.Visible = false
		end
		paintTrail()
		Sound.play("place")
		if not Motion.reduced() then
			local points = #path // 2
			local gap = Physics.SAMPLE * Physics.STEP
			local started = os.clock()
			local size = math.max(6, unit * 1.8)
			shell.Visible = true
			while alive and flying do
				local t = math.min(time, os.clock() - started)
				local i = math.min(points - 1, math.floor(t / gap) + 1)
				local from = (i - 1) * gap
				local to = if i + 1 == points then time else i * gap
				local f = math.clamp((t - from) / math.max(1e-6, to - from), 0, 1)
				local x, y = pixel(
					path[i * 2 - 1] + (path[i * 2 + 1] - path[i * 2 - 1]) * f,
					path[i * 2] + (path[i * 2 + 2] - path[i * 2]) * f
				)
				-- held at the top edge while it is above the picture
				at(shell, x, math.max(size / 2, y), size)
				if t >= time then
					break
				end
				task.wait()
			end
		end
		shell.Visible = false
		flying = false
	end

	-- Dust where it fell, and what it did.
	local function land(event: any)
		run += 1
		local this = run
		local own = event.seat == seat
		local words = "Missed"
		local them, me = event.damage[3 - seat], event.damage[seat]
		if them > 0 and me > 0 then
			words = `Both hit: them {them}, you {me}`
		elseif them > 0 then
			words = if them >= 50 then `Direct hit! {them}` else `Hit them for {them}`
		elseif me > 0 then
			words = `You lose {me}`
		elseif event.hit == "out" then
			words = "Off the field"
		end
		banner.Text = words
		banner.TextColor3 = Theme.color(if own then "you" else "opp")
		banner.Visible = true
		fit(banner, 34)
		at(banner, width / 2, 72)
		Sound.play(if them > 0 then "good" elseif me > 0 then "bad" else "tap")
		if event.hit ~= "out" and not Motion.reduced() then
			local x, y = pixel(event.x, event.y)
			local big = unit * Physics.CRATER * 2.2
			at(puff, x, y, big * 0.4)
			puff.Visible = true
			local fade = if pictures then "ImageTransparency" else "BackgroundTransparency"
			(puff :: any)[fade] = 0
			Motion.to(puff, 0.5, { Size = UDim2.fromOffset(big, big), [fade] = 1 })
		end
		task.delay(1.2, function()
			if alive and run == this then
				banner.Visible = false
				puff.Visible = false
			end
		end)
	end

	fire = function()
		if not canFire() then
			return
		end
		local action = { shot = state.count + 1, angle = angle, power = power }
		local flight = Physics.fly(state.heights, state.tanks, seat, angle, power, state.wind)
		sent = action.shot
		flying = true
		banner.Visible = false
		paintAim()
		task.spawn(fly, flight.path, flight.time)
		ctx.act(action)
	end

	-- Choosing ------------------------------------------------------------------

	local held: InputObject? = nil
	local holding: "aim" | "angle" | "power" = "aim"

	local function move(point: Vector2)
		if not canFire() then
			return
		end
		if holding == "aim" then
			local px, py = tankPoint(seat)
			local dx = point.X - scene.AbsolutePosition.X - px
			local dy = py - (point.Y - scene.AbsolutePosition.Y)
			local long = math.sqrt(dx * dx + dy * dy)
			if long < 16 then
				return
			end
			angle = math.clamp(math.floor(math.deg(math.atan2(math.max(0, dy), dx)) + 0.5), 5, 89)
			power = math.clamp(math.floor(long / (width * 0.6) * 100 + 0.5), 10, 100)
		else
			local bar = if holding == "angle" then angles.button else powers.button
			local share = math.clamp(
				(point.X - bar.AbsolutePosition.X - 10) / math.max(1, bar.AbsoluteSize.X - 20),
				0,
				1
			)
			if holding == "angle" then
				angle = 5 + math.floor(share * 84 + 0.5)
			else
				power = 10 + math.floor(share * 90 + 0.5)
			end
		end
		paintAim()
	end

	local function screenPoint(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end

	for what, object in
		{ aim = zone, angle = angles.button, power = powers.button } :: { [string]: TextButton }
	do
		maid:add(object.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if held or not canFire() then
				return
			end
			if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
				return
			end
			held, holding = input, what :: any
			move(screenPoint(input))
		end))
	end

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
			move(screenPoint(input))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			held = nil
		end
	end))

	-- Size and updates ----------------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local room = size.Y - CONTROLS - 8
		width = math.floor(math.max(100, math.min(size.X, room / TALL)))
		-- a tall screen gets more sky
		height = math.floor(math.min(room, width * 1.15))
		unit = width / Physics.WIDTH
		block.Size = UDim2.fromOffset(math.max(width, math.min(size.X, 300)), height + 8 + CONTROLS)
		scene.Size = UDim2.fromOffset(width, height)
		controls.Size = UDim2.new(1, 0, 0, CONTROLS)
		if sky then
			local across = math.min(1, TALL * width / height)
			Pictures.show(sky, "tankSky", across)
		end
		for _, each in decor do
			at(each.frame, each.x * unit, height - each.y * unit, each.w * unit, each.h * unit)
		end
		at(wind, width / 2, 20)
		at(shots, width / 2, 44)
		at(hint, width / 2, height - 16)
		draw()
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	task.defer(function()
		if alive then
			layout()
		end
	end)

	local function update(value: any, events: { Types.Event })
		for _, event in events do
			if event.kind == "resync" then
				state, ctx.state = value, value
				sent, flying, held = 0, false, nil
				banner.Visible = false
				draw()
				return
			end
		end
		for _, event: any in events do
			if event.kind == "shot" then
				held = nil
				if event.n == sent then
					while alive and flying do
						task.wait()
					end
				else
					local side = if event.seat == seat then 1 else 2
					placeBarrel(side, event.angle)
					fly(event.path, event.time)
				end
				if not alive then
					return
				end
				state, ctx.state = value, value
				draw()
				land(event)
				return
			elseif event.kind == "pass" then
				banner.Text = "Out of time"
				banner.TextColor3 = Theme.color(if event.seat == seat then "you" else "opp")
				banner.Visible = true
				fit(banner, 34)
				at(banner, width / 2, 72)
				run += 1
				local this = run
				task.delay(1.2, function()
					if alive and run == this then
						banner.Visible = false
					end
				end)
			end
		end
		state, ctx.state = value, value
		draw()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				held = nil
			end
			if not flying then
				paintAim()
				paintTrail()
			end
		end,
		destroy = function()
			alive = false
			run += 1
			maid:clean()
		end,
	}
end

return RoundRestart(View)
