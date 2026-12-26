--!strict
-- Dots & Boxes on 5 x 5 boxes (6 x 6 dots). Closing a box earns another turn.
-- Action: { line = 1..60 }
--   1..30  horizontal, six rows of five:  row * 5 + column + 1
--   31..60 vertical, five rows of six:    31 + row * 6 + column
-- Boxes are 1..25 = row * 5 + column + 1. Rows and columns count from 0, top left.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type State = {
	lines: { number }, -- 0 undrawn, otherwise the seat that drew it
	boxes: { number }, -- 0 open, otherwise the owner
	turn: number,
	last: number, -- latest line, 0 before the first
	score: { number },
	done: boolean,
}

local SIZE = 5
local ACROSS = SIZE * (SIZE + 1) -- horizontal lines come first
local LINES = ACROSS * 2
local BOXES = SIZE * SIZE

-- The four lines around each box (top, bottom, left, right) and the boxes beside each line.
local boxLines: { { number } } = {}
local lineBoxes: { { number } } = {}
for line = 1, LINES do
	lineBoxes[line] = {}
end
for box = 1, BOXES do
	local row, column = (box - 1) // SIZE, (box - 1) % SIZE
	local left = ACROSS + 1 + row * (SIZE + 1) + column
	boxLines[box] = { row * SIZE + column + 1, (row + 1) * SIZE + column + 1, left, left + 1 }
	for _, line in boxLines[box] do
		table.insert(lineBoxes[line], box)
	end
end

local Rules = {
	turnSeconds = 20,
	SIZE = SIZE,
	ACROSS = ACROSS,
	LINES = LINES,
	BOXES = BOXES,
	boxLines = boxLines,
	lineBoxes = lineBoxes,
}

function Rules.new(_seed: number, first: number): State
	return {
		lines = table.create(LINES, 0),
		boxes = table.create(BOXES, 0),
		turn = first,
		last = 0,
		score = { 0, 0 },
		done = false,
	}
end

function Rules.turn(state: State): number
	return state.turn
end

-- How many of a box's sides are drawn.
function Rules.sides(lines: { number }, box: number): number
	local count = 0
	for _, line in boxLines[box] do
		if lines[line] ~= 0 then
			count += 1
		end
	end
	return count
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local line = (action :: any).line
	return Check.int(line, 1, LINES) and state.lines[line] == 0
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local line: number = action.line
	state.lines[line] = seat
	state.last = line
	local events: { Types.Event } = { { kind = "line", seat = seat, line = line, pause = 0.25 } }

	local closed: { number } = {}
	for _, box in lineBoxes[line] do
		if Rules.sides(state.lines, box) == 4 then
			state.boxes[box] = seat
			table.insert(closed, box)
		end
	end
	if #closed == 0 then
		state.turn = 3 - seat
		return events
	end
	state.score[seat] += #closed
	state.done = state.score[1] + state.score[2] == BOXES
	table.insert(
		events,
		{ kind = "box", seat = seat, boxes = closed, line = line, pause = 0.2 } :: Types.Event
	)
	return events
end

-- Any undrawn line, chosen from the position so every device agrees.
function Rules.timeout(state: State, _seat: number): any
	local hash, open = 0, {}
	for line, owner in state.lines do
		if owner == 0 then
			table.insert(open, line)
		else
			hash = (hash * 31 + line) % 1000003
		end
	end
	return { line = Rng.new(hash):pick(open) }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.score[1], state.score[2]
	return { winner = if a > b then 1 else 2, reason = "boxes", score = { a, b } }
end

function Rules.view(state: State, _seat: number): any
	return {
		lines = state.lines,
		boxes = state.boxes,
		turn = state.turn,
		last = state.last,
		score = state.score,
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3, 5 }, usual = 1 })
