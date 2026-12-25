--!strict
-- Sudoku as a race: the same grid for both, first to solve it wins. A grid is
-- only judged when it is full and its owner asks; a wrong one costs a life.
-- options.rounds is the grid's size (4 easy, 6 medium, 9 hard), not a count.
-- Actions: { cell = i, value = v } (0 erases), { check = true }, and in practice
-- { hint = true, cell = i? }.
local Check = require("../../Check")
local Types = require("../../Types")
local Board = require("./Board")

export type State = {
	seed: number,
	solo: boolean,
	size: number,
	limit: number,
	puzzle: { number }, -- 0 where a square is to be filled
	solution: { number }, -- never leaves this side
	grid: { { number } }, -- per seat, givens included
	lives: { number },
	solvedBy: number, -- 0 until someone does
	solvedAt: number,
	hinted: boolean,
	over: boolean, -- time ran out
}

local LIVES = 3
local USUAL = 6

local Rules = { duration = 600, LIVES = LIVES }

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local wanted = options and options.rounds
	local size: number = if wanted == 4 or wanted == 9 then wanted :: number else USUAL
	local puzzle, solution = Board.generate(seed, size)
	return {
		seed = seed,
		solo = options ~= nil and options.solo == true,
		size = size,
		limit = Board.shape(size).time,
		puzzle = puzzle,
		solution = solution,
		grid = { table.clone(puzzle), table.clone(puzzle) },
		lives = { LIVES, LIVES },
		solvedBy = 0,
		solvedAt = 0,
		hinted = false,
		over = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.clock(state: State): number
	return state.limit
end

-- Squares to fill: how many a seat has written in, and how many of those are right.
local function tally(state: State, seat: number): (number, number)
	local filled, right = 0, 0
	for i, given in state.puzzle do
		local value = state.grid[seat][i]
		if given == 0 and value ~= 0 then
			filled += 1
			right += if value == state.solution[i] then 1 else 0
		end
	end
	return filled, right
end

local function blanks(state: State): number
	local count = 0
	for _, given in state.puzzle do
		count += if given == 0 then 1 else 0
	end
	return count
end

local function ended(state: State): boolean
	local out1, out2 = state.lives[1] <= 0, state.lives[2] <= 0
	return state.solvedBy ~= 0 or state.over or (out1 and (state.solo or out2))
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if ended(state) or (state.solo and seat ~= 1) or state.lives[seat] <= 0 or now > state.limit then
		return false
	end
	if type(action) ~= "table" then
		return false
	end
	local sent = action :: any
	local cells = state.size * state.size
	local grid = state.grid[seat]
	if sent.check ~= nil then
		return sent.check == true and (tally(state, seat)) == blanks(state)
	elseif sent.hint ~= nil then
		local _, right = tally(state, seat)
		return state.solo
			and sent.hint == true
			and right < blanks(state)
			and (sent.cell == nil or Check.int(sent.cell, 1, cells))
	end
	return Check.int(sent.cell, 1, cells)
		and state.puzzle[sent.cell] == 0
		and Check.int(sent.value, 0, state.size)
		and grid[sent.cell] ~= sent.value
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local grid = state.grid[seat]
	if action.hint then
		-- The chosen square if it needs help, else the first that does.
		local cell: number? = action.cell
		if not cell or grid[cell] == state.solution[cell] then
			for i, value in grid do
				if value ~= state.solution[i] then
					cell = i
					break
				end
			end
		end
		local at = cell :: number
		grid[at] = state.solution[at]
		state.hinted = true
		return { { kind = "hint", seat = seat, only = seat, cell = at, value = grid[at] } }
	elseif action.check then
		local wrong = {}
		for i, value in grid do
			if value ~= state.solution[i] then
				table.insert(wrong, i)
			end
		end
		if #wrong == 0 then
			state.solvedBy, state.solvedAt = seat, now
			return { { kind = "solved", seat = seat } }
		end
		state.lives[seat] -= 1
		return {
			{ kind = "wrong", seat = seat, only = seat, cells = wrong },
			{ kind = "life", seat = seat, left = state.lives[seat] },
		}
	end
	grid[action.cell] = action.value
	return { { kind = "set", seat = seat, only = seat, cell = action.cell, value = action.value } }
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.over = true
	return { { kind = "time" } }
end

function Rules.result(state: State): Types.Result?
	if not ended(state) then
		return nil
	end
	local _, a = tally(state, 1)
	local _, b = tally(state, 2)
	local score = { a, b }
	if state.solvedBy ~= 0 then
		return { winner = state.solvedBy, reason = "solved", score = score }
	end
	local out1, out2 = state.lives[1] <= 0, state.lives[2] <= 0
	if state.solo then
		return { winner = 1, reason = if out1 then "lives" else "time", score = { a, 0 } }
	end
	-- Being out loses to anyone still in, however much is filled.
	if out1 ~= out2 then
		return { winner = if out1 then 2 else 1, reason = "lives", score = score }
	end
	local winner = if a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "squares", score = score }
end

-- Seconds taken to solve it, without help.
function Rules.best(state: State, seat: number): number?
	if state.solvedBy ~= seat or state.hinted then
		return nil
	end
	return math.max(1, math.floor(state.solvedAt + 0.5))
end

-- Never the answer or the seed. Of the other player only how many squares they
-- have written in and their lives; the score counts right ones only at the end.
function Rules.view(state: State, seat: number): any
	local mine, right = tally(state, seat)
	local theirs, theirRight = tally(state, 3 - seat)
	local done = ended(state)
	local score = { 0, 0 }
	score[seat] = if done then right else mine
	score[3 - seat] = if done then theirRight else theirs
	return {
		solo = if state.solo then true else nil,
		size = state.size,
		timeLimit = state.limit,
		puzzle = table.clone(state.puzzle),
		grid = table.clone(state.grid[seat]),
		lives = state.lives[seat],
		theirLives = if state.solo then nil else state.lives[3 - seat],
		theirFilled = if state.solo then nil else theirs,
		blanks = blanks(state),
		done = done,
		score = score,
	}
end

return Rules
