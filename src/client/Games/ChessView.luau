--!strict
-- Chess with your side at the bottom. Tap or drag; while the other side thinks
-- you may line up one premove.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ChessPieces = require(script.Parent.ChessPieces)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Board = require(ReplicatedStorage.Shared.Games.Chess.Board)
local Types = require(ReplicatedStorage.Shared.Types)

local STRIP, GAP = 24, 4
local BESIDE = 136 -- room for the taken pieces next to the board on a wide screen
local GLIDE = 0.22
local DRAG_START = 8 -- pixels before a press becomes a drag
local PROMOS = { { "q", 5 }, { "r", 4 }, { "b", 3 }, { "n", 2 } }
local WORTH = { 1, 3, 3, 5, 9, 0 }

type Move = { from: number, to: number, promo: string? }
type Press = { input: InputObject, square: number, start: Vector3, dragging: boolean, again: boolean }

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local current: any = ctx.state
	local white: boolean = current.white == seat
	local styles = ctx.styles or {}
	-- Each side's pieces are drawn in the set its player has switched on.
	local function set(owner: number): boolean
		return styles[owner] ~= nil and styles[owner].chess == true
	end
	local myTurn = false -- the frame says this side may move
	local predicted: Move? = nil -- our move, drawn and waiting for the server
	local selected: number? = nil
	local premove: Move? = nil
	local hover: number? = nil
	local press: Press? = nil
	local picking: Frame? = nil
	local generation = 0 -- bumped to abandon a waiting premove
	local alive = true

	local board: { number } = {}
	local pieces: { [number]: ChessPieces.Piece } = {}
	local taken: { { number } } = { {}, {} }
	local squares: { TextButton } = {}
	local marks: { Instance } = {}
	local squarePixels = 44

	local root = maid:add(Kit.group({ Name = "Chess", Parent = ctx.parent }))
	local beside = false
	local stack = Kit.group({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = root,
	})
	local base = Kit.new("Frame", {
		Name = "Board",
		Position = UDim2.fromOffset(0, STRIP + GAP),
		Theme = { BackgroundColor3 = "bad" },
		Parent = stack,
	})
	local under = Kit.group({ Name = "Squares", ZIndex = 1, Parent = base })
	local field = Kit.group({ Name = "Pieces", ZIndex = 2, Parent = base })
	local over = Kit.group({ Name = "Marks", ZIndex = 3, Parent = base })
	local front = Kit.group({ Name = "Front", ZIndex = 4, Parent = base })

	-- Column and row on screen, 0..7 from the top left.
	local function cell(square: number): (number, number)
		local file, rank = (square - 1) % 8, (square - 1) // 8
		if white then
			return file, 7 - rank
		end
		return 7 - file, rank
	end

	local function spot(square: number): UDim2
		local column, row = cell(square)
		return UDim2.fromScale((column + 0.5) / 8, (row + 0.5) / 8)
	end

	local function squareAt(position: Vector3): number?
		local at, size = base.AbsolutePosition, base.AbsoluteSize
		local column = math.floor((position.X - at.X) / size.X * 8)
		local row = math.floor((position.Y - at.Y) / size.Y * 8)
		if column < 0 or column > 7 or row < 0 or row > 7 then
			return nil
		end
		if white then
			return (7 - row) * 8 + column + 1
		end
		return row * 8 + (7 - column) + 1
	end

	local function mine(piece: number): boolean
		return piece ~= 0 and (piece > 0) == white
	end

	local function newPiece(piece: number, parent: Instance): ChessPieces.Piece
		local made = ChessPieces.new(
			math.abs(piece),
			piece > 0,
			if mine(piece) then "you" else "opp",
			parent,
			set(if mine(piece) then seat else 3 - seat)
		)
		made.resize(squarePixels)
		return made
	end

	local function place(square: number, piece: number)
		board[square] = piece
		local made = newPiece(piece, field)
		-- Centred, so it grows evenly when picked up.
		made.frame.AnchorPoint = Vector2.new(0.5, 0.5)
		made.frame.Size = UDim2.fromScale(1 / 8, 1 / 8)
		made.frame.Position = spot(square)
		pieces[square] = made
	end

	-- Captured pieces ---------------------------------------------------------

	local function strip(name: string, y: number): Frame
		return Kit.group({
			Name = name,
			Position = UDim2.new(0, 0, y, if y == 0 then 0 else -STRIP),
			Size = UDim2.new(1, 0, 0, STRIP),
			Parent = stack,
		})
	end
	-- Each strip sits by a player and shows what that player has taken.
	local strips = { [seat] = strip("Taken", 1), [3 - seat] = strip("Lost", 0) }
	local shownTaken: { { ChessPieces.Piece } } = { {}, {} }

	local function drawTaken()
		local worth = { 0, 0 }
		for owner = 1, 2 do
			for _, kind in taken[owner] do
				worth[owner] += WORTH[kind]
			end
		end
		for owner = 1, 2 do
			strips[owner]:ClearAllChildren()
			shownTaken[owner] = {}
			local list = table.clone(taken[owner])
			table.sort(list)
			local x = 0
			local previous = 0
			for _, kind in list do
				if previous ~= 0 then
					x += if kind == previous then 14 else 22
				end
				previous = kind
				-- They are the other side's pieces.
				local isWhite = (owner == seat) ~= white
				local made = ChessPieces.new(
					kind,
					isWhite,
					nil,
					strips[owner],
					set(if isWhite == white then seat else 3 - seat)
				)
				made.frame.Size = UDim2.fromOffset(STRIP, STRIP)
				made.frame.Position = UDim2.fromOffset(x, 0)
				made.resize(STRIP)
				table.insert(shownTaken[owner], made)
			end
			local lead = worth[owner] - worth[3 - owner]
			if lead > 0 then
				Kit.text("+" .. lead, 15, {
					Name = "Lead",
					Position = UDim2.fromOffset(if previous ~= 0 then x + STRIP + 6 else 2, 0),
					Size = UDim2.fromOffset(40, STRIP),
					Theme = { TextColor3 = "quiet" },
					Parent = strips[owner],
				})
			end
		end
	end

	-- Highlights ----------------------------------------------------------------

	local function myTurnNow(): boolean
		return myTurn and not predicted and not current.done and current.turn == seat
	end

	-- Premoves are allowed while the other side is to move.
	local function waiting(): boolean
		return not current.done and (predicted ~= nil or current.turn ~= seat)
	end

	local function position(): Board.Position
		return Board.new(board, if white then 1 else -1, current.castle, current.ep, 0)
	end

	-- Where a premoved piece could go once the board has changed: its pattern,
	-- ignoring whatever is in the way now.
	local function reach(from: number): { number }
		local out: { number } = {}
		local kind = math.abs(board[from])
		local file = (from - 1) % 8
		if kind == 1 then
			local step = if white then 8 else -8
			for _, to in { from + step - 1, from + step, from + step + 1, from + 2 * step } do
				local near = math.abs((to - 1) % 8 - file) <= 1
				local double = to ~= from + 2 * step or (if white then from <= 16 else from > 48)
				if to >= 1 and to <= 64 and near and double then
					table.insert(out, to)
				end
			end
		elseif kind == 2 then
			out = table.clone(Board.KNIGHT_TARGETS[from])
		elseif kind == 6 then
			out = table.clone(Board.KING_TARGETS[from])
			if from == (if white then 5 else 61) then
				table.insert(out, from + 2)
				table.insert(out, from - 2)
			end
		else
			for i = if kind == 3 then 5 else 1, if kind == 4 then 4 else 8 do
				for _, to in Board.RAYS[from][i] do
					table.insert(out, to)
				end
			end
		end
		return out
	end

	local function targets(from: number): { number }
		if not myTurnNow() then
			return reach(from)
		end
		local out: { number } = {}
		for _, move in Board.legal(position()) do
			if Board.from(move) == from and not table.find(out, Board.to(move)) then
				table.insert(out, Board.to(move))
			end
		end
		return out
	end

	local function fill(square: number, token: Theme.Token, see: number, inset: number?): Frame
		local frame = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -(inset or 0), 1, -(inset or 0)),
			BackgroundTransparency = see,
			Theme = { BackgroundColor3 = token },
			Parent = squares[square],
		})
		table.insert(marks, frame)
		return frame
	end

	local function ring(frame: Frame, token: Theme.Token, weight: number)
		Kit.new("UIStroke", { Thickness = weight, Theme = { Color = token }, Parent = frame })
	end

	local function onTop(square: number, size: number, round: boolean): Frame
		local column, row = cell(square)
		local frame = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((column + 0.5) / 8, (row + 0.5) / 8),
			Size = UDim2.fromScale(size / 8, size / 8),
			Corner = if round then 1 else 0,
			Parent = over,
		})
		table.insert(marks, frame)
		return frame
	end

	local function refresh()
		for _, mark in marks do
			mark:Destroy()
		end
		marks = {}
		local last = predicted or current.last
		if last then
			fill(last.from, "near", 0.62)
			fill(last.to, "near", 0.5)
		end
		local check: number = if predicted then 0 else current.check
		if check ~= 0 then
			-- Coral as a warning, whoever is in check: blue would read as picked up.
			local glow = fill(check, "opp", 0.25, 4)
			Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = glow })
			ring(glow, "opp", 2)
		end
		if premove then
			for _, square in { premove.from, premove.to } do
				ring(fill(square, "you", 0.45, 6), "you", 3)
			end
		end
		if selected then
			fill(selected, "you", 0.55)
			local soft = not myTurnNow()
			for _, to in targets(selected) do
				local takes = board[to] ~= 0 and not mine(board[to])
				if takes and not soft then
					local circle = onTop(to, 0.9, true)
					circle.BackgroundTransparency = 1
					ring(circle, "you", math.max(3, squarePixels * 0.07))
					circle.Name = "Target"
				else
					local dot = onTop(to, if soft then 0.18 else 0.3, true)
					dot.BackgroundTransparency = if soft then 0.45 else 0.15
					Theme.bind(dot, { BackgroundColor3 = "you" })
					dot.Name = "Target"
				end
			end
		end
		if hover and hover ~= selected and (myTurnNow() or waiting()) then
			if mine(board[hover]) or selected then
				fill(hover, "you", 0.82)
			end
		end
	end

	local function deselect()
		selected = nil
		refresh()
	end

	-- Moving pieces -------------------------------------------------------------

	local function redraw()
		for _, piece in pieces do
			piece.frame:Destroy()
		end
		pieces = {}
		board = table.create(64, 0)
		for square, piece in current.board do
			if piece ~= 0 then
				place(square, piece)
			end
		end
		taken = { table.clone(current.captured[1]), table.clone(current.captured[2]) }
		drawTaken()
		refresh()
	end

	-- A captured piece shrinks away into the taker's strip.
	local function capture(square: number, by: number)
		local piece = pieces[square]
		if not piece then
			return
		end
		local kind = math.abs(board[square])
		pieces[square] = nil
		board[square] = 0
		table.insert(taken[by], kind)
		local side = base.AbsoluteSize.Y
		local y = if by == seat then side + GAP + STRIP / 2 else -(GAP + STRIP / 2)
		local x = math.min(side - STRIP, #shownTaken[by] * 17 + STRIP / 2)
		if beside then
			x = side + 8 + math.min(BESIDE - 8 - STRIP, #shownTaken[by] * 17 + STRIP / 2)
			y = if by == seat then side - STRIP / 2 else STRIP / 2
		end
		piece.frame.ZIndex = 3
		Motion.to(piece.scale, 0.35, { Scale = 0.35 })
		Motion.to(piece.frame, 0.35, { Position = UDim2.fromScale(x / side, y / side) })
		task.delay(0.36, function()
			if alive then
				piece.frame:Destroy()
				drawTaken()
			end
		end)
	end

	local function slide(from: number, to: number, instant: boolean)
		local piece = pieces[from]
		if not piece then
			return
		end
		pieces[from] = nil
		pieces[to] = piece
		board[to], board[from] = board[from], 0
		piece.frame.ZIndex = 2
		if instant then
			piece.frame.Position = spot(to)
			piece.frame.ZIndex = 1
		else
			Motion.to(piece.frame, GLIDE, { Position = spot(to) })
			task.delay(GLIDE, function()
				if alive and piece.frame.Parent then
					piece.frame.ZIndex = 1
				end
			end)
		end
	end

	-- `move` is an event from the server, or our own prediction shaped like one.
	local function animate(move: any, instant: boolean)
		if move.takenAt then
			capture(move.takenAt, move.seat)
		end
		slide(move.from, move.to, instant)
		if move.rookFrom then
			slide(move.rookFrom, move.rookTo, false)
		end
		if move.promo and pieces[move.to] then
			local kind = table.find({ "p", "n", "b", "r", "q" }, move.promo) :: number
			local sign = math.sign(board[move.to])
			pieces[move.to].frame:Destroy()
			place(move.to, kind * sign)
			Motion.pop(pieces[move.to].frame, 0.4)
		end
		Sound.play("place")
	end

	-- Draws our move at once, then sends it.
	local function commit(from: number, to: number, promo: string?, instant: boolean)
		local piece = math.abs(board[from])
		local move: any = { seat = seat, from = from, to = to, promo = promo }
		if board[to] ~= 0 then
			move.takenAt = to
		elseif piece == 1 and to == current.ep then
			move.takenAt = to - (if white then 8 else -8)
		elseif piece == 6 and math.abs(to - from) == 2 then
			move.rookFrom = if to > from then from + 3 else from - 4
			move.rookTo = (from + to) // 2
		end
		predicted = { from = from, to = to, promo = promo }
		selected = nil
		animate(move, instant)
		refresh()
		ctx.act({ from = from, to = to, promo = promo })
	end

	local function closePicker()
		if picking then
			picking:Destroy()
			picking = nil
		end
	end

	local function pickPromotion(from: number, to: number)
		closePicker()
		deselect()
		local shade = Kit.new("TextButton", {
			Name = "Shade",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.35,
			Theme = { BackgroundColor3 = "bg" },
			Parent = front,
		})
		picking = shade
		shade.Activated:Connect(function()
			closePicker()
			deselect()
		end)
		local side = math.clamp(base.AbsoluteSize.X / 5, 52, 88)
		local card = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(side * 4 + 40, side + 16),
			Corner = 16,
			Theme = { BackgroundColor3 = "card" },
			Parent = shade,
		}, { Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "line" } }) })
		for i, promo in PROMOS do
			local button = Kit.new("TextButton", {
				Name = "Promo_" .. promo[1],
				Position = UDim2.fromOffset(8 + (i - 1) * (side + 8), 8),
				Size = UDim2.fromOffset(side, side),
				Corner = 12,
				Theme = { BackgroundColor3 = "well" },
				Parent = card,
			})
			Motion.press(button)
			local made = ChessPieces.new(promo[2] :: number, white, "you", button, set(seat))
			made.resize(side)
			button.Activated:Connect(function()
				closePicker()
				if myTurnNow() then
					commit(from, to, promo[1] :: string, false)
				end
			end)
		end
		Motion.pop(card, 0.8, 0.18)
	end

	-- A chosen destination: play it, or keep it for later.
	local function choose(from: number, to: number, dragged: boolean)
		if myTurnNow() then
			local last = if white then to > 56 else to <= 8
			if math.abs(board[from]) == 1 and last then
				pickPromotion(from, to)
				return
			end
			commit(from, to, nil, dragged)
		elseif waiting() then
			premove = { from = from, to = to }
			selected = nil
			Sound.play("tap")
			refresh()
		end
	end

	-- Input -----------------------------------------------------------------------

	local function down(square: number, input: InputObject)
		if press or picking or not (myTurnNow() or waiting()) then
			return
		end
		if premove and (square == premove.from or square == premove.to) then
			premove = nil
			deselect()
			return
		end
		if
			mine(board[square])
			and not (
				selected
				and selected ~= square
				and not myTurnNow()
				and table.find(targets(selected), square)
			)
		then
			local again = selected == square
			selected = square
			press =
				{ input = input, square = square, start = input.Position, dragging = false, again = again }
			Sound.play("tap")
			refresh()
		elseif selected and table.find(targets(selected), square) then
			choose(selected, square, false)
		else
			deselect()
		end
	end

	local function held(input: InputObject): Press?
		local now = press
		if not now then
			return nil
		end
		if now.input.UserInputType == Enum.UserInputType.Touch then
			return if input == now.input then now else nil
		end
		local kind = input.UserInputType
		return if kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.MouseButton1
			then now
			else nil
	end

	local function drop()
		local now = press
		press = nil
		if now and now.dragging then
			local piece = pieces[now.square]
			if piece then
				piece.frame.ZIndex = 1
				piece.frame.Position = spot(now.square)
				piece.scale.Scale = 1
			end
		end
	end

	for square = 1, 64 do
		local file, rank = (square - 1) % 8, (square - 1) // 8
		local button: TextButton = Kit.new("TextButton", {
			Name = Board.name(square),
			Position = UDim2.fromScale(cell(square) / 8, select(2, cell(square)) / 8),
			Size = UDim2.fromScale(1 / 8, 1 / 8),
			Theme = { BackgroundColor3 = "well" },
			Parent = under,
		})
		squares[square] = button
		button.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				down(square, input)
			elseif kind == Enum.UserInputType.MouseMovement and hover ~= square then
				hover = square
				refresh()
			end
		end)
		button.MouseLeave:Connect(function()
			if hover == square then
				hover = nil
				refresh()
			end
		end)
		-- Coordinates along the left and bottom edges.
		local column, row = cell(square)
		local function label(text: string, x: number, y: number)
			Kit.text(text, 9, {
				AnchorPoint = Vector2.new(x, y),
				Position = UDim2.new(x, if x == 0 then 2 else -2, y, 0),
				Size = UDim2.fromOffset(10, 11),
				TextXAlignment = if x == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
				ZIndex = 2,
				Theme = { TextColor3 = "text" },
				TextTransparency = 0.35,
				Parent = button,
			})
		end
		if column == 0 then
			label(tostring(rank + 1), 0, 0)
		end
		if row == 7 then
			label(string.sub("abcdefgh", file + 1, file + 1), 1, 1)
		end
	end

	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		local now = held(input)
		if not now then
			return
		end
		local piece = pieces[now.square]
		if not piece then
			return
		end
		if not now.dragging then
			if (input.Position - now.start).Magnitude < DRAG_START then
				return
			end
			now.dragging = true
			piece.frame.ZIndex = 5
			-- Bigger under a finger, so it can still be seen.
			piece.scale.Scale = if now.input.UserInputType == Enum.UserInputType.Touch then 1.6 else 1.15
		end
		local at, size = base.AbsolutePosition, base.AbsoluteSize
		piece.frame.Position =
			UDim2.fromScale((input.Position.X - at.X) / size.X, (input.Position.Y - at.Y) / size.Y)
		local below = squareAt(input.Position)
		if below ~= hover then
			hover = below
			refresh()
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		local now = held(input)
		if not now then
			return
		end
		local dragged = now.dragging
		drop()
		hover = nil
		if not dragged then
			if now.again then
				selected = nil
			end
			refresh()
			return
		end
		local to = squareAt(input.Position)
		if to and to ~= now.square and table.find(targets(now.square), to) then
			choose(now.square, to, true)
		else
			refresh()
		end
	end))

	-- Layout and theme --------------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		-- With room at the sides the taken pieces stand there, and the board takes
		-- the whole height.
		beside = size.X >= size.Y + 2 * BESIDE
		local keep = if beside then 0 else 2 * (STRIP + GAP)
		local side = math.floor(math.min(size.X, size.Y - keep) / 8) * 8
		if side <= 0 then
			return
		end
		squarePixels = side / 8
		stack.Size = UDim2.fromOffset(side, side + keep)
		base.Position = UDim2.fromOffset(0, keep / 2)
		for by, frame in strips do
			local mine = by == seat
			if beside then
				frame.Position = UDim2.new(1, 8, if mine then 1 else 0, if mine then -STRIP else 0)
				frame.Size = UDim2.fromOffset(BESIDE - 8, STRIP)
			else
				frame.Position = UDim2.new(0, 0, if mine then 1 else 0, if mine then -STRIP else 0)
				frame.Size = UDim2.new(1, 0, 0, STRIP)
			end
		end
		base.Size = UDim2.fromOffset(side, side)
		for _, piece in pieces do
			piece.resize(squarePixels)
		end
		refresh()
	end

	-- Both tones are mixed from the grey underneath, differently in each theme.
	local painted = ""
	local function paint()
		if painted == Theme.name then
			return
		end
		painted = Theme.name
		local light, dark = 0.04, 0.44
		if painted == "dark" then
			light, dark = 0.78, 0.38
		end
		for square, button in squares do
			local isLight = ((square - 1) % 8 + (square - 1) // 8) % 2 == 1
			button.BackgroundTransparency = if isLight then light else dark
		end
		for _, piece in pieces do
			piece.paint()
		end
		for _, list in shownTaken do
			for _, piece in list do
				piece.paint()
			end
		end
	end

	redraw()
	paint()
	layout()
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	maid:add(base:GetPropertyChangedSignal("BackgroundColor3"):Connect(paint))

	local function matches(): boolean
		for square = 1, 64 do
			if board[square] ~= current.board[square] then
				return false
			end
		end
		return true
	end

	local function update(state: any, events: { Types.Event })
		current = state
		local finished = false
		for _, event in events do
			if event.kind == "resync" then
				predicted, premove, selected = nil, nil, nil
				closePicker()
				drop()
				redraw()
			elseif event.kind == "move" then
				if event.seat == seat and predicted then
					predicted = nil
				else
					drop()
					animate(event, false)
					-- A piece picked for a premove may just have been taken.
					local picked = selected
					if picked and not mine(board[picked]) then
						selected = nil
					end
					Motion.wait(GLIDE)
				end
				if event.check then
					Sound.play("bad")
				end
			elseif event.kind == "over" then
				finished = true
			end
		end
		if not predicted and not matches() then
			redraw()
		end
		if finished then
			predicted, premove, selected = nil, nil, nil
			closePicker()
			local king = current.check
			if king ~= 0 and pieces[king] then
				refresh()
				Motion.pulse(pieces[king].frame, 2, 1.2)
			end
			Motion.wait(0.9)
		end
		refresh()
	end

	local function playPremove()
		local planned = premove
		if not planned or not myTurnNow() then
			return
		end
		premove = nil
		local moves = Board.legal(position())
		for _, move in moves do
			if Board.from(move) == planned.from and Board.to(move) == planned.to then
				commit(planned.from, planned.to, if Board.promo(move) > 0 then "q" else nil, false)
				return
			end
		end
		refresh()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			myTurn = value
			generation += 1
			if value and premove then
				local mineNow = generation
				-- A beat, so the move that was just made is seen first.
				task.delay(0.15, function()
					if alive and mineNow == generation then
						playPremove()
					end
				end)
			end
			refresh()
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return View
