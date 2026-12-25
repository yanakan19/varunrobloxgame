--!strict
-- Sea Battle on an 8 by 8 sea (a square is 44 px on a phone; 9 by 9 is not).
-- Both players place at once (turn 0), then take turns firing; a hit fires again.
-- Ships never touch, not even at a corner, so sinking one clears the squares around
-- it: they become known water (shot 3) for the shooter.
-- Cells are 1..64, left to right and top to bottom.
-- Actions: { ships = { { c = cell, v = vertical }, ... in FLEET order } } then { cell = 1..64 }
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type Ship = { c: number, v: boolean } -- top or left end, and which way it runs
export type Sunk = { i: number, c: number, v: boolean }
export type State = {
	phase: "place" | "fire" | "done",
	turn: number,
	ships: { { Ship } }, -- by owner; a random layout until that player sends their own
	ready: { boolean },
	shots: { { number } }, -- by shooter: 0 untried, 1 miss, 2 hit, 3 cleared by smoke
	sunk: { { Sunk } }, -- by owner, in the order they went down
	salt: number, -- for shots the clock takes
	winner: number,
}

local SIZE = 8
local CELLS = SIZE * SIZE
local FLEET = { 4, 3, 3, 2, 2 }
local PLACE = 45
local GRACE = 1 -- the layout a client sends at the last moment may still be on its way

local Rules = {
	turnSeconds = 25,
	SIZE = SIZE,
	FLEET = FLEET,
	PLACE = PLACE,
}

-- The squares a ship covers, or nil if it runs off the sea.
function Rules.cells(c: number, v: boolean, length: number): { number }?
	local x, y = (c - 1) % SIZE, (c - 1) // SIZE
	if (if v then y else x) + length > SIZE then
		return nil
	end
	local out = {}
	for k = 0, length - 1 do
		out[k + 1] = c + k * (if v then SIZE else 1)
	end
	return out
end

-- Square -> index of the ship on it. Ships not yet listed are skipped.
function Rules.occupied(ships: { Ship }, skip: number?): { [number]: number }
	local taken: { [number]: number } = {}
	for i, ship in ships do
		if i ~= skip then
			for _, cell in Rules.cells(ship.c, ship.v, FLEET[i]) or {} do
				taken[cell] = i
			end
		end
	end
	return taken
end

-- Every square next to one of `cells`, corners included, but not one of them.
function Rules.around(cells: { number }): { number }
	local seen: { [number]: boolean } = {}
	for _, cell in cells do
		seen[cell] = true
	end
	local out: { number } = {}
	for _, cell in cells do
		local x, y = (cell - 1) % SIZE, (cell - 1) // SIZE
		for dy = -1, 1 do
			for dx = -1, 1 do
				local c, r = x + dx, y + dy
				local other = r * SIZE + c + 1
				if c >= 0 and c < SIZE and r >= 0 and r < SIZE and not seen[other] then
					seen[other] = true
					table.insert(out, other)
				end
			end
		end
	end
	return out
end

-- Squares no other ship may use: those under a ship and those touching one.
function Rules.blocked(ships: { Ship }, skip: number?): { [number]: boolean }
	local blocked: { [number]: boolean } = {}
	for i, ship in ships do
		if i ~= skip then
			local cells = Rules.cells(ship.c, ship.v, FLEET[i]) or {}
			for _, cell in cells do
				blocked[cell] = true
			end
			for _, cell in Rules.around(cells) do
				blocked[cell] = true
			end
		end
	end
	return blocked
end

local function clear(blocked: { [number]: boolean }, c: number, v: boolean, length: number): boolean
	local cells = Rules.cells(c, v, length)
	if not cells then
		return false
	end
	for _, cell in cells do
		if blocked[cell] then
			return false
		end
	end
	return true
end

-- Could ship `i` go there, given the others?
function Rules.fits(ships: { Ship }, i: number, c: number, v: boolean): boolean
	return clear(Rules.blocked(ships, i), c, v, FLEET[i])
end

-- Each ship on one of the places still legal. Ships laid early can leave no room
-- for a later one; then the whole fleet starts again.
function Rules.random(rng: Rng.Rng): { Ship }
	while true do
		local ships: { Ship } = {}
		for i = 1, #FLEET do
			local blocked = Rules.blocked(ships)
			local places: { Ship } = {}
			for c = 1, CELLS do
				for _, v in { false, true } do
					if clear(blocked, c, v, FLEET[i]) then
						table.insert(places, { c = c, v = v })
					end
				end
			end
			if #places == 0 then
				break
			end
			ships[i] = rng:pick(places)
		end
		if #ships == #FLEET then
			return ships
		end
	end
end

