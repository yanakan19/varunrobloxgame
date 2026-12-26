--!strict
-- Sea Battle. Arrange your fleet, then fire. On a phone the sea that matters is
-- big (theirs on your turn, yours on theirs) and the other sits small beneath it,
-- or beside it on a wide screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Board = require(script.Parent.SeaBattleBoard)
local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rng = require(ReplicatedStorage.Shared.Rng)
local Rules = require(ReplicatedStorage.Shared.Games.SeaBattle.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local SIZE, FLEET = Rules.SIZE, Rules.FLEET
local WIDE = 560 -- room for two seas
local HEADER = 26
local GAP = 10
local TAP = 44
local SEND_EARLY = 1.5 -- the layout goes this long before time runs out
local ARROWS = {
	[Enum.KeyCode.Left] = -1,
	[Enum.KeyCode.Right] = 1,
	[Enum.KeyCode.Up] = -SIZE,
	[Enum.KeyCode.Down] = SIZE,
}

local View = {}

type Drag = {
	input: InputObject,
	i: number,
	k: number, -- which square of the ship is held
	start: Vector2,
	moved: boolean,
	c: number,
	ok: boolean,
}
type Strip = { frame: Frame, label: TextLabel, row: Frame, icons: { Frame } }

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat, them = ctx.seat, 3 - ctx.seat
	local state: any = ctx.state
	local mine = false -- may act
	local layout: { Rules.Ship } = Rules.random(Rng.new(Random.new():NextInteger(1, 2 ^ 30)))
	local sent = false
	local placing = state.phase == "place"
	local shown = them -- whose sea is big (narrow screens)
	local armed: number? = nil -- a square aimed at, awaiting a second tap
	local cursor: number? = nil
	local pending: number? = nil -- a shot of ours not yet confirmed
	local drag: Drag? = nil
	local wide = false
	local width = 0
	local height = 0

	local root = maid:add(Kit.group({ Name = "SeaBattle", Parent = ctx.parent }))
	local seas: { Board.Board } = {}
	seas[seat] = Board.new(root, true)
	seas[them] = Board.new(root, false)

	-- Headings -----------------------------------------------------------------
	local function heading(text: string, token: Theme.Token): (Frame, TextLabel)
		local frame = Kit.group({ Parent = root })
		local badge = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(16, 16),
			Corner = 1,
			Theme = { BackgroundColor3 = token },
			Parent = frame,
		})
		-- Told apart by shape too: a dot for yours, a diamond for theirs.
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(6, 6),
			Rotation = if token == "you" then 0 else 45,
			Corner = if token == "you" then 1 else nil,
			Theme = { BackgroundColor3 = "onColor" },
			Parent = badge,
		})
		local label = Kit.text(text, 17, {
			Position = UDim2.fromOffset(22, 0),
			Size = UDim2.new(1, -22, 1, 0),
			FontFace = Theme.Bold,
			Parent = frame,
		})
		return frame, label
	end
	local heads: { Frame } = {}
	local titles: { TextLabel } = {}
	heads[seat], titles[seat] = heading("Your waters", "you")
	heads[them], titles[them] = heading("Their waters", "opp")
	local message = Kit.text("", 16, {
		Name = "Message",
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "quiet" },
		Parent = root,
	})

	-- Which ships are left, as little hulls.
	local function strip(text: string, owner: number): Strip
		local frame = Kit.group({ Name = if owner == seat then "MyFleet" else "TheirFleet", Parent = root })
		local label = Kit.text(text, 13, { Theme = { TextColor3 = "quiet" }, Parent = frame })
		local row = Kit.group({ Parent = frame }, { Kit.stack("x", 6) })
		local icons = {}
		for i, length in FLEET do
			icons[i] = Kit.new("Frame", {
				Size = UDim2.fromOffset(length * 11, 10),
				LayoutOrder = i,
				Corner = 1,
				Theme = { BackgroundColor3 = if owner == seat then "you" else "opp" },
				Parent = row,
			})
			Kit.new("UIStroke", {
				Thickness = 1.5,
				Theme = { Color = if owner == seat then "you" else "opp" },
				Parent = icons[i],
			})
			Kit.new("Frame", {
				Name = "Strike",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, 4, 0, 2),
				Visible = false,
				Theme = { BackgroundColor3 = "text" },
				Parent = icons[i],
			})
		end
		return { frame = frame, label = label, row = row, icons = icons }
	end
	local strips: { Strip } = {}
	strips[seat] = strip("Your ships", seat)
	strips[them] = strip("Their ships", them)

	-- Placement controls -------------------------------------------------------
	local controls = Kit.group({ Name = "Controls", Parent = root })
	local hintFor = "Drag to move, tap to turn. No touching."
	local hint = Kit.text(hintFor, 13, {
		Size = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = controls,
	})
	local shuffleButton: TextButton, readyButton: TextButton

	-- Drawing from state -------------------------------------------------------
	local function myShips(): { Rules.Ship }
		return state.mine or layout
	end

	local function sunkSet(owner: number): ({ [number]: boolean }, { [number]: boolean })
		local which: { [number]: boolean }, squares: { [number]: boolean } = {}, {}
		for _, ship in state.sunk[owner] do
			which[ship.i] = true
			for _, cell in Rules.cells(ship.c, ship.v, FLEET[ship.i]) :: { number } do
				squares[cell] = true
			end
		end
		return which, squares
	end

	-- While placing, shade where no other ship may go (not the ship in hand).
	local function shade(skip: number?)
		local cells: { [number]: boolean } = {}
		if placing and not sent then
			cells = Rules.blocked(layout, skip)
			for cell in Rules.occupied(layout) do
				cells[cell] = nil
			end
		end
		seas[seat].block(cells)
	end

	local function drawSea(owner: number)
		local sea = seas[owner]
		local ships: { [number]: boolean }, cells: { [number]: boolean } = {}, {}
		local which, squares = sunkSet(owner)
		local function put(i: number, ship: Rules.Ship, style: Board.Style)
			ships[i] = true
			sea.ship(i, ship, style)
		end
		if owner == seat then
			for i, ship in myShips() do
				put(i, ship, if which[i] then "sunk" else "afloat")
			end
		else
			-- Theirs: only what the server has told us, sunk ships until the end.
			for i, ship in state.theirs or {} do
				put(i, ship, "found")
			end
			for _, ship in state.sunk[owner] do
				put(ship.i, ship, "sunk")
			end
		end
		for cell, shot in state.shots[3 - owner] do
			if shot ~= 0 then
				cells[cell] = true
				if shot == 3 then
					sea.smoke(cell, false)
				else
					sea.mark(cell, shot == 2, squares[cell] == true)
				end
			end
		end
		sea.prune(ships, cells)
		if owner == seat then
			shade()
		end
	end

	local function fleets()
		for owner = 1, 2 do
			local which = sunkSet(owner)
			for i, icon in strips[owner].icons do
				icon.BackgroundTransparency = if which[i] then 1 else 0
				(icon:FindFirstChild("Strike") :: Frame).Visible = which[i] == true
			end
		end
	end

	local function say(text: string, token: Theme.Token?)
		message.Text = text
		Theme.bind(message, { TextColor3 = token or "quiet" })
	end

	local function prompt()
		if state.done then
			say(if state.winner == seat then "Fleet sunk!" else "Your fleet is gone", "text")
		elseif state.phase == "fire" then
			if state.turn == seat then
				say("Tap a square to fire", "you")
			else
				say("Incoming...", "opp")
			end
		end
	end

	-- The little hulls get shorter where there is not room for them at full length.
	local function fit(fleet: Strip, room: number)
		local unit = math.clamp((room - 24) // 14, 4, 11)
		for i, icon in fleet.icons do
			icon.Size = UDim2.fromOffset(FLEET[i] * unit, 10)
		end
	end

	-- Layout -------------------------------------------------------------------
	local function put(object: GuiObject, x: number, y: number, w: number, h: number, seconds: number?)
		local goal = { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) }
		if seconds then
			Motion.to(object, seconds, goal)
		else
			object.Position, object.Size = goal.Position, goal.Size
		end
	end

	-- A sea's name and the latest news. Wider than a small grid, so neither is cut off.
	local function header(owner: number, y: number, side: number)
		local w = math.max(side, math.min(width - 4, 340))
		local x = (width - w) // 2
		put(heads[owner], x, y, 122, HEADER)
		put(message, x + 122, y, w - 122, HEADER)
		message.TextXAlignment = Enum.TextXAlignment.Right
	end

	local function arrange(seconds: number?)
		width = math.floor(root.AbsoluteSize.X)
		height = math.floor(root.AbsoluteSize.Y)
		if width <= 0 or height <= 0 then
			return
		end
		-- beside each other only where that keeps the big sea big
		wide = not placing and width >= WIDE and width - 204 >= (height - HEADER) * 0.8
		local other = 3 - shown
		controls.Visible = placing
		for owner = 1, 2 do
			local visible = not placing or owner == seat
			seas[owner].frame.Visible = visible
			heads[owner].Visible = if placing then visible else (wide or owner == shown)
			strips[owner].frame.Visible = not placing
		end

		if placing then
			local side = math.min(width - 4, height - HEADER - GAP - 82)
			side -= (width - side) % 2 -- the same room on both sides
			local x = (width - side) // 2
			-- a narrow line says less rather than ending in dots
			hintFor = if width < 340
				then "Drag to move, tap to turn."
				else "Drag to move, tap to turn. No touching."
			if not sent then
				hint.Text = hintFor
			end
			local y = math.max(0, (height - HEADER - GAP - side - 82) // 2)
			header(seat, y, side)
			put(seas[seat].frame, x, y + HEADER, side, side)
			local under = math.max(side, math.min(width - 4, 260))
			put(controls, (width - under) // 2, y + HEADER + side + 6, under, 76)
			titles[seat].Text = "Your fleet"
			seas[seat].frame.ZIndex = 1
			return
		end
		titles[seat].Text = "Your waters"

		if wide then
			-- The sea that matters is big; the other sits beside it above the fleets.
			local column = math.clamp(math.floor(width * 0.3), 184, 280)
			local side = math.min(width - column - 20, height - HEADER - 8)
			side -= side % 2
			local x = (width - side - 16 - column) // 2
			local y = math.max(0, (height - side - HEADER) // 2)
			put(heads[shown], x, y, 122, HEADER)
			put(message, x + 122, y, side - 122, HEADER)
			message.TextXAlignment = Enum.TextXAlignment.Right
			seas[shown].frame.ZIndex = 2
			seas[other].frame.ZIndex = 1
			put(seas[shown].frame, x, y + HEADER, side, side, seconds)
			local left = x + side + 16
			local small = math.min(column, side - 100)
			put(heads[other], left, y, column, HEADER)
			put(seas[other].frame, left, y + HEADER, small, small, seconds)
			for n, owner in { them, seat } do
				local fleet = strips[owner]
				put(fleet.frame, left, y + HEADER + small + 12 + (n - 1) * 42, column, 34)
				put(fleet.label, 0, 0, column, 16)
				put(fleet.row, 0, 20, column, 12)
				fit(fleet, column)
			end
			return
		end

		local side = math.min(width - 4, height - HEADER - GAP - 72)
		side -= (width - side) % 2
		local x = (width - side) // 2
		local below = math.min(150, height - HEADER - GAP - side, math.floor(width * 0.42))
		local y = math.max(0, (height - HEADER - side - GAP - below) // 2)
		header(shown, y, side)
		seas[shown].frame.ZIndex = 2
		seas[other].frame.ZIndex = 1
		put(seas[shown].frame, x, y + HEADER, side, side, seconds)
		local top = y + HEADER + side + GAP
		put(seas[other].frame, x + 2, top, below - 2, below - 2, seconds)
		local left = x + below + 14
		local spare = (below - 68) // 3
		for n, owner in { them, seat } do
			local fleet = strips[owner]
			put(fleet.frame, left, top + spare + (n - 1) * (34 + spare), side - below - 14, 34)
			put(fleet.label, 0, 0, side - below - 14, 16)
			put(fleet.row, 0, 20, side - below - 14, 12)
			fit(fleet, width - left - 2)
		end
	end

	local function show(owner: number)
		if shown == owner then
			return
		end
		shown = owner
		armed, cursor = nil, nil
		seas[them].target(nil)
		arrange(0.3)
		Motion.wait(0.3)
	end

	local function emphasise()
		for owner = 1, 2 do
			seas[owner].edge(state.phase == "fire" and state.turn == 3 - owner)
		end
	end

	-- Placing ------------------------------------------------------------------
	local function lockIn()
		if sent or not placing or ctx.now() < 0 then
			return
		end
		sent = true
		if drag then
			drag = nil
			drawSea(seat)
		end
		Sound.play("place")
		shade()
		ctx.act({ ships = layout })
		shuffleButton.Visible = false
		readyButton.Visible = false
		hint.Text = "Waiting for your opponent"
		say("Ready", "you")
	end

	local function unlock()
		sent = false
		shuffleButton.Visible = true
		readyButton.Visible = true
		hint.Text = hintFor
		shade()
	end

	shuffleButton = Kit.button("Shuffle", "soft", function()
		if sent then
			return
		end
		drag = nil
		layout = Rules.random(Rng.new(Random.new():NextInteger(1, 2 ^ 30)))
		drawSea(seat)
		for i, ship in layout do
			Motion.pop(seas[seat].ship(i, ship, "afloat"), 0.7)
		end
		Sound.play("tap")
	end, {
		Name = "Shuffle",
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(0.4, -5, 0, 52),
		Parent = controls,
	})
	readyButton = Kit.button("Ready", "primary", lockIn, {
		Name = "Ready",
		Position = UDim2.new(0.4, 5, 0, 24),
		Size = UDim2.new(0.6, -5, 0, 52),
		Parent = controls,
	})

	local function pointOf(input: InputObject, sea: Board.Board): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - sea.frame.AbsolutePosition
	end

	-- The square under a point, as column and row (possibly outside the sea).
	local function squareAt(point: Vector2, sea: Board.Board): (number, number)
		local pitch = sea.frame.AbsoluteSize.X / SIZE
		return math.floor(point.X / pitch), math.floor(point.Y / pitch)
	end

	local function clampStart(x: number, y: number, v: boolean, length: number): number
		x = math.clamp(x, 0, if v then SIZE - 1 else SIZE - length)
		y = math.clamp(y, 0, if v then SIZE - length else SIZE - 1)
		return y * SIZE + x + 1
	end

	-- Turns a ship about the held square; if that will not fit, the nearest place it will.
	local function rotate(i: number, k: number)
		local ship, length = layout[i], FLEET[i]
		local x, y = Board.at(ship.c)
		local px, py = x + (if ship.v then 0 else k), y + (if ship.v then k else 0)
		local v = not ship.v
		local wx = math.clamp(px - (if v then 0 else k), 0, if v then SIZE - 1 else SIZE - length)
		local wy = math.clamp(py - (if v then k else 0), 0, if v then SIZE - length else SIZE - 1)
		local best, near = nil, math.huge
		for c = 1, SIZE * SIZE do
			local cx, cy = Board.at(c)
			local far = (cx - wx) * (cx - wx) + (cy - wy) * (cy - wy)
			if far < near and Rules.fits(layout, i, c, v) then
				best, near = c, far
			end
		end
		if best then
			layout[i] = { c = best, v = v }
			Motion.pop(seas[seat].ship(i, layout[i], "afloat"), 0.85)
			shade()
			Sound.play("tap")
		else
			Motion.shake(seas[seat].ship(i, ship, "afloat"))
		end
	end

	maid:add(seas[seat].frame.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if not placing or sent or drag then
			return
		end
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		local point = pointOf(input, seas[seat])
		local x, y = squareAt(point, seas[seat])
		if x < 0 or x >= SIZE or y < 0 or y >= SIZE then
			return
		end
		local cell = y * SIZE + x + 1
		local i = Rules.occupied(layout)[cell]
		if not i then
			return
		end
		local cells = Rules.cells(layout[i].c, layout[i].v, FLEET[i]) :: { number }
		drag = {
			input = input,
			i = i,
			k = (table.find(cells, cell) :: number) - 1,
			start = point,
			moved = false,
			c = layout[i].c,
			ok = true,
		}
	end))

	local function follows(input: InputObject): boolean
		local current = drag
		if not current then
			return false
		elseif current.input.UserInputType == Enum.UserInputType.Touch then
			return input == current.input
		end
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end

	local function dragTo(point: Vector2)
		local held = drag :: Drag
		local ship = layout[held.i]
		if not held.moved and (point - held.start).Magnitude < 10 then
			return
		end
		held.moved = true
		local x, y = squareAt(point, seas[seat])
		local c = clampStart(
			x - (if ship.v then 0 else held.k),
			y - (if ship.v then held.k else 0),
			ship.v,
			FLEET[held.i]
		)
		local ok = Rules.fits(layout, held.i, c, ship.v)
		shade(held.i)
		if c == held.c and ok == held.ok then
			return
		end
		held.c, held.ok = c, ok
		local hull = seas[seat].ship(held.i, { c = c, v = ship.v }, "afloat")
		if not ok then
			Theme.bind(hull, { BackgroundColor3 = "bad" })
			hull.BackgroundTransparency = 0.3
		end
	end

	-- Firing -------------------------------------------------------------------
	local function canFire(cell: number): boolean
		return mine
			and not state.done
			and state.phase == "fire"
			and state.turn == seat
			and pending == nil
			and state.shots[seat][cell] == 0
	end

	local function fire(cell: number)
		if not canFire(cell) or shown ~= them then
			return
		end
		armed, cursor = nil, nil
		pending = cell
		seas[them].target(cell, true)
		say("Firing...", "you")
		Sound.play("tap")
		ctx.act({ cell = cell })
	end

	local function cellAt(input: InputObject): number?
		local x, y = squareAt(pointOf(input, seas[them]), seas[them])
		if x < 0 or x >= SIZE or y < 0 or y >= SIZE then
			return nil
		end
		return y * SIZE + x + 1
	end

	maid:add(seas[them].frame.Activated:Connect(function(input: InputObject)
		local cell = input and cellAt(input)
		if not cell or not canFire(cell) then
			return
		end
		-- Squares smaller than a fingertip take two taps: aim, then fire.
		local small = seas[them].frame.AbsoluteSize.X / SIZE < TAP
		if small and input.UserInputType == Enum.UserInputType.Touch and armed ~= cell then
			armed = cell
			seas[them].target(cell)
			say("Tap again to fire", "you")
			Sound.play("tap")
			return
		end
		fire(cell)
	end))

	local function hover(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement or pending or armed then
			return
		end
		local cell = cellAt(input)
		seas[them].target(if cell and canFire(cell) then cell else nil)
	end
	maid:add(seas[them].frame.InputChanged:Connect(hover))
	maid:add(seas[them].frame.MouseLeave:Connect(function()
		if not pending and not armed then
			seas[them].target(nil)
		end
	end))

	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if follows(input) then
			dragTo(pointOf(input, seas[seat]))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not follows(input) then
			return
		end
		dragTo(pointOf(input, seas[seat]))
		local held = drag :: Drag
		drag = nil
		if not held.moved then
			rotate(held.i, held.k)
		else
			if held.ok then
				layout[held.i] = { c = held.c, v = layout[held.i].v }
				Sound.play("place")
			end
			local hull = seas[seat].ship(held.i, layout[held.i], "afloat")
			shade()
			if not held.ok then
				-- It goes back, and says why.
				Motion.shake(hull)
				say("Ships can't touch each other", "opp")
				Sound.play("bad")
			end
		end
	end))

	Keys.bind(maid, {
		Enum.KeyCode.Left,
		Enum.KeyCode.Right,
		Enum.KeyCode.Up,
		Enum.KeyCode.Down,
		Enum.KeyCode.Return,
	}, function(key)
		if placing then
			if key == Enum.KeyCode.Return then
				lockIn()
			end
			return
		end
		if not mine or state.turn ~= seat or pending then
			return
		end
		if key == Enum.KeyCode.Return then
			if cursor then
				fire(cursor)
			end
			return
		end
		local from = cursor or 28
		local step = ARROWS[key]
		local to = from + step
		local sameRow = (to - 1) // SIZE == (from - 1) // SIZE
		if cursor and to >= 1 and to <= SIZE * SIZE and (math.abs(step) == SIZE or sameRow) then
			from = to
		end
		cursor = from
		seas[them].target(from)
	end)

	-- Updates ------------------------------------------------------------------
	local function begin()
		placing, drag = false, nil
		shown = if state.turn == seat or state.done then them else seat
		drawSea(seat)
		drawSea(them)
		arrange()
		for owner = 1, 2 do
			Motion.pop(seas[owner].frame, 0.92)
		end
		Sound.play("turn")
		prompt()
	end

	local function shot(event: Types.Event)
		local shooter = event.seat :: number
		local owner = 3 - shooter
		local cell: number = event.cell
		show(owner)
		local sea = seas[owner]
		if shooter == seat then
			pending = nil
		end
		sea.target(nil)
		sea.drop(cell)
		Motion.wait(0.22)
		sea.splash(cell, event.hit)
		local mark = sea.mark(cell, event.hit, false)
		sea.last(cell)
		if event.hit and not Motion.reduced() then
			Motion.pop(mark, 0.5)
		end
		Sound.play(if not event.hit then "tap" elseif shooter == seat then "good" else "bad")
		local ship = event.sunk
		if ship then
			Motion.wait(0.2)
			local hull = sea.ship(ship.i, ship, "sunk")
			for _, square in Rules.cells(ship.c, ship.v, FLEET[ship.i]) :: { number } do
				sea.mark(square, true, true)
			end
			Motion.pop(hull, 1.35, 0.4)
			for _, square in event.smoke or {} do
				sea.smoke(square, true)
			end
			local icon = strips[owner].icons[ship.i]
			icon.BackgroundTransparency = 1
			(icon:FindFirstChild("Strike") :: Frame).Visible = true
			Motion.pulse(icon, 2, 1.3)
			say(
				if shooter == seat
					then `You sank their {FLEET[ship.i]}-square ship`
					else `Your {FLEET[ship.i]}-square ship sank`,
				if shooter == seat then "you" else "opp"
			)
			Motion.wait(0.8)
		elseif event.hit then
			say(
				if shooter == seat then "Hit! Fire again" else "They hit you",
				if shooter == seat then "you" else "opp"
			)
			Motion.wait(0.25)
		else
			say(if shooter == seat then "Miss" else "They missed")
			Motion.wait(0.45)
		end
	end

	local function redraw()
		pending, armed, cursor, drag = nil, nil, nil, nil
		placing = state.phase == "place"
		for owner = 1, 2 do
			seas[owner].last(nil)
			seas[owner].target(nil)
		end
		if placing and not state.mine then
			unlock()
		end
		shown = if state.phase == "fire" and state.turn == seat or state.done then them else seat
		if placing then
			shown = seat
		end
		drawSea(seat)
		drawSea(them)
		fleets()
		emphasise()
		arrange()
		prompt()
	end

	local function update(value: any, events: { Types.Event })
		state = value
		for _, event in events do
			if event.kind == "resync" then
				redraw()
				return
			end
		end
		for _, event in events do
			if event.kind == "begin" then
				begin()
			elseif event.kind == "shot" then
				shot(event)
			end
		end
		fleets()
		emphasise()
		if state.done then
			drawSea(seat)
			drawSea(them)
			prompt()
		elseif state.phase == "fire" then
			show(if state.turn == seat then them else seat)
			-- A "Hit!" or "Sunk" stays up while the same player carries on.
			local last = events[#events]
			if not (last and last.kind == "shot" and last.hit) then
				prompt()
			end
		end
	end

	redraw()
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		arrange()
	end))

	local lastSecond = 100
	maid:add(RunService.Heartbeat:Connect(function()
		if not placing then
			return
		end
		local now = ctx.now()
		readyButton.BackgroundTransparency = if now < 0 then 0.6 else 0
		if now >= Rules.PLACE - SEND_EARLY then
			lockIn()
		end
		local second = math.clamp(math.ceil(Rules.PLACE - now), 0, Rules.PLACE)
		local theyAre = state.ready[them] == true
		local stamp = if theyAre then -second else second
		if stamp ~= lastSecond and not sent then
			lastSecond = stamp
			local lead = if theyAre then "They are ready" else "Place your ships"
			say(`{lead}  {string.format("0:%02d", second)}`, if second <= 10 then "opp" else "quiet")
		end
	end))

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				armed, cursor = nil, nil
				seas[them].target(nil)
			end
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
