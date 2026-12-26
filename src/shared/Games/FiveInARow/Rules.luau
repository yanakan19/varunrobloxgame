--!strict
-- Five in a Row on the points of a 13 by 13 grid. Five or more wins.
-- Opening, to take the edge off moving first: the second player's first turn is
-- two stones.
-- Action: { cell = 1..169 }, numbered (row - 1) * 13 + column with row 1 at the top.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type State = {
	board: string, -- one character a point: ".", "1" or "2"
	turn: number,
	last: number, -- cell of the latest stone, 0 before the first
	lines: { { number } }, -- winning lines, each in board order
	winner: number,
	done: boolean,
}

local SIZE = 13
local CELLS = SIZE * SIZE
local DIRECTIONS = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }

local Rules = { turnSeconds = 30, SIZE = SIZE, CELLS = CELLS }

function Rules.new(_seed: number, first: number): State
	return {
		board = string.rep(".", CELLS),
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

-- 0 for an empty point, otherwise the seat.
function Rules.at(board: string, cell: number): number
	local byte = string.byte(board, cell)
	return if byte == 46 then 0 else byte - 48
end

function Rules.place(board: string, cell: number, seat: number): string
	return string.sub(board, 1, cell - 1) .. tostring(seat) .. string.sub(board, cell + 1)
end

function Rules.open(board: string, cell: number): boolean
	return Rules.at(board, cell) == 0
end

-- Does whoever placed the latest stone go again? Only after the second stone of
-- the game, which makes the second player's first turn two stones.
function Rules.again(board: string): boolean
	local _, empty = string.gsub(board, "%.", "")
	return CELLS - empty == 2
end

-- Every line of five or more that runs through `cell`.
function Rules.linesThrough(board: string, cell: number): { { number } }
	local seat = Rules.at(board, cell)
	local column, row = (cell - 1) % SIZE + 1, (cell - 1) // SIZE + 1
	local lines: { { number } } = {}
	for _, direction in DIRECTIONS do
		local dc, dr = direction[1], direction[2]
		local line = { cell }
		for _, sign in { -1, 1 } do
			local c, r = column + dc * sign, row + dr * sign
			while c >= 1 and c <= SIZE and r >= 1 and r <= SIZE do
				local other = (r - 1) * SIZE + c
				if Rules.at(board, other) ~= seat then
					break
				end
				table.insert(line, if sign == 1 then #line + 1 else 1, other)
				c, r = c + dc * sign, r + dr * sign
			end
		end
		if #line >= 5 then
			table.insert(lines, line)
		end
	end
	return lines
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local cell = (action :: any).cell
	return Check.int(cell, 1, CELLS) and Rules.open(state.board, cell)
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local cell: number = action.cell
	state.board = Rules.place(state.board, cell, seat)
	state.last = cell
	-- The pause covers the stone landing, so it doesn't eat the next player's time.
	local events: { Types.Event } = { { kind = "place", seat = seat, cell = cell, pause = 0.25 } }

	local lines = Rules.linesThrough(state.board, cell)
	if #lines > 0 then
		state.lines = lines
		state.winner = seat
		state.done = true
		table.insert(events, { kind = "win", seat = seat, lines = lines } :: Types.Event)
	elseif not string.find(state.board, ".", 1, true) then
		state.done = true
		table.insert(events, { kind = "draw" } :: Types.Event)
	else
		state.turn = if Rules.again(state.board) then seat else 3 - seat
	end
	return events
end

-- A point beside the stones already down, chosen from the position so every device agrees.
function Rules.timeout(state: State, _seat: number): any
	local board = state.board
	local hash = 0
	for cell = 1, CELLS do
		hash = (hash * 31 + string.byte(board, cell)) % 1000003
	end
	local near: { number }, open: { number } = {}, {}
	for cell = 1, CELLS do
		if Rules.open(board, cell) then
			table.insert(open, cell)
			local column, row = (cell - 1) % SIZE, (cell - 1) // SIZE
			local beside = false
			for r = math.max(0, row - 1), math.min(SIZE - 1, row + 1) do
				for c = math.max(0, column - 1), math.min(SIZE - 1, column + 1) do
					beside = beside or Rules.at(board, r * SIZE + c + 1) ~= 0
				end
			end
			if beside then
				table.insert(near, cell)
			end
		end
	end
	if state.last == 0 then
		return { cell = (CELLS + 1) // 2 }
	end
	return { cell = Rng.new(hash):pick(if #near > 0 then near else open) }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	return { winner = state.winner, reason = if state.winner == 0 then "full" else "five" }
end

function Rules.view(state: State, _seat: number): any
	return {
		board = state.board,
		turn = state.turn,
		last = state.last,
		lines = state.lines,
		winner = state.winner,
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3, 5 }, usual = 1 })
