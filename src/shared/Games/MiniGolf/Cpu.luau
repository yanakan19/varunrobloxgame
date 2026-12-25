--!strict
-- Tries strokes in its head, keeps the one that leaves the shortest walk to the
-- cup, then fumbles it a little according to level.
local Breathe = require("../../Breathe")
local Types = require("../../Types")
local Holes = require("./Holes")
local Physics = require("./Physics")
local Rules = require("./Rules")

local Cpu = {}

local CELL = 4
local COLS, ROWS = Holes.W // CELL, Holes.H // CELL

-- aim: sideways error as a share of the direction. power: error in power.
-- dirs, powers: how many strokes it considers. blunder: chance of a wild one.
type Skill = { aim: number, power: number, dirs: number, powers: number, refine: number, blunder: number }
local LEVELS: { [string]: Skill } = {
	easy = { aim = 0.128, power = 0.113, dirs = 24, powers = 6, refine = 0, blunder = 0.12 },
	medium = { aim = 0.073, power = 0.069, dirs = 36, powers = 7, refine = 0, blunder = 0.05 },
	hard = { aim = 0.05, power = 0.047, dirs = 48, powers = 9, refine = 30, blunder = 0.01 },
}

Cpu.LEVELS = LEVELS

local fields: { [Holes.Hole]: { number } } = {}

-- Walking distance from every cell to the cup, going round walls and water.
local function field(hole: Holes.Hole): { number }
	local found = fields[hole]
	if found then
		return found
	end
	local open = {}
	local function covered(rects: { any }, x: number, y: number, pad: number): boolean
		for _, r in rects do
			if x > r.x - pad and x < r.x + r.w + pad and y > r.y - pad and y < r.y + r.h + pad then
				return true
			end
		end
		return false
	end
	for i = 1, COLS * ROWS do
		local x = ((i - 1) % COLS + 0.5) * CELL
		local y = ((i - 1) // COLS + 0.5) * CELL
		local blocked = covered(hole.walls, x, y, 2) or covered(hole.water, x, y, 1)
		for _, b in hole.bumpers do
			blocked = blocked or (x - b.x) * (x - b.x) + (y - b.y) * (y - b.y) < b.r * b.r
		end
		open[i] = not blocked
	end
	local distance: { number } = table.create(COLS * ROWS, 1000)
	local start = math.floor(hole.cup.y / CELL) * COLS + math.floor(hole.cup.x / CELL) + 1
	distance[start] = 0
	-- a few hundred cells: relaxing a queue is plenty fast
	local queue = { start }
	local head = 1
	while queue[head] do
		local i = queue[head]
		head += 1
		local col, row = (i - 1) % COLS, (i - 1) // COLS
		for dy = -1, 1 do
			for dx = -1, 1 do
				local c, r = col + dx, row + dy
				if c >= 0 and c < COLS and r >= 0 and r < ROWS then
					local j = r * COLS + c + 1
					local step = distance[i] + (if dx ~= 0 and dy ~= 0 then 1.414 else 1) * CELL
					if open[j] and step < distance[j] then
						distance[j] = step
						table.insert(queue, j)
					end
				end
			end
		end
	end
	fields[hole] = distance
	return distance
end

-- Lower is better: how far the ball still has to go after this stroke.
function Cpu.rate(hole: Holes.Hole, flight: Physics.Flight): number
	if flight.outcome == "sunk" then
		return -100 + flight.time
	elseif flight.outcome == "water" then
		return 2000
	end
	local col = math.clamp(math.floor(flight.x / CELL), 0, COLS - 1)
	local row = math.clamp(math.floor(flight.y / CELL), 0, ROWS - 1)
	local dx, dy = flight.x - hole.cup.x, flight.y - hole.cup.y
	local straight = math.sqrt(dx * dx + dy * dy)
	local walk = field(hole)[row * COLS + col + 1]
	return math.min(walk, 600) + straight * 0.05
end

type Shot = { x: number, y: number, power: number, rating: number }

local function unit(x: number, y: number): (number, number)
	local length = math.sqrt(x * x + y * y)
	return x / length, y / length
end

local function choose(hole: Holes.Hole, from: Holes.Point, skill: Skill, rng: any): Shot
	local best: Shot = { x = 0, y = -1, power = 0.4, rating = math.huge }
	local tried = 0
	local function try(x: number, y: number, power: number)
		local rating = Cpu.rate(hole, Physics.simulate(hole, from.x, from.y, x, y, power))
		if rating < best.rating then
			best = { x = x, y = y, power = power, rating = rating }
		end
		tried += 1
		if tried % 32 == 0 then
			Breathe()
		end
	end
	local turn = rng:float()
	for i = 1, skill.dirs do
		local angle = (i + turn) / skill.dirs * 2 * math.pi
		for p = 1, skill.powers do
			try(math.cos(angle), math.sin(angle), (p - 0.5) / skill.powers)
		end
	end
	for _ = 1, skill.refine do
		local x, y = unit(best.x + rng:range(-0.06, 0.06), best.y + rng:range(-0.06, 0.06))
		try(x, y, math.clamp(best.power + rng:range(-0.04, 0.04), 0, 1))
	end
	return best
end

-- One stroke as a player of this skill would hit it.
function Cpu.stroke(hole: Holes.Hole, from: Holes.Point, skill: Skill, rng: any): (number, number, number)
	local shot = choose(hole, from, skill, rng)
	local aim, power = skill.aim, skill.power
	if rng:chance(skill.blunder) then
		aim, power = aim * 3, power * 3
	end
	local off = (rng:float() + rng:float() - 1) * aim * 1.6
	local x, y = unit(shot.x - shot.y * off, shot.y + shot.x * off)
	return x, y, math.clamp(shot.power + (rng:float() + rng:float() - 1) * power * 1.6, 0, 1)
end

function Cpu.next(state: Rules.State, seat: number, level: Types.Level, rng: any, now: number): (number, any?)
	if Rules.done(state, seat) or state.over then
		return 1, nil
	end
	local skill = LEVELS[level]
	local index = state.hole[seat]
	local hole = Rules.hole(state, index)
	local x, y, strength = Cpu.stroke(hole, state.ball[seat], skill, rng)
	-- wait for the ball, then take a moment (longer on reaching a new hole)
	local settle = math.max(0, state.restAt[seat] - now)
	local think = rng:range(0.5, 1.2) + (if state.strokes[seat] == 0 and index > 1 then 1.2 else 0)
	return settle + think, { x = x, y = y, power = strength }
end

return Cpu
