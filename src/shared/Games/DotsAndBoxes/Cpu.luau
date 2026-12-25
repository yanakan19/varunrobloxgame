--!strict
-- easy: random, usually grabs a free box. medium: grabs boxes and avoids giving
-- them away. hard: also plays chains: it wins the race to be handed the last long
-- ones by counting them, gives away as little as possible, and declines the last
-- two boxes of a chain (the "double cross") when keeping control is worth more.
local Rounds = require("../../Rounds")
local Rules = require("./Rules")

local Cpu = {}

local boxLines, lineBoxes = Rules.boxLines, Rules.lineBoxes
local SOLVE_LIMIT = 11 -- safe moves left at which hard starts solving them exactly

local function neighbour(line: number, box: number): number?
	local pair = lineBoxes[line]
	if pair[1] == box then
		return pair[2]
	end
	return pair[1]
end

local function openLines(lines: { number }, box: number): { number }
	local open = {}
	for _, line in boxLines[box] do
		if lines[line] == 0 then
			table.insert(open, line)
		end
	end
	return open
end

-- A line that gives the opponent no box.
local function isSafe(lines: { number }, line: number): boolean
	for _, box in lineBoxes[line] do
		if Rules.sides(lines, box) >= 2 then
			return false
		end
	end
	return true
end

local function safeLines(lines: { number }): { number }
	local safe = {}
	for line = 1, Rules.LINES do
		if lines[line] == 0 and isSafe(lines, line) then
			table.insert(safe, line)
		end
	end
	return safe
end

-- Chains and loops -----------------------------------------------------------

type Part = { boxes: { number }, loop: boolean }

