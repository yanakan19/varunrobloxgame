--!strict
-- Colour Connect: the same boards in the same order for both, two minutes. Join
-- each pair of dots, fill every square, and the next board appears.
-- Action: { board = which of my boards, lines = { { cells }, ... one per colour } }
--      or { board = which of my boards, skip = true } after SKIP seconds on it.
local Rounds = require("../../Rounds")
local Untimed = require("../../Untimed")
local Check = require("../../Check")
local Types = require("../../Types")
local Board = require("./Board")

export type State = {
	seed: number,
	solo: boolean,
	over: boolean,
	boards: { Board.Board }, -- made as the first player gets to them
	at: { number }, -- which board each seat is on
	since: { number }, -- when they got to it
	score: { number }, -- boards solved
	last: { number }, -- when the last one was solved
	limit: number?,
	untimed: any,
}

-- Without a time limit there is a last board (LAST), or a run would never end.
local Rules = { duration = 120, SKIP = 30, LAST = 6 }

local SIZES = { 5, 5, 6 }

function Rules.size(index: number): number
	return SIZES[index] or 7
end

local function board(state: State, index: number): Board.Board
	while #state.boards < index do
		local n = #state.boards + 1
		table.insert(state.boards, Board.generate((state.seed + n * 104729) % 2 ^ 31, Rules.size(n)))
	end
	return state.boards[index]
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local state: State = {
		seed = seed,
		solo = options ~= nil and options.solo == true,
		over = false,
		boards = {},
		at = { 1, 1 },
		since = { 0, 0 },
		score = { 0, 0 },
		last = { 0, 0 },
	}
	board(state, 1)
	return state
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if
		state.over
		or (state.solo and seat ~= 1)
		or now > (state.limit or Rules.duration)
		or type(action) ~= "table"
	then
		return false
	end
	local sent = action :: any
	local index = state.at[seat]
	if not Check.int(sent.board, index, index) then
		return false
	end
	if sent.skip ~= nil then
		return sent.skip == true and now - state.since[seat] >= Rules.SKIP
	end
	return Board.solves(board(state, index), sent.lines)
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local solved = not action.skip
	if solved then
		state.score[seat] += 1
		state.last[seat] = now
	end
	state.at[seat] += 1
	state.since[seat] = now
	board(state, state.at[seat])
	return { { kind = if solved then "solved" else "skipped", seat = seat } }
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.over = true
	return { { kind = "time" } }
end

function Rules.result(state: State): Types.Result?
	if not state.over then
		return nil
	end
	local a, b = state.score[1], state.score[2]
	local score = { a, b }
	if state.solo then
		return { winner = 1, reason = "points", score = score }
	end
	if a ~= b then
		return { winner = if a > b then 1 else 2, reason = "points", score = score }
	end
	local mine, theirs = state.last[1], state.last[2]
	if a > 0 and mine ~= theirs then
		return { winner = if mine < theirs then 1 else 2, reason = "faster", score = score }
	end
	return { winner = 0, reason = "points", score = score }
end

function Rules.best(state: State, seat: number): number?
	return if state.score[seat] > 0 then state.score[seat] else nil
end

-- Only the dots of the board in hand: never a solution, the seed or a later board.
function Rules.view(state: State, seat: number): any
	-- Past the last board of an untimed run, the last one stays up.
	local function shown(of: number): number
		return if state.untimed then math.min(state.at[of], Rules.LAST) else state.at[of]
	end
	local index = shown(seat)
	local mine = state.boards[index]
	local dots = {}
	for colour, pair in mine.dots do
		dots[colour] = { pair[1], pair[2] }
	end
	return {
		solo = if state.solo then true else nil,
		over = state.over,
		board = index,
		size = mine.size,
		dots = dots,
		since = state.since[seat],
		score = { state.score[1], state.score[2] },
		theirBoard = if state.solo then nil else shown(3 - seat),
	}
end

local untimed = Untimed.wrap(Rules, {
	over = function(state: State, seat: number)
		return state.at[seat] > Rules.LAST
	end,
	progress = function()
		return true -- a solve or a skip, and there are only so many of either
	end,
	ahead = function(state: State, seat: number)
		return state.score[seat] > state.score[3 - seat]
	end,
	-- A finished score the other can no longer reach.
	decided = function(state: any)
		for seat = 1, 2 do
			local other = 3 - seat
			local done = state.untimed.ended[seat] or state.at[seat] > Rules.LAST
			local left = if state.untimed.ended[other]
				then 0
				else math.max(0, Rules.LAST + 1 - state.at[other])
			if done and state.score[other] + left < state.score[seat] then
				return true
			end
		end
		return false
	end,
})

return Rounds.wrap(untimed, { choices = { 1, 3 }, usual = 1 })
