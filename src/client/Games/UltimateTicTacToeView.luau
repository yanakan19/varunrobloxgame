--!strict
-- Ultimate Tic-Tac-Toe: nine small boards. The ones you may play in are lit and
-- outlined in the colour of whoever is to move; a won board carries one large
-- mark over its faded small ones. A tap picks the nearest legal square, because
-- the squares are small on a phone. While one is pressed, the board it would
-- send them to lights up in their colour.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.UltimateTicTacToe.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

-- How far from a square's middle a tap still counts for it, in squares.
local REACH = 0.75
local FADED = 0.72

-- A cross or a ring, kept so it can be faded and re-weighted.
type Mark = { root: Frame, bars: { Frame }, stroke: UIStroke? }
type Small = { panel: Frame, outline: UIStroke, big: Mark?, pop: Frame, sends: Frame }

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local state: any = ctx.state
	local mine = false
	local predicted: number? = nil -- a move already drawn, waiting for the server to confirm it

	local board = maid:add(Kit.group({
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = ctx.parent,
	}, { Kit.square() }))

	local smalls: { Small } = {}
	local squares: { Frame } = {}
	local marks: { [number]: Mark } = {}
	local lastMark: Frame? = nil

	local function token(seat: number): Theme.Token
		return if seat == ctx.seat then "you" else "opp"
	end

	local function side(): number
		return board.AbsoluteSize.X
	end

	-- Seat 1 is a cross, seat 2 a ring, so colour is never the only clue.
	-- `thick` is the line's width as a share of `holder`.
	local function mark(holder: Frame, seat: number, thick: number, pixels: number, zindex: number): Mark
		local root = Kit.group({
			Name = if seat == 1 then "Cross" else "Ring",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			ZIndex = zindex,
			Parent = holder,
		})
		local out: Mark = { root = root, bars = {} }
		if seat == 1 then
			for _, angle in { 45, -45 } do
				table.insert(
					out.bars,
					Kit.new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Size = UDim2.fromScale(0.78, thick),
						Rotation = angle,
						Corner = 1,
						ZIndex = zindex,
						Theme = { BackgroundColor3 = token(seat) },
						Parent = root,
					})
				)
			end
		else
			local ring = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.6 - thick, 0.6 - thick),
				BackgroundTransparency = 1,
				Corner = 1,
				ZIndex = zindex,
				Parent = root,
			})
			out.stroke = Kit.new("UIStroke", {
				Thickness = math.max(2, pixels * thick),
				Theme = { Color = token(seat) },
				Parent = ring,
			})
		end
		return out
	end

	local function fade(drawn: Mark, amount: number)
		for _, bar in drawn.bars do
			bar.BackgroundTransparency = amount
		end
		if drawn.stroke then
			drawn.stroke.Transparency = amount
		end
	end

	local function place(cell: number, seat: number, animate: boolean)
		local drawn = mark(squares[cell], seat, 0.16, side() / 9, 3)
		marks[cell] = drawn
		if animate then
			Motion.pop(drawn.root, 0.4, 0.2)
			Sound.play("place")
		end
	end

	local function showLast(cell: number)
		if lastMark then
			lastMark:Destroy()
			lastMark = nil
		end
		if cell == 0 then
			return
		end
		local frame = Kit.new("Frame", {
			Name = "LastMark",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -4, 1, -4),
			BackgroundTransparency = 1,
			Corner = 7,
			ZIndex = 2,
			Parent = squares[cell],
		})
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "text" }, Parent = frame })
		lastMark = frame
	end

	-- Puts the large mark over a won board.
	local function claim(index: number, owner: number, animate: boolean)
		local small = smalls[index]
		if small.big or (owner ~= 1 and owner ~= 2) then
			return
		end
		small.big = mark(small.pop, owner, 0.13, side() / 3, 5)
		if animate then
			Motion.pop((small.big :: any).root, 0.5, 0.25)
			Sound.play(if owner == ctx.seat then "good" else "bad")
		end
	end

	-- Which boards are lit, and how strongly each mark shows.
	local function lights()
		for index, small in smalls do
			local owner: number = state.boards[index]
			local lit = not state.done and owner == 0 and (state.forced == 0 or state.forced == index)
			local fill: Theme.Token = if lit
				then "card"
				elseif owner == 1 or owner == 2 then (if owner == ctx.seat then "youSoft" else "oppSoft")
				else "well"
			Theme.glide(small.panel, { BackgroundColor3 = fill }, 0.15)
			Theme.bind(small.outline, { Color = if lit then token(state.turn) else "line" })
			small.outline.Thickness = if lit then 3 else 1
			small.panel:SetAttribute("Lit", lit)
			for square = 1, 9 do
				local drawn = marks[(index - 1) * 9 + square]
				if drawn then
					fade(drawn, if owner ~= 0 then FADED elseif lit or state.done then 0 else 0.3)
				end
			end
		end
	end

	local function redraw()
		for _, drawn in marks do
			drawn.root:Destroy()
		end
		marks = {}
		for index, small in smalls do
			if small.big then
				small.big.root:Destroy()
				small.big = nil
			end
			claim(index, state.boards[index], false)
		end
		for cell, seat in state.cells do
			if seat ~= 0 then
				place(cell, seat, false)
			end
		end
		showLast(state.last)
		lights()
	end

	for index = 1, 9 do
		local column, row = (index - 1) % 3, (index - 1) // 3
		local panel = Kit.new("Frame", {
			Name = "Small" .. index,
			Position = UDim2.new(column / 3, 2, row / 3, 2),
			Size = UDim2.new(1 / 3, -4, 1 / 3, -4),
			Corner = 8,
			Theme = { BackgroundColor3 = "well" },
			Parent = board,
		})
		local outline = Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "line" }, Parent = panel })
		for _, at in { 1 / 3, 2 / 3 } do
			for _, upright in { true, false } do
				Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = if upright then UDim2.fromScale(at, 0.5) else UDim2.fromScale(0.5, at),
					Size = if upright then UDim2.new(0, 1, 0.9, 0) else UDim2.new(0.9, 0, 0, 1),
					Theme = { BackgroundColor3 = "line" },
					Parent = panel,
				})
			end
		end
		for square = 1, 9 do
			squares[(index - 1) * 9 + square] = Kit.group({
				Name = "Cell" .. ((index - 1) * 9 + square),
				Position = UDim2.fromScale((square - 1) % 3 / 3, (square - 1) // 3 / 3),
				Size = UDim2.fromScale(1 / 3, 1 / 3),
				Parent = panel,
			})
		end
		local pop = Kit.group({ Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = panel })
		local sends = Kit.new("Frame", {
			Name = "Sends" .. index,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.7,
			Corner = 8,
			ZIndex = 6,
			Visible = false,
			Theme = { BackgroundColor3 = "opp" },
			Parent = panel,
		})
		Kit.new("UIStroke", { Thickness = 4, Theme = { Color = "opp" }, Parent = sends })
		smalls[index] = { panel = panel, outline = outline, pop = pop, sends = sends }
	end

	-- One button over everything: it works out which square was meant.
	local surface = Kit.new("TextButton", {
		Name = "Surface",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 8,
		Parent = board,
	})

	local function nearest(x: number, y: number): number?
		local best, distance = nil :: number?, math.huge
		for cell, square in squares do
			local index = (cell - 1) // 9 + 1
			if state.cells[cell] == 0 and smalls[index].panel:GetAttribute("Lit") then
				local middle = square.AbsolutePosition + square.AbsoluteSize / 2
				local dx, dy = math.abs(x - middle.X), math.abs(y - middle.Y)
				if math.max(dx, dy) <= REACH * square.AbsoluteSize.X and dx * dx + dy * dy < distance then
					best, distance = cell, dx * dx + dy * dy
				end
			end
		end
		return best
	end

	-- Whether playing `cell` would leave its own small board won or full.
	local function finishes(cell: number): boolean
		local index, square = Rules.split(cell)
		local function has(i: number): number
			return if i == square then ctx.seat else state.cells[Rules.cell(index, i)]
		end
		for _, line in Rules.LINES do
			if has(line[1]) == ctx.seat and has(line[2]) == ctx.seat and has(line[3]) == ctx.seat then
				return true
			end
		end
		for i = 1, 9 do
			if has(i) == 0 then
				return false
			end
		end
		return true
	end

	-- Lights where `cell` would send them: one board, or every open one if that
	-- board is finished.
	local function preview(cell: number?)
		local index, square = 0, 0
		local anywhere = false
		if cell then
			index, square = Rules.split(cell)
			anywhere = state.boards[square] ~= 0 or (square == index and finishes(cell))
		end
		for i, small in smalls do
			local open = state.boards[i] == 0 and not (i == index and cell ~= nil and finishes(cell))
			small.sends.Visible = cell ~= nil and (if anywhere then open else i == square)
		end
	end

	local press: InputObject? = nil

	local function aim(input: InputObject)
		preview(if mine and not state.done then nearest(input.Position.X, input.Position.Y) else nil)
	end

	surface.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			press = input
			aim(input)
		end
	end)
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		local first = press
		if
			first
			and (
				input == first
				or first.UserInputType == Enum.UserInputType.MouseButton1
					and input.UserInputType == Enum.UserInputType.MouseMovement
			)
		then
			aim(input)
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		local first = press
		if first and (input == first or input.UserInputType == Enum.UserInputType.MouseButton1) then
			press = nil
			preview(nil)
		end
	end))

	surface.Activated:Connect(function(input: InputObject)
		if not mine or state.done then
			return
		end
		local cell = nearest(input.Position.X, input.Position.Y)
		if not cell then
			-- Point at where the move has to go.
			if state.forced ~= 0 then
				Motion.pulse(smalls[state.forced].panel, 1, 1.05)
			end
			return
		end
		mine = false
		predicted = cell
		place(cell, ctx.seat, true) -- shown at once; the server confirms
		showLast(cell)
		ctx.act({ cell = cell })
	end)

	-- Ring widths are in pixels, so they follow the board's size.
	local drawnAt = side()
	maid:add(board:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if math.abs(side() - drawnAt) >= 1 then
			drawnAt = side()
			redraw()
		end
	end))
	redraw()

	return {
		update = function(newState: any, events: { Types.Event })
			state = newState
			for _, event in events do
				if event.kind == "resync" then
					predicted = nil
					redraw()
				elseif event.kind == "place" then
					if predicted ~= event.cell then
						place(event.cell, event.seat :: number, true)
						showLast(event.cell)
					end
					predicted = nil
					Motion.wait(0.2)
				elseif event.kind == "board" then
					claim(event.board, event.seat :: number, true)
					lights()
					Motion.wait(0.35)
				elseif event.kind == "over" then
					lights()
					for _, index in state.line do
						smalls[index].outline.Thickness = 3
						Theme.bind(smalls[index].outline, { Color = token(event.seat :: number) })
						Motion.pulse(smalls[index].panel, 2, 1.04)
					end
					Motion.wait(0.7)
					return
				end
			end
			lights()
		end,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				preview(nil)
			end
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
