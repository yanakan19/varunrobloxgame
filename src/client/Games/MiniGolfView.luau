--!strict
-- Mini Golf. A putt is simulated here the instant you let go, with the same
-- Physics the server runs, so the ball moves at once. When you are done you
-- watch the other player finish.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Course = require(script.Parent.MiniGolfCourse)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Replay = require(script.Parent.Replay)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Holes = require(ReplicatedStorage.Shared.Games.MiniGolf.Holes)
local Physics = require(ReplicatedStorage.Shared.Games.MiniGolf.Physics)
local Rules = require(ReplicatedStorage.Shared.Games.MiniGolf.Rules)
local Types = require(ReplicatedStorage.Shared.Types)
local Watch = require(ReplicatedStorage.Shared.Watch)

local HEADER = 42
local DEAD = 16 -- pixels of pull that still mean "never mind"
local TRAIL = 9
local WOOD, MARGIN = 5, 8 -- the pictured border and the rough round it, course units

type Ball = { root: Frame, body: Frame, shadow: Frame }

local View = {}

local function strokesText(n: number): string
	return if n == 1 then "1 stroke" else n .. " strokes"
end

local function praise(score: number, par: number, sunk: boolean): string
	if not sunk then
		return "Out of strokes · " .. score
	elseif score == 1 then
		return "Hole in one!"
	end
	local names: { [number]: string } =
		{ [-2] = "Eagle!", [-1] = "Birdie!", [0] = "Par", [1] = "Bogey", [2] = "Double bogey" }
	return names[score - par] or strokesText(score)
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local other = 3 - seat
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local alive = true
	local mine = false
	-- What this screen believes about my ball; it runs ahead of the server.
	local myHole: number = state.hole[seat]
	local myBall = { x = state.ball[seat].x, y = state.ball[seat].y }
	local myStrokes: number = state.strokes[seat]
	local myCards: { number } = table.clone(state.cards[seat])
	local myDone: boolean = state.done[seat]
	local rolling = false -- my ball is in motion, or between holes
	local awaiting = false -- the server has not confirmed my putt
	local ghostRolling = false
	local generation, ghostGeneration = 0, 0
	local shown = 0 -- the hole on screen
	local drawn: Course.Drawn? = nil
	local recorder = Watch.recorder("MiniGolf") -- what the other player will see
	local hole: Holes.Hole

	local root = maid:add(Kit.group({ Name = "MiniGolf", ClipsDescendants = true, Parent = ctx.parent }))
	local paint = Course.painter(root)

	local header = Kit.group({ Name = "Header", AnchorPoint = Vector2.new(0.5, 0), Parent = root })
	local function label(
		name: string,
		size: number,
		x: number,
		y: number,
		props: { [string]: any }
	): TextLabel
		props.Name = name
		props.AnchorPoint = Vector2.new(x, 0)
		props.Position = UDim2.new(x, 0, 0, y)
		props.Size = UDim2.new(0.5, 0, 0, size + 4)
		props.TextXAlignment = if x == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		props.Parent = header
		return Kit.text("", size, props)
	end
	local title = label("Title", 16, 0, 1, { FontFace = Theme.Bold })
	local detail = label("Detail", 13, 0, 21, { Theme = { TextColor3 = "quiet" } })
	local count = label("Strokes", 16, 1, 1, { FontFace = Theme.Bold, Theme = { TextColor3 = "you" } })
	local rival = label("Rival", 13, 1, 21, { Theme = { TextColor3 = "opp" }, Visible = not solo })

	local pictures = Pictures.has("play-golf")
	-- How tall the course would be without its pictured surround. Pulls are
	-- measured against this, so a putt feels the same either way.
	local reference = 0
	local field = Kit.new("Frame", {
		Name = "Course",
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = root,
	})
	if pictures then
		field.BackgroundTransparency = 1
		Course.frame(field, WOOD, MARGIN)
	else
		Kit.new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = field })
		paint(field, "BackgroundColor3", "grass")
		paint(Kit.new("UIStroke", { Thickness = 5, Parent = field }), "Color", "edge")
	end
	local ground = Kit.group({ Name = "Ground", ZIndex = 1, Parent = field })

	local function makeBall(name: string, ghost: boolean): Ball
		local size = Course.place(Physics.RADIUS * 2, Physics.RADIUS * 2)
		local group =
			Kit.group({ Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Size = size, Parent = field })
		local z = if ghost then 20 else 24
		local shadow = Kit.new("Frame", {
			Position = UDim2.fromOffset(2, 3),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(),
			BackgroundTransparency = if ghost then 1 else 0.68,
			Corner = 1,
			ZIndex = z,
			Parent = group,
		})
		local body = Kit.new("Frame", {
			Name = "Body",
			Size = UDim2.fromScale(1, 1),
			Corner = 1,
			ZIndex = z + 1,
			Parent = group,
		})
		Kit.new("UIStroke", {
			Thickness = 2,
			Theme = { Color = if ghost then "opp" else "you" },
			Parent = body,
		})
		if pictures then
			-- theirs is coral and a little see-through, mine white
			body.BackgroundTransparency = 1
			shadow.BackgroundTransparency = 1
			Pictures.new("golfShadow", {
				Position = UDim2.fromScale(-0.05, 0),
				Size = UDim2.fromScale(1.5, 1.5),
				ImageTransparency = if ghost then 0.7 else 0.35,
				ZIndex = z,
				Parent = shadow,
			})
			Pictures.new(if ghost then "ballOpp" else "ball", {
				ImageTransparency = if ghost then 0.15 else 0,
				ZIndex = z + 2,
				Parent = body,
			})
		elseif ghost then
			-- see-through, so it is never mistaken for mine
			body.BackgroundTransparency = 0.25
			Theme.bind(body, { BackgroundColor3 = "oppSoft" })
		else
			paint(body, "BackgroundColor3", "ball")
			Kit.new("Frame", {
				Position = UDim2.fromScale(0.2, 0.16),
				Size = UDim2.fromScale(0.3, 0.3),
				BackgroundColor3 = Color3.new(1, 1, 1),
				Corner = 1,
				ZIndex = z + 2,
				Parent = body,
			})
			local low = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.62, 0.66),
				Size = UDim2.fromScale(0.34, 0.34),
				BackgroundColor3 = Color3.new(),
				BackgroundTransparency = 0.86,
				Corner = 1,
				ZIndex = z + 2,
				Parent = body,
			})
			low.Name = "Dimple"
		end
		return { root = group, body = body, shadow = shadow }
	end
	local ball = makeBall("Ball", false)
	local ghost = makeBall("Ghost", true)

	local trail: { Frame } = {}
	for i = 1, TRAIL do
		local fade = i / TRAIL
		trail[i] = Course.disc(Physics.RADIUS * (1 - fade * 0.6), 0, 0, {
			Name = "Trail",
			BackgroundTransparency = 0.45 + fade * 0.5,
			Visible = false,
			ZIndex = 22,
			Parent = field,
		})
		paint(trail[i], "BackgroundColor3", "ball")
	end

	-- Aiming: an arrow from the ball, dots beyond it, and a ring where the pull began.
	local aim = Kit.group({ Name = "Aim", ZIndex = 40, Visible = false, Parent = field })
	local function bar(name: string): Frame
		return Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Corner = 1,
			ZIndex = 40,
			Theme = { BackgroundColor3 = "you" },
			Parent = aim,
		}, { Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "card" } }) })
	end
	local shaft, headA, headB = bar("Shaft"), bar("HeadA"), bar("HeadB")
	local dots: { Frame } = {}
	for i = 1, 5 do
		dots[i] = bar("Dot" .. i)
		dots[i].Size = UDim2.fromOffset(6 - i * 0.5, 6 - i * 0.5)
		dots[i].BackgroundTransparency = (i - 1) * 0.16
	end
	local pull = bar("Pull")
	pull.BackgroundTransparency = 0.5
	local anchor = Kit.new("Frame", {
		Name = "Anchor",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(DEAD * 2, DEAD * 2),
		BackgroundTransparency = 1,
		Corner = 1,
		ZIndex = 40,
		Parent = aim,
	})
	local rim = Kit.new("UIStroke", { Thickness = 2, Parent = anchor })
	paint(rim, "Color", "ball")
	local power = Kit.text("", 13, {
		Name = "Power",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(58, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		ZIndex = 41,
		Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
		Parent = aim,
	})
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = power })

	-- Their aim, played back from their ball: a coral arrow of the same length as mine.
	local theirAim = Kit.group({ Name = "TheirAim", ZIndex = 39, Visible = false, Parent = field })
	local theirBars: { Frame } = {}
	for i, name in { "Shaft", "HeadA", "HeadB" } do
		theirBars[i] = Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Corner = 1,
			ZIndex = 39,
			Theme = { BackgroundColor3 = "opp" },
			Parent = theirAim,
		}, { Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "card" } }) })
	end

	local function pill(name: string, y: number, z: number): TextLabel
		local text = Kit.text("", 16, {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.fromOffset(200, 34),
			FontFace = Theme.Bold,
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0,
			Visible = false,
			ZIndex = z,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = field,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = text })
		return text
	end
	local banner = pill("Banner", 0.42, 50)
	banner.TextSize = 20
	local status = pill("Status", 0.94, 45)
	local bannerRun = 0

	local function say(text: string, seconds: number?)
		bannerRun += 1
		local run = bannerRun
		banner.Text = text
		banner.Size = UDim2.fromOffset(math.max(120, #text * 9 + 36), 36)
		banner.Visible = true
		Motion.pop(banner, 0.7)
		if seconds then
			task.delay(seconds, function()
				if bannerRun == run then
					banner.Visible = false
				end
			end)
		end
	end

	local function setBall(which: Ball, x: number, y: number)
		which.root.Position = Course.place(x, y)
	end

	local function hideTrail()
		for _, dot in trail do
			dot.Visible = false
		end
	end

	local function theirHole(): number
		return state.hole[other]
	end

	local function watching(): boolean
		return myDone and not rolling and not solo and not state.done[other] and not state.over
	end

	local function paintHeader()
		local index = math.max(1, shown)
		local whose = if watching() then "Their hole" else "Hole"
		title.Text = `{whose} {index} of {#state.course} · Par {hole.par}`
		-- the how-to sits where the hole's name will be, until the first putt
		local first = not myDone and not rolling and #myCards == 0 and myStrokes == 0
		detail.Text = if first then "Pull back, let go to putt" else hole.name
		if myDone then
			local total = 0
			for _, score in myCards do
				total += score
			end
			count.Text = "Total " .. total
		else
			count.Text = strokesText(myStrokes)
		end
		if not solo then
			rival.Text = if state.done[other]
				then "Them: finished · " .. state.score[other]
				else `Them: hole {theirHole()} · {strokesText(state.strokes[other])}`
		end
		status.Visible = myDone and not rolling and not state.over
		if status.Visible then
			status.Text = if solo or state.done[other] then "Finished" else "Finished · watching them"
			status.Size = UDim2.fromOffset(#status.Text * 8 + 36, 32)
		end
	end

	local function placeGhost()
		if ghostRolling then
			return
		end
		ghost.root.Visible = not solo and not state.done[other] and theirHole() == shown
		ghost.body.Size = UDim2.fromScale(1, 1)
		if ghost.root.Visible then
			local at = state.ball[other]
			-- still on the same tee as me: sit just to one side so both show
			local beside = if not myDone and at.x == myBall.x and at.y == myBall.y then 5.5 else 0
			setBall(ghost, at.x + beside, at.y)
		end
	end

	local function show(index: number)
		if index ~= shown then
			shown = index
			ghostGeneration += 1
			ghostRolling = false
			theirAim.Visible = false
			ground:ClearAllChildren()
			hole = Rules.hole(state, index)
			drawn = Course.draw(ground, hole, paint)
		end
	end

	-- Puts everything where it belongs when nothing is moving.
	local function settle()
		if rolling then
			placeGhost()
			paintHeader()
			return
		end
		-- their ball finishes on its own hole before the view moves on to the next
		show(if watching() then (if ghostRolling then shown else theirHole()) else myHole)
		ball.root.Visible = not myDone
		ball.body.Size = UDim2.fromScale(1, 1)
		ball.shadow.Visible = true
		setBall(ball, myBall.x, myBall.y)
		hideTrail()
		placeGhost()
		paintHeader()
	end

	-- Rolling -----------------------------------------------------------------

	local function splash(x: number, y: number)
		for i = 0, 1 do
			local ring = Course.disc(2, x, y, {
				Name = "Splash",
				BackgroundTransparency = 1,
				ZIndex = 26,
				Parent = field,
			})
			local stroke = Kit.new("UIStroke", { Thickness = 2.5, Parent = ring })
			paint(stroke, "Color", "wave")
			Motion.to(
				ring,
				0.5,
				{ Size = Course.place(18 - i * 7, 18 - i * 7) },
				Enum.EasingStyle.Quad,
				nil,
				i * 0.12
			)
			Motion.to(stroke, 0.5, { Transparency = 1 }, Enum.EasingStyle.Linear, nil, i * 0.12)
			task.delay(0.8, function()
				ring:Destroy()
			end)
		end
	end

	-- Replays a flight on `which`. Yields; false if it was abandoned.
	local function roll(which: Ball, flight: Physics.Flight, current: () -> boolean, loud: boolean): boolean
		local path = flight.path :: { number }
		local points = #path // 2
		local started = os.clock()
		local nextKnock = 1
		local mover = hole.mover
		while true do
			if not alive or not current() then
				return false
			end
			local t = math.min(os.clock() - started, flight.time)
			local at = t / Physics.SAMPLE
			local i = math.clamp(math.floor(at), 0, points - 1)
			local j = math.min(i + 1, points - 1)
			local f = math.clamp(at - i, 0, 1)
			local x = path[i * 2 + 1] + (path[j * 2 + 1] - path[i * 2 + 1]) * f
			local y = path[i * 2 + 2] + (path[j * 2 + 2] - path[i * 2 + 2]) * f
			setBall(which, x, y)
			local course = drawn :: Course.Drawn
			if loud then
				for n, dot in trail do
					local back = i - n * 2
					dot.Visible = back >= 0
						and math.abs(path[back * 2 + 1] - x) + math.abs(path[back * 2 + 2] - y) > n * 0.9
					if dot.Visible then
						dot.Position = Course.place(path[back * 2 + 1], path[back * 2 + 2])
					end
				end
				-- the flag is lifted out of the way of a ball close by
				local near = math.abs(x - hole.cup.x) + math.abs(y - hole.cup.y) < 16
				course.flag.Position = Course.place(hole.cup.x, hole.cup.y - (if near then 7 else 0))
				if mover and course.mover then
					local mx, my = Physics.mover(mover, t)
					course.mover.Position = Course.place(mx, my)
				end
			end
			local knock = flight.knocks[nextKnock]
			if knock and t >= knock.t then
				nextKnock += 1
				if loud then
					Sound.play(if knock.kind == "bumper" then "tap" else "place")
				end
				if knock.kind == "bumper" then
					for n, bumper in hole.bumpers do
						local dx, dy = x - bumper.x, y - bumper.y
						local reach = bumper.r + Physics.RADIUS + 3
						if dx * dx + dy * dy < reach * reach then
							Motion.pulse(course.bumpers[n], 1, 1.18)
						end
					end
				end
			end
			if t >= flight.time then
				break
			end
			task.wait()
		end
		if loud then
			hideTrail()
			local course = drawn :: Course.Drawn
			course.flag.Position = Course.place(hole.cup.x, hole.cup.y)
			if mover and course.mover then
				Motion.to(course.mover, 0.25, { Position = Course.place(mover.x, mover.y) })
			end
		end
		return true
	end

	local function sink(which: Ball, x: number, y: number)
		which.shadow.Visible = false
		setBall(which, x, y + 0.8)
		Motion.to(which.body, 0.18, {
			Size = UDim2.fromScale(0.35, 0.35),
			Position = UDim2.fromScale(0.32, 0.32),
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Motion.wait(0.22)
		which.root.Visible = false
		which.body.Position = UDim2.new()
		which.body.Size = UDim2.fromScale(1, 1)
	end

	-- My putt, from release to whatever it leads to.
	local function putt(dirX: number, dirY: number, strength: number)
		local run = generation
		local function current(): boolean
			return generation == run
		end
		local flight = Physics.simulate(hole, myBall.x, myBall.y, dirX, dirY, strength, true)
		myStrokes += 1
		local strokes = myStrokes
		local sunk = flight.outcome == "sunk"
		local complete = sunk or strokes >= Rules.LIMIT
		rolling = true
		banner.Visible = false
		paintHeader()
		Sound.play("tap")
		Motion.pop(ball.body, 0.75, 0.15)
		if not roll(ball, flight, current, true) then
			return
		end
		myBall = { x = flight.x, y = flight.y }
		if sunk then
			Sound.play("good")
			sink(ball, flight.x, flight.y)
			Motion.pulse((drawn :: Course.Drawn).cup, 1, 1.35)
		elseif flight.outcome == "water" then
			local path = flight.path :: { number }
			ball.root.Visible = false
			splash(path[#path - 1], path[#path])
			Sound.play("bad")
			say("Splash! +1", 0.9)
			Motion.wait(0.55)
		end
		if not alive or not current() then
			return
		end
		if complete then
			local score = if sunk then strokes else Rules.FAIL
			table.insert(myCards, score)
			myStrokes = 0
			say(praise(score, hole.par, sunk))
			Motion.wait(1.2)
			if not alive or not current() then
				return
			end
			banner.Visible = false
			if myHole < #state.course then
				myHole += 1
				local tee = Rules.hole(state, myHole).tee
				myBall = { x = tee.x, y = tee.y }
			else
				myDone = true
			end
		end
		rolling = false
		settle()
		if complete and not myDone then
			Motion.pop(field, 0.94, 0.22)
			Motion.pop(ball.body, 0, 0.3)
		end
	end

	-- The arrow itself: a shaft and two strokes for the head.
	local function arrow(parts: { Frame }, ballAt: Vector2, way: Vector2, strength: number): Vector2
		local scale = field.AbsoluteSize.X / Holes.W
		local tail = ballAt + way * (Physics.RADIUS * scale + 4)
		local tip = tail + way * (18 + strength * reference * 0.2)
		local side = Vector2.new(-way.Y, way.X)
		local function lay(frame: Frame, from: Vector2, to: Vector2, thick: number)
			local delta = to - from
			local middle = (from + to) / 2
			frame.Position = UDim2.fromOffset(middle.X, middle.Y)
			frame.Size = UDim2.fromOffset(delta.Magnitude + thick / 2, thick)
			frame.Rotation = math.deg(math.atan2(delta.Y, delta.X))
		end
		lay(parts[1], tail, tip, 4 + strength * 2)
		lay(parts[2], tip - way * 10 + side * 7, tip, 4)
		lay(parts[3], tip - way * 10 - side * 7, tip, 4)
		return tip
	end

	local function replay(event: Types.Event, events: { Types.Event })
		if event.hole ~= shown then
			return
		end
		ghostGeneration += 1
		local run = ghostGeneration
		local function current(): boolean
			return ghostGeneration == run
		end
		ghostRolling = true
		ghost.root.Visible = true
		ghost.body.Size = UDim2.fromScale(1, 1)
		setBall(ghost, event.fromX, event.fromY)
		Replay.play("MiniGolf", events, current, function(s: { number })
			local way = Vector2.new(s[1], s[2])
			if way.Magnitude < 1 then
				return
			end
			local from = Vector2.new(event.fromX, event.fromY) * (field.AbsoluteSize.X / Holes.W)
			arrow(theirBars, from, way.Unit, s[3] / 100)
			theirAim.Visible = true
		end)
		if not alive or not current() then
			theirAim.Visible = false
			return
		end
		theirAim.Visible = false
		local flight = Physics.simulate(hole, event.fromX, event.fromY, event.x, event.y, event.power, true)
		if not roll(ghost, flight, current, watching()) then
			return
		end
		if flight.outcome == "sunk" then
			sink(ghost, flight.x, flight.y)
			if watching() then
				say("They holed it in " .. event.strokes, 0.9)
				Motion.wait(0.9)
			end
		end
		if current() then
			ghostRolling = false
			settle()
		end
	end

	-- Input -------------------------------------------------------------------

	local held: InputObject? = nil
	local press = Vector2.zero

	local zone = Kit.new("TextButton", {
		Name = "PuttZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 60,
		Parent = root,
	})

	local function canPutt(): boolean
		return mine and not rolling and not myDone and not state.over
	end

	local function line(frame: Frame, from: Vector2, to: Vector2, thick: number)
		local delta = to - from
		local middle = (from + to) / 2
		frame.Position = UDim2.fromOffset(middle.X, middle.Y)
		frame.Size = UDim2.fromOffset(delta.Magnitude + thick / 2, thick)
		frame.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	end

	-- The putt this pull means, or nil while it is too short to count.
	local function reading(at: Vector2): (Vector2?, number)
		local drag = at - press
		local length = drag.Magnitude
		if length < DEAD then
			return nil, 0
		end
		local full = math.clamp(reference * 0.36, 90, 170)
		return -drag / length, math.clamp((length - DEAD) / (full - DEAD), 0, 1)
	end

	local function stopAim()
		held = nil
		aim.Visible = false
		paintHeader()
	end

	local function moveAim(at: Vector2)
		local origin = field.AbsolutePosition - root.AbsolutePosition
		local scale = field.AbsoluteSize.X / Holes.W
		local from = Vector2.new(myBall.x, myBall.y) * scale
		local start = press - origin
		anchor.Position = UDim2.fromOffset(start.X, start.Y)
		line(pull, start, at - origin, 2)
		power.Position = UDim2.fromOffset(
			math.clamp(start.X, 30, field.AbsoluteSize.X - 30),
			math.max(12, start.Y - DEAD - 15)
		)
		local way, strength = reading(at)
		for _, part in { shaft, headA, headB, pull, table.unpack(dots) } do
			part.Visible = way ~= nil
		end
		aim.Visible = true
		if not way then
			power.Text = "Cancel"
			return
		end
		power.Text = math.round(strength * 100) .. "%"
		recorder.add(os.clock(), { way.X * 1000, way.Y * 1000, strength * 100 })
		local tip = arrow({ shaft, headA, headB }, from, way, strength)
		for i, dot in dots do
			local point = tip + way * (i * 11)
			dot.Position = UDim2.fromOffset(point.X, point.Y)
		end
	end

	local function release(at: Vector2)
		local way, strength = reading(at)
		stopAim()
		if not way or not canPutt() then
			return
		end
		-- the very numbers sent are the ones simulated here
		local x, y, p = way.X, way.Y, strength
		local watch = recorder.take({ x * 1000, y * 1000, p * 100 })
		awaiting = true
		-- Start our ball before sending: the reply may be immediate.
		task.spawn(putt, x, y, p)
		ctx.act({ x = x, y = y, power = p, watch = watch })
	end

	local function pointOf(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if held or not canPutt() then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		held = input
		press = pointOf(input)
		recorder.clear()
		moveAim(press)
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
			moveAim(pointOf(input))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			release(pointOf(input))
		end
	end))

	-- Layout and updates -------------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local width = math.floor(math.min(size.X - 16, (size.Y - HEADER - 12) * Holes.W / Holes.H))
		reference = math.floor(width * Holes.H / Holes.W)
		local rim = 0 -- the pictured surround, in pixels on each side
		if pictures then
			local across, down = Holes.W + 2 * MARGIN, Holes.H + 2 * MARGIN
			local unit = math.min((size.X - 4) / across, (size.Y - HEADER - 9) / down)
			width = math.floor(unit * Holes.W)
			rim = math.ceil(unit * MARGIN)
		end
		local height = math.floor(width * Holes.H / Holes.W)
		local top = math.max(0, (size.Y - HEADER - 5 - height - 2 * rim) // 2)
		-- the words get a little more room than a narrow course has
		header.Size = UDim2.fromOffset(math.min(size.X - 8, math.max(width + 10, 340)), HEADER)
		header.Position = UDim2.new(0.5, 0, 0, top)
		field.Size = UDim2.fromOffset(width, height)
		field.Position = UDim2.new(0.5, 0, 0, top + HEADER + 5 + rim)
		stopAim()
	end

	show(myHole)
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	task.defer(function()
		if alive then
			layout()
		end
	end)
	settle()

	-- Take the server's word for my ball.
	local function adopt()
		myHole = state.hole[seat]
		myBall = { x = state.ball[seat].x, y = state.ball[seat].y }
		myStrokes = state.strokes[seat]
		myCards = table.clone(state.cards[seat])
		myDone = state.done[seat]
	end

	local function matches(): boolean
		local at = state.ball[seat]
		return myHole == state.hole[seat]
			and myStrokes == state.strokes[seat]
			and myDone == state.done[seat]
			and at.x == myBall.x
			and at.y == myBall.y
	end

	local function update(value: any, events: { Types.Event })
		state = value
		ctx.state = value
		for _, event in events do
			if event.kind == "resync" then
				generation += 1
				ghostGeneration += 1
				rolling, awaiting, ghostRolling = false, false, false
				banner.Visible = false
				stopAim()
				adopt()
				shown = 0
				settle()
				-- wait out a ball the server still has rolling
				local left = state.restAt - ctx.now()
				if left > 0 then
					local run = generation
					rolling = true
					task.delay(left, function()
						if alive and generation == run then
							rolling = false
							settle()
						end
					end)
				end
				return
			end
		end
		for _, event in events do
			if event.kind == "stroke" then
				if event.seat == seat then
					awaiting = false
				elseif not state.over then
					task.spawn(replay, event, events)
				end
			end
		end
		if state.over then
			generation += 1
			ghostGeneration += 1
			rolling, awaiting, ghostRolling = false, false, false
			stopAim()
			adopt()
			settle()
			say("Time!")
			return
		end
		if not rolling and not awaiting and not matches() then
			adopt()
		end
		if not rolling then
			settle()
		else
			placeGhost()
			paintHeader()
		end
		-- The last ball of the match: let it arrive before the result covers it.
		if state.done[seat] and (solo or state.done[other]) then
			local deadline = os.clock() + 7.5
			while alive and (rolling or ghostRolling) and os.clock() < deadline do
				task.wait()
			end
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				stopAim()
			end
			paintHeader()
		end,
		destroy = function()
			alive = false
			generation += 1
			ghostGeneration += 1
			maid:clean()
		end,
	}
end

return View
