--!strict
-- Block Tower, seen from the front. Drag a block out slowly, then tap to drop it
-- back on top. The server works out the lean; this only shows it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Pictures = require(script.Parent.Pictures)
local Rules = require(ReplicatedStorage.Shared.Games.BlockTower.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local HEAD = 62 -- the lean meter and the line under it
local TABLE = 12
local PULL = 100 -- pixels of drag that take a block right out
local SPARE = 2.4 -- layers of room kept above the tower for the swinging block

type Falling = {
	frame: Frame,
	x: number,
	y: number,
	vx: number,
	vy: number,
	turn: number,
	rest: number, -- the height it settles at in the heap
	tilt: number,
	done: boolean,
}
type Grip = {
	input: InputObject?, -- the finger or mouse held down
	layer: number,
	slot: number,
	from: Vector2,
	start: number, -- progress when it was pressed
	progress: number,
	seen: number, -- time of the last movement
	spent: number, -- seconds held since the last eighth was passed
	steps: { number },
}

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local pictures = Pictures.has("play-blocktower")
	local alive, mine = true, false
	local waiting = false -- my move is shown and not yet confirmed
	local busy = false -- an animation is running
	local grip: Grip? = nil
	local falling: { Falling } = {}
	local fallAge = 0

	-- where things are, from the size of the area
	local width, height, layer, block = 358, 430, 24, 56

	-- Theme colours, mixed: wood has none of its own -----------------------------

	local paints: { () -> () } = {}
	local function paint(object: any, property: string, shade: () -> Color3)
		local function apply()
			object[property] = shade()
		end
		apply()
		table.insert(paints, apply)
	end
	local function deep(): Color3
		return Theme.color("onAccent")
	end
	local function wood(tone: number): () -> Color3
		return function()
			local base = Theme.color("accent"):Lerp(Theme.color("opp"), 0.36):Lerp(deep(), 0.08)
			return if tone >= 0 then base:Lerp(Theme.color("accent"), tone) else base:Lerp(deep(), -tone)
		end
	end
	local function token(name: Theme.Token): () -> Color3
		return function()
			return Theme.color(name)
		end
	end

	local function box(
		parent: Instance,
		name: string,
		z: number,
		shade: (() -> Color3)?,
		corner: number?
	): Frame
		local frame = Kit.new("Frame", { Name = name, ZIndex = z, Corner = corner, Parent = parent }) :: Frame
		if shade then
			paint(frame, "BackgroundColor3", shade)
		else
			frame.BackgroundTransparency = 1
		end
		return frame
	end

	local root = maid:add(Kit.new("Frame", {
		Name = "BlockTower",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = ctx.parent,
	})) :: Frame

	local function words(name: string, size: number, y: number, align: Enum.TextXAlignment): TextLabel
		return Kit.text("", size, {
			Name = name,
			Position = UDim2.fromOffset(4, y),
			Size = UDim2.new(1, -8, 0, size + 6),
			TextXAlignment = align,
			ZIndex = 8,
			Parent = root,
		})
	end
	local leanText = words("Lean", 16, 0, Enum.TextXAlignment.Left)
	local addedText = words("Added", 16, 0, Enum.TextXAlignment.Right)
	local track = box(root, "Meter", 4, token("well"), 7)
	track.Position, track.Size = UDim2.fromOffset(4, 23), UDim2.new(1, -8, 0, 14)
	local ghost = box(track, "Pending", 5, token("opp"), 7)
	ghost.BackgroundTransparency = 0.55
	local fill = box(track, "Fill", 6, token("good"), 7)
	local note = words("Note", 16, 40, Enum.TextXAlignment.Center)

	local tableTop = box(root, "Table", 4, if pictures then nil else wood(-0.55), 4)
	if pictures then
		Pictures.new("towerTable", { Name = "Art", ZIndex = 4, Parent = tableTop })
	end

	-- One block: the front, a lit top edge and a shaded foot.
	local function piece(name: string, z: number, variant: number): Frame
		local frame = box(root, name, z)
		if pictures then
			Pictures.new("wood" .. variant, { Name = "Art", ZIndex = z, Parent = frame })
		else
			local face = box(frame, "Face", z, wood(({ 0.12, -0.04, -0.14 })[variant]), 3)
			face.Size = UDim2.fromScale(1, 1)
			local top = box(face, "Top", z, wood(0.55), 2)
			top.Size = UDim2.fromScale(1, 0.18)
			local foot = box(face, "Foot", z, wood(-0.3), 2)
			foot.Position, foot.Size = UDim2.fromScale(0, 0.86), UDim2.fromScale(1, 0.14)
			for i, at in { 0.38, 0.62 } do
				local grain = box(face, "Grain", z, wood(-0.24))
				grain.Position = UDim2.fromScale(if (variant + i) % 2 == 0 then 0.1 else 0.28, at)
				grain.Size = UDim2.new(0.6, 0, 0, 1)
			end
		end
		local edge = Kit.new("UIStroke", { Name = "Edge", Thickness = 1, Parent = frame })
		paint(edge, "Color", wood(-0.6))
		return frame
	end

	local blocks: { [number]: Frame } = {} -- by layer * 10 + slot
	local holes: { [number]: Frame } = {} -- what shows where a block has gone
	local carried = piece("Carried", 20, 1)
	carried.Visible = false
	local mark = box(root, "Target", 7, nil, 3)
	local markEdge = Kit.new("UIStroke", { Thickness = 2, Parent = mark })
	mark.Visible = false

	-- Places ---------------------------------------------------------------------

	local function measure()
		local size = root.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			width, height = size.X, size.Y
		end
		local room = height - HEAD - TABLE - 2
		layer = math.min(36, math.floor(room / (math.max(#state.layers, Rules.LAYERS) + SPARE)))
		block = math.floor(math.min(layer * 2.7, (width - 4) / 6.3))
	end

	-- The centre of a place in the tower, in pixels. `x` is in block widths.
	local function spot(level: number, x: number): (number, number)
		local shear = state.side * state.lean / Rules.LIMIT * (level - 1) * block * 0.05
		return width / 2 + x * block + shear, height - TABLE - (level - 0.5) * layer
	end

	local function put(frame: Frame, x: number, y: number, grow: number?)
		local g = grow or 1
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromOffset(x, y)
		frame.Size = UDim2.fromOffset((block - 2) * g, (layer - 1) * g)
	end

	local function goal(x: number, y: number): { [string]: any }
		return { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(block - 2, layer - 1) }
	end

	-- Painting -------------------------------------------------------------------

	local function canPull(): boolean
		return mine
			and not waiting
			and not busy
			and state.fallen == 0
			and state.turn == seat
			and state.phase == "pull"
	end

	local function meter(pending: number)
		local lean = state.lean / Rules.LIMIT
		fill.Size = UDim2.fromScale(lean, 1)
		fill.Visible = lean > 0
		Theme.bind(
			fill,
			{ BackgroundColor3 = if lean < 0.4 then "good" elseif lean < 0.7 then "near" else "opp" }
		)
		ghost.Size = UDim2.fromScale(math.min(1, lean + pending / Rules.LIMIT), 1)
		ghost.Visible = pending > 0
		leanText.Text = `Lean {math.floor(state.lean + 0.5)} of {Rules.LIMIT}`
		addedText.Text = if pending >= 0.5 then `+{math.floor(pending + 0.5)}` else ""
		Theme.bind(addedText, { TextColor3 = "opp" })
	end

	local function say(text: string, colour: Theme.Token?)
		note.Text = text
		Theme.bind(note, { TextColor3 = colour or "text" })
	end

	local function prompt()
		if state.fallen ~= 0 then
			say(if state.fallen == seat then "You brought it down" else "They brought it down")
		elseif state.turn == seat then
			if state.phase == "pull" then
				say("Drag a block out, gently", "you")
			else
				say("Tap to drop it on top", "you")
			end
		else
			say(if state.phase == "pull" then "Their turn: pulling" else "Their turn: placing", "opp")
		end
	end

	local function build()
		measure()
		local count = #state.layers
		local used: { [number]: boolean } = {}
		for level = 1, count do
			local top = level > count - 2
			for slot = 1, 3 do
				local key = level * 10 + slot
				local x, y = spot(level, slot - 2)
				local there = state.layers[level][slot]
				-- a half-built top layer has nothing yet where no block is
				if there then
					local frame = blocks[key]
					if not frame then
						frame = piece("Block" .. key, 6, (level + slot) % 3 + 1)
						blocks[key] = frame
					end
					put(frame, x, y)
					frame.Rotation = 0
					frame.ZIndex = 6
					frame.Visible = true
					used[key] = true
					local edge = frame:FindFirstChild("Edge") :: UIStroke
					local held: Grip? = grip
					local chosen = held ~= nil and held.layer == level and held.slot == slot
					edge.Thickness = if chosen then 3 else 1
					edge.Color = if chosen then Theme.color("you") else wood(-0.6)()
				elseif level < count then
					local hole = holes[key]
					if not hole then
						hole = box(root, "Hole" .. key, 5, wood(-0.72), 2)
						holes[key] = hole
					end
					put(hole, x, y)
					hole.BackgroundTransparency = if top then 1 else 0.25
					hole.Visible = not top
				end
			end
		end
		for key, frame in blocks do
			if not used[key] then
				frame.Visible = false
			end
		end
		for key, hole in holes do
			local level, slot = key // 10, key % 10
			if level >= count or state.layers[level][slot] then
				hole.Visible = false
			end
		end
		tableTop.AnchorPoint = Vector2.new(0.5, 1)
		tableTop.Position = UDim2.new(0.5, 0, 1, 0)
		tableTop.Size = UDim2.fromOffset(math.min(width, block * 4.6), TABLE)

		local placing = state.phase == "place" and state.fallen == 0
		mark.Visible = placing
		carried.Visible = placing
		if placing then
			local level, slot = Rules.target(state.layers)
			local x, y = spot(level, slot - 2)
			put(mark, x, y)
			markEdge.Color = Theme.color(if state.turn == seat then "you" else "opp")
			carried.Rotation = 0
		end
		meter(0)
	end

	-- where the swinging block is now
	local function swinging(at: number): (number, number)
		local level, slot = Rules.target(state.layers)
		local x = spot(level, slot - 2 + Rules.swing(state, at))
		local _, y = spot(level + 1, 0)
		return x, y - layer * 0.3
	end

	local function redraw()
		build()
		if carried.Visible then
			put(carried, swinging(ctx.now()))
		end
		prompt()
	end

	-- The fall ---------------------------------------------------------------------

	local function collapse()
		if #falling > 0 then
			return
		end
		mark.Visible, carried.Visible = false, false
		for _, hole in holes do
			hole.Visible = false
		end
		local side = state.side
		for key, frame in blocks do
			if frame.Visible then
				local level, slot = key // 10, key % 10
				local position = frame.Position
				-- the same scatter on both screens: no randomness needed
				local odd = (level * 37 + slot * 53) % 17 / 17
				table.insert(falling, {
					frame = frame,
					x = position.X.Offset,
					y = position.Y.Offset,
					vx = side * level * 9 + (odd - 0.5) * 260,
					vy = -odd * 90,
					turn = side * (80 + odd * 260),
					rest = height - TABLE - layer * (0.5 + (level + slot * 2) % 5 * 0.55),
					tilt = (odd - 0.5) * 50,
					done = false,
				})
			end
		end
		fallAge = 0
		Sound.play("bad")
		if Motion.reduced() then
			for _, part in falling do
				local x = math.clamp(part.x + part.vx * 0.7, block / 2, width - block / 2)
				put(part.frame, x, part.rest)
				part.frame.Rotation = part.tilt
			end
		end
	end

	-- Animation --------------------------------------------------------------------

	local function step(dt: number)
		if #falling > 0 then
			if Motion.reduced() or fallAge > 1.6 then
				return
			end
			fallAge += dt
			for _, part in falling do
				if part.done then
					continue
				end
				part.vy += 900 * dt
				part.x = math.clamp(part.x + part.vx * dt, block / 2, width - block / 2)
				part.y += part.vy * dt
				part.frame.Rotation += part.turn * dt
				if part.y >= part.rest and part.vy > 0 then
					part.y, part.done = part.rest, true
					part.frame.Rotation = part.tilt
				end
				part.frame.Position = UDim2.fromOffset(part.x, part.y)
			end
		elseif carried.Visible and state.phase == "place" and not waiting and not busy then
			put(carried, swinging(ctx.now()))
		end
	end

	-- Pulling ----------------------------------------------------------------------

	local function blockAt(at: Vector2): (number?, number?)
		local point = at - root.AbsolutePosition
		local level = math.floor((height - TABLE - point.Y) / layer) + 1
		if level < 1 or level > #state.layers then
			return nil, nil
		end
		local x = spot(level, 0)
		local slot = math.floor((point.X - x) / block + 0.5) + 2
		if slot < 1 or slot > 3 or not state.layers[level][slot] then
			return nil, nil
		end
		return level, slot
	end

	-- lean a pull has earned so far, for the meter
	local function earned(held: Grip): number
		local cost = Rules.cost(state.layers, held.layer, held.slot)
		local sum = 0
		for _, taken in held.steps do
			sum += Rules.rough({ taken }) -- one eighth; the rest count as gentle
		end
		return cost + sum
	end

	local function show(held: Grip)
		local frame = blocks[held.layer * 10 + held.slot]
		local x, y = spot(held.layer, held.slot - 2)
		local p = held.progress
		put(frame, x, y + p * layer * 0.6, 1 + 0.22 * p)
		frame.ZIndex = 12
		local _, falls = Rules.cost(state.layers, held.layer, held.slot)
		local last = held.steps[#held.steps]
		meter(earned(held))
		if falls then
			say("That one holds it up!", "opp")
		elseif last and last < Rules.STEADY * 0.75 then
			say("Too fast! Slow down", "opp")
		elseif p > 0 then
			say("Steady...", "you")
		else
			say("Now drag it out slowly", "you")
		end
	end

	local function finish(held: Grip)
		grip = nil
		waiting = true
		local key = held.layer * 10 + held.slot
		local frame = blocks[key]
		local cost = earned(held)
		carried.Visible = true
		carried.Position, carried.Size = frame.Position, frame.Size
		frame.Visible = false
		local level = Rules.target(state.layers)
		local x = spot(level, 0)
		local _, y = spot(level + 1, 0)
		Motion.to(carried, 0.3, goal(x, y - layer * 0.3))
		meter(cost)
		say("Up it goes")
		Sound.play("place")
		ctx.act({ kind = "pull", layer = held.layer, slot = held.slot, steps = held.steps })
	end

	-- Moves the block on as the finger goes, timing each eighth of the way.
	local function follow(point: Vector2)
		local held = grip
		if not held or not held.input then
			return
		end
		local now = ctx.now()
		-- a finger resting and then jerking did not move all that while
		local since = math.max(held.seen, now - 0.05)
		held.spent += since - held.seen
		local before, after = held.progress, math.min(1, held.start + (point - held.from).Magnitude / PULL)
		held.seen = now
		if after <= before then
			held.spent += now - since
			return
		end
		local used = 0 -- the share of this movement already counted
		while #held.steps < Rules.STEPS and after >= (#held.steps + 1) / Rules.STEPS - 1e-6 do
			local share = math.clamp(((#held.steps + 1) / Rules.STEPS - before) / (after - before), used, 1)
			table.insert(held.steps, math.min(60, held.spent + (now - since) * (share - used)))
			held.spent, used = 0, share
		end
		held.spent += (now - since) * (1 - used)
		held.progress = after
		show(held)
		if #held.steps >= Rules.STEPS then
			finish(held)
		end
	end

	local function press(input: InputObject)
		local point = Vector2.new(input.Position.X, input.Position.Y)
		if not canPull() or (grip and grip.input) then
			return
		end
		local level, slot = blockAt(point)
		if level and slot and not Rules.pullable(state.layers, level, slot) then
			say("Not from the top two layers", "opp")
			return
		end
		local held: Grip? = grip
		if level and slot and (not held or held.layer ~= level or held.slot ~= slot) then
			local fresh: Grip = {
				input = nil,
				layer = level,
				slot = slot,
				from = point,
				start = 0,
				progress = 0,
				seen = 0,
				spent = 0,
				steps = {},
			}
			held, grip = fresh, fresh
			Sound.play("tap")
			build()
		end
		-- a chosen block can also be dragged from the empty space, clear of the finger
		if held then
			held.input, held.from, held.start = input, point, held.progress
			held.seen = ctx.now()
			show(held)
		end
	end

	local function drop()
		local at = ctx.now()
		if
			not mine
			or waiting
			or busy
			or state.fallen ~= 0
			or state.turn ~= seat
			or state.phase ~= "place"
			or at < state.from + 0.3
		then
			return
		end
		waiting = true
		local offset = Rules.swing(state, at)
		local level, slot = Rules.target(state.layers)
		put(carried, swinging(at))
		Motion.to(carried, 0.18, goal(spot(level, slot - 2 + math.clamp(offset, -0.3, 0.3))))
		local added = Rules.miss(offset)
		meter(added)
		if added == 0 then
			say("Square on!", "good")
		else
			say(if added < 9 then "A bit off" else "Way off", "opp")
		end
		Sound.play(if added == 0 then "good" else "place")
		ctx.act({ kind = "drop", at = at })
	end

	local zone = Kit.new("TextButton", {
		Name = "Zone",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, HEAD),
		Size = UDim2.new(1, 0, 1, -HEAD),
		ZIndex = 50,
		Parent = root,
	})

	local function follows(input: InputObject): boolean
		local held = grip
		if not held or not held.input then
			return false
		end
		if held.input.UserInputType == Enum.UserInputType.Touch then
			return input == held.input
		end
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			if state.phase == "place" then
				drop()
			else
				press(input)
			end
		end
	end))
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if follows(input) then
			follow(Vector2.new(input.Position.X, input.Position.Y))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			follow(Vector2.new(input.Position.X, input.Position.Y))
			local held = grip
			if held then
				held.input = nil -- it stays where it was left
			end
		end
	end))
	Keys.bind(maid, { Enum.KeyCode.Space }, drop)

	-- Size, theme and updates --------------------------------------------------------

	local function resize()
		if #falling == 0 and not busy and not waiting then
			redraw()
			local held = grip
			if held then
				show(held)
			end
		end
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))
	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
		resize()
	end)

	-- Their pull, or their drop, before the new tower is drawn.
	local function animate(event: any, old: any)
		if event.kind == "pull" then
			local frame = blocks[event.layer * 10 + event.slot]
			if not frame then
				return
			end
			local x, y = spot(event.layer, event.slot - 2)
			say("Their turn: pulling", "opp")
			frame.ZIndex = 12
			Motion.to(frame, 0.6, {
				Position = UDim2.fromOffset(x, y + layer * 0.6),
				Size = UDim2.fromOffset((block - 2) * 1.22, (layer - 1) * 1.22),
			}, Enum.EasingStyle.Sine)
			Motion.wait(0.65)
			if not alive then
				return
			end
			carried.Visible = true
			carried.Position, carried.Size = frame.Position, frame.Size
			frame.Visible = false
			local level = Rules.target(old.layers)
			local top = spot(level, 0)
			local _, up = spot(level + 1, 0)
			Motion.to(carried, 0.3, goal(top, up - layer * 0.3))
			Motion.wait(0.32)
		elseif event.kind == "drop" then
			local x = spot(event.layer, event.slot - 2 + event.offset)
			local _, up = spot(event.layer + 1, 0)
			carried.Visible = true
			put(carried, x, up - layer * 0.3) -- where they tapped
			Motion.wait(0.15)
			local lx, ly = spot(event.layer, event.slot - 2 + math.clamp(event.offset, -0.3, 0.3))
			Motion.to(carried, 0.22, goal(lx, ly))
			Sound.play("place")
			Motion.wait(0.3)
		end
	end

	local function update(value: any, events: { Types.Event })
		local old = state
		busy = true
		for _, event: any in events do
			if event.kind == "resync" then
				grip = nil
				break
			elseif (event.kind == "pull" or event.kind == "drop") and event.seat ~= seat then
				animate(event, old)
				if not alive then
					return
				end
			end
		end
		-- my own move gets a moment to land before the tower is redrawn
		if waiting then
			Motion.wait(0.3)
		end
		if not alive then
			return
		end
		state, ctx.state = value, value
		waiting, grip = false, nil
		if #falling > 0 and state.fallen == 0 then
			table.clear(falling)
		end
		busy = false
		if state.fallen ~= 0 then
			if #falling == 0 then
				busy = true
				build()
				prompt()
				collapse()
				-- the fall is seen before the result covers it
				Motion.wait(1.8)
				busy = false
			end
		else
			redraw()
			for _, event: any in events do
				if event.kind == "drop" or event.kind == "pull" then
					local added = math.floor(event.added + 0.5)
					addedText.Text = if added >= 1 then `+{added}` else ""
				end
			end
		end
	end

	redraw()
	if state.fallen ~= 0 then
		collapse()
	end
	maid:add(RunService.Heartbeat:Connect(step))

	return {
		update = function(value: any, events: { Types.Event })
			if alive then
				update(value, events)
			end
		end,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				grip = nil
			end
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
