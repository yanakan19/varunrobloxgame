--!strict
--!optimize 2
-- The chess position and its move generator, shared by the rules, the CPU and the view.
-- Squares are 1..64: a1 = 1, h1 = 8, h8 = 64. Pieces are 1..6 (pawn, knight, bishop,
-- rook, queen, king), negative for black, 0 for empty. A move is one number:
-- from + to * 128 + promotion * 16384.
local Rng = require("../../Rng")

local Board = {}

Board.PAWN, Board.KNIGHT, Board.BISHOP, Board.ROOK, Board.QUEEN, Board.KING = 1, 2, 3, 4, 5, 6

export type Position = {
	b: { number },
	side: number, -- 1 white, -1 black
	castle: number, -- bits: 1 white short, 2 white long, 4 black short, 8 black long
	ep: number, -- square a pawn may capture onto, only when one can; else 0
	half: number, -- half moves since a capture or pawn move
	key: number,
	wk: number,
	bk: number,
	ply: number,
	undo: { { number } },
}

local KNIGHT: { { number } } = {}
local KING: { { number } } = {}
local RAYS: { { { number } } } = {} -- 1..4 straight, 5..8 diagonal
do
	local function on(file: number, rank: number): boolean
		return file >= 0 and file < 8 and rank >= 0 and rank < 8
	end
	local jumps = { { 1, 2 }, { 2, 1 }, { 2, -1 }, { 1, -2 }, { -1, -2 }, { -2, -1 }, { -2, 1 }, { -1, 2 } }
	local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }
	for square = 1, 64 do
		local file, rank = (square - 1) % 8, (square - 1) // 8
		KNIGHT[square], KING[square], RAYS[square] = {}, {}, {}
		for _, jump in jumps do
			if on(file + jump[1], rank + jump[2]) then
				table.insert(KNIGHT[square], square + jump[1] + jump[2] * 8)
			end
		end
		for i, dir in dirs do
			local ray = {}
			local f, r = file + dir[1], rank + dir[2]
			while on(f, r) do
				table.insert(ray, r * 8 + f + 1)
				f += dir[1]
				r += dir[2]
			end
			RAYS[square][i] = ray
			if ray[1] then
				table.insert(KING[square], ray[1])
			end
		end
	end
end
Board.KNIGHT_TARGETS = KNIGHT
Board.KING_TARGETS = KING
Board.RAYS = RAYS

-- Random numbers that fingerprint a position, the same on every device.
local ZPIECE: { { number } } = {}
local ZCASTLE: { number } = {}
local ZEP: { number } = {}
local ZSIDE: number
do
	local rng = Rng.new(72811)
	local function draw(): number
		return math.floor(rng:float() * 4294967296)
	end
	for piece = -6, 6 do
		ZPIECE[piece] = {}
		for square = 1, 64 do
			ZPIECE[piece][square] = if piece == 0 then 0 else draw()
		end
	end
	for rights = 0, 15 do
		ZCASTLE[rights] = draw()
	end
	for file = 1, 8 do
		ZEP[file] = draw()
	end
	ZSIDE = draw()
end

-- Castling rights that survive a move touching each square.
local KEEP: { number } = table.create(64, 15)
KEEP[1], KEEP[8], KEEP[5] = 15 - 2, 15 - 1, 15 - 3
KEEP[57], KEEP[64], KEEP[61] = 15 - 8, 15 - 4, 15 - 12

local function hash(pos: Position): number
	local key = ZCASTLE[pos.castle]
	for square = 1, 64 do
		if pos.b[square] ~= 0 then
			key = bit32.bxor(key, ZPIECE[pos.b[square]][square])
		end
	end
	if pos.ep ~= 0 then
		key = bit32.bxor(key, ZEP[(pos.ep - 1) % 8 + 1])
	end
	if pos.side < 0 then
		key = bit32.bxor(key, ZSIDE)
	end
	return key
end

