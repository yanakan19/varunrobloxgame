--!strict
-- Sudoku as a race: the same grid for both, first to solve it wins. A grid is
-- only judged when it is full and its owner asks; a wrong one costs a life.
-- options.rounds is the grid's size (4 easy, 6 medium, 9 hard), not a count.
-- Actions: { cell = i, value = v } (0 erases), { check = true }, and in practice
-- { hint = true, cell = i? }.
-- A row, column or box that becomes right is told to its owner alone ("right").
-- A wrong one is never mentioned. So that numbers cannot be tried until a group
-- answers, each full but wrong group spends a try; with none left no group is
-- judged until one comes back.
local Check = require("../../Check")
local Untimed = require("../../Untimed")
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
	lit: { { boolean } }, -- [seat][group]: told to be right, and not changed since
	tries: { { left: number, at: number } }, -- per seat
	untimed: any,
}

local LIVES = 3
local USUAL = 6
local TRIES = 5
local TRY_BACK = 20 -- seconds for one try to come back

local Rules = { duration = 600, LIVES = LIVES }

-- The squares of every row, column and box of each size.
local GROUPS: { [number]: { { number } } } = {}
local function groups(size: number): { { number } }
	local known = GROUPS[size]
	if known then
		return known
	end
	local shape = Board.shape(size)
	local out = {}
	for i = 1, size * 3 do
		out[i] = {}
	end
	for i = 1, size * size do
		local r, c = (i - 1) // size, (i - 1) % size
		table.insert(out[r + 1], i)
		table.insert(out[size + c + 1], i)
		table.insert(out[size * 2 + (r // shape.tall) * shape.tall + c // shape.wide + 1], i)
	end
	GROUPS[size] = out
	return out
end

-- Whether a group is full, right, and free of a repeated number.
local function look(state: State, seat: number, group: { number }): (boolean, boolean, boolean)
	local right, plain = true, true
	local seen: { [number]: boolean } = {}
	for _, i in group do
		local value = state.grid[seat][i]
		if value == 0 then
			return false, false, false
		end
		plain = plain and not seen[value]
		seen[value] = true
		right = right and value == state.solution[i]
	end
	return true, right, plain
end

-- After `cell` changed: the groups to tell this seat are right.
local function judge(state: State, seat: number, cell: number, now: number): { { number } }
	local tries = state.tries[seat]
	tries.left = math.min(TRIES, tries.left + math.max(0, now - tries.at) / TRY_BACK)
	tries.at = now
	local may = tries.left >= 1
	local lit = state.lit[seat]
	local found: { { number } } = {}
	local broke, missed = false, false
	for n, group in groups(state.size) do
		local full, right, plain = look(state, seat, group)
		local here = table.find(group, cell) ~= nil
		if not (full and right) then
			-- A lit group that this write spoils says the number is wrong already.
			broke = broke or (here and lit[n])
			missed = missed or (here and full and plain)
			lit[n] = false
		elseif not lit[n] and may then
			lit[n] = true
			table.insert(found, table.clone(group))
		end
	end
	if may and missed and not broke then
		tries.left -= 1
	end
	return found
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local wanted = options and options.rounds
	local size: number = if wanted == 4 or wanted == 9 then wanted :: number else USUAL
	local puzzle, solution = Board.generate(seed, size)
	-- Groups that are all givens were never made right by anyone.
	local lit = { {}, {} }
	for n, group in groups(size) do
		local given = true
		for _, i in group do
			given = given and puzzle[i] ~= 0
		end
		lit[1][n], lit[2][n] = given, given
	end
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
		lit = lit,
		tries = { { left = TRIES, at = 0 }, { left = TRIES, at = 0 } },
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
		local events: { Types.Event } =
			{ { kind = "hint", seat = seat, only = seat, cell = at, value = grid[at] } }
		local found = judge(state, seat, at, now)
		if #found > 0 then
			table.insert(events, { kind = "right", seat = seat, only = seat, groups = found } :: any)
		end
		return events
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
	local events: { Types.Event } =
		{ { kind = "set", seat = seat, only = seat, cell = action.cell, value = action.value } }
	local found = judge(state, seat, action.cell, now)
	if #found > 0 then
		table.insert(events, { kind = "right", seat = seat, only = seat, groups = found } :: any)
	end
	return events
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

return Untimed.wrap(Rules, {
	over = function(state: State, seat: number)
		return state.lives[seat] <= 0
	end,
	-- A number in a square it has not been in before, or a check. Rubbing out, or
	-- swapping the same numbers back and forth, does not hold the clock off.
	progress = function(state: any, seat: number, action: any)
		if action.check or action.hint then
			return true
		end
		local key = action.cell * 10 + action.value
		local tried = state.untimed.tried[seat]
		if action.value == 0 or tried[key] then
			return false
		end
		tried[key] = true
		return true
	end,
	ahead = function(state: State, seat: number)
		return state.lives[3 - seat] <= 0
	end,
})
