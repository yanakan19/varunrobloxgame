--!strict
-- The computer player. It never looks at the other side's choice: it guesses a
-- few things they might do, tries some plans of its own against the guesses and
-- keeps the best. A level is how many plans it tries and how shaky its aim is.
local Breathe = require("../../Breathe")
local Physics = require("./Physics")
local Rounds = require("../../Rounds")
local Rules = require("./Rules")

local Cpu = {}

type Skill = { plans: number, guesses: number, shake: number, idle: number }
local SKILL: { [string]: Skill } = {
	easy = { plans = 1, guesses = 0, shake = 0.45, idle = 0.35 },
	medium = { plans = 2, guesses = 2, shake = 0.16, idle = 0.05 },
	hard = { plans = 3, guesses = 1, shake = 0.1, idle = 0 },
}

local function move(x: number, y: number, power: number, side: number): Physics.Move
	-- `side` nudges the direction sideways: no angles needed.
	local dx, dy = x - y * side, y + x * side
	local length = math.sqrt(dx * dx + dy * dy)
	if length == 0 then
		return { x = 0, y = 0 }
	end
	power = math.max(0, math.min(power, 0.999))
	return { x = dx / length * power, y = dy / length * power }
end

Cpu.SKILL = SKILL -- for tuning

-- A sensible set of moves for one seat: go for one of theirs, or back off from
-- the edge that is about to go.
local function plan(
	pucks: { Physics.Puck },
	seat: number,
	nextHalf: number,
	rng: any,
	shake: number,
	idle: number
): { Physics.Move }
	local moves = {}
	local first = (seat - 1) * Rules.PUCKS
	local other = (2 - seat) * Rules.PUCKS
	for i = 1, Rules.PUCKS do
		local own = pucks[first + i]
		moves[i] = { x = 0, y = 0 }
		if own.out or rng:float() < idle then
			continue
		end
		local edge = math.max(math.abs(own.x), math.abs(own.y))
		local aim: Physics.Puck? = nil
		local near = math.huge
		for j = 1, Rules.PUCKS do
			local them = pucks[other + j]
			if not them.out then
				local dx, dy = them.x - own.x, them.y - own.y
				-- mostly the nearest, sometimes another
				local d = math.sqrt(dx * dx + dy * dy) * rng:range(0.6, 1.4)
				if d < near then
					aim, near = them, d
				end
			end
		end
		local side = rng:range(-shake, shake)
		local back = edge > nextHalf - 3 and rng:float() < 0.6
		if back or not aim or rng:float() < 0.12 then
			local x, y = -own.x + rng:range(-12, 12), -own.y + rng:range(-12, 12)
			local far = math.sqrt(x * x + y * y)
			moves[i] = move(x, y, far * rng:range(0.45, 0.85) / Physics.REACH, side)
		else
			local x, y = aim.x - own.x, aim.y - own.y
			local far = math.sqrt(x * x + y * y)
			local power = (far + rng:range(2, 30)) / Physics.REACH
			moves[i] = move(x, y, power * (1 + rng:range(-shake, shake)), side)
		end
	end
	return moves
end

local function worth(after: { Physics.Puck }, seat: number, nextHalf: number): number
	local score = 0
	for i, puck in after do
		local mine = (i - 1) // Rules.PUCKS + 1 == seat
		if not puck.out then
			-- staying on counts, and so does staying away from the edge
			local room = (nextHalf - math.max(math.abs(puck.x), math.abs(puck.y))) / nextHalf
			local value = 10 + 2 * room
			score += if mine then value else -value
		end
	end
	return score
end

local function choose(state: any, seat: number, level: string, rng: any): { Physics.Move }
	local skill = SKILL[level] or SKILL.medium
	local half, nextHalf = state.half, Rules.halfFor(state.volley + 1)
	local guesses = {}
	for g = 1, skill.guesses do
		guesses[g] = plan(state.pucks, 3 - seat, nextHalf, rng, 0.15, 0.1)
	end
	local best, bestScore = plan(state.pucks, seat, nextHalf, rng, skill.shake, skill.idle), -math.huge
	if skill.guesses == 0 then
		return best
	end
	local still = { x = 0, y = 0 }
	for n = 1, skill.plans do
		-- now and then holding everything still is the thing to do
		local mine = if n == 1
			then { still, still, still, still }
			else plan(state.pucks, seat, nextHalf, rng, skill.shake, skill.idle)
		local total = 0
		for _, theirs in guesses do
			local moves = {}
			for i = 1, Rules.PUCKS do
				moves[(seat - 1) * Rules.PUCKS + i] = mine[i]
				moves[(2 - seat) * Rules.PUCKS + i] = theirs[i]
			end
			total += worth((Rules.resolve(state.pucks, moves, half, nextHalf)), seat, nextHalf)
		end
		Breathe()
		if total > bestScore then
			best, bestScore = mine, total
		end
	end
	return best
end

function Cpu.next(state: any, seat: number, level: string, rng: any, _now: number): (number, any?)
	if state.done or state.phase ~= "aim" or state.picks[seat] then
		return 0.2, nil
	end
	return rng:range(1, 2.5), { volley = state.volley, moves = choose(state, seat, level, rng) }
end

return Rounds.cpu(Cpu)
