--!strict
-- Colour Sort. A tap lifts the top nuts and the next tap moves them (or drag and
-- let go). Moves are drawn at once with the Rules' own Board and sent one by one;
-- Undo, Restart and the next puzzle come back from the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Board = require(ReplicatedStorage.Shared.Games.ColourSort.Board)
local Rules = require(ReplicatedStorage.Shared.Games.ColourSort.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local STRIP, WIDEST = 44, 640
local UNDO, RESTART = 70, 92 -- button widths
local SOLVED = 0.6 -- seconds a finished puzzle stays up
local MOVE = 0.14 -- seconds for a nut to travel
local BOLTS = Board.COLOURS + Board.SPARE

-- Each nut's colour: two theme colours and how far from one to the other.
local PAINTS: { { any } } = {
	{ "you", "you", 0 }, -- blue
	{ "opp", "opp", 0 }, -- red
	{ "good", "good", 0 }, -- green
	{ "accent", "accent", 0 }, -- yellow
	{ "brand", "brand", 0 }, -- purple
	{ "opp", "accent", 0.55 }, -- orange
	{ "opp", "onBrand", 0.6 }, -- pink
}

-- A shape for each colour, so colour is never the only difference: pieces as
-- { x, y, width, height, turn, round }. A turn of -1 is an empty ring.
local SHAPES: { { { number } } } = {
	{ { 0.5, 0.5, 0.7, 0.7, 0, 1 } }, -- disc
	{ { 0.5, 0.5, 0.64, 0.64, 0, 0 } }, -- square
	{ { 0.5, 0.5, 0.56, 0.56, 45, 0 } }, -- diamond
	{ { 0.5, 0.5, 0.92, 0.28, 0, 0 }, { 0.5, 0.5, 0.28, 0.92, 0, 0 } }, -- plus
	{ { 0.5, 0.5, 0.64, 0.64, -1, 1 } }, -- ring
	{ { 0.5, 0.27, 0.9, 0.24, 0, 0 }, { 0.5, 0.73, 0.9, 0.24, 0, 0 } }, -- two bars
	{ { 0.5, 0.5, 1, 0.26, 45, 0 }, { 0.5, 0.5, 1, 0.26, -45, 0 } }, -- cross
}

local function paintOf(colour: number): Color3
	local paint = PAINTS[colour]
	return Theme.color(paint[1]):Lerp(Theme.color(paint[2]), paint[3])
end

type Nut = {
	frame: Frame,
	corner: UICorner,
	mark: Frame,
	parts: { Frame },
	ring: UIStroke?,
	colour: number,
}
type Bolt = { back: Frame, edge: UIStroke, rod: Frame, cap: Frame, plate: Frame }

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local alive, mine = true, false
	local bolts: Board.Bolts = {} -- as drawn
	local stacks: { { Nut } } = {} -- the frames standing on each bolt
	local puzzle = 0
	local sent = 0 -- actions sent, counting from the server's own number
	local done, waiting = false, false -- solved, or an Undo or Restart on its way
	local picked: number? = nil
	local pressed: number? = nil -- the bolt under the finger when it came down
	local drop = false -- letting go on the same bolt puts the nuts back
	local held: InputObject? = nil
	local centres: { Vector2 } = {} -- of each bolt, the top of its base plate
	local nutW, nutH, cellW, rowH = 40, 20, 60, 120

	local root = maid:add(Kit.group({ Name = "ColourSort", Parent = ctx.parent }))
	local column = Kit.group({
		Name = "Column",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Parent = root,
	})
	local room = UDim2.new(1, -(UNDO + RESTART + 2 * Theme.Gap.s), 0, 26)
	local title = Kit.text("", Theme.Size.Heading, { Name = "Number", Size = room, Parent = column })
	local note = Kit.text("", Theme.Size.Label, {
		Name = "Note",
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(room.X.Scale, room.X.Offset, 0, 18),
		Theme = { TextColor3 = "quiet" },
		Parent = column,
	})
	local board = Kit.group({
		Name = "Bolts",
		Position = UDim2.fromOffset(0, STRIP + Theme.Gap.s),
		Parent = column,
	})

	local function frame(name: string, zindex: number, token: Theme.Token?, corner: number?): Frame
		return Kit.new("Frame", {
			Name = name,
			ZIndex = zindex,
			Corner = corner,
			Theme = if token then { BackgroundColor3 = token } else nil,
			Parent = board,
		})
	end

	-- Made once for the most there can be, and moved about after.
	local stands: { Bolt } = {}
	for i = 1, BOLTS do
		local back = frame("Stand" .. i, 1, "well", 10)
		local edge: UIStroke =
			Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "line" }, Parent = back })
		stands[i] = {
			back = back,
			edge = edge,
			rod = frame("Rod", 2, "line", 4),
			cap = frame("Cap", 2, "quiet", 1),
			plate = frame("Plate", 2, "quiet", 4),
		}
	end

	local nuts: { { Nut } } = {}
	for colour = 1, Board.COLOURS do
		nuts[colour] = {}
		for n = 1, Board.HIGH do
			local body = frame(`Nut{colour}_{n}`, 3)
			body.Visible = false
			local corner: UICorner = Kit.new("UICorner", { Parent = body })
			Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "edge" }, Parent = body })
			-- the two edges between a hex nut's faces
			for _, x in { 0.2, 0.8 } do
				Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.fromScale(x, 0),
					Size = UDim2.new(0, 2, 1, 0),
					BackgroundTransparency = 0.65,
					ZIndex = 3,
					Theme = { BackgroundColor3 = "edge" },
					Parent = body,
				})
			end
			local mark: Frame = Kit.new("Frame", {
				Name = "Mark",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				BackgroundTransparency = 1,
				ZIndex = 4,
				Parent = body,
			})
			local parts, ring = {}, nil
			for _, shape in SHAPES[colour] do
				local part: Frame = Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(shape[1], shape[2]),
					Size = UDim2.fromScale(shape[3], shape[4]),
					Rotation = if shape[6] == 0 then shape[5] else 0,
					ZIndex = 4,
					Corner = if shape[6] == 1 then 1 else nil,
					Parent = mark,
				})
				if shape[5] == -1 then
					part.BackgroundTransparency = 1
					ring = Kit.new("UIStroke", { Parent = part })
				end
				table.insert(parts, part)
			end
			nuts[colour][n] =
				{ frame = body, corner = corner, mark = mark, parts = parts, ring = ring, colour = colour }
		end
	end

	local zone: TextButton = Kit.new("TextButton", {
		Name = "TapZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = board,
	})
	local veil = Kit.new("Frame", {
		Name = "Veil",
		Size = UDim2.fromScale(1, 1),
		Corner = Theme.Corner.card,
		BackgroundTransparency = 0.3,
		ZIndex = 7,
		Visible = false,
		Theme = { BackgroundColor3 = "bg" },
		Parent = board,
	})
	Kit.text("Time!", Theme.Size.Title, {
		Name = "Verdict",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 8,
		Parent = veil,
	})

	local undo: TextButton, restart: TextButton

	-- Drawing -----------------------------------------------------------------

	local function ready(): boolean
		return mine and not state.over and not done and not waiting and ctx.now() <= Rules.duration
	end

	local function spot(bolt: number, slot: number): UDim2
		local at = centres[bolt] or Vector2.zero
		local lift = if picked == bolt and slot > #stacks[bolt] - Board.run(bolts[bolt])
			then math.round(nutH * 1.1)
			else 0
		return UDim2.fromOffset(at.X - nutW // 2, at.Y - slot * nutH - lift)
	end

	local function settle(animate: boolean)
		for i, stack in stacks do
			for slot, nut in stack do
				local goal = spot(i, slot)
				if not animate or Motion.reduced() then
					nut.frame.Position = goal
				elseif nut.frame.Position ~= goal then
					Motion.to(nut.frame, MOVE, { Position = goal }, Enum.EasingStyle.Quad)
				end
			end
		end
	end

	local function marks()
		for i, stand in stands do
			local bolt = bolts[i]
			if bolt then
				local full = Board.full(bolt)
				stand.back.BackgroundColor3 = Theme.color(if picked == i then "youSoft" else "well")
				stand.back.BackgroundTransparency = if picked == i then 0 else 0.55
				stand.edge.Enabled = picked == i or full
				stand.edge.Color = Theme.color(if picked == i then "you" else "good")
				stand.plate.BackgroundColor3 = Theme.color(if full then "good" else "quiet")
				stand.cap.BackgroundColor3 = Theme.color(if full then "good" else "quiet")
			end
		end
	end

	local function words()
		title.Text = `Puzzle {puzzle}`
		local stuck = not done and not state.over and Board.stuck(bolts)
		note.Text = if state.over
			then ""
			elseif done then "Solved!"
			elseif stuck then "No moves left"
			elseif solo then `Solved {state.score[seat]}`
			else `Them: {state.theirBolts} of {state.theirColours} full`
		Theme.bind(note, {
			TextColor3 = if done then "good" elseif stuck then "near" elseif solo then "quiet" else "opp",
		})
		veil.Visible = state.over == true
		local can = not done and not waiting and not state.over and (state.undos > 0 or sent > state.moves)
		for _, button in { undo, restart } do
			button.Active = can
			button.TextTransparency = if can then 0 else 0.6
		end
		marks()
	end

	-- Puts the frames where `next` says, leaving those already right where they are.
	local function arrange(next: Board.Bolts, animate: boolean)
		local free: { { Nut } } = {}
		for colour = 1, Board.COLOURS do
			free[colour] = table.clone(nuts[colour])
		end
		local kept: { { Nut } } = {}
		for i, bolt in next do
			kept[i] = {}
			for slot, colour in bolt do
				local nut = stacks[i] and stacks[i][slot]
				if nut and nut.colour == colour then
					kept[i][slot] = nut
					table.remove(free[colour], table.find(free[colour], nut) :: number)
				end
			end
		end
		for i, bolt in next do
			for slot, colour in bolt do
				if not kept[i][slot] then
					kept[i][slot] = table.remove(free[colour]) :: Nut
				end
			end
		end
		for _, set in free do
			for _, nut in set do
				nut.frame.Visible = false
			end
		end
		bolts = Board.copy(next)
		stacks = kept
		picked, pressed, held = nil, nil, nil
		for _, stack in stacks do
			for _, nut in stack do
				nut.frame.Visible = true
			end
		end
		settle(animate)
	end

	local function paint()
		for colour, set in nuts do
			local fill = paintOf(colour)
			local light = 0.3 * fill.R + 0.6 * fill.G + 0.1 * fill.B > 0.55
			local ink = Theme.color(if light then "onAccent" else "onBrand")
			for _, nut in set do
				nut.frame.BackgroundColor3 = fill
				for _, part in nut.parts do
					part.BackgroundColor3 = ink
				end
				if nut.ring then
					nut.ring.Color = ink
				end
			end
		end
		marks()
	end

	-- Sizes everything for the room there is and the number of bolts.
	local function fit()
		local area = root.AbsoluteSize
		local width = math.floor(math.min(area.X - 4, WIDEST))
		local height = math.floor(area.Y - STRIP - Theme.Gap.s - 4)
		local count = #bolts
		if width <= 0 or height <= 0 or count == 0 then
			return
		end
		local rows, best = 1, -1
		for tried = 1, 2 do
			local per = math.ceil(count / tried)
			local w = math.floor(math.min(width / per - 8, 84))
			local h = math.floor(math.min(height / tried / 5.9, w * 0.55, 44))
			if h * w > best then
				rows, best = tried, h * w
				nutW, nutH = w, h
			end
		end
		local per = math.ceil(count / rows)
		cellW = math.floor(math.min(width / per, nutW * 1.5))
		rowH = math.floor(math.min(height / rows, nutH * 6.6))
		local tall = rows * rowH
		column.Size = UDim2.fromOffset(width, STRIP + Theme.Gap.s + tall)
		-- Centre what is drawn: from the title down to the last bolt's plate.
		local used = STRIP
			+ Theme.Gap.s
			+ (rows - 1) * rowH
			+ (rowH - math.floor(nutH * 5.9)) // 2
			+ math.floor(nutH * 5.4)
			+ math.floor(nutH * 0.45)
			+ 3
		column.Position = UDim2.new(0.5, 0, 0, math.max(0, math.floor((area.Y - used) / 2)))
		board.Size = UDim2.fromOffset(width, tall)

		local plate = math.floor(nutH * 0.45)
		local rod = math.max(6, math.floor(nutW * 0.2))
		for i, stand in stands do
			local used = i <= count
			for _, part in { stand.back, stand.rod, stand.cap, stand.plate } do
				part.Visible = used
			end
			if used then
				local row = (i - 1) // per
				local across = math.min(per, count - row * per)
				local x = (width - across * cellW) // 2 + (i - 1 - row * per) * cellW + cellW // 2
				local top = row * rowH + (rowH - math.floor(nutH * 5.9)) // 2
				local y = top + math.floor(nutH * 5.4)
				centres[i] = Vector2.new(x, y)
				local wide = math.min(cellW - 4, nutW + 10)
				stand.back.Position = UDim2.fromOffset(x - wide // 2, top)
				stand.back.Size = UDim2.fromOffset(wide, y + plate + 3 - top)
				stand.rod.Position = UDim2.fromOffset(x - rod // 2, y - math.floor(nutH * 4.3))
				stand.rod.Size = UDim2.fromOffset(rod, math.floor(nutH * 4.3))
				stand.cap.Position = UDim2.fromOffset(x - rod // 2 - 1, y - math.floor(nutH * 4.3) - 2)
				stand.cap.Size = UDim2.fromOffset(rod + 2, math.max(5, rod // 2 + 2))
				local foot = math.min(cellW - 6, math.floor(nutW * 1.1))
				stand.plate.Position = UDim2.fromOffset(x - foot // 2, y)
				stand.plate.Size = UDim2.fromOffset(foot, plate)
			end
		end
		local mark = math.floor(math.min(nutH * 0.74, nutW * 0.5))
		for _, set in nuts do
			for _, nut in set do
				nut.frame.Size = UDim2.fromOffset(nutW, nutH - 1)
				nut.corner.CornerRadius = UDim.new(0, math.max(3, nutH // 4))
				nut.mark.Size = UDim2.fromOffset(mark, mark)
				if nut.ring then
					nut.ring.Thickness = math.max(2, mark * 0.18)
				end
			end
		end
		settle(false)
	end

	-- A puzzle fresh from the server.
	local function load()
		puzzle, sent = state.puzzle, state.moves
		done, waiting = false, false
		stacks = {}
		arrange(state.bolts, false)
		fit()
		words()
	end

	-- Input -------------------------------------------------------------------

	local function act(action: { [string]: any })
		sent += 1
		action.puzzle, action.n = puzzle, sent
		ctx.act(action)
	end

	local function move(from: number, to: number)
		local count = Board.move(bolts, from, to)
		local carried = {}
		for _ = 1, count do
			table.insert(carried, table.remove(stacks[from]) :: Nut)
		end
		for i = #carried, 1, -1 do
			table.insert(stacks[to], carried[i])
		end
		picked = nil
		done = Board.solved(bolts)
		settle(true)
		Sound.play(if done or Board.full(bolts[to]) then "place" else "tap")
		act({ from = from, to = to })
		words()
		if done then
			Motion.pulse(title, 1, 1.12)
		end
	end

	local function pick(bolt: number?)
		if bolt and (#bolts[bolt] == 0 or Board.full(bolts[bolt])) then
			bolt = nil
		end
		if bolt ~= picked then
			picked = bolt
			settle(true)
			marks()
			Sound.play("tap")
		end
	end

	local function boltAt(input: InputObject): number?
		local point = Vector2.new(input.Position.X, input.Position.Y) - board.AbsolutePosition
		for i = 1, #bolts do
			local at = centres[i]
			local top = at.Y - math.floor(nutH * 5.4)
			if math.abs(point.X - at.X) <= cellW / 2 and point.Y >= top - 4 and point.Y <= top + rowH then
				return i
			end
		end
		return nil
	end

	local function begin(input: InputObject)
		local kind = input.UserInputType
		if
			held
			or not ready()
			or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch)
		then
			return
		end
		held, drop, pressed = input, false, boltAt(input)
		local bolt = pressed
		if not bolt then
			pick(nil)
		elseif picked == bolt then
			drop = true
		elseif picked and Board.count(bolts, picked, bolt) > 0 then
			pressed = nil
			move(picked, bolt)
		else
			pick(bolt)
		end
	end

	local function finish(input: InputObject)
		local current = held
		if not current or (input ~= current and input.UserInputType ~= current.UserInputType) then
			return
		end
		held = nil
		local from, over = pressed, boltAt(input)
		if not from or picked ~= from or not ready() then
			return
		end
		if over == from then
			if drop then
				pick(nil)
			end
		elseif over and Board.count(bolts, from, over) > 0 then
			move(from, over)
		end
	end

	local function back(what: string)
		if ready() and (state.undos > 0 or sent > state.moves) then
			waiting = true
			pick(nil)
			Sound.play("tap")
			act({ [what] = true })
			words()
		end
	end

	undo = Kit.button("Undo", "plain", function()
		back("undo")
	end, {
		Name = "Undo",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(RESTART + Theme.Gap.s), 0, 0),
		Size = UDim2.fromOffset(UNDO, STRIP),
		Parent = column,
	})
	restart = Kit.button("Restart", "plain", function()
		back("restart")
	end, {
		Name = "Restart",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(RESTART, STRIP),
		Parent = column,
	})

	maid:add(zone.InputBegan:Connect(begin))
	maid:add(UserInputService.InputEnded:Connect(finish))
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	Theme.watch(root, function()
		paint()
		words()
	end)

	load()
	paint()

	return {
		update = function(value: any, events: { Types.Event })
			if not alive then
				return
			end
			state = value
			ctx.state = value
			local resync, solved = false, false
			for _, event in events do
				resync = resync or event.kind == "resync"
				solved = solved or (event.kind == "solved" and event.seat == seat)
			end
			if state.puzzle ~= puzzle then
				if solved and not resync then
					Motion.wait(SOLVED)
					if not alive then
						return
					end
				end
				load()
				return
			end
			if resync or state.moves >= sent then
				sent, waiting, done = state.moves, false, false
				for i, bolt in state.bolts do
					if table.concat(bolt) ~= table.concat(bolts[i]) then
						arrange(state.bolts, not resync)
						break
					end
				end
			end
			if state.over then
				pick(nil)
			end
			words()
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