-- Copies `board`.
function Board.new(board: { number }, side: number, castle: number, ep: number, half: number): Position
	local b = table.clone(board)
	local pos: Position = {
		b = b,
		side = side,
		castle = castle,
		ep = ep,
		half = half,
		key = 0,
		wk = table.find(b, 6) or 0,
		bk = table.find(b, -6) or 0,
		ply = 0,
		undo = {},
	}
	pos.key = hash(pos)
	return pos
end

local LETTERS = { p = 1, n = 2, b = 3, r = 4, q = 5, k = 6 }

-- From Forsyth-Edwards notation, for tests and the opening position.
function Board.fen(fen: string): Position
	local parts = string.split(fen, " ")
	local b: { number } = table.create(64, 0)
	local rank, file = 7, 0
	for char in string.gmatch(parts[1], ".") do
		if char == "/" then
			rank, file = rank - 1, 0
		elseif tonumber(char) then
			file += tonumber(char) :: number
		else
			local piece = (LETTERS :: any)[string.lower(char)]
			b[rank * 8 + file + 1] = if char == string.lower(char) then -piece else piece
			file += 1
		end
	end
	local castle = 0
	for i, letter in { "K", "Q", "k", "q" } do
		if parts[3] and string.find(parts[3], letter, 1, true) then
			castle += 2 ^ (i - 1)
		end
	end
	local ep = 0
	if parts[4] and parts[4] ~= "-" then
		ep = Board.square(parts[4])
	end
	return Board.new(b, if parts[2] == "b" then -1 else 1, castle, ep, tonumber(parts[5]) or 0)
end

-- "e4" -> 29
function Board.square(name: string): number
	return (string.byte(name, 2) - string.byte("1")) * 8 + string.byte(name, 1) - string.byte("a") + 1
end

