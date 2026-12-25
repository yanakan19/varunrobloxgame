--!strict
-- The computer player: it lands a throw's distance from the place, as a person
-- who roughly knows where it is would. Famous places get nearer pins. A level
-- only stretches or shrinks that miss.
local Rules = require("./Rules")
local Places = require("./Places")

local Cpu = {}

local SPREAD: { [string]: number } = { easy = 1.35, medium = 1, hard = 0.78 }
-- km: the usual miss of the person these levels are measured against, by tier.
Cpu.MISS = { 350, 700, 1200 }

local tiers: { [string]: number } = {}
for tier, list in Places do
	for _, place in list do
		tiers[place.name] = tier
	end
end

-- A pin about `scale` km from the place, any way round.
function Cpu.throw(place: Places.Place, scale: number, rng: any): Rules.Pin
	local km = scale * math.sqrt(-2 * math.log(1 - rng:float() * 0.999))
	local bearing = rng:range(0, 2 * math.pi)
	local lat = math.clamp(place.lat + km * math.cos(bearing) / 111.2, -89, 89)
	local shrink = math.max(0.2, math.cos(math.rad(place.lat)))
	local lon = place.lon + km * math.sin(bearing) / (111.2 * shrink)
	return { lat = lat, lon = (lon + 180) % 360 - 180 }
end

function Cpu.scale(name: string): number
	return Cpu.MISS[tiers[name] or 2]
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, now: number): (number, any?)
	if state.done or state.phase ~= "ask" or state.pins[seat] then
		return 0.2, nil
	end
	local place = state.places[state.round]
	local pin = Cpu.throw(place, Cpu.scale(place.name) * (SPREAD[level] or 1), rng)
	local wait = rng:range(3, 7) - (now - state.phaseAt)
	return math.max(0.1, wait), { round = state.round, lat = pin.lat, lon = pin.lon }
end

return Cpu
