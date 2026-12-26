--!strict
-- The computer player. It never looks at the other side's choice, nor the seed:
-- only at the kicks already taken in this match. With five equal spots nothing
-- beats a player who picks at random, so the levels differ in what they make of
-- habits. Hard reads yours: it dives where you shoot most and shoots where you
-- dive least. Easy has habits of its own: it often does what it did last time,
-- and otherwise leans the wrong way about yours. Medium just picks.
local Rules = require("./Rules")

local Cpu = {}

local READ = 1 -- how often hard acts on what it has seen
local SHARP = 3 -- how strongly a habit draws it
local REPEAT = 0.4 -- how often easy does the same again
local WRONG = 1 -- and, when not, how often it leans the wrong way

-- A spot drawn by how often it was `seen`: much more the usual ones (`want` 1) or
-- the rare ones (-1), but never for certain, so it cannot be led by the nose.
local function lean(seen: { number }, want: number, rng: any): number
	local weights = { 0.4, 0.4, 0.4, 0.4, 0.4 }
	for i, spot in seen do
		-- what was done lately counts a little more
		weights[spot] += 1 + i * 0.05
	end
	local total = 0
	for spot, n in weights do
		weights[spot] = n ^ (want * SHARP)
		total += weights[spot]
	end
	local roll = rng:float() * total
	for spot, n in weights do
		roll -= n
		if roll < 0 then
			return spot
		end
	end
	return 5
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	if state.done or state.phase ~= "aim" or state.picks[seat] then
		return 0.2, nil
	end
	local shooting = seat == state.shooter
	-- what they did in the other role to mine now, and what I did in this one
	local theirs, mine = {}, {}
	for _, kick in state.history do
		local iShot = kick.shooter == seat
		if iShot == shooting then
			table.insert(theirs, if shooting then kick.dive else kick.spot)
			table.insert(mine, if shooting then kick.spot else kick.dive)
		end
	end
	local spot = rng:int(1, Rules.SPOTS)
	if level == "hard" then
		if #theirs > 0 and rng:float() < READ then
			spot = lean(theirs, if shooting then -1 else 1, rng)
		end
	elseif level == "easy" then
		if #mine > 0 and rng:float() < REPEAT then
			spot = mine[#mine]
		elseif #theirs > 0 and rng:float() < WRONG then
			spot = lean(theirs, if shooting then 1 else -1, rng)
		end
	end
	return rng:range(0.8, 2), { kick = state.kick, spot = spot }
end

return Cpu
