--!strict
-- The computer player. It tries shots on the real land and wind, keeps the best,
-- then misses by more or less according to level, closing in as the match goes on.
local Breathe = require("../../Breathe")
local Rng = require("../../Rng")
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Physics = require("./Physics")
local Rules = require("./Rules")

local Cpu = {}

-- Typical miss in points of power, at the start.
local SPREAD: { [string]: number } = { easy = 13.5, medium = 8, hard = 4.3 }

-- How far from the other tank this shot would burst.
local function miss(state: Rules.State, seat: number, angle: number, power: number): number
	local flight = Physics.fly(state.heights, state.tanks, seat, angle, power, state.wind)
	local mark = Physics.tank(state.heights, state.tanks[3 - seat])
	local dx, dy = flight.x - mark.x, flight.y - mark.y
	local own = Physics.damage(state.heights, state.tanks, flight)[seat]
	return math.sqrt(dx * dx + dy * dy) + own + (if flight.hit == "out" then 50 else 0)
end

-- The best shot it can find. `first` is where to start looking.
function Cpu.solve(state: Rules.State, seat: number, first: number): (number, number)
	local angle, power, best = 45, 60, math.huge
	for i = 0, 4 do
		-- 45, 55, 65, 75, 35 in turn, from a different one each time
		local try = 35 + ((first + i) % 5) * 10
		for p = 20, 100, 4 do
			local d = miss(state, seat, try, p)
			if d < best then
				angle, power, best = try, p, d
			end
		end
		Breathe()
		if best < Physics.HIT then
			break
		end
	end
	local middle = power
	for p = math.max(10, middle - 3), math.min(100, middle + 3) do
		local d = miss(state, seat, angle, p)
		if d < best then
			power, best = p, d
		end
	end
	return angle, power
end

-- A rough bell curve with a standard deviation of 1.
local function bell(rng: Rng.Rng): number
	return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
end

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	if state.done or state.turn ~= seat then
		return 0.3, nil
	end
	-- Lets your shell land before taking aim, so the screen never falls behind.
	local flown = #(state.paths[3 - seat] or {}) // 2 * Physics.SAMPLE * Physics.STEP
	local wait = flown + rng:range(0.6, 1.1)
	local angle, power = Cpu.solve(state, seat, rng:int(0, 4))
	local spread = SPREAD[level] * math.max(0.5, 1 - 0.1 * state.turns[seat])
	power = math.clamp(math.floor(power + bell(rng) * spread + 0.5), 10, 100)
	angle = math.clamp(math.floor(angle + bell(rng) * spread * 0.3 + 0.5), 5, 89)
	return wait, { shot = state.count + 1, angle = angle, power = power }
end

return Rounds.cpu(Cpu)
