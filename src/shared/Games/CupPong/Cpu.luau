--!strict
-- Picks a cup, works out the flick that would land in it, then misses by a bit.
-- The level is only how big that bit is.
local Rounds = require("../../Rounds")
local Physics = require("./Physics")
local Rules = require("./Rules")

local Cpu = {}

-- Spread of the flick, in action units, against a full rack.
local SPREAD: { [string]: number } = { easy = 0.42, medium = 0.24, hard = 0.072 }

local function normal(rng: any): number
	local radius = math.sqrt(-2 * math.log(1 - rng:float()))
	return radius * math.cos(2 * math.pi * rng:float())
end

-- Stronger players go for the thick of the rack, where a near miss still drops.
local function choose(cups: { Rules.Cup }, level: string, rng: any): Rules.Cup
	local best, choices = -1, {}
	for _, cup in cups do
		if not cup.up then
			continue
		end
		local neighbours = 0
		if level ~= "easy" then
			for _, other in cups do
				local dx, dy = other.x - cup.x, other.y - cup.y
				if other.up and dx * dx + dy * dy < 6 then
					neighbours += 1
				end
			end
		end
		if neighbours > best then
			best, choices = neighbours, { cup }
		elseif neighbours == best then
			table.insert(choices, cup)
		end
	end
	return rng:pick(choices)
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, now: number): (number, any?)
	local cups = state.racks[3 - seat]
	-- Never before the cups have come to rest.
	local wait = math.max(rng:range(0.9, 1.8), state.settled - now + 0.1)
	local cup = choose(cups, level, rng)
	local x, y = Physics.flickAt(cup.x, cup.y)
	-- A thinning rack gets more care, or the last cups would take for ever.
	local spread = SPREAD[level] * (0.4 + 0.06 * Rules.count(cups))
	return wait,
		{
			x = math.clamp(x + normal(rng) * spread, -1, 1),
			y = math.clamp(y + normal(rng) * spread, 0, 1),
		}
end

return Rounds.cpu(Cpu)
