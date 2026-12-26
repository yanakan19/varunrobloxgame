local Cpu = require("../../src/shared/Games/BlockTower/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/BlockTower/Rules")
local t = require("./t")

local CLEAN = { 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2 }
local FLICK = { 0, 0, 0, 0, 0, 0, 0, 0 }

local function pull(state, layer, slot, steps)
	local action = { kind = "pull", layer = layer, slot = slot, steps = steps or CLEAN }
	local now = state.since + 3
	t.ok(Rules.validate(state, state.turn, action, now), "pull refused")
	return Rules.apply(state, state.turn, action, now)[1]
end

local function drop(state, off)
	local speed = Rules.speed(state.moves)
	local sign = if (state.moves + state.seed) % 2 == 0 then 1 else -1
	local at = state.from + (Rules.REACH + sign * (off or 0)) / speed
	local action = { kind = "drop", at = at }
	t.ok(Rules.validate(state, state.turn, action, at), "drop refused")
	return Rules.apply(state, state.turn, action, at)[1]
end

t.test("a gentle pull and a square drop move the turn on", function()
	local state = Rules.new(2, 1)
	local first = pull(state, 3, 2)
	t.eq(first.rough, 0)
	t.ok(first.added > 0 and first.added < 8)
	t.eq(state.phase, "place")
	t.eq(state.turn, 1)
	local placed = drop(state)
	t.eq(placed.added, 0)
	t.eq({ placed.layer, placed.slot }, { 13, 2 })
	t.eq(#state.layers, 13)
	t.eq(state.turn, 2)
	-- the next two fill the ends, and the layer under the new one is now out of reach
	pull(state, 1, 2)
	t.eq(drop(state).slot, 1)
	t.ok(not Rules.pullable(state.layers, 12, 2), "top two")
	t.ok(Rules.pullable(state.layers, 11, 2))
end)

t.test("rough pulls and late drops add lean", function()
	local state = Rules.new(2, 1)
	t.ok(math.abs(pull(state, 3, 2, FLICK).rough - 30) < 0.01)
	local late = drop(state, 0.6)
	t.ok(math.abs(late.added - (0.6 - Rules.TOLERANCE) * 22) < 0.01)
	t.ok(math.abs(late.offset - 0.6) < 0.001)
end)

t.test("a layer without support brings the tower down", function()
	local state = Rules.new(2, 1)
	pull(state, 4, 2)
	drop(state)
	local event = pull(state, 4, 1)
	t.ok(event.fell)
	t.eq(Rules.result(state).winner, 1)
	t.eq(Rules.result(state).reason, "toppled")
	t.eq(Rules.turn(state), 0)
end)

t.test("both ends may go, leaving the middle", function()
	local state = Rules.new(2, 1)
	pull(state, 4, 1)
	drop(state)
	local event = pull(state, 4, 3)
	t.ok(not event.fell)
end)

t.test("too much lean brings it down", function()
	local state = Rules.new(2, 1)
	state.lean = 90
	local event = pull(state, 6, 2, FLICK)
	t.ok(event.fell)
	t.eq(Rules.result(state).winner, 2)
end)

t.test("a turn that runs out is played safely", function()
	local state = Rules.new(2, 1)
	for _ = 1, 2 do
		local action = Rules.timeout(state, state.turn)
		t.ok(Rules.validate(state, state.turn, action, 40))
		t.ok(not Rules.apply(state, state.turn, action, 40)[1].fell)
	end
	t.eq(state.turn, 2)
end)

t.test("nonsense is refused", function()
	local state = Rules.new(2, 1)
	local good = { kind = "pull", layer = 3, slot = 2, steps = CLEAN }
	t.ok(Rules.validate(state, 1, good, 5))
	t.ok(not Rules.validate(state, 2, good, 5), "not their turn")
	t.ok(not Rules.validate(state, 1, good, 0.1), "longer than the turn")
	for _, change in
		{
			{ layer = 11 },
			{ layer = 0 },
			{ layer = 1.5 },
			{ layer = 0 / 0 },
			{ slot = 4 },
			{ steps = 3 },
			{ steps = { 1 } },
			{ steps = { -1, 1, 1, 1, 1, 1, 1, 1 } },
			{ steps = { 0 / 0, 1, 1, 1, 1, 1, 1, 1 } },
			{ kind = "drop", at = 5 },
		}
	do
		local bad = table.clone(good)
		for key, value in change do
			bad[key] = value
		end
		t.ok(not Rules.validate(state, 1, bad, 30))
	end
	for _, bad in { 1, "pull", {}, { kind = "drop", auto = true } } do
		t.ok(not Rules.validate(state, 1, bad, 30))
	end
	pull(state, 3, 2)
	for _, at in { 0 / 0, math.huge, -1, "x", 3, 20 } do
		t.ok(not Rules.validate(state, 1, { kind = "drop", at = at }, 10))
	end
end)

-- A sensible person: one of the easier blocks, pulled with some care, and a
-- drop usually within a tenth of a second.
local function person(state, rng, now)
	if state.phase == "pull" then
		local options = {}
		for layer = 1, #state.layers - 2 do
			for slot = 1, 3 do
				if state.layers[layer][slot] then
					local cost, falls = Rules.cost(state.layers, layer, slot)
					if not falls then
						table.insert(options, { layer, slot, cost + rng:float() * 0.1 })
					end
				end
			end
		end
		local layer, slot = Rules.safest(state.layers)
		if #options > 0 then
			table.sort(options, function(a, b)
				return a[3] < b[3]
			end)
			local choice = options[math.floor(rng:float() * math.min(14, #options)) + 1]
			layer, slot = choice[1], choice[2]
		end
		local steps = {}
		for i = 1, Rules.STEPS do
			steps[i] = rng:range(0.095, 0.2)
		end
		return 3, { kind = "pull", layer = layer, slot = slot, steps = steps }
	end
	local speed = Rules.speed(state.moves)
	local at = state.from + Rules.REACH / speed
	while at < now + 0.7 do
		at += 2 * Rules.REACH / speed
	end
	at = math.max(at + (rng:float() + rng:float() + rng:float() - 1.5) * 2 * 0.11, state.from + 0.3)
	return at - now, { kind = "drop", at = at }
end

local function match(level, seed)
	local rng = Rng.new(seed)
	local state = Rules.new(seed, 1 + seed % 2)
	local now = 0
	for turns = 1, 200 do
		local result = Rules.result(state)
		if result then
			return result.winner, turns
		end
		local seat = state.turn
		local wait, action
		if seat == 1 then
			wait, action = Cpu.next(state, seat, level, rng, now)
		else
			wait, action = person(state, rng, now)
		end
		now += wait
		t.ok(Rules.validate(state, seat, action, now), "illegal move")
		Rules.apply(state, seat, action, now)
	end
	error("never ended")
end

t.test("the computer is beatable, fair and strong by level", function()
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local wins, turns = 0, 0
		for seed = 1, 200 do
			local winner, length = match(level, seed * 31)
			wins += if winner == 1 then 1 else 0
			turns += length
		end
		rates[level] = wins / 200
		print(`  {level}: {rates[level] * 100}% over 200, {turns / 200} moves a match`)
	end
	t.ok(rates.easy > 0.1 and rates.easy < 0.38, "easy")
	t.ok(rates.medium > 0.38 and rates.medium < 0.62, "medium")
	t.ok(rates.hard > 0.62 and rates.hard < 0.9, "hard")
end)

t.done()
