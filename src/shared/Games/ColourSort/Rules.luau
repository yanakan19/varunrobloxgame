--!strict
-- Colour Sort: the same puzzles in the same order for both, two minutes. Sort the
-- nuts until every bolt holds one colour, and the next puzzle appears.
-- Action: { puzzle = which of mine, n = which of my actions this is, and either
--      from = bolt, to = bolt   or   undo = true   or   restart = true }
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Types = require("../../Types")
local Board = require("./Board")

export type Side = {
	puzzle: number,
	bolts: Board.Bolts,
	history: { Board.Bolts }, -- the positions Undo goes back to
	moves: number, -- actions taken, ever
	score: number,
}
export type State = {
	seed: number,
	solo: boolean,
	over: boolean,
	puzzles: { Board.Bolts }, -- made as the first player gets to them
	sides: { Side },
}

local Rules = { duration = 120 }

local UNDOS = 100
local SIZES = { 4, 4, 5, 5, 6 }

function Rules.colours(index: number): number
	return SIZES[index] or Board.COLOURS
end

local function puzzle(state: State, index: number): Board.Bolts
	while #state.puzzles < index do
		local n = #state.puzzles + 1
		table.insert(state.puzzles, Board.generate((state.seed + n * 104729) % 2 ^ 31, Rules.colours(n)))
	end
	return state.puzzles[index]
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local state: State = {
		seed = seed,
		solo = options ~= nil and options.solo == true,
		over = false,
		puzzles = {},
		sides = {},
	}
	for seat = 1, 2 do
		state.sides[seat] =
			{ puzzle = 1, bolts = Board.copy(puzzle(state, 1)), history = {}, moves = 0, score = 0 }
	end
	return state
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.over or (state.solo and seat ~= 1) or now > Rules.duration or type(action) ~= "table" then
		return false
	end
	local sent = action :: any
	local side = state.sides[seat]
	if sent.puzzle ~= side.puzzle or sent.n ~= side.moves + 1 then
		return false
	end
	if sent.undo ~= nil or sent.restart ~= nil then
		return (sent.undo == true or sent.restart == true) and #side.history > 0
	end
	local count = #side.bolts
	return Check.int(sent.from, 1, count)
		and Check.int(sent.to, 1, count)
		and Board.count(side.bolts, sent.from, sent.to) > 0
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local side = state.sides[seat]
	side.moves += 1
	local kind = "move"
	if action.undo then
		kind = "undo"
		side.bolts = table.remove(side.history) :: Board.Bolts
	elseif action.restart then
		kind = "restart"
		side.bolts = Board.copy(puzzle(state, side.puzzle))
		side.history = {}
	else
		table.insert(side.history, Board.copy(side.bolts))
		if #side.history > UNDOS then
			table.remove(side.history, 1)
		end
		Board.move(side.bolts, action.from, action.to)
		if Board.solved(side.bolts) then
			kind = "solved"
			side.score += 1
			side.puzzle += 1
			side.bolts = Board.copy(puzzle(state, side.puzzle))
			side.history = {}
		end
	end
	return { { kind = kind, seat = seat } }
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.over = true
	return { { kind = "time" } }
end

function Rules.result(state: State): Types.Result?
	if not state.over then
		return nil
	end
	local mine, theirs = state.sides[1], state.sides[2]
	local score = { mine.score, theirs.score }
	if state.solo then
		return { winner = 1, reason = "points", score = score }
	end
	if mine.score ~= theirs.score then
		return { winner = if mine.score > theirs.score then 1 else 2, reason = "points", score = score }
	end
	local a, b = Board.finished(mine.bolts), Board.finished(theirs.bolts)
	if a ~= b then
		return { winner = if a > b then 1 else 2, reason = "bolts", score = score }
	end
	return { winner = 0, reason = "points", score = score }
end

function Rules.best(state: State, seat: number): number?
	local score = state.sides[seat].score
	return if score > 0 then score else nil
end

-- Only the puzzle in hand: never the seed or a later puzzle.
function Rules.view(state: State, seat: number): any
	local mine, theirs = state.sides[seat], state.sides[3 - seat]
	return {
		solo = if state.solo then true else nil,
		over = state.over,
		puzzle = mine.puzzle,
		bolts = Board.copy(mine.bolts),
		moves = mine.moves,
		undos = #mine.history,
		score = { state.sides[1].score, state.sides[2].score },
		theirBolts = if state.solo then nil else Board.finished(theirs.bolts),
		theirColours = if state.solo then nil else Rules.colours(theirs.puzzle),
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
