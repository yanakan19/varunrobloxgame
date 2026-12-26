--!strict
-- Map Pin: the place asked for, the world map and a Confirm button. The pin
-- starts in the middle; a tap puts it anywhere and a drag moves it; zoomed in,
-- dragging elsewhere moves the map. Two sliders (and the arrow keys) nudge it: the
-- further one is pulled the faster it goes, and it springs back. A pin nobody
-- touched or confirmed is no answer. The map is one equirectangular rectangle, so a point on it is a latitude and a
-- longitude by proportion alone, at every size and zoom.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Land = require(script.Parent.MapPinLand)
local Pictures = require(script.Parent.Pictures)
local Rules = require(ReplicatedStorage.Shared.Games.MapPin.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local MOST = 3 -- zoom
local STEP = 1.5 -- per press of + or -
local SLOP = 8 -- px a press may wander and still be a tap
local REACH = 28 -- px from your pin that still picks it up
local TOP, TIGHT_TOP = 54, 44 -- dots, question and timer
local STATUS = 38
local BAR = 50
local CONTROLS = 2 * BAR - 2 -- zoom, the sliders and Confirm
local SHORT = 340 -- an area lower than this gives the status lines to the map
local KNOB = 30
local THROW = 50 -- px of pull for full speed, where a track is shorter than that
local REST = 0.06 -- of the pull, ignored
-- A slider's speed in screen px a second: a crawl near the middle, for the last touch.
local SLOW, FAST = 8, 172
-- An arrow key moves one px, then after a moment runs, gathering speed.
local KEY_WAIT, KEY_SPEED, KEY_GAIN, KEY_MOST = 0.25, 20, 120, 180

local ARROWS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.Up] = Vector2.new(0, -1),
	[Enum.KeyCode.Down] = Vector2.new(0, 1),
	[Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
}

local KEYS = {
	Enum.KeyCode.Return,
	Enum.KeyCode.KeypadEnter,
	Enum.KeyCode.Space,
	Enum.KeyCode.Equals,
	Enum.KeyCode.KeypadPlus,
	Enum.KeyCode.Minus,
	Enum.KeyCode.KeypadMinus,
}

local View = {}

type Press = {
	input: InputObject,
	from: Vector2,
	last: Vector2,
	moved: boolean,
	pin: boolean, -- moves the pin, not the map
	before: any, -- the pin as it was, should this turn out to be a pinch
	untouched: boolean,
}

type Slider = {
	box: TextButton,
	knob: Frame,
	along: Vector2, -- (1, 0) or (0, 1)
	input: InputObject?,
	value: number, -- -1 to 1
}

local function acrossOf(lon: number): number
	return (lon + 180) / 360
end

local function downOf(lat: number): number
	return (90 - lat) / 180
end

