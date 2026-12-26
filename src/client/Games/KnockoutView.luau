--!strict
-- Knockout, seen from above with your own pucks starting at the bottom. Drag from
-- each puck to where it should slide, press Ready, and watch both sets go at once:
-- the same physics the server ran, from the same numbers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.Knockout.Physics)
local Rules = require(ReplicatedStorage.Shared.Games.Knockout.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local HEAD, FOOT, GAP = 48, 48, 6
local SPAN = 110 -- world units across the board: the widest ice and a rim of water
local CENTRE = 53 -- the ice's middle, down from the top: its near side needs room below
local SIDE = 690 / 640 -- the slab's picture is this much taller than its top
local PUCKS = Rules.PUCKS
local COUNT = PUCKS * 2

type Shade = () -> Color3
type Puck = { root: Frame, scale: UIScale, you: GuiObject, opp: GuiObject, sunk: boolean }
type Arrow = { line: Frame, left: Frame, right: Frame }

local View = {}

local function mix(token: Theme.Token, other: Theme.Token, amount: number): Shade
	return function()
		return Theme.color(token):Lerp(Theme.color(other), amount)
	end
end

local function white(): Color3
	return Theme.color(if Theme.name == "dark" then "text" else "card")
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local flip = if seat == 1 then 1 else -1
	local state: any = ctx.state
	local alive = true
	local playing = false
	local run = 0
	local pictures = Pictures.has("play-knockout")

	local aim: { Physics.Move } = {}
	local locked = false
	local chosenFor = ""
	local autoFor = ""
	local mayAct = true

	local root = maid:add(Kit.group({ Name = "Knockout", Parent = ctx.parent }))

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
			Position = UDim2.fromScale(0.5, 0.5),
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

	local function line(name: string, y: number, h: number, size: number): TextLabel
		return Kit.text("", size, {
			Name = name,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, h),
			FontFace = if size >= Theme.Size.Body then Theme.Title else Theme.Bold,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = root,
		})
	end
	local status = line("Status", 0, 24, Theme.Size.Body)
	local note = line("Note", 24, 18, Theme.Size.Label)
	Theme.bind(note, { TextColor3 = "quiet" })

	-- The water and the ice ----------------------------------------------------

	local board = Kit.new("Frame", {
		Name = "Board",
		ClipsDescendants = true,
		Corner = 12,
		Parent = root,
	})
	paint(board, "BackgroundColor3", mix("you", "edge", 0.3))

	local slab = box(board, "Ice", 2)
	local deep: Frame? = nil
	if pictures then
		Pictures.new("iceWater", { Name = "Water", ZIndex = 1, Parent = board })
		Pictures.new("iceSlab", { ZIndex = 2, Size = UDim2.fromScale(1, SIDE), Parent = slab })
	else
		for i = 1, 8 do
			local wave = box(board, "Wave", 1, mix("you", "card", 0.5), 1)
			wave.Position = UDim2.fromScale((i * 0.37) % 1, if i <= 4 then 0.02 else 0.98)
			wave.Size = UDim2.fromOffset(18, 3)
		end
		local side = box(slab, "Side", 2, mix("you", "card", 0.45), 8)
		side.AnchorPoint = Vector2.zero
		side.Position = UDim2.fromScale(0, 0.1)
		side.Size = UDim2.fromScale(1, 0.96)
		deep = side
		local top = box(slab, "Top", 3, mix("youSoft", "card", if Theme.name == "dark" then 0 else 0.3), 8)
		top.Size = UDim2.fromScale(1, 1)
		-- ice stays pale in both themes, so pucks and arrows stand out on it
		paint(top, "BackgroundColor3", function()
			return white():Lerp(Theme.color("you"), 0.13)
		end)
		outline(top, 2, white)
		local ring = box(top, "Ring", 3, nil, 1)
		ring.Size = UDim2.fromScale(0.24, 0.24)
		outline(ring, 2, mix("you", "card", 0.55))
	end

	-- Where the ice will break off after this go.
	local nextEdge = box(board, "NextEdge", 4)
	outline(nextEdge, 2, mix("near", "edge", 0.1))

	local function arrow(i: number): Arrow
		local token: Theme.Token = if ((i - 1) // PUCKS + 1) == seat then "you" else "opp"
		local function bar(name: string): Frame
			local frame = box(board, name .. i, 6, mix(token, "edge", 0.15), 1)
			frame.Visible = false
			return frame
		end
		return { line = bar("Arrow"), left = bar("HeadA"), right = bar("HeadB") }
	end

	local arrows: { Arrow } = {}
	local pucks: { Puck } = {}
	for i = 1, COUNT do
		arrows[i] = arrow(i)
		local mine = ((i - 1) // PUCKS + 1) == seat
		local holder = box(board, "Puck" .. i, 8)
		local scale = Kit.new("UIScale", { Parent = holder })
		local you: GuiObject, opp: GuiObject
		if pictures then
			you = Pictures.new("puckYou", { ZIndex = 8, Parent = holder })
			opp = Pictures.new("puckOpp", { ZIndex = 8, Parent = holder })
		else
			local function disc(token: Theme.Token): Frame
				local frame = box(holder, token, 8, mix(token, token, 0), 1)
				frame.Size = UDim2.fromScale(1, 1)
				outline(frame, 2, mix("edge", "edge", 0))
				return frame
			end
			local a = disc("you")
			local mark = box(a, "Mark", 9, nil, 1)
			mark.Size = UDim2.fromScale(0.42, 0.42)
			outline(mark, 3, white)
			local b = disc("opp")
			local diamond = box(b, "Mark", 9, white)
			diamond.Size = UDim2.fromScale(0.38, 0.38)
			diamond.Rotation = 45
			you, opp = a, b
		end
		you.Visible, opp.Visible = mine, not mine
		pucks[i] = { root = holder, scale = scale, you = you, opp = opp, sunk = false }
	end

	local zone = Kit.new("TextButton", {
		Name = "AimZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = board,
	})

	local lockIt: () -> ()
	local button = Kit.button("Ready", "main", function()
		lockIt()
	end, { Name = "Ready", Parent = root })

	-- Geometry -----------------------------------------------------------------

	local side, unit = 0, 0

	local function pointOf(x: number, y: number): Vector2
		return Vector2.new(side / 2 + x * flip * unit, (CENTRE - y * flip) * unit)
	end

	local function place(frame: GuiObject, p: Vector2)
		frame.Position = UDim2.fromOffset(p.X, p.Y)
	end

	local function sizeIce(half: number, seconds: number?)
		local goal = UDim2.fromOffset(half * 2 * unit, half * 2 * unit)
		if seconds then
			Motion.to(slab, seconds, { Size = goal })
		else
			slab.Size = goal
		end
		if deep then
			deep.Size = UDim2.fromScale(1, 0.96)
		end
	end

	local function showEdge(half: number?, nextHalf: number?)
		nextEdge.Visible = half ~= nil and nextHalf ~= nil and (nextHalf :: number) < (half :: number)
		if nextHalf then
			nextEdge.Size = UDim2.fromOffset(nextHalf * 2 * unit, nextHalf * 2 * unit)
		end
	end

	local function put(i: number, x: number, y: number, out: boolean)
		local puck = pucks[i]
		puck.sunk = out
		puck.root.Visible = not out
		puck.scale.Scale = 1
		place(puck.root, pointOf(x, y))
	end

	local function sink(i: number)
		local puck = pucks[i]
		if puck.sunk then
			return
		end
		puck.sunk = true
		Sound.play("place")
		if Motion.reduced() then
			puck.root.Visible = false
			return
		end
		Motion.to(puck.scale, 0.35, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end

	-- An arrow from a puck to where the move would take it with nothing in the way.
	local function drawArrow(i: number, x: number, y: number, move: Physics.Move?)
		local a = arrows[i]
		local show = move ~= nil and (move.x ~= 0 or move.y ~= 0)
		a.line.Visible, a.left.Visible, a.right.Visible = show, show, show
		if not show then
			return
		end
		local m = move :: Physics.Move
		local from = pointOf(x, y)
		local to = pointOf(x + m.x * Physics.REACH, y + m.y * Physics.REACH)
		local along = to - from
		local length = along.Magnitude
		local thick = math.max(3, unit * 1.3)
		local turn = math.deg(math.atan2(along.Y, along.X))
		place(a.line, (from + to) / 2)
		a.line.Size = UDim2.fromOffset(length, thick)
		a.line.Rotation = turn
		local head = math.max(10, unit * 4)
		for n, part in { a.left, a.right } do
			local angle = math.rad(turn + if n == 1 then 145 else -145)
			place(part, to + Vector2.new(math.cos(angle), math.sin(angle)) * (head / 2 - thick / 3))
			part.Size = UDim2.fromOffset(head, thick)
			part.Rotation = math.deg(angle)
		end
	end

	local function hideArrows()
		for i = 1, COUNT do
			drawArrow(i, 0, 0, nil)
		end
	end

	-- Choosing -----------------------------------------------------------------

	local function mineAt(i: number): number
		return (seat - 1) * PUCKS + i
	end

	local function canAim(): boolean
		local between = state.series and (state.series.over or state.series.done)
		return state.phase == "aim"
			and not playing
			and not locked
			and not state.done
			and not between
			and mayAct
	end

	local function secondsLeft(): number
		local at = if state.series then state.series.at else 0
		return math.max(0, state.endsAt - (ctx.now() - at))
	end

	local function aimed(): (number, number)
		local count, standing = 0, 0
		for i = 1, PUCKS do
			if not state.pucks[mineAt(i)].out then
				standing += 1
				local move = aim[i]
				if move.x ~= 0 or move.y ~= 0 then
					count += 1
				end
			end
		end
		return count, standing
	end

	local function words()
		if playing or state.phase ~= "aim" or state.done then
			return
		end
		if state.series and state.series.over then
			status.Text, note.Text = "Next round soon", ""
			return
		end
		local clock = `  {math.ceil(secondsLeft())}s`
		status.Text = (if locked then "Waiting for them" else "Drag from each puck") .. clock
		status.TextColor3 = Theme.color(if secondsLeft() <= 5 then "opp" else "text")
		note.Text = if Rules.halfFor(state.volley + 1) < state.half
			then "Ice outside the line breaks off next"
			elseif state.volley >= Rules.VOLLEYS then "Last go: most pucks wins"
			else ""
	end

	local function paintButton()
		local count, standing = aimed()
		button.Text = if locked then "Locked in" else `Ready ({count} of {standing} aimed)`
		button.Active = canAim()
		button.BackgroundTransparency = if canAim() then 0 else 0.5
		button.Visible = not state.done
	end

	local function paintAim()
		for i = 1, PUCKS do
			local at = mineAt(i)
			local puck = state.pucks[at]
			drawArrow(at, puck.x, puck.y, if puck.out or state.phase ~= "aim" then nil else aim[i])
		end
		paintButton()
		words()
	end

	local function key(): string
		return `{if state.series then state.series.round else 1}:{state.volley}`
	end

	local function send()
		if not canAim() then
			return
		end
		locked = true
		Sound.play("tap")
		local moves = {}
		for i = 1, PUCKS do
			moves[i] = { x = aim[i].x, y = aim[i].y }
		end
		paintAim()
		ctx.act({ volley = state.volley, moves = moves })
	end
	lockIt = send

	local held: InputObject? = nil
	local holding = 0

	local function move(point: Vector2)
		if not canAim() or holding == 0 then
			return
		end
		local puck = state.pucks[mineAt(holding)]
		local d = point - board.AbsolutePosition - pointOf(puck.x, puck.y)
		local x = d.X / unit * flip / Physics.REACH
		local y = -d.Y / unit * flip / Physics.REACH
		local length = math.sqrt(x * x + y * y)
		if length * Physics.REACH < Physics.RADIUS * 1.2 then
			x, y = 0, 0 -- back on the puck: it stays put
		elseif length > 0.999 then
			x, y = x / length * 0.999, y / length * 0.999
		end
		aim[holding] = { x = x, y = y }
		paintAim()
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if held or not canAim() then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		local point = Vector2.new(input.Position.X, input.Position.Y) - board.AbsolutePosition
		local nearest, best = 0, math.max(30, Physics.RADIUS * unit * 2)
		for i = 1, PUCKS do
			local puck = state.pucks[mineAt(i)]
			local d = (pointOf(puck.x, puck.y) - point).Magnitude
			if not puck.out and d < best then
				nearest, best = i, d
			end
		end
		if nearest > 0 then
			held, holding = input, nearest
		end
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
			move(Vector2.new(input.Position.X, input.Position.Y))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			held, holding = nil, 0
		end
	end))

	-- Drawing the state ---------------------------------------------------------

	local function settle()
		if chosenFor ~= key() then
			chosenFor = key()
			for i = 1, PUCKS do
				aim[i] = { x = 0, y = 0 }
			end
			held, holding = nil, 0
		end
		locked = state.mine ~= nil
		if locked then
			for i = 1, PUCKS do
				aim[i] = table.clone(state.mine[i])
			end
		end
		local shown = state.phase ~= "aim"
		local half = if shown and state.last then state.last.next else state.half
		sizeIce(half)
		hideArrows()
		for i, puck in state.pucks do
			put(i, puck.x, puck.y, puck.out)
		end
		showEdge(if shown then nil else half, if shown then nil else Rules.halfFor(state.volley + 1))
		if shown then
			status.Text, note.Text = "", ""
		end
		paintAim()
	end

	-- The volley -----------------------------------------------------------------

	local function knocked(record: any, after: any): string
		local mine, theirs = 0, 0
		for i = 1, COUNT do
			if after[i].out and not record.from[i].out then
				if ((i - 1) // PUCKS + 1) == seat then
					mine += 1
				else
					theirs += 1
				end
			end
		end
		if mine == 0 and theirs == 0 then
			return "Everyone stayed on"
		end
		return `Off the ice: {theirs} of theirs, {mine} of yours`
	end

	-- Shows one volley: the same numbers for both players. Yields.
	local function playVolley(record: any, after: any)
		run += 1
		local this = run
		local function current(): boolean
			return alive and run == this
		end
		held, holding = nil, 0
		sizeIce(record.half)
		showEdge(record.half, record.next)
		for i, puck in record.from do
			put(i, puck.x, puck.y, puck.out)
			drawArrow(i, puck.x, puck.y, if puck.out then nil else record.moves[i])
		end
		status.Text, note.Text = "Here they go!", ""
		status.TextColor3 = Theme.color("text")
		button.Active = false
		button.BackgroundTransparency = 0.5
		Sound.play("tap")
		task.wait(Rules.REVEAL)
		if not current() then
			return
		end
		hideArrows()

		local sim = Physics.start(record.from, record.moves, record.half)
		if Motion.reduced() then
			Physics.run(sim)
		else
			local began, hits, lastHit = os.clock(), 0, 0
			while current() and not sim.done do
				task.wait()
				local due = os.clock() - began
				while sim.steps * Physics.STEP < due and not sim.done do
					Physics.step(sim)
				end
				for i, body in sim.bodies do
					if not pucks[i].sunk then
						place(pucks[i].root, pointOf(body.x, body.y))
						if not body.on then
							sink(i)
						end
					end
				end
				if sim.hits > hits and os.clock() - lastHit > 0.08 then
					hits, lastHit = sim.hits, os.clock()
					Sound.play("tap")
				end
			end
		end
		if not current() then
			return
		end
		for i, body in sim.bodies do
			if not body.on then
				sink(i)
			else
				place(pucks[i].root, pointOf(body.x, body.y))
			end
		end
		showEdge(nil, nil)
		sizeIce(record.next, 0.4)
		for i = 1, COUNT do
			if after[i].out then
				sink(i)
			end
		end
		status.Text = knocked(record, after)
		Motion.wait(0.6)
	end

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		side = math.floor(math.min(size.X - 4, size.Y - HEAD - FOOT - GAP * 2))
		unit = side / SPAN
		place(slab, pointOf(0, 0))
		place(nextEdge, pointOf(0, 0))
		local top = math.max(0, math.floor((size.Y - HEAD - FOOT - GAP * 2 - side) / 2))
		status.Position = UDim2.fromOffset(0, top)
		note.Position = UDim2.fromOffset(0, top + 24)
		board.Position = UDim2.fromOffset(math.floor((size.X - side) / 2), top + HEAD + GAP)
		board.Size = UDim2.fromOffset(side, side)
		local wide = math.min(side, 360)
		button.Position = UDim2.fromOffset(math.floor((size.X - wide) / 2), top + HEAD + side + GAP * 2)
		button.Size = UDim2.fromOffset(wide, FOOT)
		for _, puck in pucks do
			local d = Physics.RADIUS * 2 * unit
			puck.root.Size = UDim2.fromOffset(d, d)
		end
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

	-- The countdown, and sending what has been aimed when it is about to run out.
	maid:add(task.spawn(function()
		while alive do
			task.wait(0.2)
			if not playing and state.phase == "aim" and not state.done then
				words()
				if canAim() and secondsLeft() < 0.6 and autoFor ~= key() and aimed() > 0 then
					autoFor = key()
					send()
				end
			end
		end
	end))

	return {
		update = function(new: any, events: { Types.Event })
			state = new
			for _, event in events do
				if event.kind == "resync" then
					run += 1
					chosenFor = ""
				elseif event.kind == "volley" then
					playing = true
					-- between rounds the view may already hold the finished board
					playVolley((event :: any).record, new.pucks)
					playing = false
				end
			end
			if alive then
				settle()
				if events[1] and events[1].kind == "volley" and new.last then
					status.Text = knocked(new.last, new.pucks)
				end
			end
		end,
		setTurn = function(mine: boolean)
			mayAct = mine
			if not playing then
				paintButton()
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
