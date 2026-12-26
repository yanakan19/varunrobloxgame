--!strict
-- Penalty Shootout, seen from behind the ball by both players. Five spots on the
-- goal: the shooter taps where to kick, the keeper where to dive, and a second
-- button locks it in. The server's kick is played back the same to both.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.PenaltyShootout.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local STRIP, BAR = 54, 48 -- the strip equals the button and its gap, so the board is centred
local KICK = 0.9 -- the ball's flight, slow enough to follow
local REBOUND = 0.55 -- and a saved ball coming back off the gloves
local BEAT = 0.8 -- the result, looked at before the next kick
local DOTS = 10 -- shots shown for each side; older ones drop off in sudden death

-- The five spots across the goal (0 to 1) and up it, and how the keeper leans.
local SPOTS = {
	{ x = 1 / 6, y = 0.75, tilt = -55 },
	{ x = 5 / 6, y = 0.75, tilt = 55 },
	{ x = 1 / 6, y = 0.25, tilt = -82 },
	{ x = 5 / 6, y = 0.25, tilt = 82 },
	{ x = 1 / 2, y = 0.5, tilt = 0 },
}

type Shade = () -> Color3
type Mark = { root: Frame, disc: Frame, rim: UIStroke, crossA: Frame, crossB: Frame }

local View = {}

local function mix(token: Theme.Token, amount: number): Shade
	return function()
		local dark = Theme.color(if Theme.isDark() then "bg" else "text")
		return Theme.color(token):Lerp(dark, amount)
	end
end

-- White in both themes: the lines, the net, the ball and the gloves.
local function grass(amount: number): Shade
	return function()
		return mix("good", amount + if Theme.isDark() then 0.25 else 0)()
	end
end

