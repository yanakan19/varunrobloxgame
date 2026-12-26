--!strict
-- Anagrams: the same six letters for both, as many words as you can in 60 seconds.
-- Action: { word = "crate" }, 3 to 6 lower case letters, each tile used once.
-- Solo (practice): seat 1 alone for the same minute.
local Rounds = require("../../Rounds")
local Rng = require("../../Rng")
local Types = require("../../Types")
local WordHunt = require("../WordHunt/Rules")
local Board = require("./Board")

export type State = {
	letters: string, -- 6, in the order they are first dealt
	words: { string }, -- every word they spell
	found: { { string } }, -- per seat, in the order found
	score: { number },
	done: boolean,
	solo: boolean,
}

local POINTS = { [3] = 100, [4] = 400, [5] = 1200, [6] = 2000 }

local Rules = { duration = 60 }

function Rules.points(word: string): number
	return POINTS[#word] or 0
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local board = Board.generate(Rng.new(seed))
	return {
		letters = board.letters,
		words = board.words,
		found = { {}, {} },
		score = { 0, 0 },
		done = false,
		solo = options ~= nil and options.solo == true,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or (state.solo and seat ~= 1) or now > Rules.duration or type(action) ~= "table" then
		return false
	end
	local word = (action :: any).word
	return type(word) == "string" and #word >= 3 and #word <= 6 and Board.fits(state.letters, word)
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	return WordHunt.claim(state.found, state.score, seat, action.word, Rules.points(action.word))
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.done = true
	return {}
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.score[1], state.score[2]
	local winner = if state.solo then 1 elseif a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "points", score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	return if state.score[seat] > 0 then state.score[seat] else nil
end

function Rules.view(state: State, seat: number): any
	local other = 3 - seat
	return {
		letters = state.letters,
		found = state.found[seat],
		score = state.score,
		theirCount = if state.solo then nil else #state.found[other],
		done = state.done,
		theirs = if state.done and not state.solo then WordHunt.shown(state.found[other]) else nil,
		missed = if state.done then WordHunt.missed(state.words, state.found) else nil,
		solo = if state.solo then true else nil,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
