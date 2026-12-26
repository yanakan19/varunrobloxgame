--!strict
-- easy: mostly any colour. medium: takes the biggest gain now. hard: looks four
-- moves ahead and counts the ground it is closer to. The whole board is public.
local Rounds = require("../../Rounds")
local Breathe = require("../../Breathe")
local Rules = require("./Rules")

local Cpu = {}

local DEPTH = 4

local function legal(colour: { number }): { number }
	local out = {}
	for c = 1, Rules.COLOURS do
		if c ~= colour[1] and c ~= colour[2] then
			table.insert(out, c)
		end
	end
	return out
end

-- Steps from a seat's area to every free tile, through free tiles only.
local function reach(owner: { number }, seat: number): { number }
	local distance: { number } = {}
	local queue: { number } = {}
	for cell = 1, Rules.CELLS do
		if owner[cell] == seat then
			distance[cell] = 0
			table.insert(queue, cell)
		end
	end
	local head = 1
	while head <= #queue do
		local cell = queue[head]
		for _, other in Rules.NEIGHBOURS[cell] do
			if owner[other] == 0 and distance[other] == nil then
				distance[other] = distance[cell] + 1
				table.insert(queue, other)
			end
		end
		head += 1
	end
	return distance
end

-- Tiles held, plus ground walled off for one side, plus a share of the ground
-- that side is nearer to.
local function evaluate(owner: { number }, me: number): number
	local mine, theirs = reach(owner, me), reach(owner, 3 - me)
	local score = 0
	for cell = 1, Rules.CELLS do
		local who = owner[cell]
		if who == me then
			score += 1
		elseif who ~= 0 then
			score -= 1
		else
			local a, b = mine[cell], theirs[cell]
			if a and not b then
				score += 0.9
			elseif b and not a then
				score -= 0.9
			elseif a and b and a ~= b then
				score += if a < b then 0.35 else -0.35
			end
		end
	end
	return score
end

-- Applies a pick to copies, leaving the originals alone.
local function after(cells: { number }, owner: { number }, colour: { number }, seat: number, c: number)
	local newCells, newOwner, newColour = table.clone(cells), table.clone(owner), table.clone(colour)
	for _, cell in Rules.gains(cells, owner, seat, c) do
		newOwner[cell] = seat
	end
	for cell = 1, Rules.CELLS do
		if newOwner[cell] == seat then
			newCells[cell] = c
		end
	end
	newColour[seat] = c
	return newCells, newOwner, newColour
end

local function search(
	cells: { number },
	owner: { number },
	colour: { number },
	seat: number,
	me: number,
	depth: number,
	alpha: number,
	beta: number
): number
	if depth == 0 or not table.find(owner, 0) then
		return evaluate(owner, me)
	end
	local maximise = seat == me
	local best = if maximise then -math.huge else math.huge
	for _, c in legal(colour) do
		local a, b, d = after(cells, owner, colour, seat, c)
		local score = search(a, b, d, 3 - seat, me, depth - 1, alpha, beta)
		if maximise then
			best = math.max(best, score)
			alpha = math.max(alpha, score)
		else
			best = math.min(best, score)
			beta = math.min(beta, score)
		end
		if alpha >= beta then
			break
		end
	end
	return best
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	local wait = rng:range(0.5, 1.1)
	local options = legal(state.colour)
	if level == "easy" and rng:chance(0.6) then
		return wait, { colour = rng:pick(options) }
	end

	local best, choices = -math.huge, {}
	for _, c in options do
		local score
		if level == "hard" then
			Breathe()
			local a, b, d = after(state.cells, state.owner, state.colour, seat, c)
			score = search(a, b, d, 3 - seat, seat, DEPTH - 1, -math.huge, math.huge)
		else
			score = #Rules.gains(state.cells, state.owner, seat, c)
		end
		if score > best + 1e-9 then
			best, choices = score, { c }
		elseif score > best - 1e-9 then
			table.insert(choices, c)
		end
	end
	return wait, { colour = rng:pick(choices) }
end

return Rounds.cpu(Cpu)
