--!strict
-- Stack Up: both build their own tower at once by dropping a sliding block.
-- Action: { at = match time of the press }. The block's position is recomputed
-- from that time, so what the player saw is what counts.
local Rounds = require("../../Rounds")
local Untimed = require("../../Untimed")
local Check = require("../../Check")
local Types = require("../../Types")

export type Block = { x: number, z: number, w: number, d: number }
export type Tower = {
	blocks: { Block }, -- blocks[1] is the foundation
	count: number, -- blocks placed
	from: number, -- match time the sliding block set off
	run: number, -- perfect drops in a row
	out: boolean,
}
export type State = {
	seed: number,
	solo: boolean,
	over: boolean,
	towers: { Tower },
	limit: number?,
	untimed: any,
}
export type Drop = {
	outcome: "cut" | "perfect" | "miss",
	axis: "x" | "z",
	block: Block?, -- what stayed
	off: Block?, -- what fell away
	grown: boolean,
}

local SIZE = 100
local REACH = 120 -- how far either side of the top block the slide goes
local TOLERANCE = 5
local GROW_AFTER, GROW = 5, 8
local LATE, EARLY = 0.6, 0.1 -- how far from the server's clock a press may be
local QUICKEST = 0.15

local Rules = { duration = 120, SIZE = SIZE, REACH = REACH, TOLERANCE = TOLERANCE }

local function newTower(): Tower
	return { blocks = { { x = 0, z = 0, w = SIZE, d = SIZE } }, count = 0, from = 0, run = 0, out = false }
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	return {
		seed = seed,
		solo = options ~= nil and options.solo == true,
		over = false,
		towers = { newTower(), newTower() },
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.speed(count: number): number
	return math.min(125 + 3 * count, 230)
end

-- Where the sliding block is at a moment: its axis and centre. It goes back and
-- forth at a steady speed (a triangle wave: exact on every device).
function Rules.slide(tower: Tower, seed: number, at: number): ("x" | "z", Block)
	local top = tower.blocks[#tower.blocks]
	local n = tower.count
	local axis: "x" | "z" = if (n + seed) % 2 == 0 then "x" else "z"
	local side = if (n // 2 + seed // 2) % 2 == 0 then 1 else -1
	local travelled = (math.max(0, at - tower.from) * Rules.speed(n)) % (4 * REACH)
	local offset = if travelled < 2 * REACH then travelled - REACH else 3 * REACH - travelled
	offset *= side
	local block = { x = top.x, z = top.z, w = top.w, d = top.d }
	if axis == "x" then
		block.x += offset
	else
		block.z += offset
	end
	return axis, block
end

-- Drop the sliding block of one tower. Changes the tower.
function Rules.drop(tower: Tower, seed: number, at: number): Drop
	local top = tower.blocks[#tower.blocks]
	local axis, block = Rules.slide(tower, seed, at)
	local along = axis == "x"
	local size = if along then top.w else top.d
	local centre = if along then top.x else top.z
	local offset = (if along then block.x else block.z) - centre
	local gap = math.abs(offset)
	tower.from = at

	local function piece(middle: number, length: number): Block
		return if along
			then { x = middle, z = top.z, w = length, d = top.d }
			else { x = top.x, z = middle, w = top.w, d = length }
	end

	local drop: Drop = { outcome = "cut", axis = axis, grown = false }
	if gap <= TOLERANCE then
		local kept = { x = top.x, z = top.z, w = top.w, d = top.d }
		tower.run += 1
		if tower.run >= GROW_AFTER and (kept.w < SIZE or kept.d < SIZE) then
			-- the narrower side gets a little back
			if kept.w <= kept.d then
				kept.w = math.min(SIZE, kept.w + GROW)
			else
				kept.d = math.min(SIZE, kept.d + GROW)
			end
			drop.grown = true
		end
		drop.outcome = "perfect"
		drop.block = kept
	elseif size - gap < 1 then
		drop.outcome = "miss"
		drop.off = block
		tower.out = true
		return drop
	else
		local keep = size - gap
		local side = if offset > 0 then 1 else -1
		tower.run = 0
		drop.block = piece(centre + offset / 2, keep)
		drop.off = piece(centre + side * (size + gap) / 2, gap)
	end
	table.insert(tower.blocks, drop.block :: Block)
	tower.count += 1
	return drop
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.over or (state.solo and seat ~= 1) or state.towers[seat].out or type(action) ~= "table" then
		return false
	end
	local at = (action :: any).at
	return Check.number(at, 0, state.limit or Rules.duration)
		and (at :: number) >= now - LATE
		and (at :: number) <= now + EARLY
		and (at :: number) >= state.towers[seat].from + QUICKEST
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local drop = Rules.drop(state.towers[seat], state.seed, action.at)
	return {
		{
			kind = "drop",
			seat = seat,
			at = action.at,
			outcome = drop.outcome,
			axis = drop.axis,
			block = if drop.block then table.clone(drop.block) else nil,
			off = drop.off,
			grown = drop.grown,
		},
	}
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.over = true
	return { { kind = "time" } }
end

function Rules.result(state: State): Types.Result?
	local mine, theirs = state.towers[1], state.towers[2]
	local a, b = mine.count, theirs.count
	if state.solo then
		return if state.over or mine.out then { winner = 1, reason = "blocks", score = { a, 0 } } else nil
	end
	local decided = state.over or (mine.out and theirs.out) or (mine.out and b > a) or (theirs.out and a > b)
	if not decided then
		return nil
	end
	return {
		winner = if a > b then 1 elseif b > a then 2 else 0,
		reason = if a == b then "equal" else "taller",
		score = { a, b },
	}
end

function Rules.best(state: State, seat: number): number?
	local count = state.towers[seat].count
	return if count > 0 then count else nil
end

local function copy(tower: Tower): Tower
	local out = table.clone(tower)
	local blocks: { Block } = {}
	for i, block in tower.blocks do
		blocks[i] = table.clone(block)
	end
	out.blocks = blocks
	return out
end

-- Nothing is hidden: both towers are on show.
function Rules.view(state: State, _seat: number): any
	return {
		seed = state.seed,
		solo = state.solo,
		over = state.over,
		towers = { copy(state.towers[1]), copy(state.towers[2]) },
		score = { state.towers[1].count, state.towers[2].count },
	}
end

local untimed = Untimed.wrap(Rules, {
	over = function(state: State, seat: number)
		return state.towers[seat].out
	end,
	progress = function()
		return true
	end,
	ahead = function(state: State, seat: number)
		return state.towers[seat].count > state.towers[3 - seat].count
	end,
	-- A run ended by the idle limit, and already passed.
	decided = function(state: any)
		for seat = 1, 2 do
			if state.untimed.ended[seat] and state.towers[3 - seat].count > state.towers[seat].count then
				return true
			end
		end
		return false
	end,
})

return Rounds.wrap(untimed, { choices = { 1, 3 }, usual = 1 })