local function thousands(n: number): string
	local text = tostring(math.floor(n + 0.5))
	return (string.gsub(text, "^(%d+)(%d%d%d)$", "%1,%2"))
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local state: any = ctx.state
	local seat = ctx.seat
	local solo: boolean = state.solo == true
	local opponent: string = (ctx :: any).opponent or "Opponent"
	local active = false
	local shownRound = 0
	local revealed = 0
	local draft: any = nil -- my pin, before and after it is locked
	local touched = false -- only a pin that was moved counts when time runs out
	local locked = false
	local tight = false -- a short screen: no status lines while asking
	local zoom = 1
	local centre = Vector2.new(0.5, 0.5) -- the map point in the middle, 0..1
	local press: Press? = nil
	local pinchFrom: number? = nil

	local root = maid:add(Kit.group({ Name = "MapPin", Parent = ctx.parent }))

	local dots = Kit.group({ Size = UDim2.new(1, 0, 0, 8), Parent = root }, {
		Kit.stack("x", 6, Enum.HorizontalAlignment.Center),
	})
	local dotList: { Frame } = {}
	for i = 1, state.rounds do
		dotList[i] = Kit.new("Frame", {
			Size = UDim2.fromOffset(8, 8),
			LayoutOrder = i,
			Corner = 1,
			Theme = { BackgroundColor3 = "line" },
			Parent = dots,
		})
	end
	local question = Kit.text("", Theme.Size.Heading, {
		Name = "Question",
		Position = UDim2.fromOffset(0, 13),
		Size = UDim2.new(1, 0, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Parent = root,
	})
	Kit.new("UITextSizeConstraint", { MaxTextSize = Theme.Size.Heading, Parent = question })
	local track = Kit.new("Frame", {
		Position = UDim2.fromOffset(0, 45),
		Size = UDim2.new(1, 0, 0, 5),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
		Parent = root,
	})
	local bar = Kit.new("Frame", {
		Name = "Timer",
		Size = UDim2.fromScale(1, 1),
		Corner = 1,
		Theme = { BackgroundColor3 = "ink" },
		Parent = track,
	})

	-- On a short screen it takes the dots' place.
	local notice = Kit.text("", 12, {
		Name = "Notice",
		Size = UDim2.new(1, 0, 0, 12),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Theme = { TextColor3 = "opp" },
		Parent = root,
	})

	-- The window on the map -------------------------------------------------------

	local window = Kit.new("Frame", {
		Name = "Window",
		Position = UDim2.fromOffset(0, TOP),
		Size = UDim2.new(1, 0, 1, -(TOP + STATUS + CONTROLS + 6)),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = root,
	})
	local world = Kit.new("Frame", {
		Name = "World",
		ClipsDescendants = true,
		Theme = { BackgroundColor3 = "well" },
		Parent = window,
	})
	if Pictures.has("play-map") then
		Pictures.new("worldMap", {
			Name = "Land",
			ImageTransparency = 0.45,
			Theme = { ImageColor3 = "quiet" },
			Parent = world,
		})
	else
		local land = Kit.group({ Name = "LandBars", Parent = world })
		for _, run in Land.bars do
			Kit.new("Frame", {
				Position = UDim2.fromScale(run[2] / Land.columns, run[1] / Land.rows),
				Size = UDim2.fromScale(run[3] / Land.columns, 1 / Land.rows),
				BackgroundTransparency = 0.45,
				Corner = 1,
				Theme = { BackgroundColor3 = "quiet" },
				Parent = land,
			})
		end
	end
	local lines = Kit.group({ Name = "Lines", ZIndex = 2, Parent = world })

	-- Pins differ in shape as well as colour: circle, diamond, star.
	local function pinFrame(name: string, size: number, token: Theme.Token, round: number, turn: number)
		local pin = Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			Rotation = turn,
			Corner = round,
			Visible = false,
			ZIndex = 4,
			Theme = { BackgroundColor3 = token },
			Parent = world,
		})
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "onBrand" }, Parent = pin })
		return pin
	end
	local theirPin = pinFrame("TheirPin", 13, "opp", 2, 45)
	local myPin = pinFrame("MyPin", 16, "you", 1, 0)
	myPin.ZIndex = 5
	Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		Corner = 1,
		Theme = { BackgroundColor3 = "onBrand" },
		Parent = myPin,
	})
	local answer = Kit.text("★", 30, {
		Name = "Answer",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(34, 34),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		Visible = false,
		ZIndex = 3, -- under the pins, which are smaller
		Theme = { TextColor3 = "accent" },
		Parent = world,
	})
	Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "onAccent" }, Parent = answer })

	local touch = Kit.new("TextButton", {
		Name = "MapTouch",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = window,
	})

	-- Under the map ---------------------------------------------------------------

	local function line(name: string): TextLabel
		return Kit.text("", Theme.Size.Label, {
			Name = name,
			AnchorPoint = Vector2.new(0, 1),
			Size = UDim2.new(1, 0, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = root,
		})
	end
	local first, second = line("Line1"), line("Line2")

	local controls = Kit.group({
		Name = "Controls",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, CONTROLS),
		Parent = root,
	})
	Kit.new("UISizeConstraint", { MaxSize = Vector2.new(440, CONTROLS), Parent = controls })

	local function key(name: string, text: string, position: UDim2, size: UDim2, onClick: () -> ())
		return Kit.button(text, "plain", onClick, {
			Name = name,
			Position = position,
			Size = size,
			Parent = controls,
		})
	end

	-- A track with a knob in the middle and an arrow head at each end.
	local function slider(name: string, along: Vector2, position: UDim2, size: UDim2): Slider
		local box = Kit.new("TextButton", {
			Name = name,
			Text = "",
			AutoButtonColor = false,
			Position = position,
			Size = size,
			Corner = Theme.Corner.key,
			Theme = { BackgroundColor3 = "well" },
			Parent = controls,
		})
		for _, side in { -1, 1 } do
			local at = Vector2.new(0.5, 0.5) + along * side * 0.5
			Kit.text(if side < 0 then "‹" else "›", 24, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(at.X, -side * along.X * 12, at.Y, -side * along.Y * 12),
				Size = UDim2.fromOffset(20, 24),
				Rotation = along.Y * 90,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.None,
				Theme = { TextColor3 = "quiet" },
				Parent = box,
			})
		end
		local knob = Kit.new("Frame", {
			Name = "Knob",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(KNOB, KNOB),
			Corner = 1,
			Theme = { BackgroundColor3 = "ink" },
			Parent = box,
		})
		return { box = box, knob = knob, along = along, input = nil, value = 0 }
	end

	local sliders = {
		slider("SlideX", Vector2.new(1, 0), UDim2.fromOffset(54, 0), UDim2.new(1, -108, 0, BAR - 4)),
		slider("SlideY", Vector2.new(0, 1), UDim2.new(1, -48, 0, 0), UDim2.fromOffset(48, CONTROLS - 2)),
	}

	-- Layout ----------------------------------------------------------------------

	-- The map's width at zoom 1: the whole world fits the window.
	local function base(): number
		local size = window.AbsoluteSize
		return math.min(size.X, size.Y * 2)
	end

	local function onMap(lat: number, lon: number): UDim2
		return UDim2.fromScale(acrossOf(lon), downOf(lat))
	end

	-- A dotted line to the answer, the short way round the world.
	local function dotted(pin: any, to: any, token: Theme.Token, width: number)
		local x1, y1 = acrossOf(pin.lon), downOf(pin.lat)
		local x2, y2 = acrossOf(to.lon), downOf(to.lat)
		if x2 - x1 > 0.5 then
			x2 -= 1
		elseif x1 - x2 > 0.5 then
			x2 += 1
		end
		local dx, dy = (x2 - x1) * width, (y2 - y1) * width / 2
		local count = math.min(40, math.floor(math.sqrt(dx * dx + dy * dy) / 8))
		for i = 1, count do
			local f = i / (count + 1)
			Kit.new("Frame", {
				Name = "Dot",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale((x1 + (x2 - x1) * f) % 1, y1 + (y2 - y1) * f),
				Size = UDim2.fromOffset(4, 4),
				Corner = 1,
				Theme = { BackgroundColor3 = token },
				Parent = lines,
			})
		end
	end

	-- Where the lines and controls go: less room is kept for words on a short screen.
	local function arrange()
		tight = root.AbsoluteSize.Y > 0 and root.AbsoluteSize.Y < SHORT
		local top = if tight then TIGHT_TOP else TOP
		local below = CONTROLS + (if tight then 4 else STATUS + 6)
		window.Position = UDim2.fromOffset(0, top)
		window.Size = UDim2.new(1, 0, 1, -(top + below))
		local reveal = state.phase == "reveal"
		for i, label in { first, second } do
			if tight then
				-- Beside the zoom buttons, where the sliders were.
				label.Visible = reveal
				label.Position = UDim2.new(0, 54, 1, -(CONTROLS - 24 - i * 22))
				label.Size = UDim2.new(1, -54, 0, 18)
			else
				label.Visible = true
				label.Position = UDim2.new(0, 0, 1, -(CONTROLS + 4) - (2 - i) * 18)
				label.Size = UDim2.new(1, 0, 0, 18)
			end
		end
		for _, one in sliders do
			one.box.Visible = not (tight and reveal)
		end
		local confirm = controls:FindFirstChild("Confirm") :: TextButton?
		if confirm then
			confirm.Visible = not (tight and reveal)
		end
		local told = tight and not reveal and not solo and state.opponentLocked == true
		notice.Text = opponent .. " has locked in"
		notice.Visible = told
		dots.Visible = not told
	end

	local function layout()
		local size = window.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		-- Whole, even numbers, so the two-to-one shape survives rounding.
		local width = math.floor(base() * zoom / 2) * 2
		local height = width / 2
		local function place(view: number, map: number, at: number): number
			if map <= view then
				return math.floor((view - map) / 2)
			end
			return math.floor(math.clamp(view / 2 - at * map, view - map, 0) + 0.5)
		end
		local x, y = place(size.X, width, centre.X), place(size.Y, height, centre.Y)
		centre = Vector2.new((size.X / 2 - x) / width, (size.Y / 2 - y) / height)
		world.Size = UDim2.fromOffset(width, height)
		world.Position = UDim2.fromOffset(x, y)

		local shown = if state.phase == "reveal" then state.reveal else nil
		local mine = if shown then shown.pins[seat] else draft
		local theirs = if shown and not solo then shown.pins[3 - seat] else nil
		-- A turned square is not clipped by Roblox, so pins off the window hide.
		local function set(pin: GuiObject, at: any)
			if not at then
				pin.Visible = false
				return
			end
			local px, py = x + acrossOf(at.lon) * width, y + downOf(at.lat) * height
			pin.Position = onMap(at.lat, at.lon)
			pin.Visible = px >= -1 and px <= size.X + 1 and py >= -1 and py <= size.Y + 1
		end
		set(myPin, mine)
		set(theirPin, theirs)
		set(answer, shown)
		lines:ClearAllChildren()
		if shown then
			if theirs then
				dotted(theirs, shown, "opp", width)
			end
			if mine then
				dotted(mine, shown, "you", width)
			end
		end
	end

	-- Zooms so that the map point under `at` (screen coordinates) stays there.
	local function zoomTo(value: number, at: Vector2?)
		local size = window.AbsoluteSize
		local point = at or window.AbsolutePosition + size / 2
		local under = (point - world.AbsolutePosition) / world.AbsoluteSize
		zoom = math.clamp(value, 1, MOST)
		local width = base() * zoom
		local from = point - window.AbsolutePosition
		centre = Vector2.new(
			under.X + (size.X / 2 - from.X) / width,
			under.Y + (size.Y / 2 - from.Y) / (width / 2)
		)
		layout()
	end

	-- The buttons close in on your pin, if it is in view.
	local function zoomStep(by: number)
		local at = if myPin.Visible then myPin.AbsolutePosition + myPin.AbsoluteSize / 2 else nil
		zoomTo(zoom * by, at)
	end

	-- Buttons ---------------------------------------------------------------------

	key("ZoomIn", "+", UDim2.fromOffset(0, 0), UDim2.fromOffset(48, 44), function()
		zoomStep(STEP)
	end)
	key("ZoomOut", "−", UDim2.fromOffset(0, 52), UDim2.fromOffset(48, 44), function()
		zoomStep(1 / STEP)
	end)

	local confirmButton: TextButton

	local function canPin(): boolean
		return active and not locked and state.phase == "ask" and not state.done
	end

	local function confirm()
		if not canPin() then
			return
		end
		locked = true
		Sound.play("tap")
		Motion.pop(myPin, 0.6, 0.2)
		ctx.act({ round = state.round, lat = draft.lat, lon = draft.lon })
	end

	local function words()
		local ready = canPin()
		confirmButton.Text = if locked then "Locked in" else "Confirm pin"
		Theme.bind(confirmButton, {
			BackgroundColor3 = if ready then "accent" else "card",
			TextColor3 = if ready then "onAccent" else "quiet",
		})
		if state.phase == "ask" then
			first.Text = if locked
				then (if solo then "Locked in" else "Waiting for " .. opponent)
				elseif touched then "Drag to adjust, then confirm"
				else "Tap the map or use the sliders"
			Theme.bind(first, { TextColor3 = "text" })
			local told = state.opponentLocked and not solo
			second.Text = if told
				then opponent .. " has locked in"
				else `Place {state.round} of {state.rounds}`
			Theme.bind(second, { TextColor3 = if told then "opp" else "quiet" })
		elseif state.reveal then
			local function said(who: string, s: number): string
				local km = state.reveal.km[s]
				local far = if km < 0 then "no pin" else thousands(km) .. " km"
				return `{who}: {far} · +{thousands(state.reveal.gains[s])}`
			end
			first.Text = said("You", seat)
			Theme.bind(first, { TextColor3 = "you" })
			second.Text = if solo then "" else said(opponent, 3 - seat)
			Theme.bind(second, { TextColor3 = "opp" })
		end
	end

	confirmButton = key(
		"Confirm",
		"Confirm pin",
		UDim2.fromOffset(54, BAR),
		UDim2.new(1, -108, 0, BAR - 2),
		function()
			confirm()
			words()
		end
	)

	-- Pointing ----------------------------------------------------------------------

	local function at(point: Vector2): any
		local u = (point - world.AbsolutePosition) / world.AbsoluteSize
		return { lat = 90 - math.clamp(u.Y, 0, 1) * 180, lon = math.clamp(u.X, 0, 1) * 360 - 180 }
	end

	local function inside(point: Vector2): boolean
		local low, size = world.AbsolutePosition, world.AbsoluteSize
		return point.X >= low.X
			and point.Y >= low.Y
			and point.X <= low.X + size.X
			and point.Y <= low.Y + size.Y
	end

	local function screenPoint(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end

	local function drop(point: Vector2)
		draft, touched = at(point), true
		layout()
		words()
	end

	-- Moves the pin by screen pixels, so it goes as fast at every zoom; zoomed in,
	-- the map keeps it in the middle.
	local function nudge(by: Vector2)
		local size = world.AbsoluteSize
		if not canPin() or size.X <= 0 then
			return
		end
		local u = math.clamp(acrossOf(draft.lon) + by.X / size.X, 0, 1)
		local v = math.clamp(downOf(draft.lat) + by.Y / size.Y, 0, 1)
		draft = { lat = 90 - v * 180, lon = u * 360 - 180 }
		if zoom > 1 then
			centre = Vector2.new(u, v)
		end
		local was = touched
		touched = true
		layout()
		if not was then
			words()
		end
	end

	-- Sliders -----------------------------------------------------------------------

	local function travel(one: Slider): number
		return math.max(1, (one.box.AbsoluteSize:Dot(one.along) - KNOB) / 2)
	end

	local function pull(one: Slider, input: InputObject)
		local from = screenPoint(input) - one.box.AbsolutePosition - one.box.AbsoluteSize / 2
		one.value = math.clamp(from:Dot(one.along) / math.max(THROW, travel(one)), -1, 1)
		one.knob.Position =
			UDim2.new(0.5, one.along.X * one.value * travel(one), 0.5, one.along.Y * one.value * travel(one))
	end

	local function letGo(one: Slider)
		one.input, one.value = nil, 0
		Motion.to(one.knob, 0.15, { Position = UDim2.fromScale(0.5, 0.5) })
	end

	for _, one in sliders do
		maid:add(one.box.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if one.input or not canPin() then
				return
			end
			if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
				one.input = input
				pull(one, input)
			end
		end))
	end
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		for _, one in sliders do
			local held = one.input
			if
				held
				and (
					input == held
					or held.UserInputType == Enum.UserInputType.MouseButton1
						and input.UserInputType == Enum.UserInputType.MouseMovement
				)
			then
				pull(one, input)
			end
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		for _, one in sliders do
			local held = one.input
			if held and (input == held or input.UserInputType == Enum.UserInputType.MouseButton1) then
				letGo(one)
			end
		end
	end))

	local arrows: { [Enum.KeyCode]: number } = {} -- seconds each has been held
	local bound = {}
	for code in ARROWS do
		table.insert(bound, code)
	end
	Keys.bind(maid, bound, function(code)
		arrows[code] = 0
		nudge(ARROWS[code])
	end, function(code)
		arrows[code] = nil
	end)

	local function steer(dt: number)
		local by = Vector2.zero
		for _, one in sliders do
			local amount = (math.abs(one.value) - REST) / (1 - REST)
			if amount > 0 then
				by += one.along * (math.sign(one.value) * (SLOW * amount + FAST * amount ^ 3))
			end
		end
		for code, held in arrows do
			arrows[code] = held + dt
			if held + dt > KEY_WAIT then
				by += ARROWS[code] * math.min(KEY_MOST, KEY_SPEED + KEY_GAIN * (held + dt - KEY_WAIT))
			end
		end
		if by ~= Vector2.zero then
			nudge(by * dt)
		end
	end

	maid:add(touch.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if press or (kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1) then
			return
		end
		local point = screenPoint(input)
		local onPin = myPin.Visible
			and (point - myPin.AbsolutePosition - myPin.AbsoluteSize / 2).Magnitude <= REACH
		press = {
			input = input,
			from = point,
			last = point,
			moved = false,
			pin = canPin() and (onPin or zoom == 1),
			before = draft,
			untouched = not touched,
		}
	end))

	local function follows(input: InputObject): Press?
		local current = press
		if not current then
			return nil
		end
		if current.input.UserInputType == Enum.UserInputType.Touch then
			return if input == current.input then current else nil
		end
		local kind = input.UserInputType
		return if kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.MouseButton1
			then current
			else nil
	end

	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		local current = follows(input)
		if not current or pinchFrom then
			return
		end
		local point = screenPoint(input)
		current.moved = current.moved or (point - current.from).Magnitude > SLOP
		if current.moved then
			if current.pin then
				if canPin() then
					drop(point)
				end
			elseif zoom > 1 then
				centre -= (point - current.last) / world.AbsoluteSize
				layout()
			end
		end
		current.last = point
	end))

	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		local current = follows(input)
		if not current then
			return
		end
		press = nil
		local point = screenPoint(input)
		if not current.moved and canPin() and inside(point) then
			Sound.play("tap")
			drop(point)
		end
	end))

	maid:add(touch.TouchPinch:Connect(function(points: { Vector2 }, scale: number, _speed: number, phase)
		if phase == Enum.UserInputState.Begin then
			pinchFrom = zoom
			if press then
				-- The first finger of a pinch is no tap and no drag.
				draft, touched = press.before, not press.untouched
				press.moved, press.pin = true, false
			end
		end
		local from = pinchFrom
		if from and #points >= 2 then
			zoomTo(from * scale, (points[1] + points[2]) / 2)
			words()
		end
		if phase == Enum.UserInputState.End or phase == Enum.UserInputState.Cancel then
			pinchFrom = nil
		end
	end))

	maid:add(touch.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoomTo(zoom * (if input.Position.Z > 0 then 1.25 else 0.8), screenPoint(input))
		end
	end))

	maid:add(window:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange))

	Keys.bind(maid, KEYS, function(code)
		if code == Enum.KeyCode.Equals or code == Enum.KeyCode.KeypadPlus then
			zoomStep(STEP)
		elseif code == Enum.KeyCode.Minus or code == Enum.KeyCode.KeypadMinus then
			zoomStep(1 / STEP)
		else
			confirm()
			words()
		end
	end)

	-- Rounds ------------------------------------------------------------------------

	-- Closes in on the answer and both pins, unless they span the date line.
	local function frameReveal()
		local reveal = state.reveal
		local low, high = Vector2.new(acrossOf(reveal.lon), downOf(reveal.lat)), nil :: Vector2?
		local top = low
		for _, pin in reveal.pins do
			if pin then
				local point = Vector2.new(acrossOf(pin.lon), downOf(pin.lat))
				low, top = low:Min(point), top:Max(point)
			end
		end
		high = top
		local size, width = window.AbsoluteSize, base()
		if width > 0 then
			local span = (high :: Vector2) - low + Vector2.new(0.12, 0.2)
			zoom = math.clamp(math.min(size.X / (span.X * width), size.Y / (span.Y * width / 2)), 1, MOST)
			centre = (low + (high :: Vector2)) / 2
		end
	end

	local function render(animate: boolean)
		if state.round ~= shownRound then
			shownRound = state.round
			draft, touched, locked = { lat = 0, lon = 0 }, false, false
			for _, one in sliders do
				letGo(one)
			end
			zoom, centre = 1, Vector2.new(0.5, 0.5)
			press = nil
			question.Text = `Where is {state.name}?`
		end
		if state.pin and not locked then
			draft, locked = state.pin, true
		end
		arrange()
		if state.phase == "reveal" and revealed ~= state.round then
			revealed = state.round
			press = nil
			frameReveal()
			layout()
			if animate then
				local mine, theirs = state.reveal.gains[seat], state.reveal.gains[3 - seat]
				Motion.pop(answer, 0.4, 0.25)
				Sound.play(if mine >= 500 or (not solo and mine > theirs) then "good" else "bad")
			end
		else
			layout()
		end
		words()
		for i, dot in dotList do
			local points = state.marks[i]
			local token: Theme.Token = if points == nil
				then (if i == state.round then "ink" else "line")
				else (if points >= 700 then "good" elseif points >= 300 then "near" else "bad")
			Theme.glide(dot, { BackgroundColor3 = token })
			Motion.to(dot, 0.2, { Size = UDim2.fromOffset(if i == state.round then 18 else 8, 8) })
		end
	end

	render(false)

	local warned = false
	maid:add(RunService.Heartbeat:Connect(function(dt: number)
		if state.phase ~= "ask" then
			return
		end
		local left = Rules.ASK - (ctx.now() - state.phaseAt)
		bar.Size = UDim2.fromScale(math.clamp(left / Rules.ASK, 0, 1), 1)
		local low = left < Rules.ASK / 4
		if low ~= warned then
			warned = low
			Theme.glide(bar, { BackgroundColor3 = if low then "near" else "ink" })
		end
		-- A pin still unconfirmed as time runs out counts where it stands.
		if left <= 0.1 and touched and canPin() then
			confirm()
			words()
		end
		steer(math.min(dt, 0.1))
	end))

	return {
		update = function(newState: any, events: { Types.Event })
			state = newState
			for _, event in events do
				if event.kind == "resync" then
					shownRound, revealed = 0, 0
					render(false)
					return
				end
			end
			render(true)
		end,
		setTurn = function(value: boolean)
			active = value
			words()
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return View