function Rules.new(seed: number, first: number): State
	local rng = Rng.new(seed)
	return {
		phase = "place",
		turn = first,
		ships = { Rules.random(rng), Rules.random(rng) },
		ready = { false, false },
		shots = { table.create(CELLS, 0), table.create(CELLS, 0) },
		sunk = { {}, {} },
		salt = seed % 1000003,
		winner = 0,
	}
end

function Rules.turn(state: State): number
	return if state.phase == "place" then 0 else state.turn
end

local function legalFleet(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end
	local raw = value :: any
	if #raw ~= #FLEET then
		return false
	end
	local ships: { Ship } = {}
	for i = 1, #FLEET do
		local ship = raw[i]
		if type(ship) ~= "table" or not Check.int(ship.c, 1, CELLS) or type(ship.v) ~= "boolean" then
			return false
		end
		if not Rules.fits(ships, i, ship.c, ship.v) then
			return false
		end
		ships[i] = { c = ship.c, v = ship.v }
	end
	return true
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if type(action) ~= "table" then
		return false
	end
	local a = action :: any
	if state.phase == "place" then
		return not state.ready[seat] and legalFleet(a.ships)
	end
	return state.phase == "fire"
		and state.turn == seat
		and Check.int(a.cell, 1, CELLS)
		and state.shots[seat][a.cell] == 0
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	if state.phase == "place" then
		local ships: { Ship } = {}
		for i = 1, #FLEET do
			ships[i] = { c = action.ships[i].c, v = action.ships[i].v }
		end
		state.ships[seat] = ships
		state.ready[seat] = true
		local events: { Types.Event } = { { kind = "ready", seat = seat } }
		if state.ready[3 - seat] then
			state.phase = "fire"
			table.insert(events, { kind = "begin" } :: Types.Event)
		end
		return events
	end

	local cell: number = action.cell
	local owner = 3 - seat
	local shots = state.shots[seat]
	local i = Rules.occupied(state.ships[owner])[cell]
	shots[cell] = if i then 2 else 1
	local event: Types.Event = { kind = "shot", seat = seat, cell = cell, hit = i ~= nil, pause = 0.8 }
	if not i then
		state.turn = owner
		return { event }
	end
	local ship = state.ships[owner][i]
	for _, part in Rules.cells(ship.c, ship.v, FLEET[i]) :: { number } do
		if shots[part] ~= 2 then
			return { event }
		end
	end
	local sunk: Sunk = { i = i, c = ship.c, v = ship.v }
	table.insert(state.sunk[owner], sunk)
	event.sunk = table.clone(sunk)
	event.pause = 1.4
	local smoke: { number } = {}
	for _, other in Rules.around(Rules.cells(ship.c, ship.v, FLEET[i]) :: { number }) do
		if shots[other] == 0 then
			shots[other] = 3
			table.insert(smoke, other)
		end
	end
	event.smoke = smoke
	if #state.sunk[owner] == #FLEET then
		state.phase = "done"
		state.winner = seat
	end
	return { event }
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.phase ~= "place" or now < PLACE + GRACE then
		return {}
	end
	-- Whoever sent nothing keeps the random layout they were dealt.
	state.ready = { true, true }
	state.phase = "fire"
	return { { kind = "begin" } }
end

function Rules.timeout(state: State, seat: number): any
	if state.phase ~= "fire" then
		return nil
	end
	local open, fired = {}, 0
	for cell, shot in state.shots[seat] do
		if shot == 0 then
			table.insert(open, cell)
		else
			fired += 1
		end
	end
	return { cell = Rng.new(state.salt + seat * 101 + fired * 7919):pick(open) }
end

function Rules.result(state: State): Types.Result?
	if state.phase ~= "done" then
		return nil
	end
	return { winner = state.winner, reason = "fleet", score = { #state.sunk[2], #state.sunk[1] } }
end

local function copyShips(ships: { any }): { any }
	local out = {}
	for i, ship in ships do
		out[i] = table.clone(ship)
	end
	return out
end

-- The other side's ships are only ever here once sunk, or when it is all over.
function Rules.view(state: State, seat: number): any
	local done = state.phase == "done"
	return {
		phase = state.phase,
		turn = Rules.turn(state),
		ready = table.clone(state.ready),
		-- Not before Ready: the screen deals its own starting layout.
		mine = if state.ready[seat] then copyShips(state.ships[seat]) else nil,
		theirs = if done then copyShips(state.ships[3 - seat]) else nil,
		shots = { table.clone(state.shots[1]), table.clone(state.shots[2]) },
		sunk = { copyShips(state.sunk[1]), copyShips(state.sunk[2]) },
		score = { #state.sunk[2], #state.sunk[1] },
		done = done,
		winner = state.winner,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
