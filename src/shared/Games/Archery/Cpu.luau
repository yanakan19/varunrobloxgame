--!strict
-- The computer player. It aims off for the wind it can see, allows for the sway,
-- and misses by more or less according to level.
local Rng = require("../../Rng")
local Types = require("../../Types")
local Rules = require("./Rules")

local Cpu = {}

-- Typical miss, in target radiuses.
local SPREAD: { [string]: number } = { easy = 0.183, medium = 0.152, hard = 0.131 }

-- A rough bell curve with a standard deviation of 1.
local function bell(rng: Rng.Rng): number
	return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
end

function Cpu.next(state: Rules.State, seat: number, level: Types.Level, rng: any, now: number): (number, any?)
	if Rules.turn(state) ~= seat then
		return 0.3, nil
	end
	-- long enough for the arrow before to land
	local wait = rng:range(1, 1.5)
	local wind = state.wind[#state.shots[seat] + 1]
	local sx, sy = Rules.sway(state.sway, now + wait)
	local reach = Rules.REACH
	local x = math.clamp(-wind * Rules.PUSH - sx + bell(rng) * SPREAD[level], -reach, reach)
	local y = math.clamp(-sy + bell(rng) * SPREAD[level], -reach, reach)
	return wait, { arrow = #state.shots[1] + #state.shots[2] + 1, x = x, y = y }
end

return Cpu
