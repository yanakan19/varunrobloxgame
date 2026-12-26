--!strict
-- Block Tower: take turns pulling a block out and putting it back on top.
-- Every pull and every badly timed drop adds lean; whoever brings it down loses.
-- Actions: { kind = "pull", layer, slot, steps } and { kind = "drop", at }.
-- `steps` is how long each eighth of the drag took; `at` is the match time of
-- the tap. Either may carry `auto = true` instead (the turn ran out).
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Types = require("../../Types")

export type Layer = { boolean } -- left, middle, right
export type State = {
	layers: { Layer }, -- layers[1] is the bottom one
	turn: number,
	phase: "pull" | "place",
	since: number, -- match time of the last move
	from: number, -- match time the block on top set off
	lean: number, -- 0 to LIMIT
	side: number, -- which way it leans, -1 or 1
	moves: number, -- blocks put back so far
	seed: number,
	fallen: number, -- the seat that brought it down, or 0
}

local LAYERS = 12
local LIMIT = 100
local STEPS = 8
local STEADY = 0.14 -- seconds an eighth of a pull must take to add nothing
local ROUGH = 30 -- lean added by yanking the block out at once
local REACH = 1.6 -- block widths the top block swings each way
local TOLERANCE = 0.08 -- block widths that still count as square
local PER_WIDTH, WORST = 22, 30 -- lean for a block put down off-centre
local LATE, EARLY = 0.6, 0.1 -- how far from the server's clock a tap may be
local QUICKEST = 0.25
local AUTO_ROUGH, AUTO_OFF = 6, 0.55
local ORDER = { 2, 1, 3 } -- how a new layer on top is filled

local Rules = {
	turnSeconds = 30,
	LAYERS = LAYERS,
	LIMIT = LIMIT,
	STEPS = STEPS,
	STEADY = STEADY,
	REACH = REACH,
	TOLERANCE = TOLERANCE,
}

function Rules.new(seed: number, first: number, _options: Types.Options?): State
	local layers: { Layer } = {}
	for i = 1, LAYERS do
		layers[i] = { true, true, true }
	end
	return {
		layers = layers,
		turn = first,
		phase = "pull",
		since = 0,
		from = 0,
		lean = 0,
		side = if seed % 2 == 0 then 1 else -1,
		moves = 0,
		seed = seed,
		fallen = 0,
	}
end

function Rules.turn(state: State): number
	return if state.fallen == 0 then state.turn else 0
end

-- There is a block here and it is below the top two layers.
function Rules.pullable(layers: { Layer }, layer: number, slot: number): boolean
	return layer >= 1 and layer <= #layers - 2 and layers[layer] ~= nil and layers[layer][slot] == true
end

