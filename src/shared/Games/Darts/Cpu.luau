--!strict
-- The computer player. It picks the bed a sensible player would, allows for the
-- sway, and misses by more or less according to level.
local Rng = require("../../Rng")
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Rules = require("./Rules")

local Cpu = {}

-- Typical miss, in board radiuses.
local SPREAD: { [string]: number } = { easy = 0.242, medium = 0.16, hard = 0.115 }

-- The bed to go for with `left` still to score.
function Cpu.target(left: number): (number, number)
	local number, mult = Rules.finisher(left)
	if number then
		return number, mult :: number
	elseif left <= 40 then
		return 1, 1 -- leave an even number
	elseif left <= 60 then
		return left - 40, 1 -- leave double 20
	elseif left <= 80 then
		return 20, 1
	end
	return 20, 3
end

-- A rough bell curve with a standard deviation of 1.
local function bell(rng: Rng.Rng): number
	return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
end

function Cpu.next(state: Rules.State, seat: number, level: Types.Level, rng: any, now: number): (number, any?)
	if state.done or state.turn ~= seat then
		return 0.3, nil
	end
	local wait = rng:range(0.7, 1.2)
	local x, y = Rules.spot(Cpu.target(state.left[seat]))
	-- where the ring will be when it lets go
	local sx, sy = Rules.sway(state.sway, now + wait)
	local reach = Rules.REACH
	x = math.clamp(x - sx + bell(rng) * SPREAD[level], -reach, reach)
	y = math.clamp(y - sy + bell(rng) * SPREAD[level], -reach, reach)
	return wait, { dart = state.count + 1, x = x, y = y }
end

return Rounds.cpu(Cpu)
