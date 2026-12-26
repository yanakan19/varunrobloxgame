--!strict
-- Word Cross: the same crosswords for both, one after another, for two minutes.
-- Spell words from a wheel of letters to fill them in.
-- Action: { grid = n, path = { wheel letters, ... } }  3 or more, none twice.
-- Solo (practice): seat 1 alone for the same two minutes.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Dictionary = require("../../Words/Dictionary")
local Grid = require("./Grid")

export type State = {
	seed: number,
	grids: { Grid.Grid }, -- made as the first player reaches them
	at: { number }, -- per seat, which grid
	found: { { boolean } }, -- per seat, per slot of the grid in hand
	bonus: { { string } }, -- per seat, extra words on the grid in hand
	score: { number },
	done: boolean,
	solo: boolean,
}

local LETTER = 100
local BONUS = 50
local CLEAR = 500
-- Letters on the wheel, grid by grid; after these it alternates 6 and 7.
local SIZES = { 5, 5, 6, 6, 7 }

local Rules = { duration = 120, LETTER = LETTER, BONUS = BONUS, CLEAR = CLEAR }

function Rules.size(number: number): number
	return SIZES[number] or 6 + (number - #SIZES + 1) % 2
end

-- Grid `number` of this match, the same whoever gets there first.
function Rules.grid(state: State, number: number): Grid.Grid
	for k = #state.grids + 1, number do
		local used = {}
		for _, grid in state.grids do
			used[Grid.key(grid.letters)] = true
		end
		local rng = Rng.new((state.seed + k * 104729) % 2 ^ 31)
		state.grids[k] = Grid.generate(rng, Rules.size(k), used)
	end
	return state.grids[number]
end

local function open(state: State, seat: number)
	local grid = Rules.grid(state, state.at[seat])
	state.found[seat] = table.create(#grid.words, false)
	state.bonus[seat] = {}
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local state: State = {
		seed = seed,
		grids = {},
		at = { 1, 1 },
		found = { {}, {} },
		bonus = { {}, {} },
		score = { 0, 0 },
		done = false,
		solo = options ~= nil and options.solo == true,
	}
	open(state, 1)
	open(state, 2)
	return state
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or (state.solo and seat ~= 1) or now > Rules.duration or type(action) ~= "table" then
		return false
	end
	local number, path = (action :: any).grid, (action :: any).path
	if number ~= state.at[seat] or type(path) ~= "table" then
		return false
	end
	local letters = Rules.grid(state, number).letters
	local length = #path
	if length < 3 or length > #letters then
		return false
	end
	local used: { [number]: boolean } = {}
	for i = 1, length do
		local at = path[i]
		if not Check.int(at, 1, #letters) or used[at] then
			return false
		end
		used[at] = true
	end
	return true
end

function Rules.spell(letters: string, path: { number }): string
	local parts = {}
	for i, at in path do
		parts[i] = string.sub(letters, at, at)
	end
	return table.concat(parts)
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local number = state.at[seat]
	local grid = Rules.grid(state, number)
	local word = Rules.spell(grid.letters, action.path)
	local slot = table.find(grid.words, word)
	local found, bonus = state.found[seat], state.bonus[seat]
	local event: Types.Event = { kind = "unknown", seat = seat, only = seat, word = word, points = 0 }
	if (slot and found[slot]) or table.find(bonus, word) then
		event.kind = "already"
	elseif slot then
		found[slot] = true
		event.kind, event.slot, event.points = "grid", slot, #word * LETTER
		state.score[seat] += #word * LETTER
		if not table.find(found, false) then
			event.cleared = CLEAR
			state.score[seat] += CLEAR
			state.at[seat] = number + 1
			open(state, seat)
		end
	elseif Dictionary.has(word) then
		table.insert(bonus, word)
		event.kind, event.points = "bonus", BONUS
		state.score[seat] += BONUS
	end
	return { event }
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

-- Shapes, wheel letters and the words this seat has already found. Never the rest.
function Rules.view(state: State, seat: number): any
	local number = state.at[seat]
	local grid = Rules.grid(state, number)
	local slots = {}
	for i, slot in grid.slots do
		slots[i] = {
			x = slot.x,
			y = slot.y,
			down = slot.down,
			len = slot.len,
			word = if state.found[seat][i] then grid.words[i] else nil,
		}
	end
	local them = nil
	if not state.solo then
		local other = 3 - seat
		local filled = 0
		for _, got in state.found[other] do
			filled += if got then 1 else 0
		end
		them = { grid = state.at[other], filled = filled, of = #state.found[other] }
	end
	return {
		grid = number,
		letters = grid.letters,
		cols = grid.cols,
		rows = grid.rows,
		slots = slots,
		bonus = table.clone(state.bonus[seat]),
		score = state.score,
		them = them,
		done = state.done,
		solo = if state.solo then true else nil,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