function Board.name(square: number): string
	return string.char(string.byte("a") + (square - 1) % 8) .. tostring((square - 1) // 8 + 1)
end

function Board.move(from: number, to: number, promo: number?): number
	return from + to * 128 + (promo or 0) * 16384
end

function Board.from(move: number): number
	return move % 128
end

function Board.to(move: number): number
	return move // 128 % 128
end

function Board.promo(move: number): number
	return move // 16384
end

-- Is `square` attacked by the side `by`?
function Board.attacked(pos: Position, square: number, by: number): boolean
	local b = pos.b
	local file = (square - 1) % 8
	-- A pawn attacks from one rank behind, seen from its own side.
	local behind = square - by * 8
	if behind >= 1 and behind <= 64 then
		if file > 0 and b[behind - 1] == by then
			return true
		end
		if file < 7 and b[behind + 1] == by then
			return true
		end
	end
	local knight, king = 2 * by, 6 * by
	for _, s in KNIGHT[square] do
		if b[s] == knight then
			return true
		end
	end
	for _, s in KING[square] do
		if b[s] == king then
			return true
		end
	end
	local rays = RAYS[square]
	local rook, bishop, queen = 4 * by, 3 * by, 5 * by
	for i = 1, 8 do
		local slider = if i <= 4 then rook else bishop
		for _, s in rays[i] do
			local piece = b[s]
			if piece ~= 0 then
				if piece == slider or piece == queen then
					return true
				end
				break
			end
		end
	end
	return false
end

function Board.inCheck(pos: Position): boolean
	return Board.attacked(pos, if pos.side > 0 then pos.wk else pos.bk, -pos.side)
end

-- Moves that obey how pieces move but may leave the king attacked. Fills `out`
-- and returns how many. `loud` keeps only captures and queen promotions.
function Board.generate(pos: Position, out: { number }, loud: boolean?): number
	local b, side = pos.b, pos.side
	local n = 0
	local function add(move: number)
		n += 1
		out[n] = move
	end
	for from = 1, 64 do
		local piece = b[from] * side
		if piece <= 0 then
			continue
		end
		if piece == 1 then
			local file = (from - 1) % 8
			local ahead = from + 8 * side
			local last = if side > 0 then ahead > 56 else ahead <= 8
			local function push(to: number)
				local move = from + to * 128
				if not last then
					add(move)
				elseif loud then
					add(move + 5 * 16384)
				else
					for promo = 5, 2, -1 do
						add(move + promo * 16384)
					end
				end
			end
			if b[ahead] == 0 then
				if last or not loud then
					push(ahead)
				end
				local start = if side > 0 then from <= 16 else from > 48
				if not loud and start and b[ahead + 8 * side] == 0 then
					add(from + (ahead + 8 * side) * 128)
				end
			end
			if file > 0 and (b[ahead - 1] * side < 0 or ahead - 1 == pos.ep) then
				push(ahead - 1)
			end
			if file < 7 and (b[ahead + 1] * side < 0 or ahead + 1 == pos.ep) then
				push(ahead + 1)
			end
		elseif piece == 2 or piece == 6 then
			for _, to in if piece == 2 then KNIGHT[from] else KING[from] do
				local there = b[to] * side
				if there < 0 or (there == 0 and not loud) then
					add(from + to * 128)
				end
			end
		else
			local rays = RAYS[from]
			for i = if piece == 3 then 5 else 1, if piece == 4 then 4 else 8 do
				for _, to in rays[i] do
					local there = b[to] * side
					if there == 0 then
						if not loud then
							add(from + to * 128)
						end
					else
						if there < 0 then
							add(from + to * 128)
						end
						break
					end
				end
			end
		end
	end

	if not loud then
		local home = if side > 0 then 5 else 61
		local rights = if side > 0 then pos.castle % 4 else pos.castle // 4
		if rights ~= 0 and b[home] == 6 * side and not Board.attacked(pos, home, -side) then
			-- The square landed on is checked with every other move.
			if
				rights % 2 == 1
				and b[home + 1] == 0
				and b[home + 2] == 0
				and b[home + 3] == 4 * side
				and not Board.attacked(pos, home + 1, -side)
			then
				add(home + (home + 2) * 128)
			end
			if
				rights >= 2
				and b[home - 1] == 0
				and b[home - 2] == 0
				and b[home - 3] == 0
				and b[home - 4] == 4 * side
				and not Board.attacked(pos, home - 1, -side)
			then
				add(home + (home - 2) * 128)
			end
		end
	end
	return n
end

local function record(pos: Position): { number }
	pos.ply += 1
	local u = pos.undo[pos.ply]
	if not u then
		u = table.create(8, 0)
		pos.undo[pos.ply] = u
	end
	u[1], u[2], u[3], u[4] = pos.castle, pos.ep, pos.half, pos.key
	return u
end

-- Plays a pseudo-legal move. False (and already taken back) if it leaves the king attacked.
function Board.make(pos: Position, move: number): boolean
	local b, side = pos.b, pos.side
	local from, to, promo = move % 128, move // 128 % 128, move // 16384
	local piece, taken = b[from], b[to]
	local takenAt = to
	local u = record(pos)
	local key = pos.key
	if pos.ep ~= 0 then
		key = bit32.bxor(key, ZEP[(pos.ep - 1) % 8 + 1])
		if to == pos.ep and piece == side then
			takenAt = to - 8 * side
			taken = b[takenAt]
			b[takenAt] = 0
		end
	end
	u[5], u[6], u[7], u[8] = move, piece, taken, takenAt

	local placed = if promo > 0 then promo * side else piece
	b[from] = 0
	b[to] = placed
	key = bit32.bxor(key, ZPIECE[piece][from], ZPIECE[placed][to], ZPIECE[taken][takenAt], ZSIDE)

	local ep = 0
	local half = pos.half + 1
	if piece == side then
		half = 0
		if to - from == 16 * side then
			local file = (to - 1) % 8
			if (file > 0 and b[to - 1] == -side) or (file < 7 and b[to + 1] == -side) then
				ep = from + 8 * side
				key = bit32.bxor(key, ZEP[(ep - 1) % 8 + 1])
			end
		end
	elseif piece == 6 * side then
		if side > 0 then
			pos.wk = to
		else
			pos.bk = to
		end
		if to - from == 2 or from - to == 2 then
			local rookFrom = if to > from then from + 3 else from - 4
			local rookTo = (from + to) // 2
			local rook = b[rookFrom]
			b[rookFrom] = 0
			b[rookTo] = rook
			key = bit32.bxor(key, ZPIECE[rook][rookFrom], ZPIECE[rook][rookTo])
		end
	end
	if taken ~= 0 then
		half = 0
	end
	local castle = bit32.band(pos.castle, KEEP[from], KEEP[to])
	if castle ~= pos.castle then
		key = bit32.bxor(key, ZCASTLE[pos.castle], ZCASTLE[castle])
	end
	pos.castle, pos.ep, pos.half, pos.key, pos.side = castle, ep, half, key, -side

	if Board.attacked(pos, if side > 0 then pos.wk else pos.bk, -side) then
		Board.unmake(pos)
		return false
	end
	return true
end

function Board.unmake(pos: Position)
	local u = pos.undo[pos.ply]
	pos.ply -= 1
	local b = pos.b
	local side = -pos.side
	pos.side = side
	pos.castle, pos.ep, pos.half, pos.key = u[1], u[2], u[3], u[4]
	local move, piece, taken, takenAt = u[5], u[6], u[7], u[8]
	local from, to = move % 128, move // 128 % 128
	b[to] = 0
	b[takenAt] = taken
	b[from] = piece
	if piece == 6 * side then
		if side > 0 then
			pos.wk = from
		else
			pos.bk = from
		end
		if to - from == 2 or from - to == 2 then
			local rookFrom = if to > from then from + 3 else from - 4
			local rookTo = (from + to) // 2
			b[rookFrom] = b[rookTo]
			b[rookTo] = 0
		end
	end
end

-- Passes the turn, for the CPU's "what if I did nothing" test. Undo with unmakeNull.
function Board.makeNull(pos: Position)
	record(pos)
	if pos.ep ~= 0 then
		pos.key = bit32.bxor(pos.key, ZEP[(pos.ep - 1) % 8 + 1])
	end
	pos.key = bit32.bxor(pos.key, ZSIDE)
	pos.ep, pos.half, pos.side = 0, 0, -pos.side
end

function Board.unmakeNull(pos: Position)
	local u = pos.undo[pos.ply]
	pos.ply -= 1
	pos.side = -pos.side
	pos.castle, pos.ep, pos.half, pos.key = u[1], u[2], u[3], u[4]
end

function Board.legal(pos: Position): { number }
	local moves: { number } = {}
	local out = {}
	for i = 1, Board.generate(pos, moves) do
		if Board.make(pos, moves[i]) then
			Board.unmake(pos)
			table.insert(out, moves[i])
		end
	end
	return out
end

-- Neither side can ever mate: bare kings, one minor piece, or bishops all on one colour.
function Board.deadDraw(pos: Position): boolean
	local knights, bishops, colours = 0, 0, {}
	for square = 1, 64 do
		local kind = math.abs(pos.b[square])
		if kind == 1 or kind == 4 or kind == 5 then
			return false
		elseif kind == 2 then
			knights += 1
		elseif kind == 3 then
			bishops += 1
			colours[((square - 1) % 8 + (square - 1) // 8) % 2] = true
		end
	end
	if knights + bishops <= 1 then
		return true
	end
	return knights == 0 and not (colours[0] and colours[1])
end

function Board.perft(pos: Position, depth: number): number
	local moves: { number } = {}
	local count = 0
	for i = 1, Board.generate(pos, moves) do
		if Board.make(pos, moves[i]) then
			count += if depth > 1 then Board.perft(pos, depth - 1) else 1
			Board.unmake(pos)
		end
	end
	return count
end

return Board
