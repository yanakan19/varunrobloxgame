--!strict
-- Eight ball from above, long side upright. Their rack and yours on the left,
-- the power pull on the right. The shot is replayed with the same Physics the
-- server runs, so it starts the moment the pull is released.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Art = require(script.Parent.PoolArt)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Replay = require(script.Parent.Replay)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.Pool.Physics)
local Rules = require(ReplicatedStorage.Shared.Games.Pool.Rules)
local Types = require(ReplicatedStorage.Shared.Types)
local Watch = require(ReplicatedStorage.Shared.Watch)

local RACK_W, SLIDER_W, GAP = 34, 44, 2 -- as narrow as they go: the table gets the rest
local BALL = Physics.RADIUS * 2
local CUE_LENGTH = 72
local CANCEL = 0.05 -- a weaker pull than this is a change of mind
-- The pull's colour, soft to hard.
local PULL = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromHex("2FA35A")),
	ColorSequenceKeypoint.new(0.5, Color3.fromHex("E8B020")),
	ColorSequenceKeypoint.new(1, Color3.fromHex("D8382C")),
})

local function pullColour(value: number): Color3
	local keys = PULL.Keypoints
	local from, to = keys[1], keys[2]
	if value > 0.5 then
		from, to = keys[2], keys[3]
	end
	return from.Value:Lerp(to.Value, math.clamp((value - from.Time) / (to.Time - from.Time), 0, 1))
end
local ROW = 30 -- height of a rack lying above or below a turned table
local SHADOW = 8 -- left round the table for its shadow

local View = {}

local function copy(balls: any): { Physics.Ball }
	local out = {}
	for i, ball in balls do
		out[i] = { x = ball.x, y = ball.y, on = ball.on }
	end
	return out
end

