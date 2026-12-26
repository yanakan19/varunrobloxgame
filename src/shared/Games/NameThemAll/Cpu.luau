--!strict
-- Names members at a human pace, slowing as they get harder to think of. Stronger
-- levels are quicker and know more of a long list.
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Categories = require("./Categories")
local Rules = require("./Rules")

local Cpu = {}

-- pace: seconds for the first answers. knows: how many of a list it can reach.
local LEVELS: { [string]: { pace: number, knows: number } } = {
	easy = { pace = 4.3, knows = 18 },
	medium = { pace = 4.0, knows = 22 },
	hard = { pace = 3.75, knows = 25 },
}

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	local skill = LEVELS[level]
	local names = Categories.get(state.category).names
	local count = #state.found[seat]
	-- Short lists are known nearly whole even on easy.
	local knows = math.min(#names, math.max(skill.knows, 7))
	if state.done or count >= knows then
		return 1, nil
	end
	local rest = {}
	for _, name in names do
		if not table.find(state.found[seat], name) then
			table.insert(rest, name)
		end
	end
	local wait = skill.pace * (1 + (count / knows) ^ 2) * rng:range(0.6, 1.4)
	return wait, { word = rest[rng:int(1, #rest)] }
end

return Rounds.cpu(Cpu)
