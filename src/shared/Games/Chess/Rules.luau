--!strict
-- Chess. The seat that moves first plays white.
-- Action: { from = 1..64, to = 1..64, promo = "q"|"r"|"b"|"n"? }  (a1 = 1, h8 = 64)
-- `promo` is required when a pawn reaches the last rank and refused otherwise.
local Check = require("../../Check")
local Types = require("../../Types")
local Board = require("./Board")
local Search = require("./Search")

export type State = {
	board: { number },
	white: number, -- which seat
	turn: number,
	castle: number,
	ep: number,
	half: number,
	keys: { number }, -- earlier positions that could still come back
	last: { from: number, to: number }?,
	captured: { { number } }, -- by seat: kinds of piece that seat has taken
	done: boolean,
	winner: number,
	reason: string,
}

local PROMOS = { n = 2, b = 3, r = 4, q = 5 }
local LETTERS: { [number]: string } = { [2] = "n", [3] = "b", [4] = "r", [5] = "q" }

local Rules = { turnSeconds = 60 }

function Rules.position(state: State): Board.Position
	local side = if state.turn == state.white then 1 else -1
	return Board.new(state.board, side, state.castle, state.ep, state.half)
end

function Rules.new(_seed: number, first: number): State
	local pos = Board.fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
	return {
		board = pos.b,
		white = first,
		turn = first,
		castle = pos.castle,
		ep = 0,
		half = 0,
		keys = {},
		captured = { {}, {} },
		done = false,
		winner = 0,
		reason = "",
	}
end

function Rules.turn(state: State): number
	return state.turn
end

-- The engine's number for an action that is legal now, else nil.
local function find(state: State, action: any): number?
	if not Check.int(action.from, 1, 64) or not Check.int(action.to, 1, 64) then
		return nil
	end
	local promo = 0
	if action.promo ~= nil then
		if not Check.text(action.promo, 1) or not (PROMOS :: any)[action.promo] then
			return nil
		end
		promo = (PROMOS :: any)[action.promo]
	end
	local move = Board.move(action.from, action.to, promo)
	return if table.find(Board.legal(Rules.position(state)), move) then move else nil
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	return find(state, action) ~= nil
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local move = find(state, action) :: number
	local pos = Rules.position(state)
	local before = pos.key
	local from, to, promo = Board.from(move), Board.to(move), Board.promo(move)
	local piece = math.abs(pos.b[from])
	Board.make(pos, move)
	local taken, takenAt = math.abs(pos.undo[pos.ply][7]), pos.undo[pos.ply][8]

	state.board = table.clone(pos.b)
	state.castle, state.ep, state.half = pos.castle, pos.ep, pos.half
	state.turn = 3 - seat
	state.last = { from = from, to = to }
	-- After a capture or pawn move no earlier position can come back.
	if pos.half == 0 then
		table.clear(state.keys)
	else
		table.insert(state.keys, before)
	end

	local event: Types.Event = { kind = "move", seat = seat, from = from, to = to, piece = piece }
	if taken ~= 0 then
		table.insert(state.captured[seat], taken)
		event.taken, event.takenAt = taken, takenAt
	end
	if promo > 0 then
		event.promo = LETTERS[promo]
	end
	if piece == 6 and math.abs(to - from) == 2 then
		event.rookFrom = if to > from then from + 3 else from - 4
		event.rookTo = (from + to) // 2
	end
	local check = Board.inCheck(pos)
	event.check = check

	local repeats = 0
	for _, key in state.keys do
		repeats += if key == pos.key then 1 else 0
	end
	local reason: string? = nil
	if #Board.legal(pos) == 0 then
		reason = if check then "checkmate" else "stalemate"
		state.winner = if check then seat else 0
	elseif Board.deadDraw(pos) then
		reason = "not enough pieces"
	elseif repeats >= 2 then
		reason = "repetition"
	elseif state.half >= 100 then
		reason = "fifty moves"
	end
	if reason then
		state.done, state.reason = true, reason
		-- Time for the mate to be seen before the result covers it.
		event.pause = 1
		return { event, { kind = "over", seat = state.winner, reason = reason } }
	end
	return { event }
end

-- A quick, sensible move for a player whose time ran out.
function Rules.timeout(state: State, _seat: number): any
	local move = Search.best(Rules.position(state), { depth = 2, nodes = 3000, history = state.keys })
	local promo = Board.promo(move)
	return { from = Board.from(move), to = Board.to(move), promo = LETTERS[promo] }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	return { winner = state.winner, reason = state.reason }
end

function Rules.view(state: State, _seat: number): any
	local pos = Rules.position(state)
	return {
		board = state.board,
		white = state.white,
		turn = state.turn,
		castle = state.castle,
		ep = state.ep,
		last = state.last,
		check = if Board.inCheck(pos) then (if pos.side > 0 then pos.wk else pos.bk) else 0,
		captured = state.captured,
		done = state.done,
	}
end

return Rules
