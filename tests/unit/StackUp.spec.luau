local Cpu = require("../../src/shared/Games/StackUp/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/StackUp/Rules")
local t = require("./t")

-- the moment the sliding block is `off` units from square
local function moment(tower, off)
	off = off or 0
	local speed = Rules.speed(tower.count)
	local at = tower.from + (Rules.REACH + off) / speed
	if at < tower.from + 0.2 then
		at += 2 * Rules.REACH / speed
	end
	return at
end

local function drop(state, seat, off)
	local at = moment(state.towers[seat], off)
	t.ok(Rules.validate(state, seat, { at = at }, at))
	return Rules.apply(state, seat, { at = at }, at)[1]
end

t.test("a perfect drop keeps the size, a late one is cut", function()
	local state = Rules.new(4, 1)
	local perfect = drop(state, 1, 3)
	t.eq(perfect.outcome, "perfect")
	t.eq({ perfect.block.w, perfect.block.d }, { 100, 100 })

	local cut = drop(state, 1, 30)
	t.eq(cut.outcome, "cut")
	local block, off = cut.block, cut.off
	local key, along = if cut.axis == "x" then "x" else "z", if cut.axis == "x" then "w" else "d"
	t.ok(math.abs(block[along] - 70) < 1e-6, "kept")
	t.ok(math.abs(off[along] - 30) < 1e-6, "cut off")
	t.ok(math.abs(math.abs(block[key] - off[key]) - 50) < 1e-6, "the pieces touch")
	t.eq(state.towers[1].count, 2)
end)

t.test("the axis takes turns and a run of perfects grows the block back", function()
	local state = Rules.new(4, 1)
	local first = drop(state, 1, 40)
	local second = drop(state, 1, 0)
	t.ok(first.axis ~= second.axis)
	local before = second.block
	local grown = 0
	for _ = 2, 8 do
		local event = drop(state, 1, 0)
		t.eq(event.outcome, "perfect")
		if event.grown then
			grown += 1
		end
	end
	local after = state.towers[1].blocks[#state.towers[1].blocks]
	t.eq(grown, 4)
	t.ok(after.w + after.d > before.w + before.d)
	t.ok(after.w <= 100 and after.d <= 100)
end)

t.test("missing ends the tower", function()
	local state = Rules.new(4, 1, { solo = true })
	t.eq(Rules.best(state, 1), nil)
	drop(state, 1, 0)
	t.eq(Rules.result(state), nil)
	local event = drop(state, 1, 110)
	t.eq(event.outcome, "miss")
	t.eq(Rules.result(state), { winner = 1, reason = "blocks", score = { 1, 0 } })
	t.eq(Rules.best(state, 1), 1)
	t.ok(not Rules.validate(state, 1, { at = 9 }, 9))
	t.ok(not Rules.validate(Rules.new(4, 1, { solo = true }), 2, { at = 1 }, 1))
end)

t.test("the race ends as soon as it is decided", function()
	local state = Rules.new(9, 1)
	drop(state, 1, 0)
	drop(state, 1, 110) -- seat 1 is out on one block
	t.eq(Rules.result(state), nil)
	drop(state, 2, 0)
	t.eq(Rules.result(state), nil) -- level: seat 2 plays on
	drop(state, 2, 0)
	t.eq(Rules.result(state), { winner = 2, reason = "taller", score = { 1, 2 } })

	local level = Rules.new(9, 1)
	drop(level, 1, 110)
	drop(level, 2, 110)
	t.eq(Rules.result(level), { winner = 0, reason = "equal", score = { 0, 0 } })

	local timed = Rules.new(9, 1)
	drop(timed, 2, 0)
	Rules.finish(timed, 120)
	t.eq(Rules.result(timed).winner, 2)
end)

t.test("bad and badly timed actions are refused", function()
	local state = Rules.new(1, 1)
	for _, action in { 1, "x", {}, { at = "1" }, { at = 0 / 0 }, { at = 1 / 0 }, { at = -5 } } do
		t.ok(not Rules.validate(state, 1, action, 5))
	end
	t.ok(not Rules.validate(state, 1, { at = 4 }, 5), "too long ago")
	t.ok(not Rules.validate(state, 1, { at = 5.5 }, 5), "in the future")
	t.ok(Rules.validate(state, 1, { at = 4.6 }, 5))
	Rules.apply(state, 1, { at = 4.6 }, 5)
	state.towers[1].out = false
	t.ok(not Rules.validate(state, 1, { at = 4.5 }, 5), "before the last press")
end)

t.test("both sides reach the same tower, and the view is a copy", function()
	local state, mirror = Rules.new(12, 1), Rules.new(12, 1)
	for i = 1, 6 do
		local at = moment(state.towers[1], i * 3)
		Rules.apply(state, 1, { at = at }, at)
		Rules.drop(mirror.towers[1], 12, at)
	end
	t.eq(mirror.towers[1], state.towers[1])
	local view = Rules.view(state, 2)
	t.eq(view.score, { 6, 0 })
	view.towers[1].blocks[1].w = 0
	t.eq(state.towers[1].blocks[1].w, 100)
end)

t.test("the three levels build very different towers", function()
	local heights = {}
	for _, level in { "easy", "medium", "hard" } do
		local rng, total = Rng.new(3), 0
		for game = 1, 60 do
			local state = Rules.new(game, 1, { solo = true })
			local now = 0
			while not state.towers[1].out and now < 120 do
				local wait, action = Cpu.next(state, 1, level, rng, now)
				now += wait
				t.ok(Rules.validate(state, 1, action, now))
				Rules.apply(state, 1, action, now)
			end
			total += state.towers[1].count
		end
		heights[level] = total / 60
	end
	t.ok(heights.easy > 5 and heights.easy < 11, "easy " .. heights.easy)
	t.ok(heights.medium > 14 and heights.medium < 23, "medium " .. heights.medium)
	t.ok(heights.hard > 28, "hard " .. heights.hard)
end)

t.done()
