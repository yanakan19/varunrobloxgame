--!strict
-- Cup Pong seen from the local player's end of the table, in a fake perspective.
-- Your rack is at the bottom, theirs at the far end; their throws fly towards you.
-- The flight shown here is the same Physics the server runs, so a throw starts
-- the moment the finger lifts and the server only confirms it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.CupPong.Physics)
local Types = require(ReplicatedStorage.Shared.Types)

-- Table space: the thrower releases at y = 0; the far rack is around y = 21.
local NEAR_EDGE = -3
local FAR_EDGE = 27
local MIRROR = 28.5 -- their throws and your cups are flipped about y = MIRROR / 2
local HALF_TABLE = 7
local CAMERA = 55 -- distance behind the near edge; smaller = stronger perspective
local LIFT = 0.55 -- screen height per unit of z, relative to width
local TILT = 0.6 -- a rim's height over its width
local TOP_PAD = 0.11 -- headroom for the far end of the arc, as a share of height

-- Flick tuning. Speeds are in play-area heights per second.
local MIN_FLICK = 0.35
local MID_FLICK = 2
local FLICK_SPAN = 1.8
local AIM_GAIN = 1.8
local WINDOW = 0.08

type Cup = Physics.Cup
type CupArt = { root: CanvasGroup, x: number, y: number }
type Sample = { t: number, x: number, y: number }

local View = {}

local function copy(racks: any): { { Cup } }
	local out: { { Cup } } = { {}, {} }
	for owner = 1, 2 do
		for i, cup in racks[owner] do
			out[owner][i] = { x = cup.x, y = cup.y, up = cup.up }
		end
	end
	return out
end

local function sameRacks(a: { { Cup } }, b: any): boolean
	for owner = 1, 2 do
		for i, cup in a[owner] do
			local other = b[owner][i]
			if cup.up ~= other.up or (cup.up and (cup.x ~= other.x or cup.y ~= other.y)) then
				return false
			end
		end
	end
	return true
end

