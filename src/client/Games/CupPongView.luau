--!strict
-- Cup Pong seen from the local player's end of the table, in a fake perspective.
-- Your rack is at the bottom, theirs at the far end; their throws fly towards you.
-- The flight shown here is the same Physics the server runs, so a throw starts
-- the moment the finger lifts and the server only confirms it.
-- Two ways to throw share this view: "flick", and "aim" (drag to aim, then stop a
-- swinging power bar). Both send the same { x = aim, y = power }.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Art = require(script.Parent.CupPongArt)
local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Replay = require(script.Parent.Replay)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.CupPong.Physics)
local Rules = require(ReplicatedStorage.Shared.Games.CupPong.Rules)
local Types = require(ReplicatedStorage.Shared.Types)
local Watch = require(ReplicatedStorage.Shared.Watch)

-- Table space: the thrower releases at y = 0; the far rack is around y = 21.
local NEAR_EDGE = -2
local FAR_EDGE = 26
local MIRROR = 28.5 -- their throws and your cups are flipped about y = MIRROR / 2
local HALF_TABLE = 5.9 -- narrower than the physics table, so the cups are big
local CAMERA = 70 -- distance behind the near edge; smaller = stronger perspective
local LIFT = 0.55 -- screen height per unit of z, relative to width
local TOP_PAD = 0.11 -- headroom for the far end of the arc, as a share of height
-- A ball of ours is drawn well above its true path while it crosses our own rack,
-- or it would seem to drop into it. Nothing about where it lands changes.
local CLEAR = 16 -- table distance by which it is back on the true path
local CLEAR_RISE = 0.22 -- extra screen height at its most, as a share of the area
local CLEAR_GROW = 0.2 -- and how much bigger, being that much nearer the eye

-- Flick tuning. Speeds are in play-area heights per second.
local MIN_FLICK = 0.35
local MID_FLICK = 2
local FLICK_SPAN = 1.8
local AIM_GAIN = 1.8
local WINDOW = 0.08

-- Aim mode tuning.
local SWEEP = 1.1 -- seconds for the power bar to run one way
local AIM_LIMIT = 0.75
local AIM_DRAG = 1.4 -- aim per play-area width dragged
local AIM_STEP = 0.025 -- one press of an arrow key
local SLOP = 8 -- pixels a press may wander and still be a tap

type Cup = Physics.Cup
type CupArt = { root: Frame, tall: number, rx: number, x: number, y: number }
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

export type Mode = "flick" | "aim"

