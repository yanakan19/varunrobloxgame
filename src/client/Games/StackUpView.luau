--!strict
-- Stack Up. A press is applied here at once with the same Rules the server runs,
-- using the time of the press, so the two never disagree about where it landed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Blocks = require(script.Parent.Parent.Ui.Blocks)
local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.StackUp.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local UNIT = 0.1 -- studs per rules unit
local HIGH = 2.2 -- studs: the height of one block
local FOOT = 60 -- how far the foundation reaches down
local KEPT = 25 -- blocks drawn while building
local SPAN, WIDE = 42, 34 -- studs that must fit from top to bottom, and across
local MINI = 14 -- blocks in the little picture of their tower

type Falling = { part: Part, at: Vector3, speed: Vector3, turn: Vector3, age: number }

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local other = 3 - seat
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local seed: number = state.seed
	local start = (seed % 997) / 997
	local alive, mine = true, false
	local pending = 0 -- my drops the server has not confirmed
	local tower: Rules.Tower

	local function copy(from: any): Rules.Tower
		local out = table.clone(from)
		out.blocks = table.clone(from.blocks)
		return out
	end

	local root = maid:add(Kit.new("Frame", {
		Name = "StackUp",
		Size = UDim2.fromScale(1, 1),
		Corner = 16,
		ClipsDescendants = true,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = ctx.parent,
	}))
	local sky = Kit.new("UIGradient", { Rotation = 90, Parent = root })
	local scene, camera = Blocks.scene(root, 2)

	-- the foot of the tower sinks into the background
	local mist = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.24),
		ZIndex = 3,
		Theme = { BackgroundColor3 = "bg" },
		Parent = root,
	})
	Kit.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(1, 0),
		Parent = mist,
	})

	local function words(name: string, text: string, size: number, y: number): TextLabel
		return Kit.text(text, size, {
			Name = name,
			Position = UDim2.new(0, 0, 0, y),
			Size = UDim2.new(1, 0, 0, math.ceil(size * 1.2)),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 5,
			Parent = root,
		})
	end
	local height = words("Height", "0", 72, 10)
	height.FontFace = Theme.Regular
	local note = words("Note", "Tap to drop", 16, 100)
	Theme.bind(note, { TextColor3 = "quiet" })

	-- Their tower, small ------------------------------------------------------

	local rival = Kit.new("Frame", {
		Name = "Rival",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(58, 126),
		BackgroundTransparency = 0.15,
		Corner = 12,
		ZIndex = 5,
		Visible = not solo,
		Theme = { BackgroundColor3 = "card" },
		Parent = root,
	})
	Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "opp" }, Parent = rival })
	local function small(name: string, size: number, y: number): TextLabel
		return Kit.text("", size, {
			Name = name,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, size + 4),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 6,
			Theme = { TextColor3 = "opp" },
			Parent = rival,
		})
	end
	local who = small("Who", 13, 4)
	local theirs = small("Count", 24, 20)
	local bars: { Frame } = {}
	for i = 1, MINI do
		bars[i] = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -7 - (i - 1) * 5),
			Size = UDim2.fromOffset(40, 4),
			Corner = 1,
			ZIndex = 6,
			Parent = rival,
		})
	end

	-- Blocks ------------------------------------------------------------------

	local parts: { [number]: Part } = {} -- by index in tower.blocks
	local spare: { Part } = {}
	local falling: { Falling } = {}
	local ring: { Part } = {}
	for i = 1, 4 do
		ring[i] = Blocks.box(scene)
		ring[i].Name = "Ring"
		ring[i].Color = Color3.new(1, 1, 1)
		ring[i].Transparency = 1
	end
	local ringAge, ringBlock, ringY = 9, nil :: Rules.Block?, 0
	local squashAge, shakeAge = 9, 9
	local slider = Blocks.box(scene)
	slider.Name = "Slider"
	local whole = false -- pulled back to show the whole tower
	local looking, span = 0, SPAN -- what the camera shows now

	local function colour(index: number): Color3
		return Blocks.hue(index - 1, start, Theme.isDark())
	end

	local function size(block: Rules.Block, tall: number): Vector3
		return Vector3.new(block.w * UNIT, tall, block.d * UNIT)
	end

	-- Block 1 is the foundation; its top is at 0.
	local function middle(index: number): number
		return (index - 1.5) * HIGH
	end

	local function put(part: Part, block: Rules.Block, y: number, tall: number)
		part.Size = size(block, tall)
		part.CFrame = CFrame.new(block.x * UNIT, y, block.z * UNIT)
	end

	local function free(index: number)
		local part = parts[index]
		parts[index] = nil
		part.Parent = nil
		table.insert(spare, part)
	end

	local function place(index: number)
		local part = parts[index]
		if not part then
			part = table.remove(spare) or Blocks.box(scene)
			part.Parent = scene
			part.Name = "Block"
			parts[index] = part
		end
		part.Color = colour(index)
		if index == 1 then
			put(part, tower.blocks[1], -FOOT / 2, FOOT)
		else
			put(part, tower.blocks[index], middle(index), HIGH)
		end
	end

	local function build()
		local count = #tower.blocks
		local lowest = if whole then 1 else math.max(1, count - KEPT + 1)
		local gone = {}
		for index in parts do
			if index < lowest or index > count then
				table.insert(gone, index)
			end
		end
		for _, index in gone do
			free(index)
		end
		for index = lowest, count do
			place(index)
		end
	end

	-- Words and their tower ---------------------------------------------------

	local function paintSky()
		local bg = Theme.color("bg")
		local tint = Blocks.hue(tower.count + 8, start, Theme.isDark())
		sky.Color = ColorSequence.new(bg:Lerp(tint, 0.34), bg)
	end

	local function paint()
		paintSky()
		height.Text = tostring(tower.count)
		note.Visible = tower.count == 0 or tower.out or state.over
		if state.over then
			note.Text = "Time!"
		elseif tower.out then
			note.Text = if solo or state.towers[other].out then "Tower finished" else "You are out"
		else
			note.Text = "Tap to drop"
		end
		if solo then
			return
		end
		local them = state.towers[other]
		who.Text = if them.out then "They're out" else "Them"
		theirs.Text = tostring(them.count)
		local blocks = them.blocks
		local first = math.max(1, #blocks - MINI + 1)
		for i, bar in bars do
			local block = blocks[first + i - 1]
			bar.Visible = block ~= nil
			if block then
				bar.Size = UDim2.fromOffset(math.max(3, (block.w + block.d) / 2 * 0.38), 4)
				bar.BackgroundColor3 = colour(first + i - 1)
				bar.BackgroundTransparency = if them.out then 0.5 else 0
			end
		end
	end

	-- Animation ---------------------------------------------------------------

	local function fall(block: Rules.Block, y: number, index: number, axis: string, away: number)
		local part = Blocks.box(scene)
		part.Name = "Offcut"
		part.Color = colour(index)
		put(part, block, y, HIGH)
		local out = if axis == "x" then Vector3.new(away, 0, 0) else Vector3.new(0, 0, away)
		table.insert(falling, {
			part = part,
			at = Vector3.new(block.x * UNIT, y, block.z * UNIT),
			speed = out * 5,
			turn = if axis == "x" then Vector3.new(0, 0, -away) else Vector3.new(away, 0, 0),
			age = 0,
		})
	end

	local function goal(): (number, number)
		local view = scene.AbsoluteSize
		local fit = math.max(SPAN, WIDE * math.max(1, view.Y) / math.max(1, view.X))
		local top = tower.count * HIGH
		if not whole then
			return top + fit * 0.06, fit -- the newest block sits just below the middle
		end
		-- the whole tower, its top clear of the number and the words
		local all = math.max(fit, top * 1.65)
		return top - all * 0.2, all
	end

	local function pullBack()
		if not whole then
			whole = true
			build()
		end
	end

	local function step(dt: number)
		local blend = 1 - math.exp(-dt * 6)
		local wantAt, wantSpan = goal()
		looking += (wantAt - looking) * blend
		span += (wantSpan - span) * blend

		shakeAge += dt
		local shake = if shakeAge < 0.35 and not Motion.reduced()
			then math.sin(shakeAge * 70) * (0.35 - shakeAge) * 2.2
			else 0
		Blocks.aim(camera, Vector3.new(shake, looking, -shake), span)

		local now = ctx.now()
		if mine and not tower.out and not state.over then
			local _, block = Rules.slide(tower, seed, now)
			slider.Parent = scene
			slider.Color = colour(#tower.blocks + 1)
			put(slider, block, middle(#tower.blocks + 1), HIGH)
		else
			slider.Parent = nil
		end

		-- the landed block squashes for a moment
		squashAge += dt
		local index = #tower.blocks
		local part = parts[index]
		if part and index > 1 then
			local squash = if squashAge < 0.16 and not Motion.reduced()
				then math.sin(squashAge / 0.16 * math.pi) * 0.35
				else 0
			local block = tower.blocks[index]
			local tall = HIGH * (1 - squash)
			local wide = 1 + squash * 0.12
			part.Size = Vector3.new(block.w * UNIT * wide, tall, block.d * UNIT * wide)
			part.CFrame = CFrame.new(block.x * UNIT, middle(index) - (HIGH - tall) / 2, block.z * UNIT)
		end

		ringAge += dt
		local around = ringBlock
		local t = ringAge / 0.6
		if around and t < 1 then
			local out = 0.5 + 2.6 * math.sqrt(t)
			local w, d = around.w * UNIT + out * 2, around.d * UNIT + out * 2
			local x, z = around.x * UNIT, around.z * UNIT
			for i, bar in ring do
				local side = if i % 2 == 0 then 1 else -1
				local along = i <= 2
				bar.Size = if along then Vector3.new(w, 0.3, 0.55) else Vector3.new(0.55, 0.3, d)
				bar.CFrame = if along
					then CFrame.new(x, ringY, z + side * d / 2)
					else CFrame.new(x + side * w / 2, ringY, z)
				bar.Transparency = t * t
			end
		else
			for _, bar in ring do
				bar.Transparency = 1
			end
		end

		for i = #falling, 1, -1 do
			local piece = falling[i]
			piece.age += dt
			piece.speed -= Vector3.new(0, 60 * dt, 0)
			piece.at += piece.speed * dt
			local turn = piece.turn * piece.age * 3
			piece.part.CFrame = CFrame.new(piece.at) * CFrame.Angles(turn.X, 0, turn.Z)
			piece.part.Transparency = math.clamp((piece.age - 0.8) / 0.6, 0, 1)
			if piece.age > 1.4 then
				piece.part:Destroy()
				table.remove(falling, i)
			end
		end
	end

	-- Dropping ----------------------------------------------------------------

	local function drop()
		local at = ctx.now()
		if
			not mine
			or tower.out
			or state.over
			or at < tower.from + 0.2
			or (not state.untimed and at > Rules.duration)
		then
			return
		end
		local index = #tower.blocks + 1
		local result = Rules.drop(tower, seed, at)
		local y = middle(index)
		local top = tower.blocks[#tower.blocks]
		local off = result.off
		if off then
			local along = result.axis == "x"
			local from = result.block or top
			local gap = if along then off.x - from.x else off.z - from.z
			fall(off, y, index, result.axis, if gap > 0 then 1 else -1)
		end
		if result.outcome == "miss" then
			shakeAge = 0
			Sound.play("bad")
			pullBack()
		else
			build()
			squashAge = 0
			if result.outcome == "perfect" then
				ringAge, ringBlock, ringY = 0, result.block, y - HIGH / 2
				Sound.play(if result.grown then "win" else "good")
			else
				Sound.play("place")
			end
		end
		paint()
		Motion.pop(height, 0.8, 0.18)
		pending += 1
		ctx.act({ at = at })
	end

	local zone = Kit.new("TextButton", {
		Name = "DropZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = root,
	})
	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			drop()
		end
	end))
	Keys.bind(maid, { Enum.KeyCode.Space }, drop)

	-- the theme glides, so follow a colour that glides with it
	local probe = Kit.new("Frame", {
		Visible = false,
		Theme = { BackgroundColor3 = "bg" },
		Parent = root,
	})
	maid:add(probe:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		build()
		paint()
	end))

	local function adopt()
		tower = copy(state.towers[seat])
		pending = 0
		whole = tower.out
		build()
		paint()
	end

	adopt()
	looking, span = goal()
	step(0)
	maid:add(RunService.Heartbeat:Connect(step))

	local function over(): boolean
		local a, b = state.towers[seat], state.towers[other]
		if state.over then
			return true
		elseif solo then
			return a.out
		end
		return (a.out and b.out) or (a.out and b.count > a.count) or (b.out and a.count > b.count)
	end

	local function update(value: any, events: { Types.Event })
		local before = state.towers[other].count
		state = value
		ctx.state = value
		for _, event in events do
			if event.kind == "resync" then
				adopt()
				return
			elseif event.kind == "drop" and event.seat == seat then
				pending = math.max(0, pending - 1)
			end
		end
		local real = state.towers[seat]
		if pending == 0 and (real.count ~= tower.count or real.out ~= tower.out) then
			adopt()
		end
		paint()
		if not solo and state.towers[other].count > before then
			Motion.pop(theirs, 0.6, 0.25)
		end
		if over() then
			-- show the finished tower before the result covers it
			pullBack()
			paint()
			Motion.wait(1.5)
		end
	end

	return {
		update = function(value: any, events: { Types.Event })
			if alive then
				update(value, events)
			end
		end,
		setTurn = function(value: boolean)
			mine = value
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
