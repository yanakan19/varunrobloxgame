--!strict
-- The computer captain. It aims from Rules.view, so it knows exactly what a person
-- in its seat would: its own shots, which hit, and the ships already sunk.
--   easy    fires at random and only sometimes follows up a hit
--   medium  hunts on a checkerboard, then works along a ship until it sinks
--   hard    counts every way the ships still afloat could lie
local Rounds = require("../../Rounds")
local Rng = require("../../Rng")
local Rules = require("./Rules")
local Types = require("../../Types")

local SIZE = Rules.SIZE
local CELLS = SIZE * SIZE
local FLEET = Rules.FLEET
local FOLLOW = 0.3 -- how often easy bothers with a hit
local HIT_WEIGHT = 30

local Cpu = {}

local function neighbour(cell: number, dx: number, dy: number): number?
	local x, y = (cell - 1) % SIZE + dx, (cell - 1) // SIZE + dy
	if x < 0 or x >= SIZE or y < 0 or y >= SIZE then
		return nil
	end
	return y * SIZE + x + 1
end

local DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function around(shots: { number }, hits: { [number]: boolean }, inLine: boolean): { number }
	local out: { number } = {}
	for cell in hits do
		for _, d in DIRECTIONS do
			-- In line: only past the end of two hits that already sit side by side.
			local behind = neighbour(cell, -d[1], -d[2])
			local ahead = neighbour(cell, d[1], d[2])
			if ahead and shots[ahead] == 0 and (not inLine or (behind and hits[behind])) then
				table.insert(out, ahead)
			end
		end
	end
	table.sort(out) -- `hits` has no order of its own
	return out
end

local function probable(
	shots: { number },
	hits: { [number]: boolean },
	sunkCells: { [number]: boolean },
	afloat: { number },
	targeting: boolean
): { number }
	local weight = table.create(CELLS, 0)
	for _, length in afloat do
		for c = 1, CELLS do
			for _, v in { false, true } do
				local cells = Rules.cells(c, v, length)
				if not cells then
					continue
				end
				local through, open = 0, true
				for _, cell in cells do
					if shots[cell] == 1 or shots[cell] == 3 or sunkCells[cell] then
						open = false
						break
					end
					if hits[cell] then
						through += 1
					end
				end
				if open and (not targeting or through > 0) then
					local w = HIT_WEIGHT ^ through
					for _, cell in cells do
						weight[cell] += w
					end
				end
			end
		end
	end
	local best, choices = 0, {}
	for cell = 1, CELLS do
		if shots[cell] == 0 then
			if weight[cell] > best then
				best, choices = weight[cell], { cell }
			elseif weight[cell] == best then
				table.insert(choices, cell)
			end
		end
	end
	return choices
end

local function aim(view: any, seat: number, level: Types.Level, rng: Rng.Rng): number
	local shots: { number } = view.shots[seat]
	local sunkCells: { [number]: boolean } = {}
	local afloat = table.clone(FLEET)
	local gone: { [number]: boolean } = {}
	for _, ship in view.sunk[3 - seat] do
		gone[ship.i] = true
		for _, cell in Rules.cells(ship.c, ship.v, FLEET[ship.i]) :: { number } do
			sunkCells[cell] = true
		end
	end
	for i = #FLEET, 1, -1 do
		if gone[i] then
			table.remove(afloat, i)
		end
	end

	local hits: { [number]: boolean } = {}
	local open: { number } = {}
	local targeting = false
	for cell = 1, CELLS do
		if shots[cell] == 0 then
			table.insert(open, cell)
		elseif shots[cell] == 2 and not sunkCells[cell] then
			hits[cell] = true
			targeting = true
		end
	end

	if level == "hard" then
		return rng:pick(probable(shots, hits, sunkCells, afloat, targeting))
	end

	if targeting and (level == "medium" or rng:chance(FOLLOW)) then
		if level == "medium" then
			local line = around(shots, hits, true)
			if #line > 0 then
				return rng:pick(line)
			end
		end
		local near = around(shots, hits, false)
		if #near > 0 then
			return rng:pick(near)
		end
	end

	if level == "medium" then
		local checker: { number } = {}
		for _, cell in open do
			if ((cell - 1) % SIZE + (cell - 1) // SIZE) % 2 == 0 then
				table.insert(checker, cell)
			end
		end
		if #checker > 0 then
			return rng:pick(checker) :: number
		end
	end
	return rng:pick(open)
end

function Cpu.next(state: any, seat: number, level: Types.Level, rng: Rng.Rng, _now: number): (number, any?)
	local view = Rules.view(state, seat)
	if view.phase == "place" then
		if view.ready[seat] then
			return 0.5, nil
		end
		return rng:range(0.5, 1.2), { ships = Rules.random(rng) }
	end
	if view.turn ~= seat then
		return 0.5, nil
	end
	return rng:range(0.5, 1.2), { cell = aim(view, seat, level, rng) }
end

return Rounds.cpu(Cpu)
