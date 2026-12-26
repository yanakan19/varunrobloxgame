--!strict
-- Ultimate Tic-Tac-Toe: nine small boards in a 3x3 grid. The square you pick
-- names the small board your opponent must play in; if that one is won or full
-- they may play in any open board. Three small boards in a line win, otherwise
-- the most small boards once all nine are finished.
-- Action: { cell = 1..81 }, cell = (board - 1) * 9 + square, both left to right,
-- top to bottom.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type State = {
	cells: { number }, -- 81: 0 empty, otherwise the seat
	boards: { number }, -- 9: 0 open, the seat that won it, or DRAWN
	forced: number, -- the board to play in, 0 for any open one
	turn: number,
	last: number, -- the last cell played, 0 for none
	line: { number }, -- the winning three boards, empty until there are any
	winner: number,
	done: boolean,
	seed: number,
}

local DRAWN = 3

local Rules = { turnSeconds = 25, DRAWN = DRAWN }

local LINES = {
	{ 1, 2, 3 },
	{ 4, 5, 6 },
	{ 7, 8, 9 },
	{ 1, 4, 7 },
	{ 2, 5, 8 },
	{ 3, 6, 9 },
	{ 1, 5, 9 },
	{ 3, 5, 7 },
}
Rules.LINES = LINES

function Rules.cell(board: number, square: number): number
	return (board - 1) * 9 + square
end

-- The board and the square within it.
function Rules.split(cell: number): (number, number)
	return (cell - 1) // 9 + 1, (cell - 1) % 9 + 1
end

function Rules.new(seed: number, first: number, _options: Types.Options?): State
	return {
		cells = table.create(81, 0),
		boards = table.create(9, 0),
		forced = 0,
		turn = first,
		last = 0,
		line = {},
		winner = 0,
		done = false,
		seed = seed,
	}
end

function Rules.turn(state: State): number
	return state.turn
end

-- Whether `cell` may be played now, whoever's turn it is.
function Rules.open(state: State, cell: number): boolean
	local board = (cell - 1) // 9 + 1
	return not state.done
		and state.cells[cell] == 0
		and state.boards[board] == 0
		and (state.forced == 0 or state.forced == board)
end

function Rules.moves(state: State): { number }
	local out = {}
	local from, to = 1, 81
	if state.forced ~= 0 then
		from, to = Rules.cell(state.forced, 1), Rules.cell(state.forced, 9)
	end
	for cell = from, to do
		if Rules.open(state, cell) then
			table.insert(out, cell)
		end
	end
	return out
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local cell = (action :: any).cell
	return Check.int(cell, 1, 81) and Rules.open(state, cell)
end

local function lineOf(marks: { number }, seat: number): { number }?
	for _, line in LINES do
		if marks[line[1]] == seat and marks[line[2]] == seat and marks[line[3]] == seat then
			return line
		end
	end
	return nil
end

-- How many small boards a seat has won.
function Rules.count(boards: { number }, seat: number): number
	local n = 0
	for _, owner in boards do
		if owner == seat then
			n += 1
		end
	end
	return n
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local cell: number = action.cell
	local board, square = Rules.split(cell)
	state.cells[cell] = seat
	state.last = cell
	local events: { Types.Event } = { { kind = "place", seat = seat, cell = cell, pause = 0.3 } }

	local small = table.create(9, 0)
	for i = 1, 9 do
		small[i] = state.cells[Rules.cell(board, i)]
	end
	local taken = if lineOf(small, seat) then seat elseif not table.find(small, 0) then DRAWN else 0
	if taken ~= 0 then
		state.boards[board] = taken
		local won: any =
			{ kind = "board", board = board, seat = if taken == DRAWN then 0 else taken, pause = 0.4 }
		table.insert(events, won)
		local line = if taken == seat then lineOf(state.boards, seat) else nil
		if line or not table.find(state.boards, 0) then
			local a, b = Rules.count(state.boards, 1), Rules.count(state.boards, 2)
			state.winner = if line then seat elseif a == b then 0 elseif a > b then 1 else 2
			state.line = if line then table.clone(line) else {}
			state.done = true
			state.forced = 0
			table.insert(events, { kind = "over", seat = state.winner, pause = 0.8 } :: any)
			return events
		end
	end
	state.forced = if state.boards[square] == 0 then square else 0
	state.turn = 3 - seat
	return events
end

-- Out of time: a random legal square, the same wherever it is worked out.
function Rules.timeout(state: State, _seat: number): any
	local moves = Rules.moves(state)
	if #moves == 0 then
		return nil
	end
	local played = 0
	for _, mark in state.cells do
		if mark ~= 0 then
			played += 1
		end
	end
	return { cell = Rng.new(state.seed + played * 7919):pick(moves) }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	return {
		winner = state.winner,
		reason = if #state.line > 0 then "line" else "boards",
		score = { Rules.count(state.boards, 1), Rules.count(state.boards, 2) },
	}
end

function Rules.view(state: State, _seat: number): any
	return {
		cells = state.cells,
		boards = state.boards,
		forced = state.forced,
		turn = state.turn,
		last = state.last,
		line = state.line,
		done = state.done,
		score = { Rules.count(state.boards, 1), Rules.count(state.boards, 2) },
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
