--!strict
-- The computer player. It never looks at the other side's choice: only at which
-- kick it is and at the kicks already taken. A level is how often it thinks the
-- choice through instead of just picking a spot.
local Rules = require("./Rules")

local Cpu = {}

local SMART: { [string]: number } = { easy = 0, medium = 0.05, hard = 0.35 }
local CLUMSY: { [string]: number } = { easy = 0.75, medium = 0.25, hard = 0 }
local TRIES = 24

local function side(rng: any): number
	return if rng:float() < 0.5 then -1 else 1
end

local function anyShot(rng: any): Rules.Shot
	return {
		x = if rng:float() < 0.15 then rng:range(-0.2, 0.2) else side(rng) * rng:range(0.4, 0.9),
		y = rng:range(0.05, 0.75),
		power = rng:range(0.4, 0.8),
	}
end

local function anyDive(rng: any): Rules.Dive
	return {
		x = if rng:float() < 0.2 then rng:range(-0.15, 0.15) else side(rng) * rng:range(0.35, 0.85),
		y = rng:range(0.15, 0.65),
		early = rng:range(0.2, 0.9),
	}
end

-- The shot the fewest of a spread of likely dives would stop, leaning away from
-- where this keeper has been going.
local function shoot(state: Rules.State, keeper: number, rng: any): Rules.Shot
	local dives = {}
	for i = 1, TRIES do
		dives[i] = anyDive(rng)
	end
	for _, kick in state.history do
		if kick.shooter ~= keeper then
			table.insert(dives, kick.dive)
			table.insert(dives, kick.dive)
		end
	end
	local best, bestScore = anyShot(rng), -1
	for _ = 1, TRIES do
		local shot: Rules.Shot = {
			x = side(rng) * rng:range(0.3, 0.96),
			y = rng:range(0.05, 0.9),
			power = rng:range(0.45, 0.85),
		}
		local score = 0
		for _, dive in dives do
			if Rules.resolve(1, shot, dive).outcome == "goal" then
				score += 1
			end
		end
		if score > bestScore then
			best, bestScore = shot, score
		end
	end
	return best
end

local function save(state: Rules.State, shooter: number, rng: any): Rules.Dive
	local shots = {}
	for i = 1, TRIES do
		shots[i] = anyShot(rng)
	end
	for _, kick in state.history do
		if kick.shooter == shooter then
			table.insert(shots, kick.shot)
			table.insert(shots, kick.shot)
		end
	end
	local best, bestScore = anyDive(rng), -1
	for _ = 1, TRIES do
		local dive = anyDive(rng)
		local score = 0
		for _, shot in shots do
			if Rules.resolve(1, shot, dive).outcome == "save" then
				score += 1
			end
		end
		if score > bestScore then
			best, bestScore = dive, score
		end
	end
	return best
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	if state.done or state.phase ~= "aim" or state.picks[seat] then
		return 0.2, nil
	end
	local shooting = seat == state.shooter
	local clumsy = rng:float() < CLUMSY[level]
	local smart = rng:float() < SMART[level]
	local pick: any
	if clumsy then
		-- Weak and near the middle, or a dive that hardly goes anywhere.
		pick = if shooting
			then { x = rng:range(-0.45, 0.45), y = rng:range(0.05, 0.4), power = rng:range(0.2, 0.55) }
			else { x = rng:range(-0.3, 0.3), y = rng:range(0.2, 0.5), early = rng:range(0.6, 1) }
	elseif shooting then
		pick = table.clone(if smart then shoot(state, 3 - seat, rng) else anyShot(rng))
	else
		pick = table.clone(if smart then save(state, 3 - seat, rng) else anyDive(rng))
	end
	pick.kick = state.kick
	return rng:range(0.8, 2), pick
end

return Cpu
