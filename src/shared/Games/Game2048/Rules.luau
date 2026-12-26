--!strict
-- 2048 as a race: the same start and the same sequence of new tiles for both, each
-- on their own board for two minutes.
-- Action: { dir = 1 up, 2 down, 3 left, 4 right, n = which of my swipes this is }.
-- A swipe that moves nothing is still counted: a client sends its next swipe before
-- it has heard where the last new tile landed, so it cannot always know.
local Rounds = require("../../Rounds")
local Untimed = require("../../Untimed")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type Board = {
	cells: { number }, -- 16, row by row; 0 is empty
	score: number,
	moves: number, -- swipes taken
	draw: number, -- where this board has got to in the sequence of new tiles
	stuck: boolean,
}
export type State = { solo: boolean, over: boolean, boards: { Board }, limit: number?, untimed: any }
export type Step = { from: number, to: number, merge: boolean }
export type Spawn = { at: number, value: number }

local Rules = { duration = 120 }

-- The cells of each row or column, the end being pushed towards first.
local LINES: { { { number } } } = {}
for dir = 1, 4 do
	LINES[dir] = {}
	for line = 0, 3 do
		local cells = {}
		for i = 0, 3 do
			local along = if dir == 2 or dir == 4 then 3 - i else i
			cells[i + 1] = if dir <= 2 then along * 4 + line + 1 else line * 4 + along + 1
		end
		LINES[dir][line + 1] = cells
	end
end

-- One swipe, without the new tile: the board after it, the points it made, whether
-- anything moved, and where each tile went (for the animation).
function Rules.slide(cells: { number }, dir: number): ({ number }, number, boolean, { Step })
	local out = table.create(16, 0)
	local steps: { Step } = {}
	local gained, changed = 0, false
	for _, line in LINES[dir] do
		local filled, open = 0, false -- `open`: the last tile can still take a partner
		for _, from in line do
			local value = cells[from]
			if value == 0 then
				continue
			end
			local merge = open and out[line[filled]] == value
			if merge then
				out[line[filled]] = value * 2
				gained += value * 2
				open = false
			else
				filled += 1
				out[line[filled]] = value
				open = true
			end
			local to = line[filled]
			changed = changed or to ~= from
			table.insert(steps, { from = from, to = to, merge = merge })
		end
	end
	return out, gained, changed, steps
end

function Rules.stuck(cells: { number }): boolean
	for dir = 1, 4 do
		local _, _, changed = Rules.slide(cells, dir)
		if changed then
			return false
		end
	end
	return true
end

-- The next tile of the sequence, put on an empty cell. Always two draws, so both
-- boards stay on the same sequence whatever they look like.
local function spawn(board: Board): Spawn?
	local rng = Rng.new(0)
	rng.s = board.draw
	local where, what = rng:float(), rng:float()
	board.draw = rng.s
	local empty = {}
	for i, value in board.cells do
		if value == 0 then
			table.insert(empty, i)
		end
	end
	if #empty == 0 then
		return nil
	end
	local tile = { at = empty[1 + math.floor(where * #empty)], value = if what < 0.9 then 2 else 4 }
	board.cells[tile.at] = tile.value
	return tile
end

local function newBoard(seed: number): Board
	local rng = Rng.new(seed)
	for _ = 1, 8 do
		rng:float() -- neighbouring seeds start out alike
	end
	local board = { cells = table.create(16, 0), score = 0, moves = 0, draw = rng.s, stuck = false }
	spawn(board)
	spawn(board)
	return board
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	return {
		solo = options ~= nil and options.solo == true,
		over = false,
		boards = { newBoard(seed), newBoard(seed) },
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	local board = state.boards[seat]
	if state.over or (state.solo and seat ~= 1) or board.stuck or now > (state.limit or Rules.duration) then
		return false
	end
	if type(action) ~= "table" then
		return false
	end
	local dir, n = (action :: any).dir, (action :: any).n
	return Check.int(dir, 1, 4) and n == board.moves + 1
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local board = state.boards[seat]
	local cells, gained, changed = Rules.slide(board.cells, action.dir)
	board.moves += 1
	local tile: Spawn? = nil
	if changed then
		board.cells = cells
		board.score += gained
		tile = spawn(board)
		board.stuck = Rules.stuck(board.cells)
	end
	-- only the mover is told where the tile landed: the other is due the same one
	return { { kind = "move", seat = seat, only = seat, dir = action.dir, spawn = tile } }
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.over = true
	return { { kind = "time" } }
end

function Rules.result(state: State): Types.Result?
	local mine, theirs = state.boards[1], state.boards[2]
	local a, b = mine.score, theirs.score
	if state.solo then
		return if state.over or mine.stuck then { winner = 1, reason = "points", score = { a, 0 } } else nil
	end
	if not state.over and not (mine.stuck and theirs.stuck) then
		return nil
	end
	local winner = if a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "points", score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	local score = state.boards[seat].score
	return if score > 0 then score else nil
end

-- Their board stays hidden: it would show tiles of the sequence still to come.
-- Only their biggest tile is told.
function Rules.view(state: State, seat: number): any
	local mine, theirs = state.boards[seat], state.boards[3 - seat]
	local top = 0
	for _, value in theirs.cells do
		top = math.max(top, value)
	end
	return {
		solo = state.solo,
		over = state.over,
		cells = table.clone(mine.cells),
		moves = mine.moves,
		stuck = mine.stuck,
		theirTop = if state.solo then nil else top,
		theirStuck = if state.solo then nil else theirs.stuck,
		score = { state.boards[1].score, state.boards[2].score },
	}
end

local untimed = Untimed.wrap(Rules, {
	over = function(state: State, seat: number)
		return state.boards[seat].stuck
	end,
	-- A swipe that moves nothing gets no new tile.
	progress = function(_state, _seat, _action, events)
		return events[1].spawn ~= nil
	end,
	ahead = function(state: State, seat: number)
		return state.boards[seat].score > state.boards[3 - seat].score
	end,
})

return Rounds.wrap(untimed, { choices = { 1, 3 }, usual = 1 })
