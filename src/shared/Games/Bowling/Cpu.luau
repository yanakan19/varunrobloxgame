--!strict
-- The computer player. It decides where the ball should meet the pins (trying a
-- few in its head when some are left), then misses by more or less by level.
local Breathe = require("../../Breathe")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Physics = require("./Physics")
local Rules = require("./Rules")

local Cpu = {}

-- Typical miss at the pins, in inches.
local SPREAD: { [string]: number } = { easy = 7.5, medium = 4, hard = 1.4 }
local POCKET = 3 -- where the first ball is sent

-- Where to send the ball at `pins` with nothing to go wrong.
function Cpu.aim(pins: { number }, search: boolean): number
	if #pins == 10 then
		return POCKET
	end
	local middle = 0
	for _, pin in pins do
		middle += Physics.PINS[pin][1]
	end
	middle /= math.max(1, #pins)
	if not search then
		return middle
	end
	-- the line that fells most, counting its near misses too
	local best, most = middle, -1
	local counts: { number } = {}
	for i = 0, 24 do
		counts[i] = #Physics.roll(pins, -18 + i * 1.5, 0, 0).fallen
		Breathe()
	end
	for i = 0, 24 do
		local near = 2 * counts[i] + (counts[i - 1] or 0) + (counts[i + 1] or 0)
		if near > most then
			best, most = -18 + i * 1.5, near
		end
	end
	return best
end

-- A rough bell curve with a standard deviation of 1.
local function bell(rng: Rng.Rng): number
	return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
end

function Cpu.next(state: Rules.State, seat: number, level: Types.Level, rng: any, now: number): (number, any?)
	if state.over or Rules.done(state, seat) or (state.solo and seat ~= 1) then
		return 0.5, nil
	end
	if now < state.restAt[seat] then
		return math.max(0.1, state.restAt[seat] - now), nil
	end
	local at = Cpu.aim(state.standing[seat], level ~= "easy") + bell(rng) * SPREAD[level]
	local reach = Physics.SPOT
	-- a slight angle from a little to one side, as a person would
	local dir = math.clamp(bell(rng) * 0.01, -Physics.ANGLE, Physics.ANGLE)
	local x = math.clamp(at - dir * Physics.HEAD, -reach, reach)
	return rng:range(0.6, 1.2), { n = #state.rolls[seat] + 1, x = x, dir = dir, spin = 0 }
end

return Cpu
