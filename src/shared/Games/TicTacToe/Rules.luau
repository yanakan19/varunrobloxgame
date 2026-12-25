--!strict
-- Tic-Tac-Toe: first to three rounds (or one, or five), at most 2n + 1 played.
-- Action: { cell = 1..9 }  (left to right, top to bottom)
local Check = require("../../Check")
local Types = require("../../Types")

export type State = {
	cells: { number }, -- 0 empty, otherwise the seat
	turn: number,
	first: number, -- who opened this round
	round: number,
	wins: { number },
	done: boolean,
	target: number, -- rounds needed to win
}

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
local CHOICES = { 1, 3, 5 }

local Rules = { turnSeconds = 20 }

function Rules.new(_seed: number, first: number, options: Types.Options?): State
	local wanted = options and (options :: any).rounds
	return {
		target = if table.find(CHOICES, wanted) then wanted :: number else 3,
		cells = table.create(9, 0),
		turn = first,
		first = first,
		round = 1,
		wins = { 0, 0 },
		done = false,
	}
end

function Rules.turn(state: State): number
	return state.turn
end

-- The winning line if `seat` has one.
function Rules.line(cells: { number }, seat: number): { number }?
	for _, line in LINES do
		if cells[line[1]] == seat and cells[line[2]] == seat and cells[line[3]] == seat then
			return line
		end
	end
	return nil
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local cell = (action :: any).cell
	return Check.int(cell, 1, 9) and state.cells[cell] == 0
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local cell: number = action.cell
	state.cells[cell] = seat
	local events: { Types.Event } = { { kind = "place", seat = seat, cell = cell } }

	local line = Rules.line(state.cells, seat)
	if not line and table.find(state.cells, 0) then
		state.turn = 3 - seat
		return events
	end

	if line then
		state.wins[seat] += 1
	end
	state.done = state.wins[seat] >= state.target or state.round >= 2 * state.target + 1
	events[2] =
		{ kind = "round", seat = if line then seat else 0, line = line, last = state.done, pause = 1.6 }
	if not state.done then
		state.round += 1
		state.first = 3 - state.first
		state.turn = state.first
		state.cells = table.create(9, 0)
	end
	return events
end

function Rules.timeout(state: State, _seat: number): any
	return { cell = table.find(state.cells, 0) }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.wins[1], state.wins[2]
	return { winner = if a == b then 0 elseif a > b then 1 else 2, reason = "rounds", score = { a, b } }
end

function Rules.view(state: State, _seat: number): any
	return {
		cells = state.cells,
		turn = state.turn,
		round = state.round,
		score = state.wins,
		done = state.done,
		series = {
			mode = "firstTo",
			round = state.round,
			total = state.target,
			wins = table.clone(state.wins),
			over = false,
			winner = 0,
		},
	}
end

return Rules
