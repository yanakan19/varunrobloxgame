--!strict
-- Picks words off the solved letters at a human pace. Stronger levels are quicker
-- and go after longer words.
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Rules = require("./Rules")

local Cpu = {}

-- pace: seconds between words. taste: how much each extra letter attracts it.
local LEVELS: { [string]: { pace: number, taste: number, longest: number } } = {
	easy = { pace = 8, taste = 0.3, longest = 4 },
	medium = { pace = 4.2, taste = 0.8, longest = 5 },
	hard = { pace = 2.7, taste = 2, longest = 6 },
}

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	local skill = LEVELS[level]
	local taken: { [string]: boolean } = {}
	for _, word in state.found[seat] do
		taken[word] = true
	end
	-- Weighted pick in one pass.
	local total, choice = 0, nil :: string?
	for _, word in state.words do
		if not taken[word] and #word <= skill.longest then
			local weight = skill.taste ^ (#word - 3)
			total += weight
			if rng:float() * total < weight then
				choice = word
			end
		end
	end
	local wait = skill.pace * rng:range(0.6, 1.4)
	return wait, if choice then { word = choice } else nil
end

return Rounds.cpu(Cpu)
