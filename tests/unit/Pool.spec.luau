local t = require("./t")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Pool/Rules")
local Cpu = require("../../src/shared/Games/Pool/Cpu")
local Physics = require("../../src/shared/Games/Pool/Physics")

local R = Physics.RADIUS

local function sound(balls)
	for i, a in balls do
		if a.on then
			t.ok(
				a.x >= -R and a.x <= Physics.WIDTH + R and a.y >= -R and a.y <= Physics.LENGTH + R,
				"ball off the table"
			)
			for j = i + 1, #balls do
				local b = balls[j]
				if b.on then
					local dx, dy = a.x - b.x, a.y - b.y
					t.ok(math.sqrt(dx * dx + dy * dy) >= 2 * R - 0.01, `balls {i - 1} and {j - 1} overlap`)
				end
			end
		end
	end
end

-- A table with only the balls named, mid-game. spots[number] = { x, y }
local function setup(spots, groups)
	local state = Rules.new(1, 1)
	for i, ball in state.balls do
		local spot = spots[i - 1]
		ball.on = spot ~= nil
		if spot then
			ball.x, ball.y = spot[1], spot[2]
		end
	end
	state.broken, state.hand = true, false
	state.groups = groups or { "", "" }
	return state
end

local function aim(state, x, y, power)
	local cue = state.balls[1]
	local ux, uy = Physics.unit(x - cue.x, y - cue.y)
	return { x = ux, y = uy, power = power }
end

-- cue ball, target and pocket in one line into the top left corner
local function straight(number, extra, groups)
	local spots = { [0] = { 40, 40 }, [number] = { 20, 20 } }
	for k, v in extra or {} do
		spots[k] = v
	end
	return setup(spots, groups)
end

