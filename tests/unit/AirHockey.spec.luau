--!strict
local t = require("./t")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/AirHockey/Rules")
local Cpu = require("../../src/shared/Games/AirHockey/Cpu")
local Physics = require("../../src/shared/Games/AirHockey/Physics")
local Predict = require("../../src/shared/Games/AirHockey/Predict")

local function quiet(state: any)
	-- mallets parked in the corners, out of the puck's way
	state.keys = { { { t = -100, x = 0.09, y = 0.09 } }, { { t = -100, x = 0.09, y = 1.51 } } }
end

local function shoot(state: any, vy: number)
	quiet(state)
	state.base.vy = vy
end

t.test("bad moves are refused without erroring", function()
	local s = Rules.new(1, 1)
	for _, bad in
		{
			false :: any,
			"x",
			{},
			{ x = 0 / 0, y = 0 },
			{ x = 0.5, y = math.huge },
			{ x = 0.5, y = 0.5, t = 0 / 0 },
		}
	do
		t.ok(not Rules.validate(s, 1, bad, 1))
	end
	t.ok(not Rules.validate(s, 3, { x = 0.5, y = 0.5 }, 1))
	t.ok(not Rules.validate(s, 1, { x = 0.5, y = 0.5 }, -1))
	t.ok(Rules.validate(s, 1, { x = 0.5, y = 0.5 }, 1))
end)