function View.mount(ctx: Types.ViewContext, mode: Mode?): Types.GameView
	local aiming = mode == "aim"
	local maid = Maid.new()
	local seat = ctx.seat
	local racks = copy(ctx.state.racks)
	local turn: number = ctx.state.turn
	local left: number = ctx.state.left
	local mine = false
	local awaiting = false -- a throw of ours the server has not confirmed yet
	local flying = false
	local settling = false -- a rack is tightening: no throw until the cups stand still
	local generation = 0 -- bumped to abandon whatever is animating
	local recording = if aiming then "CupPongAim" else "CupPong"
	local recorder = Watch.recorder(recording) -- what the other player will see
	local alive = true

	local width, height, unit, depthScale, bottom = 358, 430, 24, 1, 424

	local pictures = Pictures.has("play-cup")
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

	local function colour(owner: number): Theme.Token
		return if owner == seat then "you" else "opp"
	end

	-- the room, and the table picture, made once
	local setRoom = Art.room(Kit.group({ Name = "Room", ZIndex = 0, Parent = root }))
	local tablePicture: ImageLabel? = nil
	if pictures then
		tablePicture = Pictures.new("cupTable", { ZIndex = 2, Parent = tableLayer })
	end

	local function drawTable()
		local _, _, farScale, top = project(0, FAR_EDGE, 0)
		local _, _, nearScale, low = project(0, NEAR_EDGE, 0)
		local half = HALF_TABLE * unit
		setRoom(top + height * 0.06)
		if tablePicture then
			-- on the sheet the surface runs from y 20 to 900 around x 300, and its
			-- near end is 560 wide; the far end keeps the view's perspective
			local sx, sy = half / 280, (low - top) / 880
			tablePicture.Position = UDim2.fromOffset(width / 2 - 300 * sx, top - 20 * sy)
			tablePicture.Size = UDim2.fromOffset(600 * sx, 960 * sy)
			return
		end
		tableLayer:ClearAllChildren()
		Art.table(tableLayer, width / 2, top, low, half * farScale, half * nearScale)
	end

	local function cupPlace(owner: number, cup: Cup): (number, number, number)
		local x, y = shown(owner, cup.x, cup.y)
		local sx, _, s, ground = project(x, y, 0)
		return math.floor(sx + 0.5), math.floor(ground + 0.5), unit * s * Physics.CUP_RADIUS
	end

	local function makeCup(owner: number, index: number)
		local sx, ground, rx = cupPlace(owner, racks[owner][index])
		local tall = Physics.CUP_HEIGHT * rx * LIFT / Physics.CUP_RADIUS
		local art = Art.cup(
			rx,
			tall,
			colour(owner),
			owner ~= seat,
			ctx.styles ~= nil and ctx.styles[owner] ~= nil and ctx.styles[owner].cups == true
		)
		art.root.Name = `Cup{owner}_{index}`
		art.root.Position = UDim2.fromOffset(sx, ground)
		art.root.ZIndex = ground * 2 -- nearer cups cover the ones behind
		art.root.Parent = field
		cupArt[owner][index] = { root = art.root, tall = art.tall, rx = art.rx, x = sx, y = ground }
	end

	local function clearCups()
		for owner = 1, 2 do
			for _, art in cupArt[owner] do
				art.root:Destroy()
			end
		end
		cupArt = { {}, {} }
	end

	-- Cups that are already drawn are only moved, so nothing blinks, and a cup
	-- that is out is never drawn at all.
	local function drawCups()
		for owner = 1, 2 do
			for index, cup in racks[owner] do
				local art = cupArt[owner][index]
				if art then
					local sx, ground, rx = cupPlace(owner, cup)
					if cup.up and math.floor(rx + 0.5) == art.rx then
						art.x, art.y = sx, ground
						art.root.Position = UDim2.fromOffset(sx, ground)
						art.root.ZIndex = ground * 2
						continue
					end
					art.root:Destroy()
					cupArt[owner][index] = nil
				end
				if cup.up then
					makeCup(owner, index)
				end
			end
		end
	end

	-- The ball, its shadow, the aim dots and the flight -----------------------

	local shadow = Art.shadow(field)
	local ball, ballFor = Art.ball(field)

	local releaseY = 0 -- where on the screen's table this throw started

	local function paintBall(thrower: number)
		releaseY = if thrower == seat then 0 else MIRROR
		ballFor(colour(thrower))
	end

	local function ballRadius(s: number, z: number): number
		-- it swells towards the top of the arc, which sells the height
		return math.max(5, unit * s * 0.45 * (1 + math.max(0, z - 3) * 0.07))
	end

	-- Draws the ball at a point already flipped into screen space. `over` is 0..1,
	-- how far to lift it clear of our rack.
	local function putBall(
		x: number,
		y: number,
		z: number,
		ox: number,
		oy: number,
		inCup: boolean,
		over: number?
	)
		local lift = over or 0
		-- the top of the arc is flattened, or the far end would throw off screen
		local drawn = if z > 3 then 3 + (z - 3) * 0.5 else z
		local sx, sy, s, ground = project(x, y, drawn)
		local r = ballRadius(s, z) * (1 + CLEAR_GROW * lift)
		sy -= lift * height * CLEAR_RISE
		-- their end of the table is at the very top: never let the ball leave it
		sy = math.max(sy, r + 3 - oy)
		ball.Position = UDim2.fromOffset(sx + ox, sy + oy)
		ball.Size = UDim2.fromOffset(r * 2, r * 2)
		local high = z > Physics.CUP_HEIGHT and not inCup
		ball.ZIndex = if high then 4000 else math.floor(ground) * 2 + 1
		ball.Visible = true
		local fade = math.clamp(z / 14, 0, 1)
		-- in the hand the shadow sits just under the ball; it drops to the table
		-- as the ball leaves
		local away = math.clamp(math.abs(y - releaseY) / 4, 0, 1)
		shadow.Position = UDim2.fromOffset(sx + ox, sy + oy + r * 0.95 + (ground - sy - oy - r * 0.95) * away)
		shadow.ZIndex = math.floor(ground) * 2
		shadow.Size = UDim2.fromOffset(r * (2 - fade), r * (1.1 - 0.6 * fade))
		if pictures then
			-- the soft picture fades out at its edge, so it is drawn larger
			shadow.Size = UDim2.fromOffset(r * (3 - fade), r * (1.7 - 0.9 * fade));
			(shadow :: ImageLabel).ImageTransparency = 0.35 + 0.3 * fade
		else
			shadow.BackgroundTransparency = 0.7 + 0.15 * fade
		end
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
		if turn == seat and not flying and not awaiting and not settling and not ctx.state.done then
			paintBall(seat)
			putBall(0, 0, Physics.RELEASE_HEIGHT, 0, 0, false)
		elseif not flying then
			hideBall()
		end
	end

	local dots: { Frame } = {}
	for i = 1, 7 do
		dots[i] = Kit.new("Frame", {
			Name = "Aim" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(9 - i // 2, 9 - i // 2),
			BackgroundTransparency = (i - 1) * 0.09,
			Visible = false,
			ZIndex = 4500,
			Corner = 1,
			Theme = { BackgroundColor3 = "text" },
		}, {
			Kit.new(
				"UIStroke",
				{ Thickness = 1.5, Transparency = (i - 1) * 0.12, Theme = { Color = "card" } }
			),
		})
	end

	-- Overlay: throws left, notes and the first-time hint ---------------------

	local overlay = Kit.group({ Name = "Overlay", ZIndex = 10, Parent = root })
	local counter = Kit.group({
		Name = "Throws",
		Position = UDim2.fromOffset(8, 6), -- the table is narrow up here, so it stays clear
		Size = UDim2.fromOffset(78, 36),
		Parent = overlay,
	})
	Kit.new("Frame", {
		Name = "Back",
		Position = UDim2.fromOffset(-4, -4),
		Size = UDim2.new(1, 8, 1, 8),
		ZIndex = 0,
		Corner = 8,
		Theme = { BackgroundColor3 = "card" },
		Parent = counter,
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
		Size = UDim2.fromOffset(78, 17),
		Theme = { TextColor3 = "quiet" },
		Parent = counter,
	})
	local hint = Kit.text("Flick up to throw", 13, {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -28),
		Size = UDim2.fromOffset(230, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0.1,
		Corner = 1,
		Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
		Visible = false,
		Parent = overlay,
	})

	-- Aim mode ----------------------------------------------------------------

	local phase: "aim" | "power" = "aim"
	local aim = 0
	local sweepFrom = 0
	local frozen: number? = nil -- the bar holds still while a finger is down
	local sweeps = 0 -- bumped to stop the running bar
	local locked, thrown = false, false -- which hints have been used up
	local keyboard = UserInputService.KeyboardEnabled

	local bar = Kit.new("Frame", {
		Name = "PowerBar",
		Size = UDim2.fromOffset(20, 200),
		AnchorPoint = Vector2.new(0.5, 0),
		Visible = false,
		Corner = 8,
		Theme = { BackgroundColor3 = "card" },
		Parent = overlay,
	}, { Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "quiet" } }) })
	local fill = Kit.new("Frame", {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		Corner = 8,
		Theme = { BackgroundColor3 = "youSoft" },
		Parent = bar,
	})
	-- where each row of standing cups is: the targets to stop the marker on
	local marks = Kit.group({ Name = "Rows", ZIndex = 2, Parent = bar })
	local marker = Kit.new("Frame", {
		Name = "Marker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(1, 10, 0, 8),
		ZIndex = 3,
		Corner = 1,
		Theme = { BackgroundColor3 = "you" },
		Parent = bar,
	}, { Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "text" } }) })
	Kit.text("Power", 12, {
		Name = "PowerLabel",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 6),
		Size = UDim2.fromOffset(36, 16),
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		Corner = 8,
		Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
		Parent = bar,
	})

	local function swing(): number
		-- Fastest through the middle, where the rows are, so a stop takes timing.
		-- Only this device reads it (the throw sends the number), so cos is safe.
		return (1 - math.cos(math.pi * (os.clock() - sweepFrom) / SWEEP)) / 2
	end

	local function showPower(power: number)
		marker.Position = UDim2.fromScale(0.5, 1 - power)
		fill.Size = UDim2.fromScale(1, power)
	end

	local function markRows()
		marks:ClearAllChildren()
		local seen: { [number]: boolean } = {}
		for _, cup in racks[3 - seat] do
			local _, power = Physics.flickAt(0, cup.y)
			if cup.up and not seen[math.floor(power * 100)] then
				seen[math.floor(power * 100)] = true
				Kit.new("Frame", {
					Name = "Row",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 1 - power),
					Size = UDim2.new(1, -4, 0, 4),
					ZIndex = 2,
					Corner = 1,
					Theme = { BackgroundColor3 = "opp" },
					Parent = marks,
				})
			end
		end
	end

	-- A short dotted line from the ball. It stops well before the cups, so it
	-- gives the line of the throw and not where it lands.
	local function showGuide()
		local on = aiming
			and mine
			and turn == seat
			and not flying
			and not awaiting
			and not settling
			and not ctx.state.done
		local hx, hy = project(0, 0, Physics.RELEASE_HEIGHT)
		local far, farY = project(aim * Physics.AIM_RANGE * 0.42, 21.2 * 0.42, 0)
		for i, dot in dots do
			local f = 0.14 + 0.86 * (i - 1) / (#dots - 1)
			dot.Position = UDim2.fromOffset(hx + (far - hx) * f, hy + (farY - hy) * f)
			if aiming then
				dot.Visible = on
			end
		end
	end

	local function showHint()
		local ready = mine
			and turn == seat
			and not flying
			and not awaiting
			and not settling
			and not ctx.state.done
		if not aiming then
			hint.Visible = ready and ctx.state.score[seat] == 0
			return
		end
		if phase == "aim" then
			hint.Text = if keyboard then "Arrows to aim, space to lock" else "Drag left or right to aim"
			hint.Visible = ready and not locked
		else
			hint.Text = if keyboard then "Space to stop the bar" else "Tap to stop. Drag to re-aim"
			hint.Visible = ready and not thrown
		end
	end

	local function toAim()
		sweeps += 1
		phase = "aim"
		frozen = nil
		bar.Visible = false
		showHint()
		showGuide()
	end

	local function lock()
		sweeps += 1
		local run = sweeps
		phase = "power"
		locked = true
		frozen = nil
		sweepFrom = os.clock()
		markRows()
		showPower(0)
		bar.Visible = true
		showHint()
		Sound.play("tap")
		task.spawn(function()
			while run == sweeps do
				local power = frozen or swing()
				showPower(power)
				recorder.add(os.clock(), { aim * 1000, power * 100 })
				task.wait()
			end
		end)
	end

	local function showCounter()
		local token = colour(turn)
		for i, pip in pips do
			local full = i <= left
			Theme.bind(pip, { BackgroundColor3 = if full then token else "line" })
		end
		counterText.Text = if left == 1 then "1 throw left" else `{left} throws left`
		counter.Visible = not ctx.state.done and left > 0
		showHint()
		showGuide()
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
		local ring = Kit.new("Frame", {
			Name = "Ring",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(rx * 1.6, rx * 1.6 * Art.TILT),
			BackgroundTransparency = 1,
			ZIndex = 4150,
			Corner = 1,
			Parent = field,
		})
		local edge = Kit.new("UIStroke", { Thickness = 3, Theme = { Color = token }, Parent = ring })
		Motion.to(
			ring,
			0.45,
			{ Size = UDim2.fromOffset(rx * 3.8, rx * 3.8 * Art.TILT) },
			Enum.EasingStyle.Quad
		)
		Motion.to(edge, 0.45, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.5, function()
			ring:Destroy()
		end)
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
			-- started later, not tweened with a delay: that would cancel the rise
			task.delay(0.22, function()
				Motion.to(drop, 0.22, {
					Position = UDim2.fromOffset(x - math.cos(angle) * reach * 1.4, y),
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(3, 3),
				}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end)
			task.delay(0.5, function()
				drop:Destroy()
			end)
		end
	end

	-- The cup drops through the table: it slides down inside a group that ends at
	-- its foot, so it is cut off there and fades as it goes.
	local function removeCup(owner: number, index: number)
		local art = cupArt[owner][index]
		racks[owner][index].up = false
		if not art then
			return
		end
		cupArt[owner][index] = nil
		splash(art.x, art.y - art.tall, art.rx, owner)
		local size = art.root.Size
		local foot = art.root.AnchorPoint.Y * size.Y.Offset + art.rx * 0.5
		local sinker = Kit.new("CanvasGroup", {
			Name = "Sinking",
			Position = UDim2.fromOffset(
				art.x - size.X.Offset / 2,
				art.y - art.root.AnchorPoint.Y * size.Y.Offset
			),
			Size = UDim2.fromOffset(size.X.Offset, foot),
			BackgroundTransparency = 1,
			ZIndex = art.root.ZIndex,
			Parent = field,
		})
		art.root.AnchorPoint = Vector2.zero
		art.root.Position = UDim2.fromOffset(0, 0)
		art.root.Parent = sinker
		Motion.to(
			art.root,
			0.55,
			{ Position = UDim2.fromOffset(0, foot * 0.8) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In,
			0.1
		)
		Motion.to(
			sinker,
			0.55,
			{ GroupTransparency = 1 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In,
			0.15
		)
		task.delay(0.75, function()
			sinker:Destroy()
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
		showGuide()
		paintBall(thrower)
		-- slow enough to follow; long rattles play faster so nobody waits on them
		local rate = flight.time / Rules.playTime(flight.time)
		if Motion.reduced() then
			rate = 3
		end
		local started = os.clock()
		local knock = 1
		-- the front of the cup the ball drops into, drawn over the ball
		local lip: Frame? = nil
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
			-- the root makes it rise early, while the rack is still under it
			local over = if thrower == seat
				then math.sqrt(math.max(0, math.sin(math.pi * math.clamp(py / CLEAR, 0, 1))))
				else 0
			putBall(x, y, pz, offsetX * blend, offsetY * blend, sinking, over)
			local into = if pictures and sinking then cupArt[owner][flight.hit] else nil
			if into then
				if not lip then
					local name = if owner == seat then "lipYou" else "lipOpp"
					local front = Art.cupPiece(name, into.rx)
					front.Name = "Lip"
					front.Position = into.root.Position
					front.ZIndex = into.root.ZIndex + 2
					Pictures.new(name, { Parent = front })
					front.Parent = field
					lip = front
				end
				ball.ZIndex = into.root.ZIndex + 1
			end
			if sinking and pz < Physics.CUP_HEIGHT - 0.3 then
				hideBall()
				break
			end
			if t >= flight.time then
				break
			end
			task.wait()
		end
		if lip then
			lip:Destroy()
		end
		if not alive or generation ~= run then
			return
		end
		if flight.hit > 0 then
			Sound.play(if thrower == seat then "good" else "bad")
			hideBall()
			removeCup(owner, flight.hit)
			-- the cup is seen to go before anything else happens
			task.wait(Rules.BEAT)
		else
			if thrower == seat then
				local word = ({ short = "Short", long = "Long", side = "Wide", rim = "Rim out" })[flight.miss or "rim"]
				local bx = math.clamp(ball.Position.X.Offset, 50, width - 50)
				note(word, "bad", bx, math.max(20, ball.Position.Y.Offset - 30), Rules.BEAT)
			end
			task.wait(Rules.BEAT)
			hideBall()
		end
		if generation == run then
			flying = false
		end
	end

	-- Their aim, played back from the far end of the table. Yields.
	local function watch(events: { Types.Event }): boolean
		local run = generation
		-- the far end is our own table turned round
		local bx, by = shown(seat, 0, 0)
		local hx, hy = project(bx, by, Physics.RELEASE_HEIGHT)
		local function dotted(tx: number, ty: number)
			for i, dot in dots do
				local f = 0.14 + 0.86 * (i - 1) / (#dots - 1)
				dot.Position = UDim2.fromOffset(hx + (tx - hx) * f, hy + (ty - hy) * f)
				dot.Visible = true
			end
		end
		local watched = Replay.play(recording, events, function()
			return alive and generation == run
		end, function(s: { number })
			if aiming then
				local x, y = shown(seat, s[1] / 1000 * Physics.AIM_RANGE * 0.42, 21.2 * 0.42)
				putBall(bx, by, Physics.RELEASE_HEIGHT, 0, 0, false)
				dotted(project(x, y, 0))
				bar.Visible = s[2] >= 0
				if bar.Visible then
					marks:ClearAllChildren()
					Theme.bind(marker, { BackgroundColor3 = "opp" })
					Theme.bind(fill, { BackgroundColor3 = "oppSoft" })
					showPower(math.clamp(s[2] / 100, 0, 1))
				end
				return
			end
			putBall(bx, by, Physics.RELEASE_HEIGHT, -s[1], -s[2], false)
			local way = Vector2.new(-s[3], -s[4])
			way = if way.Magnitude > 1 then way.Unit else Vector2.new(0, 1)
			local from = Vector2.new(hx - s[1], hy - s[2])
			for i, dot in dots do
				local at = from + way * (14 + i * 14)
				dot.Position = UDim2.fromOffset(at.X, at.Y)
				dot.Visible = true
			end
		end)
		for _, dot in dots do
			dot.Visible = false
		end
		if aiming then
			bar.Visible = false
			Theme.bind(marker, { BackgroundColor3 = "you" })
			Theme.bind(fill, { BackgroundColor3 = "youSoft" })
		end
		return watched
	end

	-- Input ---------------------------------------------------------------

	local held: InputObject? = nil
	local samples: { Sample } = {}
	local press = Vector2.zero
	local anchor = Vector2.zero -- the lowest point of this drag, where a flick starts

	local zone = Kit.new("TextButton", {
		Name = if aiming then "AimZone" else "FlickZone",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, if aiming then 0 else 0.45),
		Size = UDim2.fromScale(1, if aiming then 1 else 0.55),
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

	local startAim, dragged = 0, false

	local function canThrow(): boolean
		return mine and turn == seat and not flying and not awaiting and not settling and left > 0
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
		recorder.add(os.clock(), { ox, oy, way.X * 100, way.Y * 100 })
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
		shadow.Position = UDim2.fromOffset(hx, hy + ball.Size.Y.Offset * 0.48)
	end

	local function throw(x: number, y: number, ox: number, oy: number)
		awaiting = true
		flying = true
		thrown = true
		left -= 1
		showCounter()
		-- Start our copy of the flight before sending: the reply may be immediate.
		task.spawn(fly, seat, x, y, ox, oy)
		local last = if aiming then { x * 1000, y * 100 } else { ox, oy, x * 50, -100 }
		ctx.act({ x = x, y = y, watch = recorder.take(last) })
	end

	local function stopBar(power: number)
		toAim()
		throw(aim, math.clamp(power, 0, 1), 0, 0)
	end

	local function steer(to: number)
		aim = math.clamp(to, -AIM_LIMIT, AIM_LIMIT)
		showGuide()
		if phase == "aim" then
			recorder.add(os.clock(), { aim * 1000, -100 })
		end
	end

	local function release(at: Vector2)
		held = nil
		if aiming then
			if phase == "aim" then
				if canThrow() then
					lock()
				end
			elseif frozen and not dragged then
				stopBar(frozen)
			end
			return
		end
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
		local ox, oy = dragOffset(at)
		throw(math.clamp(vx / -vy * AIM_GAIN, -1, 1), powerFor(speed), ox, oy)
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
		if aiming then
			startAim, dragged = aim, false
			if phase == "power" then
				frozen = swing()
				showPower(frozen :: number)
			end
			return
		end
		anchor = press
		recorder.clear() -- a ball picked up and put back is not part of this throw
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
		if aiming then
			if not dragged and math.abs(at.X - press.X) < SLOP then
				return
			end
			if not dragged then
				dragged = true
				press = at -- swing from here, without a jump
				if phase == "power" then
					toAim()
				end
			end
			steer(startAim + (at.X - press.X) / math.max(width, 1) * AIM_DRAG)
			return
		end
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
		if aiming then
			held = nil
			toAim()
		elseif held then
			held = nil
			hideDots()
		end
	end

	if aiming then
		Keys.bind(maid, { Enum.KeyCode.Left, Enum.KeyCode.Right, Enum.KeyCode.Space }, function(key)
			if not canThrow() or held then
				return
			end
			if key == Enum.KeyCode.Space then
				if phase == "aim" then
					lock()
				else
					stopBar(swing())
				end
				return
			end
			if phase == "power" then
				toAim()
			end
			steer(aim + (if key == Enum.KeyCode.Right then AIM_STEP else -AIM_STEP))
		end)
	end

	-- Layout and updates ---------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		width, height = size.X, size.Y
		local farthest = CAMERA / (CAMERA + FAR_EDGE - NEAR_EDGE)
		bottom = height - 18 -- room for the table's front edge
		local top = height * TOP_PAD
		depthScale = (bottom - top) / (1 - farthest)
		unit = math.min((width - 16) / (HALF_TABLE * 2), (bottom - top) / 13)
		if not aiming then
			dropDrag()
		end
		-- beside the table, level with the space between the racks
		bar.Position =
			UDim2.fromOffset(math.min(width - 18, width / 2 + HALF_TABLE * unit + 24), height * 0.1)
		bar.Size = UDim2.fromOffset(18, height * 0.4)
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
		if state.turn ~= seat then
			recorder.clear()
		end
		ctx.state = state
		turn = state.turn
		left = state.left
	end

	local function resync(state: any)
		generation += 1
		flying = false
		awaiting = false
		settling = false
		dropDrag()
		racks = copy(state.racks)
		takeState(state)
		drawCups()
		showCounter()
		restBall()
	end

	-- The cups that are left move to their new places, with the old places marked.
	local function slide(owner: number, cups: { Cup })
		local message = Kit.text("Re-rack", 16, {
			Name = "Reracking",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(width / 2, middleY()),
			Size = UDim2.fromOffset(150, 36),
			FontFace = Theme.Bold,
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = overlay,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = message })
		local marks: { ImageLabel } = {}
		if pictures then
			for _, art in cupArt[owner] do
				table.insert(
					marks,
					Pictures.new("ring", {
						Name = "Mark",
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromOffset(art.x, art.y),
						Size = UDim2.fromOffset(art.rx * 1.6, art.rx * 1.6 * Art.TILT),
						ZIndex = 1,
						Parent = field,
					})
				)
			end
		end
		-- the note first, so the eye is on the cups before they move
		local times = Rules.RERACK
		local run = generation
		task.wait(times.note)
		if not alive or generation ~= run then
			message:Destroy()
			return
		end
		for index, cup in cups do
			racks[owner][index] = { x = cup.x, y = cup.y, up = cup.up }
			local art = cupArt[owner][index]
			if art and cup.up then
				local sx, ground = cupPlace(owner, racks[owner][index])
				local place = UDim2.fromOffset(sx, ground)
				if Motion.reduced() then
					art.root.Position = place
				else
					Motion.to(
						art.root,
						times.slide,
						{ Position = place },
						Enum.EasingStyle.Sine,
						Enum.EasingDirection.InOut
					)
				end
			end
		end
		Sound.play("place")
		task.wait(times.slide + times.hold)
		message:Destroy()
		for _, mark in marks do
			mark:Destroy()
		end
		drawCups()
	end

	local function update(state: any, events: { Types.Event })
		for _, event in events do
			if event.kind == "resync" then
				resync(state)
				return
			end
		end
		-- held from the start, so nothing can be thrown between the ball landing
		-- and the cups closing up
		settling = false
		for _, event in events do
			if event.kind == "rerack" then
				settling = true
				dropDrag()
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
					local run = generation
					if not watch(events) then
						Motion.wait(0.25)
					end
					if not alive or generation ~= run then
						return
					end
					left -= 1
					showCounter()
					fly(thrower, event.x, event.y, 0, 0)
				end
			elseif event.kind == "bonus" then
				note("Balls back", colour(thrower), width / 2, middleY(), 0.9)
				Sound.play("turn")
				Motion.wait(0.4)
			elseif event.kind == "rerack" then
				slide(event.rack, event.cups)
			end
		end
		if not alive then
			return
		end
		settling = false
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
			sweeps += 1
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