-- A flick's strength is gentle around the middle, where the cups are, and
-- steep at the ends: fingers are not precise enough for a straight line.
local function powerFor(speed: number): number
	local u = math.clamp((speed - MID_FLICK) / FLICK_SPAN, -1, 1)
	return 0.5 + 0.25 * u + 0.25 * u * u * u
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local racks = copy(ctx.state.racks)
	local turn: number = ctx.state.turn
	local left: number = ctx.state.left
	local mine = false
	local awaiting = false -- a throw of ours the server has not confirmed yet
	local flying = false
	local generation = 0 -- bumped to abandon whatever is animating
	local alive = true

	local width, height, unit, depthScale, bottom = 358, 430, 24, 1, 424

	local root = maid:add(Kit.group({ Name = "CupPong", ClipsDescendants = true, Parent = ctx.parent }))
	local tableLayer = Kit.group({ Name = "Table", ZIndex = 1, Parent = root })
	local field = Kit.group({ Name = "Field", ZIndex = 2, Parent = root })
	local cupArt: { { [number]: CupArt } } = { {}, {} }

	-- Screen position of a table point, plus the perspective scale and the
	-- ground line under it (which decides what draws in front).
	local function project(x: number, y: number, z: number): (number, number, number, number)
		local s = CAMERA / (CAMERA + y - NEAR_EDGE)
		local ground = bottom - depthScale * (1 - s)
		return width / 2 + x * unit * s, ground - z * unit * s * LIFT, s, ground
	end

	local function shown(owner: number, x: number, y: number): (number, number)
		if owner == seat then
			return -x, MIRROR - y
		end
		return x, y
	end

	local function colour(owner: number): (Theme.Token, Theme.Token)
		if owner == seat then
			return "you", "youSoft"
		end
		return "opp", "oppSoft"
	end

	-- Frames cannot be ellipses, but pills can fill one: each of these is the widest
	-- pill of its height that fits inside, so together they follow the outline and
	-- keep smooth edges. Needs rx > ry.
	local OVAL_LAYERS = 5
	local function oval(
		parent: Instance,
		cx: number,
		cy: number,
		rx: number,
		ry: number,
		token: Theme.Token,
		zindex: number
	)
		local thinnest = ry * ry / rx
		for i = 0, OVAL_LAYERS - 1 do
			local h = thinnest + (ry - thinnest) * i / (OVAL_LAYERS - 1)
			local reach = math.sqrt((rx * rx - ry * ry) * math.max(0, ry * ry - h * h)) / ry
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(cx, cy),
				Size = UDim2.fromOffset((reach + h) * 2, h * 2),
				ZIndex = zindex,
				Corner = 1,
				Theme = { BackgroundColor3 = token },
				Parent = parent,
			})
		end
	end

	local function drawTable()
		tableLayer:ClearAllChildren()
		local _, farY = project(0, FAR_EDGE, 0)
		local _, nearY = project(0, NEAR_EDGE, 0)
		local top, low = math.floor(farY), math.floor(nearY)
		local function halfAt(screenY: number): number
			local s = 1 - (bottom - screenY) / depthScale
			return HALF_TABLE * unit * s
		end
		-- the thickness of the near edge
		Kit.new("Frame", {
			Position = UDim2.fromOffset(width / 2 - halfAt(low), low - 2),
			Size = UDim2.fromOffset(halfAt(low) * 2, 7),
			ZIndex = 1,
			Corner = 3,
			Theme = { BackgroundColor3 = "line" },
			Parent = tableLayer,
		})
		for y = top, low - 1, 3 do
			local half = math.floor(halfAt(y + 1.5) + 0.5)
			Kit.new("Frame", {
				Position = UDim2.fromOffset(width // 2 - half, y),
				Size = UDim2.fromOffset(half * 2, math.min(3, low - y)),
				ZIndex = 2,
				Theme = { BackgroundColor3 = "card" },
				Parent = tableLayer,
			})
		end
		local function stroke(x0: number, y0: number, x1: number, y1: number, thickness: number)
			local dx, dy = x1 - x0, y1 - y0
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset((x0 + x1) / 2, (y0 + y1) / 2),
				Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, thickness),
				Rotation = math.deg(math.atan2(dy, dx)),
				ZIndex = 3,
				Corner = 1,
				Theme = { BackgroundColor3 = "line" },
				Parent = tableLayer,
			})
		end
		for _, side in { -1, 1 } do
			stroke(width / 2 + side * halfAt(top), top, width / 2 + side * halfAt(low), low, 2)
		end
		stroke(width / 2 - halfAt(top), top, width / 2 + halfAt(top), top, 2)
		stroke(width / 2 - halfAt(low), low, width / 2 + halfAt(low), low, 2)
		local _, middle = project(0, MIRROR / 2, 0)
		stroke(width / 2 - halfAt(middle), middle, width / 2 + halfAt(middle), middle, 2)
	end

	local function cupPlace(owner: number, cup: Cup): (number, number, number, number)
		local x, y = shown(owner, cup.x, cup.y)
		local sx, _, s, ground = project(x, y, 0)
		return sx, ground, unit * s * Physics.CUP_RADIUS, s
	end

	local function makeCup(owner: number, index: number)
		local cup = racks[owner][index]
		local sx, ground, rx = cupPlace(owner, cup)
		local tall = Physics.CUP_HEIGHT * rx * LIFT / Physics.CUP_RADIUS
		local ry = rx * TILT
		local token, soft = colour(owner)
		local pad = math.ceil(rx * 0.5)
		local w = math.ceil(rx * 2) + pad * 2
		local h = math.ceil(tall + ry * 2) + pad
		local cx, base = w / 2, h - ry - pad / 2
		-- The group's anchor is the cup's foot, so moving it moves the cup.
		local group = Kit.new("CanvasGroup", {
			Name = `Cup{owner}_{index}`,
			AnchorPoint = Vector2.new(0.5, base / h),
			Position = UDim2.fromOffset(sx, ground),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			ZIndex = math.floor(ground) * 2,
			Parent = field,
		})
		-- Shadow: one see-through pill, since overlapping ones would show.
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cx + rx * 0.3, base + ry * 0.1),
			Size = UDim2.fromOffset(rx * 1.8, ry * 1.6),
			BackgroundTransparency = 0.88,
			ZIndex = 1,
			Corner = 1,
			Theme = { BackgroundColor3 = "text" },
			Parent = group,
		})
		local rimY = base - tall
		local waist = rx * 0.78
		oval(group, cx, base, waist, ry * 0.8, token, 2)
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(cx, rimY),
			Size = UDim2.fromOffset(waist * 2, tall),
			ZIndex = 2,
			Theme = { BackgroundColor3 = token },
			Parent = group,
		})
		Kit.new("Frame", {
			Position = UDim2.fromOffset(cx - waist * 0.7, rimY + ry * 1.2),
			Size = UDim2.fromOffset(math.max(2, rx * 0.16), math.max(2, tall - ry * 0.9)),
			BackgroundTransparency = 0.7,
			ZIndex = 3,
			Corner = 1,
			Theme = { BackgroundColor3 = "card" },
			Parent = group,
		})
		oval(group, cx, rimY, rx, ry, token, 4)
		oval(group, cx, rimY, rx * 0.86, ry * 0.74, soft, 5)
		cupArt[owner][index] = { root = group, x = sx, y = ground }
	end

	local function drawCups()
		-- only the cups: the ball and its shadow share this layer
		for _, child in field:GetChildren() do
			if child:IsA("CanvasGroup") then
				child:Destroy()
			end
		end
		cupArt = { {}, {} }
		for owner = 1, 2 do
			for index, cup in racks[owner] do
				if cup.up then
					makeCup(owner, index)
				end
			end
		end
	end

	-- The ball, its shadow, the aim dots and the flight -----------------------

	local shadow = Kit.new("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		ZIndex = 3,
		Corner = 1,
		Theme = { BackgroundColor3 = "text" },
		Parent = field,
	})
	-- A white ball in both themes, ringed in the thrower's colour so it never
	-- sinks into the table or the cups.
	local ball = Kit.new("Frame", {
		Name = "Ball",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		Corner = 1,
		Parent = field,
	})
	local ring = Kit.new("UIStroke", { Thickness = 2.5, Parent = ball })

	local painted = "" -- the theme the ball was last painted for

	local function paintBall(thrower: number)
		local token = colour(thrower)
		painted = Theme.name
		-- The token that is white depends on the theme. A glide rather than a
		-- bind, so that it wins over a theme fade already under way.
		Theme.glide(ball, { BackgroundColor3 = if Theme.name == "dark" then "ink" else "line" }, 0.05)
		Theme.bind(ring, { Color = token })
		ball:SetAttribute("Thrower", thrower)
	end

	-- Theme has no change signal, but anything bound to it changes colour.
	local probe = Kit.new("Frame", { Visible = false, Theme = { BackgroundColor3 = "bg" }, Parent = root })
	maid:add(probe:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		local thrower = ball:GetAttribute("Thrower")
		if thrower and painted ~= Theme.name then
			paintBall(thrower :: number)
		end
	end))

	local function ballRadius(s: number, z: number): number
		-- it swells towards the top of the arc, which sells the height
		return math.max(5, unit * s * 0.45 * (1 + math.max(0, z - 3) * 0.09))
	end

	-- Draws the ball at a point already flipped into screen space.
	local function putBall(x: number, y: number, z: number, ox: number, oy: number, inCup: boolean)
		-- the top of the arc is flattened, or the far end would throw off screen
		local drawn = if z > 3 then 3 + (z - 3) * 0.5 else z
		local sx, sy, s, ground = project(x, y, drawn)
		local r = ballRadius(s, z)
		ball.Position = UDim2.fromOffset(sx + ox, sy + oy)
		ball.Size = UDim2.fromOffset(r * 2, r * 2)
		local high = z > Physics.CUP_HEIGHT and not inCup
		ball.ZIndex = if high then 4000 else math.floor(ground) * 2 + 1
		ball.Visible = true
		local fade = math.clamp(z / 14, 0, 1)
		shadow.Position = UDim2.fromOffset(sx + ox, ground)
		shadow.Size = UDim2.fromOffset(r * (2 - fade), r * (1.1 - 0.6 * fade))
		shadow.BackgroundTransparency = 0.72 + 0.18 * fade
		shadow.Visible = not inCup
	end

	local function hideBall()
		ball.Visible = false
		shadow.Visible = false
	end

	local function restBall()
		if not alive then
			return
		end
		if turn == seat and not flying and not awaiting and not ctx.state.done then
			paintBall(seat)
			putBall(0, 0, Physics.RELEASE_HEIGHT, 0, 0, false)
		elseif not flying then
			hideBall()
		end
	end

	local dots: { Frame } = {}
	for i = 1, 6 do
		dots[i] = Kit.new("Frame", {
			Name = "Aim" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(8 - i * 0.7, 8 - i * 0.7),
			BackgroundTransparency = 0.1 + i * 0.1,
			Visible = false,
			ZIndex = 4500,
			Corner = 1,
			Theme = { BackgroundColor3 = "quiet" },
		})
	end

	-- Overlay: throws left, notes and the first-time hint ---------------------

	local overlay = Kit.group({ Name = "Overlay", ZIndex = 10, Parent = root })
	local counter = Kit.group({
		Name = "Throws",
		Position = UDim2.fromOffset(8, 4), -- the table is narrow up here, so it stays clear
		Size = UDim2.fromOffset(100, 36),
		Parent = overlay,
	})
	local pips: { Frame } = {}
	for i = 1, 2 do
		pips[i] = Kit.new("Frame", {
			Name = "Pip" .. i,
			Position = UDim2.fromOffset((i - 1) * 22, 0),
			Size = UDim2.fromOffset(16, 16),
			Corner = 1,
			Theme = { BackgroundColor3 = "you" },
			Parent = counter,
		})
	end
	local counterText = Kit.text("", 13, {
		Name = "Left",
		Position = UDim2.fromOffset(0, 19),
		Size = UDim2.fromOffset(100, 17),
		Theme = { TextColor3 = "quiet" },
		Parent = counter,
	})
	local hint = Kit.text("Flick up to throw", 13, {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(160, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Visible = false,
		Parent = overlay,
	})

	local function showCounter()
		local token = colour(turn)
		for i, pip in pips do
			local full = i <= left
			Theme.bind(pip, { BackgroundColor3 = if full then token else "line" })
		end
		counterText.Text = if left == 1 then "1 throw left" else `{left} throws left`
		counter.Visible = not ctx.state.done and left > 0
		hint.Visible = mine and turn == seat and not flying and not awaiting and ctx.state.score[seat] == 0
	end

	local function note(text: string, token: Theme.Token, x: number, y: number, seconds: number)
		local pill = Kit.text(text, 20, {
			Name = "Note",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(#text * 10 + 36, 36),
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0,
			Theme = { BackgroundColor3 = token, TextColor3 = "onColor" },
			Parent = overlay,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = pill })
		Motion.pop(pill, 0.5)
		task.delay(seconds, function()
			pill:Destroy()
		end)
	end

	-- the centre line, clear of both racks
	local function middleY(): number
		return select(4, project(0, MIRROR / 2, 0))
	end

	local function splash(x: number, y: number, rx: number, owner: number)
		local token = colour(owner)
		for i = 1, 7 do
			local angle = math.pi * (0.1 + 0.8 * (i - 1) / 6)
			local drop = Kit.new("Frame", {
				Name = "Drop",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(7, 7),
				ZIndex = 4200,
				Corner = 1,
				Theme = { BackgroundColor3 = token },
				Parent = field,
			})
			local reach = rx * (1.1 + (i % 3) * 0.35)
			Motion.to(drop, 0.22, {
				Position = UDim2.fromOffset(x - math.cos(angle) * reach, y - math.sin(angle) * reach * 1.3),
			}, Enum.EasingStyle.Quad)
			Motion.to(drop, 0.22, {
				Position = UDim2.fromOffset(x - math.cos(angle) * reach * 1.4, y),
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(3, 3),
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0.22)
			task.delay(0.5, function()
				drop:Destroy()
			end)
		end
	end

	local function removeCup(owner: number, index: number)
		local art = cupArt[owner][index]
		racks[owner][index].up = false
		if not art then
			return
		end
		cupArt[owner][index] = nil
		local _, _, rx = cupPlace(owner, racks[owner][index])
		splash(art.x, art.y - Physics.CUP_HEIGHT * rx * LIFT, rx, owner)
		art.root.ZIndex = 4100
		Motion.to(art.root, 0.5, {
			Position = UDim2.fromOffset(art.x, art.y - 46),
			GroupTransparency = 1,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0.12)
		task.delay(0.75, function()
			art.root:Destroy()
		end)
	end

	local function nudge(owner: number, x: number, y: number)
		for index, art in cupArt[owner] do
			local cup = racks[owner][index]
			if (cup.x - x) * (cup.x - x) + (cup.y - y) * (cup.y - y) < 4 then
				Motion.shake(art.root)
				return
			end
		end
	end

	-- Plays one throw from release to splash. Yields.
	local function fly(thrower: number, aim: number, power: number, offsetX: number, offsetY: number)
		local owner = 3 - thrower
		local flight = Physics.simulate(aim, power, racks[owner], true)
		local path = flight.path :: { Physics.Point }
		local run = generation
		flying = true
		hint.Visible = false
		paintBall(thrower)
		-- long rattles play faster so nobody waits on them
		local rate = math.max(1, flight.time / 1.6)
		if Motion.reduced() then
			rate = 3
		end
		local started = os.clock()
		local knock = 1
		Sound.play("tap")
		while alive and generation == run do
			local t = math.min((os.clock() - started) * rate, flight.time)
			local at = t / Physics.SAMPLE
			local i = math.clamp(math.floor(at) + 1, 1, #path)
			local a, b = path[i], path[math.min(i + 1, #path)]
			local f = math.clamp(at - (i - 1), 0, 1)
			local px, py, pz = a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f, a.z + (b.z - a.z) * f
			local nextKnock = flight.knocks[knock]
			if nextKnock and t >= nextKnock then
				knock += 1
				Sound.play("place")
				nudge(owner, px, py)
			end
			local x, y = shown(owner, px, py)
			local blend = math.max(0, 1 - t / 0.18)
			-- falling into its cup: hide it once it is below the rim
			local sinking = false
			if flight.hit > 0 then
				local cup = racks[owner][flight.hit]
				sinking = (px - cup.x) * (px - cup.x) + (py - cup.y) * (py - cup.y) < 1
					and pz < Physics.CUP_HEIGHT
			end
			putBall(x, y, pz, offsetX * blend, offsetY * blend, sinking)
			if sinking and pz < Physics.CUP_HEIGHT - 0.3 then
				hideBall()
				break
			end
			if t >= flight.time then
				break
			end
			task.wait()
		end
		if not alive or generation ~= run then
			return
		end
		if flight.hit > 0 then
			Sound.play(if thrower == seat then "good" else "bad")
			hideBall()
			removeCup(owner, flight.hit)
			Motion.wait(0.3)
		else
			if thrower == seat then
				local word = ({ short = "Short", long = "Long", side = "Wide", rim = "Rim out" })[flight.miss or "rim"]
				local bx = math.clamp(ball.Position.X.Offset, 50, width - 50)
				note(word, "bad", bx, math.max(20, ball.Position.Y.Offset - 30), 0.6)
			end
			Motion.wait(0.15)
			hideBall()
		end
		if generation == run then
			flying = false
		end
	end

	-- Input ---------------------------------------------------------------

	local held: InputObject? = nil
	local samples: { Sample } = {}
	local press = Vector2.zero
	local anchor = Vector2.zero -- the lowest point of this drag, where a flick starts

	local zone = Kit.new("TextButton", {
		Name = "FlickZone",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.45),
		Size = UDim2.fromScale(1, 0.55),
		ZIndex = 20,
		Parent = root,
	})
	for _, dot in dots do
		dot.Parent = overlay
	end

	local function hideDots()
		for _, dot in dots do
			dot.Visible = false
		end
	end

	local function canThrow(): boolean
		return mine and turn == seat and not flying and not awaiting and left > 0
	end

	local function ballHome(): (number, number)
		local sx, sy = project(0, 0, Physics.RELEASE_HEIGHT)
		return sx, sy
	end

	local function dragOffset(at: Vector2): (number, number)
		local dx, dy = at.X - press.X, at.Y - press.Y
		local length = math.sqrt(dx * dx + dy * dy)
		local k = math.min(1, 56 / math.max(length, 1))
		return dx * k, math.clamp(dy * k, -56, 40)
	end

	local function moveHeld(at: Vector2)
		if at.Y >= anchor.Y then
			anchor = at
		end
		local ox, oy = dragOffset(at)
		putBall(0, 0, Physics.RELEASE_HEIGHT, ox, oy, false)
		local way = at - anchor
		if way.Magnitude < 12 then
			way = Vector2.new(0, -1)
		end
		way = way.Unit
		local hx, hy = ballHome()
		for i, dot in dots do
			local reach = 14 + i * 14
			dot.Position = UDim2.fromOffset(hx + ox + way.X * reach, hy + oy + way.Y * reach)
			dot.Visible = true
		end
	end

	local function cancel(from: Vector2)
		local ox, oy = dragOffset(from)
		local hx, hy = ballHome()
		ball.Position = UDim2.fromOffset(hx + ox, hy + oy)
		Motion.to(ball, 0.2, { Position = UDim2.fromOffset(hx, hy) }, Enum.EasingStyle.Back)
		shadow.Position = UDim2.fromOffset(hx, select(4, project(0, 0, 0)))
	end

	local function release(at: Vector2)
		held = nil
		hideDots()
		local now = os.clock()
		-- the newest sample that is at least WINDOW old, else the first one
		local from = samples[1]
		for _, sample in samples do
			if now - sample.t >= WINDOW then
				from = sample
			end
		end
		local dt = math.max(now - from.t, 0.016)
		local vx, vy = (at.X - from.x) / dt, (at.Y - from.y) / dt
		local speed = -vy / math.max(height, 1)
		if not canThrow() or speed < MIN_FLICK then
			if turn == seat and not flying then
				cancel(at)
			end
			return
		end
		local aim = math.clamp(vx / -vy * AIM_GAIN, -1, 1)
		local power = powerFor(speed)
		local ox, oy = dragOffset(at)
		awaiting = true
		flying = true
		left -= 1
		showCounter()
		-- Start our copy of the flight before sending: the reply may be immediate.
		task.spawn(fly, seat, aim, power, ox, oy)
		ctx.act({ x = aim, y = power })
	end

	local function pointOf(input: InputObject): Vector2
		-- local to the play area
		return Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if held or not canThrow() then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		held = input
		press = pointOf(input)
		anchor = press
		samples = { { t = os.clock(), x = press.X, y = press.Y } }
		moveHeld(press)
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
		if not follows(input) then
			return
		end
		local at = pointOf(input)
		table.insert(samples, { t = os.clock(), x = at.X, y = at.Y })
		while #samples > 2 and os.clock() - samples[2].t > WINDOW do
			table.remove(samples, 1)
		end
		moveHeld(at)
	end))

	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not follows(input) then
			return
		end
		release(pointOf(input))
	end))

	local function dropDrag()
		if held then
			held = nil
			hideDots()
		end
	end

	-- Layout and updates ---------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		width, height = size.X, size.Y
		local farthest = CAMERA / (CAMERA + FAR_EDGE - NEAR_EDGE)
		bottom = height - 8
		local top = height * TOP_PAD
		depthScale = (bottom - top) / (1 - farthest)
		unit = math.min((width - 8) / (HALF_TABLE * 2 + 0.2), (bottom - top) / 16)
		dropDrag()
		drawTable()
		drawCups()
		showCounter()
		restBall()
	end

	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	task.defer(function()
		if alive then
			layout()
		end
	end)

	local function takeState(state: any)
		ctx.state = state
		turn = state.turn
		left = state.left
	end

	local function resync(state: any)
		generation += 1
		flying = false
		awaiting = false
		dropDrag()
		racks = copy(state.racks)
		takeState(state)
		drawCups()
		showCounter()
		restBall()
	end

	local function slide(owner: number, cups: { Cup })
		for index, cup in cups do
			racks[owner][index] = { x = cup.x, y = cup.y, up = cup.up }
			local art = cupArt[owner][index]
			if art and cup.up then
				local sx, ground = cupPlace(owner, racks[owner][index])
				Motion.to(art.root, 0.45, { Position = UDim2.fromOffset(sx, ground) }, Enum.EasingStyle.Quad)
			end
		end
		Sound.play("place")
		Motion.wait(0.5)
		drawCups()
	end

	local function update(state: any, events: { Types.Event })
		for _, event in events do
			if event.kind == "resync" then
				resync(state)
				return
			end
		end
		for _, event in events do
			local thrower = event.seat or 0
			if event.kind == "throw" then
				if thrower == seat and awaiting then
					while flying and alive do
						task.wait()
					end
					awaiting = false
				else
					-- theirs, or ours played for us when the clock ran out
					dropDrag()
					turn = thrower
					left = 3 - event.ball
					showCounter()
					paintBall(thrower)
					local x, y = shown(3 - thrower, 0, 0)
					flying = true
					putBall(x, y, Physics.RELEASE_HEIGHT, 0, 0, false)
					Motion.wait(0.25)
					left -= 1
					showCounter()
					fly(thrower, event.x, event.y, 0, 0)
				end
			elseif event.kind == "bonus" then
				note("Balls back", colour(thrower), width / 2, middleY(), 0.9)
				Sound.play("turn")
				Motion.wait(0.4)
			elseif event.kind == "rerack" then
				note("Rerack", "bad", width / 2, middleY(), 0.7)
				slide(event.rack, event.cups)
			end
		end
		if not alive then
			return
		end
		takeState(state)
		if not sameRacks(racks, state.racks) then
			racks = copy(state.racks)
			drawCups()
		end
		showCounter()
		restBall()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				dropDrag()
			end
			showCounter()
			if not held then
				restBall()
			end
		end,
		destroy = function()
			alive = false
			generation += 1
			maid:clean()
		end,
	}
end

return View
