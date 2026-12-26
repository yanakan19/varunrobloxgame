--!strict
-- Guesses like a person: it knows only what its own screen shows (the wheel, the
-- shapes and the letters filled in) and tries everyday words that would fit an
-- empty space. Stronger levels think of the next one sooner.
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Grid = require("./Grid")
local Rules = require("./Rules")

local Cpu = {}

-- Seconds a guess.
Cpu.pace = { easy = 5.35, medium = 4.65, hard = 4.1 }

local fitting: { [string]: { string } } = {}

-- Could `word` go in `slot`, given the letters that already cross it?
local function fits(known: { [number]: number }, slot: any, word: string): boolean
	if #word ~= slot.len then
		return false
	end
	for i = 1, #word do
		local x = slot.x + (if slot.down then 0 else i - 1)
		local y = slot.y + (if slot.down then i - 1 else 0)
		local letter = known[y * 64 + x]
		if letter and letter ~= string.byte(word, i) then
			return false
		end
	end
	return true
end

function Cpu.guess(view: any, rng: any): { number }?
	local all = fitting[view.letters]
	if not all then
		all = Grid.fitting(view.letters)
		fitting[view.letters] = all
	end
	local known: { [number]: number } = {}
	local tried: { [string]: boolean } = {}
	for _, word in view.bonus do
		tried[word] = true
	end
	for _, slot in view.slots do
		if slot.word then
			tried[slot.word] = true
			for i = 1, slot.len do
				local x = slot.x + (if slot.down then 0 else i - 1)
				local y = slot.y + (if slot.down then i - 1 else 0)
				known[y * 64 + x] = string.byte(slot.word, i)
			end
		end
	end
	-- Weighted pick in one pass: short words come to mind first.
	local total, choice = 0, nil
	for _, word in all do
		if tried[word] then
			continue
		end
		for _, slot in view.slots do
			if not slot.word and fits(known, slot, word) then
				local weight = 0.7 ^ (#word - 3)
				total += weight
				if rng:float() * total < weight then
					choice = word
				end
				break
			end
		end
	end
	if not choice then
		return nil
	end
	local path = {}
	local used: { [number]: boolean } = {}
	for i = 1, #choice do
		for at = 1, #view.letters do
			if not used[at] and string.byte(view.letters, at) == string.byte(choice, i) then
				used[at] = true
				path[i] = at
				break
			end
		end
	end
	return path
end

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	local view = Rules.view(state, seat)
	local wait = Cpu.pace[level] * rng:range(0.6, 1.4)
	-- A new grid takes a moment to look over.
	if #view.bonus == 0 and not table.find(state.found[seat], true) then
		wait += 1.5
	end
	local path = Cpu.guess(view, rng)
	return wait, if path then { grid = view.grid, path = path } else nil
end

return Rounds.cpu(Cpu)