t.test("a mallet keeps to its half and its speed", function()
	local s = Rules.new(1, 1)
	Rules.apply(s, 1, { x = 0.5, y = 1.5, t = 1 }, 1)
	local key = s.keys[1][#s.keys[1]]
	t.ok(key.y <= 0.8 - Physics.MALLET + 1e-9)
	Rules.apply(s, 1, { x = 0.09, y = 0.09, t = 1.05 }, 1.05)
	local after = s.keys[1][#s.keys[1]]
	local dx, dy = after.x - key.x, after.y - key.y
	t.ok(math.sqrt(dx * dx + dy * dy) <= Physics.MALLET_SPEED * 0.05 + 0.021)
end)

t.test("a stamp from too long ago or the future is pulled into range", function()
	local s = Rules.new(1, 1)
	Rules.apply(s, 1, { x = 0.5, y = 0.3, t = -5 }, 10)
	t.ok(math.abs(s.keys[1][#s.keys[1]].t - (10 - Rules.WINDOW)) < 1e-9)
	Rules.apply(s, 1, { x = 0.5, y = 0.3, t = 50 }, 10)
	t.ok(math.abs(s.keys[1][#s.keys[1]].t - 10) < 1e-9)
end)

t.test("a goal counts once it can no longer be undone", function()
	local s = Rules.new(1, 1)
	shoot(s, 1.5) -- towards seat 2's goal
	local events = Rules.tick(s, 0.9)
	t.eq(#events, 0)
	local scored = 0
	for i = 10, 40 do
		scored += #Rules.tick(s, i / 10)
	end
	t.eq(scored, 1)
	t.eq(Rules.view(s, 1).score, { 1, 0 })
	-- and the puck comes back to the side that let it in
	t.eq(s.base.y, Physics.LENGTH - 0.5)
end)

t.test("a late save still counts", function()
	local s = Rules.new(1, 1)
	shoot(s, 1.5)
	Rules.tick(s, 0.7)
	-- the defender's points arrive 0.3 s after they were made
	Rules.apply(s, 2, { x = 0.5, y = 1.45, t = 0.55 }, 0.85)
	for i = 9, 30 do
		Rules.tick(s, i / 10)
	end
	t.eq(Rules.view(s, 1).score, { 0, 0 })
	t.ok(s.base.hits >= 1)
end)

t.test("seven goals win, and the clock ends it otherwise", function()
	local s = Rules.new(1, 1)
	s.base.score, s.told = { 6, 2 }, { 6, 2 }
	shoot(s, 1.5)
	for i = 1, 40 do
		Rules.tick(s, i / 10)
	end
	t.eq(Rules.result(s), { winner = 1, reason = "goals", score = { 7, 2 } })
	t.ok(not Rules.validate(s, 1, { x = 0.5, y = 0.5 }, 5))

	local d = Rules.new(1, 2)
	t.eq(Rules.result(d), nil)
	Rules.finish(d, 120)
	t.eq(Rules.result(d), { winner = 0, reason = "time", score = { 0, 0 } })
end)

t.test("a puck held on one side goes to the other", function()
	local s = Rules.new(1, 1)
	quiet(s)
	Rules.tick(s, Physics.STALL + 1)
	t.eq(s.base.side, 2)
end)

t.test("the same inputs give the same puck", function()
	local function run(): any
		local s = Rules.new(1, 1)
		local rng = Rng.new(3)
		local now = 0
		while now < 20 do
			for seat = 1, 2 do
				local _, action = Cpu.next(s, seat, "medium", rng, now)
				if action then
					Rules.apply(s, seat, action, now)
				end
			end
			Rules.tick(s, now)
			now += 0.1
		end
		return Rules.view(s, 1)
	end
	local a = run()
	t.eq(a, run())
	t.ok(a.base.hits > 0)
end)

-- The sensible player the levels are measured against plays as medium does.
local function match(level: string, seed: number): number
	local rng, other = Rng.new(seed), Rng.new(seed + 991)
	local s = Rules.new(seed, 1 + seed % 2)
	local now, ticked = 0, 0
	local wake = { 0, 0 }
	while not Rules.result(s) do
		for seat = 1, 2 do
			if now >= wake[seat] then
				local wait, action
				if seat == 1 then
					wait, action = Cpu.play(s, 1, Cpu.skills.medium, other, now)
				else
					wait, action = Cpu.next(s, 2, level, rng, now)
				end
				wake[seat] = now + wait
				if action then
					Rules.apply(s, seat, action, now)
				end
			end
		end
		if now >= ticked then
			ticked += 0.2
			Rules.tick(s, now)
		end
		now += 1 / 60
		if now >= Rules.duration then
			Rules.finish(s, now)
		end
	end
	local result = Rules.result(s) :: any
	return if result.winner == 2 then 1 elseif result.winner == 0 then 0.5 else 0
end

local function share(level: string, matches: number): number
	local won = 0
	for seed = 1, matches do
		won += match(level, seed * 17)
	end
	return won / matches
end

t.test("the levels are clearly different", function()
	local easy, medium, hard = share("easy", 16), share("medium", 16), share("hard", 16)
	print(string.format("wins: easy %.2f medium %.2f hard %.2f", easy, medium, hard))
	t.ok(easy < 0.5 and easy < hard - 0.15, "easy " .. easy)
	t.ok(medium > 0.25 and medium < 0.75, "medium " .. medium)
	t.ok(hard > 0.6, "hard " .. hard)
end)

-- Two screens and a server joined by a slow, uneven line, each screen playing from
-- what it shows. The screens do what AirHockeyView does.
local function online(delay: number, jitter: number, seconds: number)
	local rng = Rng.new(11)
	local server = Rules.new(1, 1)
	local truth: { [number]: { number } } = {}
	local step = Physics.step
	Physics.step = function(puck: any, keys: any)
		step(puck, keys)
		if puck == server.base then
			truth[puck.n] = { puck.x, puck.y, puck.goalAt }
		end
	end

	local up, down = { {}, {} }, { {}, {} } -- in flight: { at, body }
	local function send(line: any, now: number, body: any)
		local last = line[#line]
		local at = now + delay + rng:range(-jitter, jitter)
		table.insert(line, { at = if last then math.max(at, last.at) else at, body = body })
	end

	local screens = {}
	for seat = 1, 2 do
		local predict = Predict.new(seat, Rules.view(server, seat))
		local home = predict.keys[seat][1]
		screens[seat] = {
			predict = predict,
			x = home.x,
			y = home.y,
			tx = home.x,
			ty = home.y,
			sx = home.x,
			sy = home.y,
			sent = -1,
			wake = 0,
			offX = 0,
			offY = 0,
			shown = {},
			updates = 0,
			jumps = 0,
			rng = Rng.new(seat * 31),
		}
	end

	local now, ticked, delta = 0, 0, 1 / 60
	local late, inputs = 0, 0
	while now < seconds and not Rules.result(server) do
		local changed = false
		for seat = 1, 2 do
			local line = up[seat]
			while line[1] and line[1].at <= now do
				local action = table.remove(line, 1).body
				inputs += 1
				if now - action.t > Rules.WINDOW then
					late += 1
				end
				if Rules.validate(server, seat, action, now) then
					Rules.apply(server, seat, action, now)
					for other = 1, 2 do
						send(down[other], now, Rules.view(server, other))
					end
				end
			end
		end
		if now >= ticked then
			ticked += 0.2
			changed = #Rules.tick(server, now) > 0
		end
		for seat, c in screens do
			if changed then
				send(down[seat], now, Rules.view(server, seat))
			end
			local line = down[seat]
			while line[1] and line[1].at <= now do
				local view = table.remove(line, 1).body
				c.updates += 1
				local before = c.predict:head(now)
				c.predict:adopt(view)
				local after = c.predict:head(now)
				local dx, dy = before.x - after.x, before.y - after.y
				c.offX += dx
				c.offY += dy
				if dx * dx + dy * dy > Physics.PUCK * Physics.PUCK then
					c.jumps += 1
				end
				if c.offX * c.offX + c.offY * c.offY > 0.16 then
					c.offX, c.offY = 0, 0
				end
			end
			if now >= c.wake then
				local seen = { base = c.predict.base, keys = c.predict.keys, over = false }
				local wait, action = Cpu.play(seen, seat, Cpu.skills.medium, c.rng, now)
				c.wake = now + wait
				if action then
					c.tx, c.ty = action.x, action.y
				end
			end
			local dx, dy = c.tx - c.x, c.ty - c.y
			local far = math.sqrt(dx * dx + dy * dy)
			local most = Physics.MALLET_SPEED * delta
			if far > most then
				c.x, c.y = c.x + dx * most / far, c.y + dy * most / far
			else
				c.x, c.y = c.tx, c.ty
			end
			local moved = math.abs(c.x - c.sx) + math.abs(c.y - c.sy) > 0.002
			if moved and now - c.sent >= Physics.SEND then
				c.sx, c.sy, c.sent = c.x, c.y, now
				c.predict:sent(now, c.x, c.y)
				send(up[seat], now, { x = c.x, y = c.y, t = now })
			end
			local head = c.predict:head(now, if moved then { t = now, x = c.x, y = c.y } else nil)
			local fade = math.exp(-delta / 0.09)
			c.offX, c.offY = c.offX * fade, c.offY * fade
			c.shown[head.n] = { head.x + c.offX, head.y + c.offY, head.goalAt }
		end
		now += delta
	end
	Physics.step = step

	local all, own = {}, {}
	local updates, jumps = 0, 0
	for seat, c in screens do
		for n, p in c.shown do
			local real = truth[n]
			if real and real[3] < 0 and p[3] < 0 then
				local dx, dy = p[1] - real[1], p[2] - real[2]
				local off = math.sqrt(dx * dx + dy * dy)
				table.insert(all, off)
				if (real[2] < Physics.LENGTH / 2) == (seat == 1) then
					table.insert(own, off)
				end
			end
		end
		updates += c.updates / 2
		jumps += c.jumps / 2
	end
	local function at(list: { number }, share: number): number
		table.sort(list)
		return list[math.max(1, math.floor(#list * share))]
	end
	local function beyond(list: { number }): number
		local count = 0
		for _, off in list do
			if off > Physics.PUCK * 2 then
				count += 1
			end
		end
		return count / #list
	end
	return {
		updates = updates / now,
		jumps = jumps / now * 60,
		late = late / math.max(1, inputs),
		median = at(all, 0.5),
		p95 = at(all, 0.95),
		bad = beyond(all),
		ownMedian = at(own, 0.5),
		ownP95 = at(own, 0.95),
		ownBad = beyond(own),
		hits = server.base.hits,
		score = server.base.score,
	}
end

t.test("over a slow line both screens stay close to the server", function()
	for _, ms in { 50, 100, 150, 250 } do
		local r = online(ms / 1000, 0.02, 40)
		print(
			string.format(
				"%3d ms: %.1f updates/s, late %.3f; off (widths) median %.3f p95 %.3f wrong %.2f; own half %.3f %.3f %.2f; jumps/min %.0f; hits %d score %d-%d",
				ms,
				r.updates,
				r.late,
				r.median,
				r.p95,
				r.bad,
				r.ownMedian,
				r.ownP95,
				r.ownBad,
				r.jumps,
				r.hits,
				r.score[1],
				r.score[2]
			)
		)
		t.ok(r.updates <= 20.5, "too chatty: " .. r.updates)
		t.ok(r.hits > 20, "nothing happened")
		if ms <= 100 then
			t.ok(r.median < Physics.PUCK, "far off: " .. r.median)
		end
	end
end)

t.done()
