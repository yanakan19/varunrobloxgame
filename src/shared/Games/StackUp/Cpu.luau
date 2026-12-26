--!strict
-- Aims for the moment the block is square on the tower, and misses that moment
-- by more or less according to level. It reads nothing a player cannot see.
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Rules = require("./Rules")

local Cpu = {}

-- Typical timing error, in seconds.
local SPREAD: { [string]: number } = { easy = 0.175, medium = 0.083, hard = 0.045 }

function Cpu.next(state: Rules.State, seat: number, level: Types.Level, rng: any, now: number): (number, any?)
	local tower = state.towers[seat]
	if tower.out or state.over then
		return 1, nil
	end
	-- the first time the block passes over the middle that leaves a moment to look
	local speed = Rules.speed(tower.count)
	local at = tower.from + Rules.REACH / speed
	local soonest = math.max(now, tower.from) + rng:range(0.35, 0.8)
	while at < soonest do
		at += 2 * Rules.REACH / speed
	end
	-- three uniforms added make a fair bell curve with a standard deviation of a half
	local bell = rng:float() + rng:float() + rng:float() - 1.5
	at += bell * 2 * SPREAD[level]
	return math.max(0, at - now), { at = at }
end

return Rounds.cpu(Cpu)