t.test("rack: sixteen balls, 8 in the middle, mixed back corners, seeded", function()
	for seed = 1, 30 do
		local state = Rules.new(seed, 1)
		t.eq(#state.balls, 16)
		sound(state.balls)
		t.eq(state.balls[2].y, 55) -- the 1 at the front
		t.ok(math.abs(state.balls[9].x - 50) < 0.001) -- the 8 in the middle
		local back = {}
		for i = 2, 16 do
			local ball = state.balls[i]
			if ball.y < 30 and math.abs(ball.x - 50) > 14 then
				table.insert(back, Rules.group(i - 1))
			end
		end
		table.sort(back)
		t.eq(back, { "solid", "stripe" })
		t.eq(state, Rules.new(seed, 1))
	end
	t.serialisable(Rules.view(Rules.new(1, 1), 1))
end)

t.test("full power break: scatters, rests within 7 s, no overlap, repeatable", function()
	for seed = 1, 20 do
		local state = Rules.new(seed, 1)
		local rng = Rng.new(seed)
		local x, y = Physics.unit(rng:range(-0.05, 0.05), -1)
		local a = Physics.run(Physics.start(state.balls, x, y, 1))
		local b = Physics.run(Physics.start(state.balls, x, y, 1))
		t.ok(a.done and a.time <= 7, "did not stop")
		t.eq(a.bodies, b.bodies)
		t.ok(a.first > 0 and a.clicks > 10)
		sound(Physics.balls(a))
	end
end)

t.test("no tunnelling at full power", function()
	for offset = -5, 5 do
		local state = setup({ [0] = { 50, 190 }, [1] = { 50 + offset, 100 } })
		local sim = Physics.run(Physics.start(state.balls, 0, -1, 1))
		t.eq(sim.first, 1, "passed through at offset " .. offset)
	end
	local rng = Rng.new(9)
	for _ = 1, 300 do
		local state = setup({ [0] = { rng:range(5, 95), rng:range(5, 195) } })
		local x, y = Physics.unit(rng:range(-1, 1), rng:range(-1, 1))
		local sim = Physics.run(Physics.start(state.balls, x, y, 1))
		sound(Physics.balls(sim))
		local cue = sim.bodies[1]
		t.ok(
			not cue.on or (cue.x >= R - 0.01 and cue.x <= 100 - R + 0.01) or math.abs(cue.y - 100) < 8,
			"left the cloth"
		)
	end
end)

t.test("pockets take what is aimed at them, rails do not", function()
	for p, pocket in Physics.POCKETS do
		local fromX, fromY = 50, if pocket.y < 50 then 50 elseif pocket.y > 150 then 150 else 100
		local state = setup({ [0] = { fromX, fromY } })
		local x, y = Physics.unit(pocket.x - fromX, pocket.y - fromY)
		local sim = Physics.run(Physics.start(state.balls, x, y, 0.4))
		t.eq(sim.potted, { 0 }, "missed pocket " .. p)
		t.eq(sim.pocket, { p })
	end
	-- along the long rail, straight past the side pocket
	local state = setup({ [0] = { R, 160 } })
	local sim = Physics.run(Physics.start(state.balls, 0, -1, 0.25))
	t.eq(sim.potted, {})
	t.ok(sim.bodies[1].y < 90, "stopped at the side pocket")
end)

t.test("actions are checked", function()
	local state = Rules.new(1, 1)
	t.rejectsHostile(Rules, state, 1)
	local good = { x = 0, y = -1, power = 1 }
	t.ok(Rules.validate(state, 1, good, 0))
	t.ok(not Rules.validate(state, 2, good, 0), "out of turn")
	for _, bad in
		{
			{ x = 0, y = -2, power = 1 },
			{ x = 0, y = 0, power = 1 },
			{ x = 0 / 0, y = -1, power = 1 },
			{ x = 0, y = -1, power = 1.1 },
			{ x = 0, y = -1, power = 0 / 0 },
			{ x = 0, y = -1, power = 1, cx = 50 },
			{ x = 0, y = -1, power = 1, cx = 50, cy = 100 }, -- ahead of the head string
			{ x = 0, y = -1, power = 1, cx = 1, cy = 160 },
			{ x = 0, y = -1, power = 1, cx = 1e9, cy = 160 },
			{ x = 0, y = -1, power = 1, cx = 0 / 0, cy = 160 },
		}
	do
		t.ok(not Rules.validate(state, 1, bad, 0), "accepted a bad shot")
	end
	t.ok(Rules.validate(state, 1, { x = 0, y = -1, power = 1, cx = 30, cy = 170 }, 0))
	state.broken = true
	t.ok(Rules.validate(state, 1, { x = 0, y = -1, power = 1, cx = 50, cy = 100 }, 0))
	t.ok(not Rules.validate(state, 1, { x = 0, y = -1, power = 1, cx = 50, cy = 55 }, 0), "on top of a ball")
	state.hand = false
	t.ok(not Rules.validate(state, 1, { x = 0, y = -1, power = 1, cx = 30, cy = 170 }, 0), "not in hand")
end)

t.test("a legal pot assigns groups and keeps the turn", function()
	local state = straight(3, { [8] = { 80, 150 }, [12] = { 80, 50 } })
	local events = Rules.apply(state, 1, aim(state, 20, 20, 0.45), 0)
	t.eq(events[1].potted, { 3 })
	t.eq(events[1].foul, "")
	t.eq(events[1].group, "solid")
	t.ok(events[1].pause > 0 and events[1].pause <= 8)
	t.eq(state.groups, { "solid", "stripe" })
	t.eq(state.turn, 1)
	t.eq(Rules.view(state, 1).score, { 7, 6 })
	t.serialisable(events)
end)

t.test("fouls hand the cue ball over", function()
	-- nothing hit
	local state = setup({ [0] = { 50, 150 }, [3] = { 20, 20 }, [8] = { 80, 150 } })
	local events = Rules.apply(state, 1, { x = 0, y = -1, power = 0.1 }, 0)
	t.eq(events[1].foul, "No ball hit")
	t.ok(state.hand)
	t.eq(state.turn, 2)
	-- the wrong group first
	state = straight(12, { [3] = { 80, 150 }, [8] = { 80, 50 } }, { "solid", "stripe" })
	events = Rules.apply(state, 1, aim(state, 20, 20, 0.45), 0)
	t.eq(events[1].foul, "Wrong ball first")
	t.eq(state.turn, 2)
	-- the 8 first on an open table
	state = straight(8, { [3] = { 80, 150 } })
	events = Rules.apply(state, 1, aim(state, 20, 20, 0.2), 0)
	t.eq(events[1].foul, "Hit the 8 first")
	-- cue ball down: it is put back and may be moved
	state = setup({ [0] = { 20, 20 }, [3] = { 80, 150 }, [8] = { 80, 50 } })
	events = Rules.apply(state, 1, aim(state, 0, 0, 0.3), 0)
	t.eq(events[1].foul, "Cue ball potted")
	t.ok(state.balls[1].on and state.hand)
	sound(state.balls)
end)

t.test("the 8 ball: win when cleared, lose early or with the cue ball", function()
	local state = straight(8, { [12] = { 80, 150 } }, { "solid", "stripe" })
	local events = Rules.apply(state, 1, aim(state, 20, 20, 0.45), 0)
	t.eq(events[1].over, 1)
	t.eq(Rules.result(state), { winner = 1, reason = "eight", score = { 8, 6 } })
	t.ok(not Rules.validate(state, 1, { x = 0, y = -1, power = 1 }, 0))
	-- with own balls left
	state = straight(8, { [3] = { 80, 150 } }, { "solid", "stripe" })
	Rules.apply(state, 1, aim(state, 20, 20, 0.45), 0)
	t.eq((Rules.result(state) :: any).winner, 2)
	-- early, on an open table
	state = setup({ [0] = { 40, 40 }, [3] = { 24, 24 }, [8] = { 14, 14 } })
	Rules.apply(state, 1, aim(state, 14, 14, 0.6), 0)
	t.eq((Rules.result(state) :: any).reason, "early8")
	-- cue ball goes down on the same shot: look for a cut that does that
	local rng = Rng.new(2)
	for _ = 1, 3000 do
		state = setup({ [0] = { rng:range(8, 90), rng:range(8, 90) }, [8] = { 8, 8 } }, { "solid", "stripe" })
		local shot = aim(state, 8 + rng:range(-6, 6), 8 + rng:range(-6, 6), rng:range(0.4, 1))
		local sim = Physics.run(Physics.start(state.balls, shot.x, shot.y, shot.power))
		if table.find(sim.potted, 0) and table.find(sim.potted, 8) then
			Rules.apply(state, 1, shot, 0)
			t.eq((Rules.result(state) :: any).winner, 2)
			return
		end
	end
	error("no double pot found to test")
end)

t.test("an 8 potted on the break comes back", function()
	local state = straight(8, { [3] = { 80, 150 } })
	state.broken = false
	Rules.apply(state, 1, aim(state, 20, 20, 0.45), 0)
	t.eq(Rules.result(state), nil)
	t.ok(state.balls[9].on)
	sound(state.balls)
end)

t.test("timeout is a legal shot and a long game is cut off", function()
	local state = Rules.new(4, 2)
	t.ok(Rules.validate(state, 2, Rules.timeout(state, 2), 0))
	state.shots = Rules.MAX_SHOTS - 1
	local events = Rules.apply(state, 2, Rules.timeout(state, 2), 0)
	t.eq(events[1].reason, "limit")
	t.ok(Rules.result(state))
end)

t.test("CPU games finish, stay legal and leave a sound table", function()
	local levels = { "easy", "medium", "hard" }
	for seed = 1, 9 do
		local level = levels[1 + seed % 3]
		local result = t.playout(Rules, Cpu, { level, level }, seed)
		t.ok(result.winner >= 0)
	end
	local state, rng = Rules.new(5, 1), Rng.new(5)
	for _ = 1, 15 do
		if Rules.result(state) then
			break
		end
		local seat = state.turn
		local _, action = Cpu.next(state, seat, "medium", rng, 0)
		t.ok(Rules.validate(state, seat, action, 0))
		Rules.apply(state, seat, action, 0)
		sound(state.balls)
	end
end)

local function duel(a, b, games)
	local wins = 0
	for g = 1, games do
		local levels = if g % 2 == 0 then { a, b } else { b, a }
		local rng = Rng.new(g * 7919)
		local state = Rules.new(g, 1 + (g // 2) % 2)
		while not Rules.result(state) do
			local seat = state.turn
			local _, action = Cpu.next(state, seat, levels[seat], rng, 0)
			Rules.apply(state, seat, action, 0)
		end
		local result = Rules.result(state) :: any
		if result.winner > 0 and levels[result.winner] == a then
			wins += 1
		end
	end
	print(`{a} beat {b} in {wins} of {games}`)
	return wins / games
end

t.test("levels are clearly different", function()
	t.ok(duel("medium", "easy", 60) >= 0.75)
	t.ok(duel("hard", "medium", 60) >= 0.7)
end)

t.done()