local function plural(group: string): string
	return if group == "solid" then "solids" else "stripes"
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local balls = copy(state.balls)
	local mine = false
	local awaiting = false -- our shot is out and the server has not confirmed it
	local flying = false
	local generation = 0 -- bumped to abandon whatever is animating
	local alive = true
	local aimX, aimY = 0, -1
	local power = 0
	local moved = false -- the cue ball was placed by hand this turn
	local aimed = false -- this turn already has its starting aim
	local recorder = Watch.recorder("Pool") -- what the other player will see

	local root = maid:add(Kit.group({ Name = "Pool", ClipsDescendants = true, Parent = ctx.parent }))
	local board = Kit.group({ Name = "Board", Parent = root })
	-- With the picture sheet the table is one image. On a wide screen the table,
	-- pictured or drawn, is turned on its side.
	local pictures = Pictures.has("play-pool")
	-- The Shop's table and cue, if either player has them on. It is drawn, not pictured.
	local plum = false
	for _, style in ctx.styles or {} do
		plum = plum or style.cloth == true
	end
	local turned = false
	local cloth: ImageLabel? = nil
	local turnTable: (boolean) -> () = function() end
	Art.shadow(board)
	if pictures and not plum then
		cloth = Pictures.new("poolTable", {
			Name = "Table",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = 1,
			Parent = board,
		})
	else
		turnTable = Art.table(board, plum)
	end

	local function at(x: number, y: number): UDim2
		return Art.at(x, y, turned)
	end
	local function span(w: number, h: number): UDim2
		return Art.span(w, h, turned)
	end
	local function stroke(object: GuiObject, x0: number, y0: number, x1: number, y1: number, thick: number)
		Art.stroke(object, x0, y0, x1, y1, thick, turned)
	end
	-- pixels per table unit
	local function scale(): number
		return board.AbsoluteSize.X / (if turned then Art.BOARD_H else Art.BOARD_W)
	end

	local art: { Frame } = {}
	for i = 1, 16 do
		local ball = Art.ball(i - 1, board, i > 1)
		ball.ZIndex = 8
		art[i] = ball
	end

	-- Guide: where the cue ball goes, and where the ball it meets will go.
	local function bar(name: string, z: number, props: { [string]: any }): Frame
		local all: { [string]: any } = {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			ZIndex = z,
			Parent = board,
		}
		for key, value in props do
			all[key] = value
		end
		return Kit.new("Frame", all)
	end
	-- on the cloth the guide is white in both themes
	local white = Color3.new(1, 1, 1)
	local guide = bar("Guide", 6, { BackgroundTransparency = 0.2, BackgroundColor3 = white })
	local deflect = bar("Deflect", 9, { BackgroundTransparency = 0.1, BackgroundColor3 = white })
	local ghost = bar("Ghost", 7, { BackgroundTransparency = 1, Corner = 1 })
	Kit.new("UIStroke", { Thickness = 1.5, Color = white, Parent = ghost })
	local cross = Kit.text("✕", 13, {
		Name = "Illegal",
		Size = UDim2.fromScale(1, 1),
		TextScaled = true,
		TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Parent = ghost,
	})
	Theme.bind(cross, { TextColor3 = "onBrand" })

	-- The cue: one picture, or shaft, butt and tip.
	local shaft: GuiObject = if pictures
		then Pictures.new("cue", {
			Name = "Cue",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			ZIndex = 12,
			Parent = board,
		})
		else bar("Cue", 12, { Corner = 1 })
	local butt = bar("Butt", 13, { Corner = 1 })
	local tip = bar("Tip", 13, { Corner = 1, Theme = { BackgroundColor3 = "card" } })

	shaft.BackgroundColor3 = Color3.fromHex("D9AE72")
	butt.BackgroundColor3 = Color3.fromHex("3A1E12")
	if plum then
		shaft.BackgroundColor3 = Art.GOLD
		if shaft:IsA("ImageLabel") then
			shaft.ImageColor3 = Art.GOLD
		end
	end

	-- Side columns ------------------------------------------------------------

	-- above the table, so a long cue passes under them
	local racks = Kit.group({ Name = "Racks", ZIndex = 2, Parent = root })
	type Rack = { name: TextLabel, sort: TextLabel, slots: { Frame }, shown: { Frame? } }
	local function rackFor(owner: number): Rack
		local me = owner == seat
		local frame = Kit.group({ Name = if me then "MyRack" else "TheirRack", Parent = racks })
		local function label(text: string, offset: number, token: Theme.Token): TextLabel
			return Kit.text(text, 13, {
				Position = UDim2.fromOffset(0, offset),
				Size = UDim2.new(1, 0, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.None,
				Theme = { TextColor3 = token },
				Parent = frame,
			})
		end
		local name = label(if me then "You" else "Them", 0, if me then "you" else "opp")
		local sort = label("", 15, "quiet")
		sort.TextSize = 11
		local slots: { Frame } = {}
		for i = 1, 7 do
			local slot = Kit.new("Frame", {
				Name = "Slot" .. i,
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				Corner = 1,
				Parent = frame,
			})
			Kit.new(
				"UIStroke",
				{ Thickness = 1.5, Theme = { Color = if me then "you" else "opp" }, Parent = slot }
			)
			slots[i] = slot
		end
		return { name = name, sort = sort, slots = slots, shown = {} }
	end
	local rackArt = { rackFor(1), rackFor(2) }

	local function showRacks()
		for owner = 1, 2 do
			local rack = rackArt[owner]
			local group = state.groups[owner]
			rack.sort.Text = if group == "" then "Open" elseif group == "solid" then "Solids" else "Stripes"
			local numbers = {}
			if group ~= "" then
				for n = 1, 15 do
					if Rules.group(n) == group and balls[n + 1].on then
						table.insert(numbers, n)
					end
				end
				if #numbers == 0 and balls[9].on then
					numbers = { 8 }
				end
			end
			for i, slot in rack.slots do
				local old = rack.shown[i]
				local n = numbers[i]
				if old and old.Name ~= "Ball" .. tostring(n) then
					old:Destroy()
					rack.shown[i] = nil
					old = nil
				end
				if n and not old then
					local ball = Art.ball(n, slot, true)
					ball.Position = UDim2.fromScale(0.5, 0.5)
					ball.Size = UDim2.fromScale(1, 1)
					rack.shown[i] = ball
				end
				local stroke = slot:FindFirstChildOfClass("UIStroke") :: UIStroke
				stroke.Transparency = if n then 1 elseif group == "" then 0.6 else 0.35
			end
		end
	end

	local slider = Kit.new("TextButton", {
		Name = "Power",
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = root,
	})
	local track = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 20),
		Size = UDim2.new(0, 16, 1, -40),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
		Parent = slider,
	})
	local fill = Kit.new("Frame", {
		Size = UDim2.fromScale(1, 0),
		Corner = 1,
		Parent = track,
	})
	local knob = Kit.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(36, 28),
		Corner = 10,
		ZIndex = 2,
		Theme = { BackgroundColor3 = "ink" },
		Parent = track,
	})
	for i = -1, 1 do
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, i * 6),
			Size = UDim2.fromOffset(18, 2),
			ZIndex = 3,
			Theme = { BackgroundColor3 = "onInk" },
			Parent = knob,
		})
	end
	local sliderLabel = Kit.text("Pull", 13, {
		Name = "PullLabel",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = slider,
	})

	-- Notes over the table ----------------------------------------------------

	local function pill(name: string, size: number): TextLabel
		local label = Kit.text("", size, {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			AutomaticSize = Enum.AutomaticSize.XY,
			Size = UDim2.new(),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			BackgroundTransparency = 0.05,
			Visible = false,
			ZIndex = 20,
			Theme = { BackgroundColor3 = "ink", TextColor3 = "onInk" },
			Parent = root,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = label })
		Kit.pad(12, 7).Parent = label
		return label
	end
	local note = pill("Note", 16)
	local hint = pill("Hint", 13)
	local noteCount = 0
	local function say(text: string, seconds: number?)
		noteCount += 1
		local this = noteCount
		note.Text = text
		note.Visible = true
		Motion.pop(note, 0.7)
		task.delay(seconds or 2.2, function()
			if alive and noteCount == this then
				note.Visible = false
			end
		end)
	end

	-- Drawing -----------------------------------------------------------------

	local function place(index: number)
		local ball = balls[index]
		local frame = art[index]
		frame.Visible = ball.on
		if ball.on then
			frame.Position = at(ball.x, ball.y)
			frame.Size = span(BALL, BALL)
		end
	end

	local function drawBalls()
		for i = 1, 16 do
			place(i)
		end
	end

	local function hideAim()
		for _, part in { guide, deflect, ghost, shaft, butt, tip } do
			part.Visible = false
		end
	end

	-- The cue behind the cue ball, drawn back by `pull` table units. It is cut
	-- short at the sides of the table where the racks are.
	local function drawCue(pull: number)
		local cue = balls[1]
		local thick = math.max(4, scale() * 2)
		local room = math.huge
		if aimX > 0 then
			room = (cue.x + Art.RAIL) / aimX
		elseif aimX < 0 then
			room = (Physics.WIDTH + Art.RAIL - cue.x) / -aimX
		end
		local start = Physics.RADIUS + 1.5
		start = math.max(start, math.min(start + pull, room - 12))
		local length = math.clamp(room - start, 6, CUE_LENGTH)
		local function behind(distance: number): (number, number)
			return cue.x - aimX * distance, cue.y - aimY * distance
		end
		local x0, y0 = behind(start)
		local x1, y1 = behind(start + length)
		stroke(shaft, x0, y0, x1, y1, thick)
		if pictures then
			Pictures.show(shaft :: ImageLabel, "cue", length / CUE_LENGTH)
			return
		end
		if length > CUE_LENGTH * 0.62 then
			local bx, by = behind(start + CUE_LENGTH * 0.62)
			stroke(butt, bx, by, x1, y1, thick + 1.5)
		else
			butt.Visible = false
		end
		local tx, ty = behind(start + 2)
		stroke(tip, x0, y0, tx, ty, thick)
	end

	local function canShoot(): boolean
		return mine and state.turn == seat and not flying and not awaiting and not state.done
	end

	-- `theirs`: their aim being played back, so their group decides what is legal.
	local function drawAim(theirs: boolean?)
		if not theirs and not canShoot() then
			hideAim()
			return
		end
		local who = if theirs then 3 - seat else seat
		local cue = balls[1]
		local far, hit = Physics.cast(balls, cue.x, cue.y, aimX, aimY)
		local gx, gy = cue.x + aimX * far, cue.y + aimY * far
		local from = Physics.RADIUS + 0.5
		if far - Physics.RADIUS > from then
			local to = far - Physics.RADIUS
			stroke(guide, cue.x + aimX * from, cue.y + aimY * from, cue.x + aimX * to, cue.y + aimY * to, 2)
		else
			guide.Visible = false
		end
		ghost.Position = at(gx, gy)
		ghost.Size = span(BALL, BALL)
		ghost.Visible = true
		local legal = true
		deflect.Visible = false
		if hit then
			legal = not state.broken or Rules.legalTarget(balls, state.groups[who], hit - 1)
			local target = balls[hit]
			local ux, uy = Physics.unit(target.x - gx, target.y - gy)
			if legal then
				local reach = Physics.RADIUS + 16 * math.max(0.25, ux * aimX + uy * aimY)
				-- the line ends where the ball it shows would meet another
				reach = math.min(reach, (Physics.cast(balls, target.x, target.y, ux, uy)))
				if reach > Physics.RADIUS + 0.5 then
					stroke(
						deflect,
						target.x + ux * Physics.RADIUS,
						target.y + uy * Physics.RADIUS,
						target.x + ux * reach,
						target.y + uy * reach,
						2
					)
				end
			end
		end
		cross.Visible = not legal
		drawCue(power * 24)
	end

	local function setPower(value: number)
		power = value
		fill.Size = UDim2.fromScale(1, value)
		fill.BackgroundColor3 = pullColour(value)
		knob.Position = UDim2.fromScale(0.5, value)
		sliderLabel.Text = if value >= CANCEL then `{math.floor(value * 100 + 0.5)}%` else "Pull"
	end

	local function showHint()
		local text = ""
		if canShoot() then
			if not state.broken then
				text = "Aim, then pull to break"
			elseif state.hand then
				text = "Drag the white ball to place it"
			end
		end
		hint.Text = text
		hint.Visible = text ~= ""
		slider.Visible = not state.done
		local dim = if canShoot() then 0 else 0.65
		knob.BackgroundTransparency = dim
		sliderLabel.TextTransparency = dim
	end

	-- A sensible first aim: at the nearest ball that may be hit.
	local function startAim()
		if aimed or not canShoot() then
			return
		end
		aimed = true
		local cue = balls[1]
		if not state.broken then
			aimX, aimY = Physics.unit(balls[2].x - cue.x, balls[2].y - cue.y)
			return
		end
		local action = Rules.timeout({ balls = balls, groups = state.groups } :: any, seat)
		aimX, aimY = action.x, action.y
	end

	local function refresh()
		startAim()
		drawBalls()
		showRacks()
		drawAim()
		showHint()
	end

	-- Animation ---------------------------------------------------------------

	local function sink(index: number, pocket: number)
		local hole = Art.HOLES[pocket]
		local frame = art[index]
		balls[index].on = false
		Motion.to(frame, 0.22, {
			Position = at(hole.x, hole.y),
			Size = span(BALL * 0.2, BALL * 0.2),
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local run = generation
		task.delay(0.25, function()
			if alive and run == generation and not balls[index].on then
				frame.Visible = false
			end
		end)
		Sound.play("good")
	end

	-- Plays one shot from the strike to the last ball stopping. Yields.
	local function play(start: { Physics.Ball }, x: number, y: number, strength: number)
		local run = generation
		flying = true
		hint.Visible = false
		balls = copy(start)
		drawBalls()
		local ux, uy = Physics.unit(x, y)
		aimX, aimY = ux, uy
		-- how long it takes, so a long rattle can be played a little faster
		local length = Physics.run(Physics.start(balls, ux, uy, strength)).time
		local rate = if Motion.reduced() then 3 else math.max(1, length / 5.8)
		for _, part in { guide, deflect, ghost } do
			part.Visible = false
		end
		-- the stroke
		local began = os.clock()
		while alive and generation == run do
			local t = (os.clock() - began) / 0.16
			if t >= 1 or Motion.reduced() then
				break
			end
			drawCue(strength * 24 * (1 - t * t))
			task.wait()
		end
		if not alive or generation ~= run then
			return
		end
		drawCue(0)
		Sound.play("place")
		local sim = Physics.start(balls, ux, uy, strength)
		local potted, clicks, lastClick = 0, 0, 0
		began = os.clock()
		while alive and generation == run and not sim.done do
			task.wait()
			if not alive or generation ~= run then
				return
			end
			local due = (os.clock() - began) * rate
			while sim.time < due and not sim.done do
				Physics.step(sim)
			end
			for i, body in sim.bodies do
				if body.on then
					balls[i].x, balls[i].y = body.x, body.y
					art[i].Position = at(body.x, body.y)
				end
			end
			while potted < #sim.potted do
				potted += 1
				sink(sim.potted[potted] + 1, sim.pocket[potted])
			end
			if sim.clicks > clicks and os.clock() - lastClick > 0.07 then
				clicks, lastClick = sim.clicks, os.clock()
				Sound.play("tap")
			end
			if sim.time > 0.3 then
				shaft.Visible, butt.Visible, tip.Visible = false, false, false
			end
		end
		Motion.wait(0.25)
		if alive and generation == run then
			flying = false
			hideAim()
		end
	end

	-- Input -------------------------------------------------------------------

	local held: InputObject? = nil
	local holding = "" -- "aim" | "place" | "power"
	local pressAt = Vector2.zero
	local lastAt = Vector2.zero
	local travelled = 0

	local felt = Kit.new("TextButton", {
		Name = "Felt",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,
		Parent = board,
	})

	local function toTable(screen: Vector2): (number, number)
		local unit = scale()
		local u = (screen.X - board.AbsolutePosition.X) / unit - Art.RAIL
		local v = (screen.Y - board.AbsolutePosition.Y) / unit - Art.RAIL
		if turned then
			return Physics.WIDTH - v, u
		end
		return u, v
	end

	-- This moment's aim, as the other player will see it.
	local function sample(): { number }
		local cue = balls[1]
		return { aimX * 1000, aimY * 1000, power * 100, cue.x * 8, cue.y * 8 }
	end

	local function shoot()
		local strength = power
		setPower(0)
		if not canShoot() or strength < CANCEL then
			drawAim()
			return
		end
		local cue = balls[1]
		local action: any = { x = aimX, y = aimY, power = strength }
		if moved then
			action.cx, action.cy = cue.x, cue.y
		end
		awaiting = true
		power = strength
		action.watch = recorder.take(sample())
		power = 0
		local start = copy(balls)
		task.spawn(play, start, aimX, aimY, strength)
		showHint()
		ctx.act(action)
	end

	local function point(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end

	local function drag(at: Vector2)
		if holding == "power" then
			local reach = math.max(80, track.AbsoluteSize.Y * 0.8)
			setPower(math.clamp((at.Y - pressAt.Y) / reach, 0, 1))
			drawAim()
			recorder.add(os.clock(), sample())
			return
		end
		travelled += (at - lastAt).Magnitude
		local x, y = toTable(at)
		local cue = balls[1]
		if holding == "place" then
			local head = not state.broken
			x = math.clamp(x, Physics.RADIUS, Physics.WIDTH - Physics.RADIUS)
			y = math.clamp(y, if head then Rules.HEAD else Physics.RADIUS, Physics.LENGTH - Physics.RADIUS)
			if Rules.canPlace(balls, x, y, head) then
				cue.x, cue.y = x, y
				moved = true
				place(1)
			end
		elseif travelled > 6 then
			-- turn the aim as far as the finger turned around the cue ball, so
			-- the farther out it is the finer the control
			local px, py = toTable(lastAt)
			local ax, ay, bx, by = px - cue.x, py - cue.y, x - cue.x, y - cue.y
			local a, b = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
			if a > 4 and b > 4 then
				local turn = (ax * by - ay * bx) / (math.max(a, 25) * math.max(b, 25))
				aimX, aimY = Physics.unit(aimX - aimY * turn, aimY + aimX * turn)
			end
		end
		lastAt = at
		drawAim()
		recorder.add(os.clock(), sample())
	end

	local function begin(input: InputObject, kind: string)
		local source = input.UserInputType
		if held or not canShoot() then
			return
		end
		if source ~= Enum.UserInputType.MouseButton1 and source ~= Enum.UserInputType.Touch then
			return
		end
		held, holding = input, kind
		pressAt = point(input)
		lastAt, travelled = pressAt, 0
		if kind == "aim" and state.hand then
			local x, y = toTable(pressAt)
			local cue = balls[1]
			local dx, dy = x - cue.x, y - cue.y
			-- a finger is bigger than a ball
			if math.sqrt(dx * dx + dy * dy) * scale() < 26 then
				holding = "place"
			end
		end
		hint.Visible = false
	end

	maid:add(felt.InputBegan:Connect(function(input: InputObject)
		begin(input, "aim")
	end))
	maid:add(slider.InputBegan:Connect(function(input: InputObject)
		begin(input, "power")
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
			drag(point(input))
		end
	end))

	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not follows(input) then
			return
		end
		local kind = holding
		held, holding = nil, ""
		if kind == "power" then
			shoot()
		elseif kind == "aim" and travelled <= 6 then
			-- a tap aims straight at that spot
			local x, y = toTable(point(input))
			local cue = balls[1]
			if (x - cue.x) * (x - cue.x) + (y - cue.y) * (y - cue.y) > 16 then
				aimX, aimY = Physics.unit(x - cue.x, y - cue.y)
				drawAim()
				recorder.add(os.clock(), sample())
			end
		end
	end))

	local function dropDrag()
		held, holding = nil, ""
		setPower(0)
	end

	-- Layout ------------------------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		-- The table sits in the middle, so each side keeps room for the wider of the two.
		local sides = 2 * (math.max(RACK_W, SLIDER_W) + GAP)
		local tall = size.Y - SHADOW
		local unit = math.min((size.X - sides) / Art.BOARD_W, tall / Art.BOARD_H)
		-- on its side only if that gives a clearly bigger table
		local across =
			math.min((size.X - 2 * (SLIDER_W + GAP)) / Art.BOARD_H, (size.Y - 2 * ROW) / Art.BOARD_W)
		turned = across > unit * 1.05
		if turned then
			unit = across
		end
		local long = math.floor(unit * Art.BOARD_H)
		local short = math.floor(unit * Art.BOARD_W)
		local w, h = if turned then long else short, if turned then short else long
		local x = (size.X - w) // 2
		local top = (size.Y - h) // 2
		board.Position = UDim2.fromOffset(x, top)
		board.Size = UDim2.fromOffset(w, h)
		turnTable(turned)
		if cloth then
			cloth.Size = UDim2.fromOffset(short, long)
			cloth.Rotation = if turned then -90 else 0
		end
		-- Upright, the players sit either side of the table, the pull below theirs.
		-- Lying down, there is only room above and below.
		local half = h // 2
		if turned then
			slider.Position = UDim2.fromOffset(x + w + GAP, top + math.floor(h * 0.22))
			slider.Size = UDim2.fromOffset(SLIDER_W, math.floor(h * 0.7))
		else
			slider.Position = UDim2.fromOffset(x + w + GAP, top + half)
			slider.Size = UDim2.fromOffset(SLIDER_W, h - half)
		end
		note.Position = UDim2.fromOffset(x + w // 2, top + math.floor(h * 0.44))
		hint.Position = UDim2.fromOffset(x + w // 2, top + math.floor(h * 0.08) + (if turned then 8 else 0))
		local slot = if turned then 24 else math.min(26, (half - 36) // 7 - 3)
		for owner = 1, 2 do
			local mineRack = owner == seat
			local rack = rackArt[owner]
			local frame = rack.name.Parent :: Frame
			if turned then
				frame.Position = UDim2.fromOffset(x, if mineRack then top + h else top - ROW)
				frame.Size = UDim2.fromOffset(w, ROW)
				for index, label in { rack.name, rack.sort } do
					label.AnchorPoint = Vector2.new(0, 0.5)
					label.Position = UDim2.new(0, (index - 1) * 48, 0.5, 0)
					label.Size = UDim2.fromOffset(if index == 1 then 44 else 52, 16)
				end
			else
				frame.Position = UDim2.fromOffset(if mineRack then x - GAP - RACK_W else x + w + GAP, top)
				frame.Size = UDim2.fromOffset(if mineRack then RACK_W else SLIDER_W, half)
				for index, label in { rack.name, rack.sort } do
					label.AnchorPoint = Vector2.zero
					label.Position = UDim2.fromOffset(0, (index - 1) * 15)
					label.Size = UDim2.new(1, 0, 0, 16)
				end
			end
			for i, place_ in rack.slots do
				place_.Size = UDim2.fromOffset(slot, slot)
				local offset = 36 + (i - 0.5) * (slot + 3)
				place_.Position = if turned
					then UDim2.new(0, 72 + offset, 0.5, 0)
					else UDim2.new(0.5, 0, 0, offset)
			end
		end
		drawBalls()
		dropDrag()
		drawAim()
	end

	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	task.defer(function()
		if alive then
			layout()
		end
	end)
	refresh()

	-- Updates -----------------------------------------------------------------

	local function takeState(value: any)
		if value.turn ~= seat then
			recorder.clear()
		end
		state = value
		balls = copy(value.balls)
		moved = false
	end

	local function announce(event: any)
		local me = event.seat == seat
		if event.over then
			if event.reason == "early8" then
				say(if me then "You potted the 8 too soon" else "They potted the 8 too soon", 3)
			elseif event.reason == "eight" then
				say(if me then "You sank the 8" else "They sank the 8", 3)
			end
		elseif event.foul ~= "" then
			say(if me then "Foul: " .. event.foul else `Foul! Your ball in hand`)
		elseif event.group ~= "" then
			local own = if me then event.group elseif event.group == "solid" then "stripe" else "solid"
			say("You are " .. plural(own))
		elseif event.breaking and state.balls[9].on and table.find(event.potted, 8) then
			say("The 8 comes back up")
		end
	end

	local function update(value: any, events: { Types.Event })
		for _, event in events do
			if event.kind == "resync" then
				generation += 1
				flying, awaiting, aimed = false, false, false
				dropDrag()
				takeState(value)
				refresh()
				return
			end
		end
		for _, event in events do
			if event.kind ~= "shot" then
				continue
			end
			if event.seat == seat and awaiting then
				while flying and alive do
					task.wait()
				end
				awaiting = false
			else
				-- theirs, or ours played for us when the clock ran out
				local run = generation
				dropDrag()
				flying = true
				balls = copy(event.balls)
				drawBalls()
				hideAim()
				hint.Visible = false
				local watched = Replay.play("Pool", events, function()
					return alive and generation == run
				end, function(s: { number })
					aimX, aimY = Physics.unit(s[1], s[2])
					power = s[3] / 100
					balls[1].x, balls[1].y = s[4] / 8, s[5] / 8
					place(1)
					drawAim(true)
				end)
				if not alive then
					return
				elseif generation ~= run then
					continue
				end
				power = 0
				-- where the shot really started
				balls = copy(event.balls)
				place(1)
				aimX, aimY = Physics.unit(event.x, event.y)
				local began = os.clock()
				while alive and generation == run and not watched and not Motion.reduced() do
					local t = math.min(1, (os.clock() - began) / 0.55)
					drawCue(event.power * 24 * t)
					if t >= 1 then
						break
					end
					task.wait()
				end
				play(event.balls, event.x, event.y, event.power)
			end
			if not alive then
				return
			end
			takeState(value)
			aimed = false
			announce(event)
		end
		if not alive then
			return
		end
		takeState(value)
		refresh()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				dropDrag()
			end
			if not flying then
				startAim()
				drawAim()
				showHint()
			end
		end,
		destroy = function()
			alive = false
			generation += 1
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