-- Runs of boxes with exactly two sides open, joined through those sides.
local function parts(lines: { number }): { Part }
	local two: { [number]: { number } } = {}
	for box = 1, Rules.BOXES do
		local open = openLines(lines, box)
		if #open == 2 then
			two[box] = open
		end
	end

	local seen: { [number]: boolean } = {}
	local found: { Part } = {}
	for box = 1, Rules.BOXES do
		if not two[box] or seen[box] then
			continue
		end
		seen[box] = true
		local part: Part = { boxes = { box }, loop = false }
		for side, first in two[box] do
			local line, from = first, box
			while true do
				local nextBox = neighbour(line, from)
				if not nextBox or not two[nextBox] then
					break
				end
				if seen[nextBox] then
					part.loop = part.loop or (nextBox == box and line ~= two[box][3 - side])
					break
				end
				seen[nextBox] = true
				-- One end grows forwards and the other backwards, keeping path order.
				table.insert(part.boxes, if side == 1 then 1 else #part.boxes + 1, nextBox)
				local open = two[nextBox]
				line, from = if open[1] == line then open[2] else open[1], nextBox
			end
		end
		table.insert(found, part)
	end
	return found
end

-- Net boxes (mine minus theirs) for the player who must now open one of `chains`
-- and `loops`, both lists of lengths, with best play from both.
local function endgame(chains: { number }, loops: { number }, memo: { [string]: number }): number
	if #chains == 0 and #loops == 0 then
		return 0
	end
	table.sort(chains)
	table.sort(loops)
	local key = table.concat(chains, ",") .. "|" .. table.concat(loops, ",")
	local known = memo[key]
	if known then
		return known
	end
	local best = -math.huge
	for isLoop, list in { chains, loops } do
		for i, size in list do
			if i > 1 and list[i - 1] == size then
				continue
			end
			table.remove(list, i)
			local rest = endgame(table.clone(chains), table.clone(loops), memo)
			table.insert(list, i, size)
			-- The opponent takes everything and moves on, or leaves the last
			-- two (four in a loop) so that we have to open the next one.
			local theirs = size + rest
			if isLoop == 1 and size >= 3 then
				theirs = math.max(theirs, size - 4 - rest)
			elseif isLoop == 2 and size >= 4 then
				theirs = math.max(theirs, size - 8 - rest)
			end
			best = math.max(best, -theirs)
		end
	end
	memo[key] = best
	return best
end

local function lengths(list: { Part }, skip: number?): ({ number }, { number })
	local chains, loops = {}, {}
	for i, part in list do
		if i ~= skip then
			table.insert(if part.loop then loops else chains, #part.boxes)
		end
	end
	return chains, loops
end

-- Value of a position with no free box, for the player to move, counting only
-- safe moves before the chains are opened. `lines` is restored before returning.
local function solve(
	lines: { number },
	candidates: { number },
	mask: number,
	cache: { [number]: number },
	memo: { [string]: number }
): number
	local known = cache[mask]
	if known then
		return known
	end
	local best = -math.huge
	for i, line in candidates do
		local bit = 2 ^ (i - 1)
		if lines[line] == 0 and isSafe(lines, line) then
			lines[line] = 1
			best = math.max(best, -solve(lines, candidates, mask + bit, cache, memo))
			lines[line] = 0
		end
	end
	if best == -math.huge then
		local chains, loops = lengths(parts(lines))
		best = endgame(chains, loops, memo)
	end
	cache[mask] = best
	return best
end

local function bestSafe(lines: { number }, safe: { number }, rng: any): number
	if #safe > SOLVE_LIMIT then
		return rng:pick(safe)
	end
	local cache, memo = {}, {}
	local best, choices = -math.huge, {}
	for i, line in safe do
		lines[line] = 1
		local value = -solve(lines, safe, 2 ^ (i - 1), cache, memo)
		lines[line] = 0
		if value > best then
			best, choices = value, { line }
		elseif value == best then
			table.insert(choices, line)
		end
	end
	return rng:pick(choices)
end

-- No safe line is left: hand over the cheapest chain or loop.
local function sacrifice(lines: { number }, rng: any): number
	local list = parts(lines)
	local memo = {}
	local best, choice = -math.huge, 1
	for i, part in list do
		local size = #part.boxes
		local chains, loops = lengths(list, i)
		local rest = endgame(chains, loops, memo)
		local theirs = size + rest
		if size >= (if part.loop then 4 else 3) then
			theirs = math.max(theirs, size - (if part.loop then 8 else 4) - rest)
		end
		if -theirs > best then
			best, choice = -theirs, i
		end
	end
	local boxes = list[choice].boxes
	if #boxes == 2 and not list[choice].loop then
		-- Cut between the two, so they can't be declined back to us.
		for _, line in openLines(lines, boxes[1]) do
			if neighbour(line, boxes[1]) == boxes[2] then
				return line
			end
		end
	end
	return rng:pick(openLines(lines, boxes[1]))
end

-- Free boxes -----------------------------------------------------------------

-- Boxes that can be taken in a row, starting from one with a single open side.
type Run = { boxes: { number }, links: { number }, closed: boolean }

local function runs(lines: { number }): { Run }
	local seen: { [number]: boolean } = {}
	local found: { Run } = {}
	for box = 1, Rules.BOXES do
		if seen[box] or Rules.sides(lines, box) ~= 3 then
			continue
		end
		seen[box] = true
		-- links[i] is the line between boxes[i] and boxes[i + 1].
		local run: Run = { boxes = { box }, links = {}, closed = false }
		local line, from = openLines(lines, box)[1], box
		while true do
			local nextBox = neighbour(line, from)
			if not nextBox or seen[nextBox] then
				break
			end
			local open = openLines(lines, nextBox)
			if #open > 2 then
				break
			end
			seen[nextBox] = true
			table.insert(run.boxes, nextBox)
			table.insert(run.links, line)
			if #open == 1 then
				run.closed = true -- free at both ends
				break
			end
			line, from = if open[1] == line then open[2] else open[1], nextBox
		end
		table.insert(found, run)
	end
	return found
end

-- How many boxes a run must hold for declining it to be possible.
local function declineSize(run: Run): number
	return if run.closed then 4 else 2
end

local function capture(lines: { number }, free: { Run }, rng: any): number
	-- Take everything else first and leave the decision for the last run.
	local run = free[1]
	for _, other in free do
		if #other.boxes ~= declineSize(other) then
			run = other
			break
		end
	end
	local take = openLines(lines, run.boxes[1])[1]
	if #free > 1 or #run.boxes ~= declineSize(run) then
		return take
	end

	-- What would the rest be worth to us if we took these and had to move on?
	local after = table.clone(lines)
	for _, box in run.boxes do
		for _, line in openLines(after, box) do
			after[line] = 1
		end
	end
	if #safeLines(after) > 0 then
		return take
	end
	local chains, loops = lengths(parts(after))
	if #chains + #loops == 0 then
		return take
	end
	local rest = endgame(chains, loops, {})
	local size = #run.boxes
	if rest >= -size then
		return take -- taking and opening is as good
	end
	if run.closed then
		return run.links[2] -- splits four into two pairs
	end
	for _, line in openLines(lines, run.boxes[2]) do
		if line ~= run.links[1] then
			return line
		end
	end
	return rng:pick(openLines(lines, run.boxes[1]))
end

-- ---------------------------------------------------------------------------

function Cpu.next(state: Rules.State, _seat: number, level: string, rng: any, _now: number): (number, any?)
	local lines = table.clone(state.lines)
	local open: { number } = {}
	for line = 1, Rules.LINES do
		if lines[line] == 0 then
			table.insert(open, line)
		end
	end
	local free = runs(lines)
	-- Boxes in a row go quickly; thinking moves take a moment.
	local wait = if #free > 0 then rng:range(0.35, 0.55) else rng:range(0.5, 1.1)

	local line: number
	if level == "easy" then
		if #free > 0 and rng:chance(0.75) then
			line = openLines(lines, free[1].boxes[1])[1]
		else
			line = rng:pick(open)
		end
	else
		local safe = safeLines(lines)
		if level == "medium" then
			if #free > 0 then
				line = openLines(lines, free[1].boxes[1])[1]
			else
				line = rng:pick(if #safe > 0 then safe else open)
			end
		elseif #free > 0 then
			line = capture(lines, free, rng)
		elseif #safe > 0 then
			line = bestSafe(lines, safe, rng)
		else
			line = sacrifice(lines, rng)
		end
	end
	return wait, { line = line }
end

return Rounds.cpu(Cpu)