-- The lean a gentle pull adds, and whether taking this block brings it down:
-- a layer holds only on its middle block, or on both ends.
function Rules.cost(layers: { Layer }, layer: number, slot: number): (number, boolean)
	local left = table.clone(layers[layer])
	left[slot] = false
	local falls = not (left[2] or (left[1] and left[3]))
	local cost = 2 + 4 * (#layers - layer) / #layers
	if slot ~= 2 then
		cost += 1.5
	end
	if left[2] and not left[1] and not left[3] then
		cost += 2 -- standing on one block
	end
	return cost, falls
end

-- The lean added by the speed of a pull: each eighth of it counts.
function Rules.rough(steps: { number }): number
	local sum = 0
	for i = 1, STEPS do
		sum += math.max(0, 1 - (steps[i] or STEADY) / STEADY)
	end
	return ROUGH * sum / STEPS
end

-- Where the next block goes.
function Rules.target(layers: { Layer }): (number, number)
	local top = layers[#layers]
	for _, slot in ORDER do
		if not top[slot] then
			return #layers, slot
		end
	end
	return #layers + 1, ORDER[1]
end

function Rules.speed(moves: number): number
	return math.min(2 + 0.04 * moves, 3)
end

-- How far the swinging block is from its place at a moment, in block widths.
-- A triangle wave, so it is exact on every device.
function Rules.swing(state: State, at: number): number
	local travelled = (math.max(0, at - state.from) * Rules.speed(state.moves)) % (4 * REACH)
	local offset = if travelled < 2 * REACH then travelled - REACH else 3 * REACH - travelled
	return if (state.moves + state.seed) % 2 == 0 then offset else -offset
end

-- The lean a block put down this far from its place adds.
function Rules.miss(offset: number): number
	return math.min(WORST, math.max(0, math.abs(offset) - TOLERANCE) * PER_WIDTH)
end

-- The pullable block that costs least, for a turn that ran out.
function Rules.safest(layers: { Layer }): (number, number)
	local bestLayer, bestSlot, best = 1, 2, math.huge
	for layer = 1, #layers - 2 do
		for slot = 1, 3 do
			if layers[layer][slot] then
				local cost, falls = Rules.cost(layers, layer, slot)
				if falls then
					cost += 1000
				end
				if cost < best then
					bestLayer, bestSlot, best = layer, slot, cost
				end
			end
		end
	end
	return bestLayer, bestSlot
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.fallen ~= 0 or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local move = action :: any
	if move.kind ~= state.phase and not (move.kind == "drop" and state.phase == "place") then
		return false
	end
	if move.auto == true then
		return true
	end
	if move.kind == "pull" then
		if not Check.int(move.layer, 1, #state.layers) or not Check.int(move.slot, 1, 3) then
			return false
		end
		if not Rules.pullable(state.layers, move.layer, move.slot) or type(move.steps) ~= "table" then
			return false
		end
		local total = 0
		for i = 1, STEPS do
			local step = move.steps[i]
			if not Check.number(step, 0, 60) then
				return false
			end
			total += step
		end
		-- nobody can have pulled for longer than the turn has lasted
		return total <= now - state.since + 1
	end
	local at = move.at
	return Check.number(at, 0, 1e6)
		and (at :: number) >= now - LATE
		and (at :: number) <= now + EARLY
		and (at :: number) >= state.from + QUICKEST
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local event: any
	if action.kind == "pull" then
		local layer, slot = action.layer, action.slot
		if action.auto then
			layer, slot = Rules.safest(state.layers)
		end
		local cost, falls = Rules.cost(state.layers, layer, slot)
		local rough = if action.auto then AUTO_ROUGH else Rules.rough(action.steps)
		state.layers[layer][slot] = false
		state.lean = math.min(LIMIT, state.lean + cost + rough)
		if slot ~= 2 then
			state.side = if slot == 1 then 1 else -1 -- away from the gap
		end
		state.from = now
		state.phase = "place"
		event =
			{ kind = "pull", seat = seat, layer = layer, slot = slot, added = cost + rough, rough = rough }
		if falls or state.lean >= LIMIT then
			state.fallen = seat
		end
	else
		local offset = if action.auto then AUTO_OFF else Rules.swing(state, action.at)
		local added = Rules.miss(offset)
		local layer, slot = Rules.target(state.layers)
		if not state.layers[layer] then
			state.layers[layer] = { false, false, false }
		end
		state.layers[layer][slot] = true
		state.lean = math.min(LIMIT, state.lean + added)
		if added > 4 then
			state.side = if offset > 0 then 1 else -1
		end
		state.moves += 1
		state.phase = "pull"
		event = { kind = "drop", seat = seat, layer = layer, slot = slot, added = added, offset = offset }
		if state.lean >= LIMIT then
			state.fallen = seat
		else
			state.turn = 3 - seat
		end
	end
	state.since = now
	if state.fallen ~= 0 then
		event.fell = true
		event.pause = 2
	end
	return { event }
end

function Rules.timeout(state: State, _seat: number): any
	return { kind = if state.phase == "pull" then "pull" else "drop", auto = true }
end

function Rules.result(state: State): Types.Result?
	if state.fallen == 0 then
		return nil
	end
	return { winner = 3 - state.fallen, reason = "toppled" }
end

-- Nothing is hidden.
function Rules.view(state: State, _seat: number): any
	local out = table.clone(state) :: any
	local layers: { Layer } = {}
	for i, layer in state.layers do
		layers[i] = table.clone(layer)
	end
	out.layers = layers
	return out
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
