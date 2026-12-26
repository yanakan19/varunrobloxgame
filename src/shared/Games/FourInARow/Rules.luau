--!strict
-- Four in a Row, 7 wide and 6 high. One game decides the match.
-- Action: { column = 1..7 }  (left to right)
-- Cells are numbered (row - 1) * 7 + column, with row 1 at the bottom.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type State = {
	cells: { number }, -- 0 empty, otherwise the seat
	turn: number,
	last: number, -- cell of the latest disc, 0 before the first
	lines: { { number } }, -- winning lines, each in board order
	winner: number, -- 0 until someone connects four
	done: boolean,
}

local COLUMNS, ROWS = 7, 6
-- column step, row step
local DIRECTIONS = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }

local Rules = { turnSeconds = 30, COLUMNS = COLUMNS, ROWS = ROWS }

function Rules.new(_seed: number, first: number): State
	return {
		cells = table.create(COLUMNS * ROWS, 0),
		turn = first,
		last = 0,
		lines = {},
		winner = 0,
		done = false,
	}
end

function Rules.turn(state: State): number
	return state.turn
end

-- The row a disc dropped in `column` would land on, or nil if the column is full.
function Rules.landing(cells: { number }, column: number): number?
	for row = 1, ROWS do
		if cells[(row - 1) * COLUMNS + column] == 0 then
			return row
		end
	end
	return nil
end

-- Every line of four or more that runs through `cell`.
function Rules.linesThrough(cells: { number }, cell: number): { { number } }
	local seat = cells[cell]
	local column, row = (cell - 1) % COLUMNS + 1, (cell - 1) // COLUMNS + 1
	local lines: { { number } } = {}
	for _, direction in DIRECTIONS do
		local dc, dr = direction[1], direction[2]
		local line = { cell }
		for _, sign in { -1, 1 } do
			local c, r = column + dc * sign, row + dr * sign
			while c >= 1 and c <= COLUMNS and r >= 1 and r <= ROWS do
				local other = (r - 1) * COLUMNS + c
				if cells[other] ~= seat then
					break
				end
				table.insert(line, if sign == 1 then #line + 1 else 1, other)
				c, r = c + dc * sign, r + dr * sign
			end
		end
		if #line >= 4 then
			table.insert(lines, line)
		end
	end
	return lines
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local column = (action :: any).column
	return Check.int(column, 1, COLUMNS) and Rules.landing(state.cells, column) ~= nil
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local column: number = action.column
	local row = Rules.landing(state.cells, column) :: number
	local cell = (row - 1) * COLUMNS + column
	state.cells[cell] = seat
	state.last = cell
	-- The pause covers the fall, so it doesn't eat the next player's time.
	local events: { Types.Event } =
		{ { kind = "drop", seat = seat, column = column, row = row, cell = cell, pause = 0.5 } }

	local lines = Rules.linesThrough(state.cells, cell)
	if #lines > 0 then
		state.lines = lines
		state.winner = seat
		state.done = true
		table.insert(events, { kind = "win", seat = seat, lines = lines } :: Types.Event)
	elseif not table.find(state.cells, 0) then
		state.done = true
		table.insert(events, { kind = "draw" } :: Types.Event)
	else
		state.turn = 3 - seat
	end
	return events
end

-- Any legal column, chosen from the position so every device agrees.
function Rules.timeout(state: State, _seat: number): any
	local hash = 0
	for cell, seat in state.cells do
		hash = (hash * 31 + cell * seat) % 1000003
	end
	local open: { number } = {}
	for column = 1, COLUMNS do
		if Rules.landing(state.cells, column) then
			table.insert(open, column)
		end
	end
	return { column = Rng.new(hash):pick(open) }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	return { winner = state.winner, reason = if state.winner == 0 then "full" else "four" }
end

function Rules.view(state: State, _seat: number): any
	return {
		cells = state.cells,
		turn = state.turn,
		last = state.last,
		lines = state.lines,
		winner = state.winner,
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3, 5 }, usual = 1 })
