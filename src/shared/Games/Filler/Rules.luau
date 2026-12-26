--!strict
-- Filler: take turns picking a colour; your area turns that colour and absorbs
-- the tiles of that colour that touch it. Most tiles wins.
-- Board is 8 wide by 7 high, numbered left to right, top to bottom. Seat 1 starts
-- bottom left, seat 2 top right, so turning the board round is cell -> 57 - cell.
-- Action: { colour = 1..6 }, neither player's current colour.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type State = {
	cells: { number }, -- colour 1..6
	owner: { number }, -- 0 nobody, otherwise the seat
	colour: { number }, -- each seat's current colour
	turn: number,
	moves: number,
	idle: number, -- moves in a row that took nothing
	done: boolean,
}

local Rules = {
	turnSeconds = 20,
	WIDTH = 8,
	HEIGHT = 7,
	COLOURS = 6,
	HOME = { 49, 8 },
}

local CELLS = Rules.WIDTH * Rules.HEIGHT
Rules.CELLS = CELLS

-- The two tiles next to each corner, sideways one first.
local BESIDE = { { 50, 41 }, { 7, 16 } }

-- Guards against two players who refuse to take anything.
local MAX_IDLE = 10
local MAX_MOVES = 90

local NEIGHBOURS: { { number } } = {}
for cell = 1, CELLS do
	local x, y = (cell - 1) % Rules.WIDTH, (cell - 1) // Rules.WIDTH
	local list: { number } = {}
	if x > 0 then
		table.insert(list, cell - 1)
	end
	if x < Rules.WIDTH - 1 then
		table.insert(list, cell + 1)
	end
	if y > 0 then
		table.insert(list, cell - Rules.WIDTH)
	end
	if y < Rules.HEIGHT - 1 then
		table.insert(list, cell + Rules.WIDTH)
	end
	NEIGHBOURS[cell] = list
end
Rules.NEIGHBOURS = NEIGHBOURS

function Rules.new(seed: number, first: number): State
	local rng = Rng.new(seed)
	local second = 3 - first
	local beside = BESIDE[first]
	local cells: { number } = {}
	repeat
		-- No two neighbours share a colour, so nobody absorbs anything before moving.
		for cell = 1, CELLS do
			local choices = {}
			for colour = 1, Rules.COLOURS do
				local left = (cell - 1) % Rules.WIDTH > 0 and cells[cell - 1] == colour
				local above = cell > Rules.WIDTH and cells[cell - Rules.WIDTH] == colour
				if not left and not above then
					table.insert(choices, colour)
				end
			end
			cells[cell] = rng:pick(choices)
		end
	until cells[Rules.HOME[1]] ~= cells[Rules.HOME[2]]
		and cells[beside[1]] == cells[beside[2]]
		and cells[beside[1]] ~= cells[Rules.HOME[second]]

	local owner = table.create(CELLS, 0)
	owner[Rules.HOME[1]] = 1
	owner[Rules.HOME[2]] = 2
	-- Moving first is worth a lot here. To even it out the second player starts
	-- with two tiles, while the first can always open by taking two.
	owner[BESIDE[second][1]] = second
	cells[BESIDE[second][1]] = cells[Rules.HOME[second]]
	return {
		cells = cells,
		owner = owner,
		colour = { cells[Rules.HOME[1]], cells[Rules.HOME[2]] },
		turn = first,
		moves = 0,
		idle = 0,
		done = false,
	}
end

function Rules.turn(state: State): number
	return state.turn
end

-- The tiles `seat` would gain by picking `colour`. Does not change anything.
function Rules.gains(cells: { number }, owner: { number }, seat: number, colour: number): { number }
	local taken: { number } = {}
	local seen: { [number]: boolean } = {}
	local queue: { number } = {}
	for cell = 1, CELLS do
		if owner[cell] == seat then
			table.insert(queue, cell)
		end
	end
	local head = 1
	while head <= #queue do
		for _, other in NEIGHBOURS[queue[head]] do
			if owner[other] == 0 and cells[other] == colour and not seen[other] then
				seen[other] = true
				table.insert(taken, other)
				table.insert(queue, other)
			end
		end
		head += 1
	end
	return taken
end

function Rules.count(owner: { number }, seat: number): number
	local n = 0
	for cell = 1, CELLS do
		if owner[cell] == seat then
			n += 1
		end
	end
	return n
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local colour = (action :: any).colour
	return Check.int(colour, 1, Rules.COLOURS) and colour ~= state.colour[1] and colour ~= state.colour[2]
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local colour: number = action.colour
	local gained = Rules.gains(state.cells, state.owner, seat, colour)
	for _, cell in gained do
		state.owner[cell] = seat
	end
	for cell = 1, CELLS do
		if state.owner[cell] == seat then
			state.cells[cell] = colour
		end
	end
	state.colour[seat] = colour
	state.moves += 1
	state.idle = if #gained > 0 then 0 else state.idle + 1
	state.done = not table.find(state.owner, 0) or state.idle >= MAX_IDLE or state.moves >= MAX_MOVES
	state.turn = 3 - seat
	-- The pause covers the ripple the view plays.
	return { { kind = "pick", seat = seat, colour = colour, gained = gained, pause = 0.9 } }
end

-- A player who runs out of time takes something if they can, not the best thing.
function Rules.timeout(state: State, seat: number): any
	local spare: number? = nil
	for colour = 1, Rules.COLOURS do
		if colour ~= state.colour[1] and colour ~= state.colour[2] then
			if #Rules.gains(state.cells, state.owner, seat, colour) > 0 then
				return { colour = colour }
			end
			spare = spare or colour
		end
	end
	return { colour = spare }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = Rules.count(state.owner, 1), Rules.count(state.owner, 2)
	return { winner = if a == b then 0 elseif a > b then 1 else 2, reason = "tiles", score = { a, b } }
end

function Rules.view(state: State, _seat: number): any
	return {
		cells = state.cells,
		owner = state.owner,
		colour = state.colour,
		turn = state.turn,
		score = { Rules.count(state.owner, 1), Rules.count(state.owner, 2) },
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3, 5 }, usual = 1 })