local function white(): Color3
	return Theme.color(if Theme.isDark() then "text" else "card")
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local alive = true
	local pictures = Pictures.has("play-goal")

	local choice: number? = nil -- the spot I have tapped for this kick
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
	local repaint: (() -> ())? = nil
	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
		if repaint then
			repaint()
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
		for i = 1, DOTS do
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
		local taken: { { string } } = { {}, {} }
		for i = 1, upTo do
			local kick = state.history[i]
			table.insert(taken[if kick.shooter == seat then 1 else 2], kick.outcome)
		end
		local most = math.max(#taken[1], #taken[2])
		local slots = math.max(state.shots, most)
		if state.phase == "aim" and state.taken[state.shooter] >= slots then
			slots += 1 -- sudden death: room for the pair being taken
		end
		local first = math.max(0, slots - DOTS)
		slots = math.min(slots, DOTS)
		local width = root.AbsoluteSize.X
		local step = math.min(22, (width - 60) / math.max(slots, 1))
		local left = math.floor((width - 48 - step * slots) / 2)
		for row = 1, 2 do
			local y = 14 + (row - 1) * 22
			at(names[row], left, y - 10)
			for i, mark in rows[row] do
				mark.root.Visible = i <= slots
				at(mark.root, left + 48 + (i - 0.5) * step, y)
				dot(mark, taken[row][first + i])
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
			Position = UDim2.fromScale(0.5, -30 / 375),
			Size = UDim2.fromScale(1.1, 420 / 375),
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

	-- The five spots: a big ring on the goal in a touch area a third of it wide.
	-- The chosen one is filled and thicker, with a dot in it.
	local spots: { { button: TextButton, ring: Frame, rim: UIStroke, pip: Frame } } = {}
	for i = 1, Rules.SPOTS do
		local button = Kit.new("TextButton", {
			Name = "Spot" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			ZIndex = 20,
			Parent = scene,
		})
		local ring = box(button, "Ring", 20, white, 1)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		local rim = outline(ring, 3, white)
		local pip = box(ring, "Pip", 21, mix("edge", 0), 1)
		pip.Position, pip.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.34, 0.34)
		spots[i] = { button = button, ring = ring, rim = rim, pip = pip }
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

	-- Controls -----------------------------------------------------------------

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

	local function spotPoint(i: number): Vector2
		local spot = SPOTS[i]
		return Vector2.new(mid + (spot.x - 0.5) * gw, ground - spot.y * gh)
	end

	local function shooting(): boolean
		return state.shooter == seat
	end

	local function placeKeeper(p: Vector2)
		at(keeper, p.X, p.Y)
	end

	local function placeBall(p: Vector2, size: number, floor: number)
		at(ball, p.X, p.Y, size, size)
		at(shadow, p.X, floor, size * 1.2, size * 0.45)
	end

	local function canChoose(): boolean
		return state.phase == "aim" and not playing and not locked and not state.over and not state.done
	end

	local function paintSpots(shown: boolean)
		for i, spot in spots do
			local picked = choice == i
			spot.button.Visible = shown
			spot.button.Active = canChoose()
			spot.ring.BackgroundColor3 = if picked then Theme.color("accent") else white()
			spot.ring.BackgroundTransparency = if picked then 0.1 else 0.78
			spot.rim.Thickness = if picked then 5 else 2.5
			spot.pip.Visible = picked
		end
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
			placeKeeper(Vector2.new(mid, ground - gh * 0.55))
		end
		paintSpots(aiming)

		cue.Visible = aiming
		cue.Text = if locked then "Locked in" elseif mine then "SHOOT" else "SAVE"
		cue.TextColor3 = Theme.color("you")
		hint.Visible = aiming
		hint.Text = if locked
			then "Ready. Waiting for them"
			elseif choice then "Lock it in, or tap another"
			elseif mine then "Tap where to kick"
			else "Tap where to dive"
		for _, frame in { cue, hint } do
			frame.Size = UDim2.fromOffset(
				math.min(scene.Size.X.Offset - 8, frame.TextBounds.X + 28),
				if frame == cue then 30 else 24
			)
		end

		local ready = canChoose() and choice ~= nil
		button.Text = if locked
			then "Locked"
			elseif not choice then "Pick a spot"
			elseif mine then "Shoot"
			else "Dive"
		button.Active = ready
		button.AutoButtonColor = ready
		button.BackgroundTransparency = if ready then 0 else 0.5
		button.Visible = not state.done
	end

	-- Choosing -----------------------------------------------------------------

	-- Nothing is sent until the button: a tap only marks the spot.
	for i, spot in spots do
		maid:add(spot.button.Activated:Connect(function()
			if not canChoose() then
				return
			end
			choice = i
			Sound.play("tap")
			paintAim()
		end))
	end

	repaint = function()
		if not playing and state.phase == "aim" then
			paintAim()
		end
	end

	lockIt = function()
		if not canChoose() or not choice then
			return
		end
		locked = true
		Sound.play("tap")
		local action = { kick = state.kick, spot = choice }
		paintAim()
		ctx.act(action)
	end

	-- The kick ------------------------------------------------------------------

	local run = 0

	local function words(outcome: string, mine: boolean): string
		if outcome == "goal" then
			return "GOAL!"
		end
		return if mine then "Saved by them" else "You saved it!"
	end

	-- Where the ball lies once it is all over: in the net, or bounced out from the
	-- keeper on to the grass in front.
	local function rest(record: any): (Vector2, number)
		local target = spotPoint(record.spot)
		if record.outcome == "goal" then
			return Vector2.new(target.X, math.min(ground - 2, target.Y + gh * 0.3)), ballSize * 0.55
		end
		local way = if SPOTS[record.spot].x < 0.5 then -1 else 1
		local x = math.clamp(target.X + way * gw * 0.14, ballSize, scene.Size.X.Offset - ballSize)
		return Vector2.new(x, ground + (ballHome.Y - ground) * 0.55), ballSize * 0.75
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
		for _, frame in { cue, hint, banner } :: { GuiObject } do
			frame.Visible = false
		end
		paintSpots(false)
		button.Active = false
		button.BackgroundTransparency = 0.5

		local target = spotPoint(record.spot)
		local hands = spotPoint(record.dive)
		local home = Vector2.new(mid, ground - gh * 0.55)
		local tilt = SPOTS[record.dive].tilt
		local small = ballSize * 0.55
		local floor = ground - 2

		local function frame(t: number)
			local k = math.clamp((t - 0.15) / 0.7, 0, 1)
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
		ripple.Visible = false
		if Motion.reduced() then
			frame(1)
			local p, size = rest(record)
			placeBall(p, size, if record.outcome == "goal" then floor else p.Y + size * 0.45)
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
		local good = (record.outcome == "goal") == mine
		Sound.play(if good then "good" else "bad")
		banner.Text = words(record.outcome, mine)
		banner.TextColor3 = Theme.color(if good then "you" else "opp")
		banner.Size = UDim2.fromOffset(math.min(scene.Size.X.Offset - 8, banner.TextBounds.X + 44), 44)
		banner.Visible = true
		Motion.pop(banner, 0.7)
		paintScore(#state.history)
		if Motion.reduced() then
			-- the same pause, with everything where it ended
			task.wait(REBOUND + BEAT)
			return
		end

		local p, size = rest(record)
		if record.outcome == "goal" then
			-- the net takes it: a ring spreads and the ball drops to the ground
			ripple.Visible = true
			at(ripple, target.X, target.Y, small, small)
			rippleRim.Transparency = 0
			Motion.to(ripple, REBOUND, { Size = UDim2.fromOffset(small * 4, small * 4) })
			Motion.to(rippleRim, REBOUND, { Transparency = 1 }, Enum.EasingStyle.Linear)
		end
		local started = os.clock()
		while current() do
			local t = math.min(1, (os.clock() - started) / REBOUND)
			if record.outcome == "save" then
				-- off the gloves, one hop, on to the grass
				local hop = math.sin(math.pi * t) * gh * 0.3
				local b = target:Lerp(p, t)
				placeBall(
					b - Vector2.new(0, hop),
					small + (size - small) * t,
					floor + (p.Y + size * 0.45 - floor) * t
				)
			else
				placeBall(target:Lerp(p, t * t), size, floor)
			end
			if t >= 1 then
				break
			end
			task.wait()
		end
		if current() then
			task.wait(BEAT)
		end
	end

	-- Updates -------------------------------------------------------------------

	-- A new kick wipes the last choice; a locked one comes back from the state.
	local function adopt()
		if chosenFor ~= state.kick then
			chosenFor = state.kick
			choice = nil
		end
		locked = state.mine ~= nil
		if locked then
			choice = state.mine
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
			cue.Visible, hint.Visible = false, false
			paintSpots(false)
			local side = if record.shooter == seat then 2 else 1
			for i, art in keeperArt do
				art.Visible = i == side
			end
			keeperArt[side].Rotation = if pictures then SPOTS[record.dive].tilt else 0
			placeKeeper(spotPoint(record.dive))
			local p, size = rest(record)
			placeBall(p, size, if record.outcome == "goal" then ground - 2 else p.Y + size * 0.45)
			button.Visible = not state.done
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
		-- as wide as fits with room for the cue above and the ball below
		gw = math.floor(math.max(100, math.min(width * 0.9, (height - 96) * 2.4)))
		gh = gw / 2.4
		mid = width / 2
		ballSize = math.max(26, gw * 0.1)
		local top = math.max(36, (height - gh - ballSize - 70) / 2)
		ground = math.floor(top + gh)
		ballHome = Vector2.new(mid, math.min(height - ballSize / 2 - 30, ground + gh * 0.7))

		at(goal, mid, ground - gh / 2, gw, gh)
		at(turf, mid, (ground + height) / 2, width, height - ground)
		at(goalLine, mid, ground, width, 2)
		at(spotMark, mid, ballHome.Y + ballSize * 0.45, ballSize * 0.5, ballSize * 0.18)
		at(cue, mid, 18)
		at(hint, mid, height - 15)
		at(banner, mid, ground + (ballHome.Y - ground) * 0.5)
		local tall = gh * 0.85
		keeper.Size = UDim2.fromOffset(tall * 180 / 250, tall)
		keeper.AnchorPoint = Vector2.new(0.5, 0.22)

		-- a corner's touch area is half the goal high, but never too small to tap
		local high = math.max(44, gh / 2)
		local across = math.max(30, math.min(gh * 0.46, gw / 3 * 0.8))
		for i, spot in spots do
			local p = spotPoint(i)
			local shift = (high - gh / 2) / 2
			local y = if i <= 2 then p.Y - shift elseif i <= 4 then p.Y + shift else p.Y
			at(spot.button, p.X, y, math.max(44, gw / 3), high)
			spot.ring.Size = UDim2.fromOffset(across, across)
		end

		local bar = math.min(width, 320)
		at(button, math.floor((size.X - bar) / 2), STRIP + height + 6, bar, 48)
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
				paintScore(#state.history - 1)
				playKick(event.record)
				playing = false
				return
			end
		end
		-- The other side locking in changes nothing here.
		if #events > 0 or before.kick ~= state.kick or (state.mine ~= nil) ~= locked then
			-- the next kick is here: whatever was still being shown is over
			run += 1
			playing = false
			settle()
		end
	end

	return {
		update = update,
		setTurn = function(_value: boolean) end,
		destroy = function()
			alive = false
			run += 1
			maid:clean()
		end,
	}
end

return View
