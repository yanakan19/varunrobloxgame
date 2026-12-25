--!strict
-- Penalty Shootout, seen from behind the ball by both players. The shooter drags
-- to a spot and sets the power; the keeper drags the gloves and sets how early to
-- go. Each locks in, and the server's kick is played back the same to both.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.PenaltyShootout.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local STRIP, BAR = 58, 52 -- equal with the gap, so the board is centred
local KICK = 0.7
local MAX = Rules.CAP

type Shade = () -> Color3
type Mark = { root: Frame, disc: Frame, rim: UIStroke, crossA: Frame, crossB: Frame }

local View = {}

local function mix(token: Theme.Token, amount: number): Shade
	return function()
		local dark = Theme.color(if Theme.name == "dark" then "bg" else "text")
		return Theme.color(token):Lerp(dark, amount)
	end
end

-- White in both themes: the lines, the net, the ball and the gloves.
local function grass(amount: number): Shade
	return function()
		return mix("good", amount + if Theme.name == "dark" then 0.25 else 0)()
	end
end

local function white(): Color3
	return Theme.color(if Theme.name == "dark" then "text" else "card")
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local alive = true
	local pictures = Pictures.has("play-goal")

	-- What I am choosing for this kick.
	local shot = { x = 0, y = 0.45, power = 0.6 }
	local dive = { x = 0, y = 0.35, early = 0.5 }
	local touched = false -- something to send if the clock runs out
	local locked = false
	local playing = false -- the kick is being shown
	local chosenFor = 0 -- the kick the above belongs to

	local root =
		maid:add(Kit.group({ Name = "PenaltyShootout", ClipsDescendants = true, Parent = ctx.parent }))

	local paints: { () -> () } = {}
	local function paint(instance: Instance, property: string, shade: Shade)
		local function apply()
			(instance :: any)[property] = shade()
		end
		table.insert(paints, apply)
		apply()
	end
	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
	end)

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

	local function outline(parent: Instance, thick: number, shade: Shade): UIStroke
		local stroke = Kit.new("UIStroke", { Thickness = thick, Parent = parent })
		paint(stroke, "Color", shade)
		return stroke
	end

	local function at(frame: GuiObject, x: number, y: number, w: number?, h: number?)
		frame.Position = UDim2.fromOffset(x, y)
		if w and h then
			frame.Size = UDim2.fromOffset(w, h)
		end
	end

	-- Score -------------------------------------------------------------------

	local strip = Kit.group({ Name = "Shots", Size = UDim2.new(1, 0, 0, STRIP), Parent = root })
	local rows: { { Mark } } = {}
	local names: { TextLabel } = {}
	for row = 1, 2 do
		local token: Theme.Token = if row == 1 then "you" else "opp"
		names[row] = Kit.text(if row == 1 then "You" else "Them", Theme.Size.Label, {
			Name = "Side" .. row,
			Size = UDim2.fromOffset(44, 20),
			FontFace = Theme.Bold,
			Theme = { TextColor3 = token },
			Parent = strip,
		})
		rows[row] = {}
		for i = 1, MAX do
			local holder = Kit.group({
				Name = `Dot{row}_{i}`,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(15, 15),
				Parent = strip,
			})
			local disc = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Corner = 1,
				Theme = { BackgroundColor3 = token },
				Parent = holder,
			})
			local rim = Kit.new("UIStroke", { Thickness = 2.5, Theme = { Color = token }, Parent = disc })
			local function cross(turn: number): Frame
				return Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(17, 3),
					Rotation = turn,
					Corner = 1,
					Theme = { BackgroundColor3 = token },
					Parent = holder,
				})
			end
			rows[row][i] = { root = holder, disc = disc, rim = rim, crossA = cross(45), crossB = cross(-45) }
		end
	end

	-- A goal is a full disc, a save a ring, a miss a cross.
	local function dot(mark: Mark, outcome: string?)
		local ring = outcome == "save"
		mark.disc.Visible = outcome ~= "miss"
		mark.disc.Size = if outcome == nil
			then UDim2.fromOffset(5, 5)
			elseif ring then UDim2.fromOffset(10, 10)
			else UDim2.fromOffset(15, 15)
		mark.disc.BackgroundTransparency = if ring then 1 elseif outcome == nil then 0.4 else 0
		mark.rim.Enabled = ring
		mark.crossA.Visible = outcome == "miss"
		mark.crossB.Visible = outcome == "miss"
		mark.root.Name = string.gsub(mark.root.Name, ":.*", "") .. (if outcome then ":" .. outcome else "")
	end

	local function paintScore(upTo: number)
		local slots = math.max(state.shots, state.taken[1], state.taken[2])
		if state.phase == "aim" and state.taken[state.shooter] >= slots then
			slots += 1 -- sudden death: room for the pair being taken
		end
		slots = math.min(slots, state.cap)
		local taken: { { string } } = { {}, {} }
		for i = 1, upTo do
			local kick = state.history[i]
			table.insert(taken[if kick.shooter == seat then 1 else 2], kick.outcome)
		end
		local width = root.AbsoluteSize.X
		local step = math.min(22, (width - 60) / math.max(slots, 1))
		local left = math.floor((width - 48 - step * slots) / 2)
		for row = 1, 2 do
			local y = 17 + (row - 1) * 23
			at(names[row], left, y - 10)
			for i, mark in rows[row] do
				mark.root.Visible = i <= slots
				at(mark.root, left + 48 + (i - 0.5) * step, y)
				dot(mark, taken[row][i])
			end
		end
	end

	-- Scene --------------------------------------------------------------------

	local scene = Kit.new("Frame", {
		Name = "Board",
		Position = UDim2.fromOffset(0, STRIP),
		ClipsDescendants = true,
		Corner = 12,
		Parent = root,
	})
	paint(scene, "BackgroundColor3", mix("youSoft", 0.05))

	local turf = box(scene, "Turf", 2, grass(0.15))
	local stripes: { Frame } = {}
	for i = 1, 3 do
		stripes[i] = box(turf, "Stripe", 2, grass(0.04))
		stripes[i].AnchorPoint = Vector2.zero
		stripes[i].Position = UDim2.fromScale(0, (i - 1) * 0.36)
		stripes[i].Size = UDim2.fromScale(1, 0.18)
		stripes[i].Visible = not pictures
	end
	if pictures then
		turf.BackgroundTransparency = 1
		Pictures.new("goalTurf", { ZIndex = 2, Parent = turf })
	end
	local goalLine = box(scene, "GoalLine", 3, white)
	local spotMark = box(scene, "Spot", 3, white, 1)

	local goal = box(scene, "Goal", 4)
	local netLines: { Frame } = {}
	local posts: { Frame } = {}
	if pictures then
		Pictures.new("goal", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, -0.1),
			Size = UDim2.fromScale(1.1, 340 / 300),
			ZIndex = 4,
			Parent = goal,
		})
	else
		for i = 1, 11 do
			netLines[i] = box(goal, "Net", 4, white)
			netLines[i].BackgroundTransparency = 0.6
			netLines[i].Position = UDim2.fromScale(i / 12, 0.5)
			netLines[i].Size = UDim2.new(0, 1, 1, 0)
		end
		for i = 1, 3 do
			local across = box(goal, "Net", 4, white)
			across.BackgroundTransparency = 0.6
			across.Position = UDim2.fromScale(0.5, i / 4)
			across.Size = UDim2.new(1, 0, 0, 1)
		end
		for i = 1, 3 do
			posts[i] = box(goal, "Post", 5, white, 3)
			outline(posts[i], 1, mix("quiet", 0.5))
		end
		posts[1].Position, posts[1].Size = UDim2.fromScale(0, 0.5), UDim2.new(0, 7, 1, 6)
		posts[2].Position, posts[2].Size = UDim2.fromScale(1, 0.5), UDim2.new(0, 7, 1, 6)
		posts[3].Position, posts[3].Size = UDim2.fromScale(0.5, 0), UDim2.new(1, 7, 0, 7)
	end

	local ripple = box(scene, "Ripple", 6)
	ripple.Visible = false
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ripple })
	local rippleRim = outline(ripple, 2, white)

	-- The catch circle, and the wider one a keeper who waits can shift to.
	local function circle(name: string, thick: number, fade: number): Frame
		local frame = box(scene, name, 8, white)
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = frame })
		frame.BackgroundTransparency = fade
		outline(frame, thick, white).Transparency = if fade < 1 then 0 else 0.6
		return frame
	end
	local readRing = circle("Read", 1, 1)
	local catchRing = circle("Reach", 2, 0.82)

	-- The keeper: the gloves are at its position, the shirt hangs below.
	local keeper = box(scene, "Keeper", 10)
	local keeperArt: { [number]: GuiObject } = {}
	for side, token in { "you", "opp" } :: { Theme.Token } do
		if pictures then
			keeperArt[side] = Pictures.new(if side == 1 then "keeperYou" else "keeperOpp", {
				Name = "Art" .. side,
				ZIndex = 10,
				Parent = keeper,
			})
		else
			local body = Kit.group({ Name = "Art" .. side, ZIndex = 10, Parent = keeper })
			keeperArt[side] = body
			local function part(x: number, y: number, w: number, h: number, shade: Shade, z: number): Frame
				local frame = box(body, "Part", z, shade, 8)
				frame.Position = UDim2.fromScale(x, y)
				frame.Size = UDim2.fromScale(w, h)
				outline(frame, 1.5, mix("edge", 0))
				return frame
			end
			local shirt = mix(token, 0)
			part(0.25, 0.46, 0.18, 0.34, mix(token, 0.2), 10).Rotation = 25
			part(0.75, 0.46, 0.18, 0.34, mix(token, 0.2), 10).Rotation = -25
			part(0.5, 0.74, 0.46, 0.5, shirt, 11)
			part(0.27, 0.22, 0.32, 0.3, white, 12).Rotation = -12
			part(0.73, 0.22, 0.32, 0.3, white, 12).Rotation = 12
			part(0.29, 0.36, 0.26, 0.08, shirt, 13)
			part(0.71, 0.36, 0.26, 0.08, shirt, 13)
		end
	end

	-- The ball, with a shadow that stays on the ground.
	local shadow = box(scene, "Shadow", 12)
	if pictures then
		Pictures.new("goalShadow", { ImageTransparency = 0.5, ZIndex = 12, Parent = shadow })
	else
		shadow.BackgroundTransparency = 0.7
		paint(shadow, "BackgroundColor3", mix("edge", 0))
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = shadow })
	end
	local ball = box(scene, "Ball", 14)
	if pictures then
		Pictures.new("football", { ZIndex = 14, Parent = ball })
	else
		ball.BackgroundTransparency = 0
		paint(ball, "BackgroundColor3", white)
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ball })
		outline(ball, 1.5, mix("edge", 0))
		for _, p in
			{
				{ 0.5, 0.5, 0.32 },
				{ 0.5, 0.12, 0.18 },
				{ 0.14, 0.4, 0.18 },
				{ 0.86, 0.4, 0.18 },
				{ 0.28, 0.83, 0.18 },
				{ 0.72, 0.83, 0.18 },
			}
		do
			local patch = box(ball, "Patch", 15, mix("edge", 0), 1)
			patch.Position = UDim2.fromScale(p[1], p[2])
			patch.Size = UDim2.fromScale(p[3], p[3])
		end
	end

	-- Where the shot is aimed, and where it will really go.
	local aimMark = box(scene, "Aim", 16)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = aimMark })
	outline(aimMark, 3, mix("accent", 0))
	local aimDot = box(aimMark, "Centre", 17, mix("accent", 0), 1)
	aimDot.Position, aimDot.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(6, 6)
	local lands = box(scene, "Lands", 18)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = lands })
	local landsRim = outline(lands, 3, white)
	local drift: { Frame } = {}
	for i = 1, 3 do
		drift[i] = box(scene, "Drift", 16, white, 1)
		drift[i].Size = UDim2.fromOffset(5, 5)
	end

	local function pill(name: string, z: number, size: number): TextLabel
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
	local cue = pill("Cue", 30, Theme.Size.Heading)
	local hint = pill("Hint", 30, Theme.Size.Label)
	hint.FontFace = Theme.Bold
	local banner = pill("Banner", 40, Theme.Size.Title)
	banner.Visible = false

	local zone = Kit.new("TextButton", {
		Name = "AimZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = scene,
	})

	-- Controls -----------------------------------------------------------------

	local slider = Kit.new("TextButton", {
		Name = "Slider",
		BackgroundTransparency = 0,
		Corner = 12,
		Theme = { BackgroundColor3 = "well" },
		Parent = root,
	})
	local fill = Kit.new("Frame", {
		Name = "Fill",
		Position = UDim2.new(0, 8, 1, -16),
		Corner = 1,
		ZIndex = 2,
		Theme = { BackgroundColor3 = "you" },
		Parent = slider,
	})
	local knob = Kit.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		Corner = 1,
		ZIndex = 3,
		Theme = { BackgroundColor3 = "you" },
		Parent = slider,
	})
	local reading = Kit.text("", Theme.Size.Label, {
		Name = "Reading",
		Position = UDim2.fromOffset(0, 3),
		Size = UDim2.new(1, 0, 0, 20),
		FontFace = Theme.Bold,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
		Parent = slider,
	})
	local track = Kit.new("Frame", {
		Name = "Track",
		Position = UDim2.new(0, 8, 1, -14),
		Size = UDim2.new(1, -16, 0, 6),
		Corner = 1,
		Theme = { BackgroundColor3 = "line" },
		Parent = slider,
	})
	track.ZIndex = 1
	local lockIt: () -> ()
	local button = Kit.button("Shoot", "main", function()
		lockIt()
	end, { Name = "Lock", Parent = root })

	-- Geometry -----------------------------------------------------------------

	-- The goal mouth in the scene's pixels: middle, ground line, width, height.
	local mid, ground, gw, gh, ballHome, ballSize = 0, 0, 0, 0, Vector2.zero, 0

	local function pointOf(x: number, y: number): Vector2
		return Vector2.new(mid + x * gw / 2, ground - y * gh)
	end

	local function metres(n: number): number
		return n * gw / (2 * Rules.HALF)
	end

	local function shooting(): boolean
		return state.shooter == seat
	end

	local function placeKeeper(x: number, y: number)
		local p = pointOf(x, y)
		at(keeper, p.X, p.Y)
	end

	local function placeBall(p: Vector2, size: number, floor: number)
		at(ball, p.X, p.Y, size, size)
		at(shadow, p.X, floor, size * 1.2, size * 0.45)
	end

	local function ring(frame: Frame, p: Vector2, radius: number)
		at(frame, p.X, p.Y, radius * 2, radius * 2)
	end

	local function canChoose(): boolean
		return state.phase == "aim" and not playing and not locked and not state.over and not state.done
	end

	-- Draws everything that shows my choice.
	local function paintAim()
		local aiming = state.phase == "aim" and not playing and not state.done
		local mine = shooting()
		local side = if mine then 2 else 1 -- the keeper's colour
		for i, art in keeperArt do
			art.Visible = i == side
		end
		if not playing then
			keeperArt[side].Rotation = 0
			placeBall(ballHome, ballSize, ballHome.Y + ballSize * 0.45)
			ball.Visible, shadow.Visible = true, true
		end

		aimMark.Visible = aiming and mine
		lands.Visible = false
		for _, part in drift do
			part.Visible = false
		end
		catchRing.Visible = aiming and not mine
		readRing.Visible = false
		if aiming and mine then
			placeKeeper(Rules.HOME.x, Rules.HOME.y)
			local from = pointOf(shot.x, shot.y)
			at(aimMark, from.X, from.Y, 34, 34)
			local bx, by = Rules.landing(shot.x, shot.y, shot.power)
			local to = pointOf(bx, by)
			local missed = Rules.missed(bx, by)
			if (to - from).Magnitude > 3 then
				lands.Visible = true
				at(lands, to.X, to.Y, ballSize * 0.55, ballSize * 0.55)
				landsRim.Color = if missed then Theme.color("opp") else white()
				for i, part in drift do
					part.Visible = (to - from).Magnitude > 20
					local p = from:Lerp(to, i / 4)
					at(part, p.X, p.Y)
				end
			end
			hint.Text = if missed
				then "Too hard: misses!"
				elseif lands.Visible then "Hard: carries to the white ring"
				else "Drag from the ball to aim"
		elseif aiming then
			local x, y = Rules.stretch(dive.x, dive.y, dive.early)
			placeKeeper(x, y)
			local p = pointOf(x, y)
			local reach = Rules.reach(x, y)
			ring(catchRing, p, metres(reach))
			local shift = Rules.reading(dive.early, 0.2)
			readRing.Visible = shift > 0.2
			ring(readRing, p, metres(reach + shift))
			hint.Text = if dive.early > 0.66
				then "Early: reaches far corners"
				elseif dive.early < 0.34 then "Late: follows a soft shot"
				else "Drag your gloves"
		elseif not playing then
			placeKeeper(Rules.HOME.x, Rules.HOME.y)
		end

		cue.Visible = aiming
		cue.Text = if locked then "Locked in" elseif mine then "SHOOT" else "SAVE"
		cue.TextColor3 = Theme.color("you")
		hint.Visible = aiming
		if locked then
			hint.Text = "Waiting for them"
		end
		for _, frame in { cue, hint } do
			frame.Size = UDim2.fromOffset(
				math.min(scene.Size.X.Offset - 8, frame.TextBounds.X + 28),
				if frame == cue then 30 else 24
			)
		end

		local value = if mine then shot.power else dive.early
		local room = math.max(1, slider.Size.X.Offset - 16)
		fill.Position = UDim2.new(0, 8, 1, -14)
		fill.Size = UDim2.fromOffset(value * room, 6)
		knob.Position = UDim2.new(0, 8 + value * room, 1, -11)
		reading.Text = if mine
			then `Power {math.round(value * 100)}%`
			elseif value > 0.66 then "Dive early"
			elseif value < 0.34 then "Dive late"
			else "Dive: in between"
		button.Text = if locked then "Locked" elseif mine then "Shoot" else "Dive"
		button.Active = canChoose()
		button.BackgroundTransparency = if canChoose() then 0 else 0.5
		slider.Visible = not state.done
		button.Visible = not state.done
	end

	-- Choosing -----------------------------------------------------------------

	local function send()
		if not canChoose() then
			return
		end
		locked = true
		Sound.play("tap")
		local action = if shooting()
			then { kick = state.kick, x = shot.x, y = shot.y, power = shot.power }
			else { kick = state.kick, x = dive.x, y = dive.y, early = dive.early }
		paintAim()
		ctx.act(action)
	end
	lockIt = send

	-- A choice made but not locked still counts when the time is up.
	local function touch()
		if touched then
			return
		end
		touched = true
		local kick = state.kick
		task.delay(math.max(0, state.endsAt - ctx.now() - 0.35), function()
			if alive and state.kick == kick then
				send()
			end
		end)
	end

	local held: InputObject? = nil
	local holding: "aim" | "slider" = "aim"
	local pressedAt = 0
	local press: Vector2 = Vector2.zero

	local function screenPoint(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end

	local function move(point: Vector2)
		if not canChoose() then
			return
		end
		if holding == "slider" then
			local value = math.clamp(
				(point.X - slider.AbsolutePosition.X - 8) / math.max(1, slider.AbsoluteSize.X - 16),
				0,
				1
			)
			if shooting() then
				shot.power = value
			else
				dive.early = value
			end
		else
			local p = point - scene.AbsolutePosition
			local x = math.clamp((p.X - mid) / (gw / 2), -1, 1)
			local y = math.clamp((ground - p.Y) / gh, 0, 1)
			if shooting() then
				shot.x, shot.y = x, y
			else
				dive.x, dive.y = x, y
			end
		end
		touch()
		paintAim()
	end

	-- A quick flick that stops short of the goal carries on along its line.
	local function release(point: Vector2)
		local p, from = point - scene.AbsolutePosition, press - scene.AbsolutePosition
		local rise = from.Y - p.Y
		if
			holding == "aim"
			and shooting()
			and os.clock() - pressedAt < 0.3
			and p.Y > ground
			and rise > 24
		then
			local reach = (from.Y - (ground - gh * 0.55)) / rise
			move(press:Lerp(point, reach))
		end
		held = nil
	end

	local function begin(what: "aim" | "slider", input: InputObject)
		local kind = input.UserInputType
		if held or not canChoose() then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		held, holding = input, what
		local point = screenPoint(input)
		pressedAt, press = os.clock(), point
		-- A press on the ball is the start of a drag, not yet an aim.
		if
			what == "slider"
			or (point - ball.AbsolutePosition - ball.AbsoluteSize / 2).Magnitude > ballSize
		then
			move(point)
		end
	end
	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		begin("aim", input)
	end))
	maid:add(slider.InputBegan:Connect(function(input: InputObject)
		begin("slider", input)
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
			move(screenPoint(input))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			release(screenPoint(input))
		end
	end))

	-- The kick ------------------------------------------------------------------

	local run = 0

	local function words(outcome: string, mine: boolean): string
		if outcome == "goal" then
			return "GOAL!"
		elseif outcome == "save" then
			return if mine then "Saved by them" else "You saved it!"
		end
		return if mine then "You missed" else "They missed"
	end

	-- Shows one kick: the same numbers for both players. Yields.
	local function playKick(record: any)
		run += 1
		local this = run
		local function current(): boolean
			return alive and run == this
		end
		local mine = record.shooter == seat
		local side = if mine then 2 else 1
		for i, art in keeperArt do
			art.Visible = i == side
		end
		for _, frame in { aimMark, lands, catchRing, readRing, cue, hint, banner } :: { GuiObject } do
			frame.Visible = false
		end
		for _, part in drift do
			part.Visible = false
		end

		local target = pointOf(record.bx, record.by)
		-- On a save the gloves are drawn right onto the ball.
		local reach = if record.outcome == "save" then 0.75 else 0
		local hands = pointOf(record.kx, record.ky):Lerp(target, reach)
		local home = pointOf(Rules.HOME.x, Rules.HOME.y)
		local tilt = math.clamp(record.kx * 70, -70, 70)
		local small = ballSize * (if record.outcome == "miss" then 0.45 else 0.55)
		local floor = ground - 2

		local function frame(t: number)
			-- the earlier the dive, the sooner the keeper moves
			local start = 0.35 * (1 - record.dive.early)
			local k = math.clamp((t - start) / (0.85 - start), 0, 1)
			k = 1 - (1 - k) * (1 - k)
			local g = home:Lerp(hands, k)
			at(keeper, g.X, g.Y)
			keeperArt[side].Rotation = if pictures then tilt * k else 0
			local b = ballHome:Lerp(target, t)
			local arc = math.sin(math.pi * t) * gh * 0.18
			placeBall(
				b - Vector2.new(0, arc),
				ballSize + (small - ballSize) * t,
				ballHome.Y + ballSize * 0.45 + (floor - ballHome.Y - ballSize * 0.45) * t
			)
		end

		ball.Visible, shadow.Visible = true, true
		if Motion.reduced() then
			frame(1)
		else
			Sound.play("place")
			local started = os.clock()
			while current() do
				local t = math.min(1, (os.clock() - started) / KICK)
				frame(t)
				if t >= 1 then
					break
				end
				task.wait()
			end
		end
		if not current() then
			return
		end
		if record.outcome == "goal" and not Motion.reduced() then
			ripple.Visible = true
			at(ripple, target.X, target.Y, small, small)
			rippleRim.Transparency = 0
			Motion.to(ripple, 0.45, { Size = UDim2.fromOffset(small * 3.5, small * 3.5) })
			Motion.to(rippleRim, 0.45, { Transparency = 1 }, Enum.EasingStyle.Linear)
			Motion.to(
				ball,
				0.35,
				{ Position = UDim2.fromOffset(target.X, math.min(floor, target.Y + gh * 0.3)) }
			)
		elseif record.outcome == "save" and not Motion.reduced() then
			Motion.pulse(keeper, 1, 1.12)
		end
		local good = (record.outcome == "goal") == mine
		Sound.play(if good then "good" else "bad")
		banner.Text = words(record.outcome, mine)
		banner.TextColor3 = Theme.color(if good then "you" else "opp")
		banner.Size = UDim2.fromOffset(math.min(scene.Size.X.Offset - 8, banner.TextBounds.X + 44), 44)
		banner.Visible = true
		Motion.pop(banner, 0.7)
	end

	-- Updates -------------------------------------------------------------------

	-- A new kick wipes the last choice; a locked one comes back from the state.
	local function adopt()
		if chosenFor ~= state.kick then
			chosenFor = state.kick
			shot = { x = 0, y = 0.45, power = 0.6 }
			dive = { x = Rules.HOME.x, y = Rules.HOME.y, early = 0.5 }
			touched, held = false, nil
		end
		locked = state.mine ~= nil
		if locked then
			local mine = table.clone(state.mine)
			if shooting() then
				shot = mine
			else
				dive = mine
			end
		end
	end

	-- After a kick the picture stays until the next one.
	local function settle()
		ripple.Visible = false
		if state.phase == "aim" then
			banner.Visible = false
			adopt()
		end
		paintScore(#state.history)
		if state.phase == "aim" then
			paintAim()
		else
			local record = state.history[#state.history]
			for _, frame in { aimMark, lands, catchRing, readRing, cue, hint } :: { GuiObject } do
				frame.Visible = false
			end
			local side = if record.shooter == seat then 2 else 1
			for i, art in keeperArt do
				art.Visible = i == side
			end
			local hands = pointOf(record.kx, record.ky)
			if record.outcome == "save" then
				hands = hands:Lerp(pointOf(record.bx, record.by), 0.75)
			end
			at(keeper, hands.X, hands.Y)
			placeBall(pointOf(record.bx, record.by), ballSize * 0.55, ground - 2)
			slider.Visible, button.Visible = not state.done, not state.done
			button.Active = false
			button.BackgroundTransparency = 0.5
		end
	end

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local width, height = math.floor(size.X - 4), math.floor(size.Y - STRIP - BAR - 6)
		scene.Position = UDim2.fromOffset(2, STRIP)
		scene.Size = UDim2.fromOffset(width, height)
		-- room for a miss wide of the posts, and one over the bar
		gw = math.floor(math.min(width * 0.78, (height - 76) * 1.2))
		gh = gw / 3
		mid = width / 2
		ballSize = math.max(28, gw * 0.12)
		local group = gh * 2.55
		local top = math.max(32, (height - group) / 2)
		ground = math.floor(top + gh * 1.35)
		ballHome = Vector2.new(mid, math.min(height - ballSize / 2 - 34, ground + gh * 1.1))

		at(goal, mid, ground - gh / 2, gw, gh)
		at(turf, mid, (ground + height) / 2, width, height - ground)
		at(goalLine, mid, ground, width, 2)
		at(spotMark, mid, ballHome.Y + ballSize * 0.45, ballSize * 0.5, ballSize * 0.18)
		at(cue, mid, 19)
		at(hint, mid, height - 17)
		at(banner, mid, ground + (ballHome.Y - ground) * 0.5)
		local tall = gw * 1.4 / (2 * Rules.HALF) * 250 / 180
		keeper.Size = UDim2.fromOffset(tall * 180 / 250, tall)
		keeper.AnchorPoint = Vector2.new(0.5, 0.22)

		local bar = math.min(width, 440)
		local left = math.floor((size.X - bar) / 2)
		local y = STRIP + height + 6
		at(slider, left, y, bar - 116, 44)
		at(button, left + bar - 108, y, 108, 44)
		settle()
	end

	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not playing then
			layout()
		end
	end))
	layout()
	task.defer(function()
		if alive and not playing then
			layout()
		end
	end)

	local function update(value: any, events: { Types.Event })
		local before = state
		state = value
		ctx.state = value
		for _, event in events do
			if event.kind == "resync" then
				run += 1
				playing = false
				chosenFor = if before.kick == state.kick then chosenFor else 0
				settle()
				return
			end
		end
		for _, event in events do
			if event.kind == "kick" then
				playing = true
				held = nil
				paintScore(#state.history - 1)
				playKick(event.record)
				playing = false
				if alive then
					paintScore(#state.history)
				end
				return
			end
		end
		-- The other side locking in changes nothing here.
		if #events > 0 or before.kick ~= state.kick or (state.mine ~= nil) ~= locked then
			settle()
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			if not value then
				held = nil
			end
		end,
		destroy = function()
			alive = false
			run += 1
			maid:clean()
		end,
	}
end

return View
