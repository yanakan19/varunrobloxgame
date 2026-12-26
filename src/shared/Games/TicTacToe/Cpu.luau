--!strict
-- easy: mostly random. medium: wins and blocks. hard: never loses.
local Breathe = require("../../Breathe")
local Rules = require("./Rules")

local Cpu = {}

local function winningCell(cells: { number }, seat: number): number?
	for cell = 1, 9 do
		if cells[cell] == 0 then
			cells[cell] = seat
			local won = Rules.line(cells, seat) ~= nil
			cells[cell] = 0
			if won then
				return cell
			end
		end
	end
	return nil
end

-- Score for `me` with `seat` to move. Quicker wins score higher.
local function search(cells: { number }, seat: number, me: number, depth: number): number
	if Rules.line(cells, 3 - seat) then
		return if 3 - seat == me then 10 - depth else depth - 10
	end
	local best: number? = nil
	for cell = 1, 9 do
		if cells[cell] == 0 then
			cells[cell] = seat
			local score = search(cells, 3 - seat, me, depth + 1)
			cells[cell] = 0
			if not best or (if seat == me then score > best else score < best) then
				best = score
			end
		end
	end
	return best or 0
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	local cells = table.clone(state.cells)
	local open: { number } = {}
	for cell = 1, 9 do
		if cells[cell] == 0 then
			table.insert(open, cell)
		end
	end
	local wait = rng:range(0.5, 1.1)

	if level == "easy" and rng:chance(0.7) then
		return wait, { cell = rng:pick(open) }
	end
	if level ~= "hard" then
		local cell = winningCell(cells, seat) or winningCell(cells, 3 - seat) or rng:pick(open)
		return wait, { cell = cell }
	end

	-- Every first move draws with perfect play, so open with a random one.
	if #open == 9 then
		return wait, { cell = rng:pick({ 1, 3, 5, 7, 9 }) }
	end
	local best, choices = -math.huge, {}
	for _, cell in open do
		Breathe()
		cells[cell] = seat
		local score = search(cells, 3 - seat, seat, 1)
		cells[cell] = 0
		if score > best then
			best, choices = score, { cell }
		elseif score == best then
			table.insert(choices, cell)
		end
	end
	return wait, { cell = rng:pick(choices) }
end

return Cpu
