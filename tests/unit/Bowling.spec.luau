local Cpu = require("../../src/shared/Games/Bowling/Cpu")
local Physics = require("../../src/shared/Games/Bowling/Physics")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Bowling/Rules")
local t = require("./t")

local ALL = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }

local function throw(s, seat, x, now)
	local action = { n = #s.rolls[seat] + 1, x = x, dir = 0, spin = 0 }
	t.ok(Rules.validate(s, seat, action, now or s.restAt[seat]), "refused")
	return Rules.apply(s, seat, action, now or s.restAt[seat])
end

t.test("strikes, spares and the last frame's bonus balls", function()
	local perfect = Rules.card({ 10, 10, 10, 10, 10, 10, 10 }, 5)
	t.eq({ perfect.total, perfect.done }, { 150, true })
	t.eq(perfect.totals, { 30, 60, 90, 120, 150 })
	t.eq(perfect.marks[5], { "X", "X", "X" })
	local spares = Rules.card({ 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5 }, 5)
	t.eq({ spares.total, spares.done }, { 75, true })
	t.eq(spares.marks[1], { "5", "/" })
	t.eq(spares.marks[5], { "5", "/", "5" })
	local open = Rules.card({ 0, 7, 10, 3, 4, 9, 1, 2 }, 5)
	t.eq(open.marks, { { "-", "7" }, { "X" }, { "3", "4" }, { "9", "/" }, { "2" } })
	t.eq(open.totals, { 7, 24, 31, 43 })
	t.eq({ open.total, open.frame, open.ball, open.fresh, open.done }, { 45, 5, 2, false, false })
	-- a strike is not counted until both bonus balls are in
	local waiting = Rules.card({ 10, 10 }, 5)
	t.eq(waiting.totals, {})
	t.eq(waiting.total, 30)
	t.eq(Rules.card({ 3, 4, 3, 4, 10 }, 3).done, false)
	t.eq(Rules.card({ 3, 4, 3, 4, 3, 4 }, 3).done, true)
	local last = Rules.card({ 0, 0, 0, 0, 10, 4, 6 }, 3)
	t.eq({ last.marks[3], last.total, last.done }, { { "X", "4", "/" }, 20, true })
	t.eq(
		{ Rules.card({ 0, 0, 0, 0, 10 }, 3).fresh, Rules.card({ 0, 0, 0, 0, 7, 3 }, 3).fresh },
		{ true, true }
	)
	t.eq(Rules.card({ 0, 0, 0, 0, 10, 3 }, 3).fresh, false)
end)

t.test("the fall: the same every time, only standing pins, gutters, the pocket", function()
	local a, b = Physics.roll(ALL, 3, 0.002, -0.2), Physics.roll(ALL, 3, 0.002, -0.2)
	t.eq(a, b)
	t.ok(#a.fallen >= 7, "a ball in the pocket fells most")
	t.ok(a.time > 1 and a.time < 6, "time " .. a.time)
	local wide = Physics.roll(ALL, 18, Physics.ANGLE, 1)
	t.eq({ #wide.fallen, wide.gutter }, { 0, true })
	for _, pin in Physics.roll({ 7, 10 }, -17, 0, 0).fallen do
		t.ok(pin == 7 or pin == 10)
	end
	t.eq(Physics.roll({ 10 }, 18, 0, 0).fallen, { 10 })
	t.ok(#Physics.roll(ALL, 0, 0, 0).fallen < 8, "dead centre leaves a split")
	local hooked = Physics.roll(ALL, 0, 0, -1, true).frames
	t.ok(hooked[#hooked].bx < -10, "spin turns the ball")
	-- possible but not easy with an unsteady hand
	local rng, strikes = Rng.new(2), 0
	for _ = 1, 200 do
		local roll = Physics.roll(ALL, 3 + (rng:float() - 0.5) * 6, (rng:float() - 0.5) * 0.02, 0)
		strikes += if #roll.fallen == 10 then 1 else 0
	end
	t.ok(strikes > 20 and strikes < 80, "strikes " .. strikes)
end)

t.test("both bowl at once; the pins that stay are faced next; garbage refused", function()
	local s = Rules.new(1, 1)
	t.eq(Rules.turn(s), 0)
	for _, bad in
		{
			false,
			7,
			{},
			{ n = 2, x = 0, dir = 0, spin = 0 },
			{ n = 1, x = 0 / 0, dir = 0, spin = 0 },
			{ n = 1, x = 40, dir = 0, spin = 0 },
			{ n = 1, x = 0, dir = 1, spin = 0 },
			{ n = 1, x = 0, dir = 0, spin = math.huge },
			{ n = 1, x = "0", dir = 0, spin = 0 },
		}
	do
		t.ok(not Rules.validate(s, 1, bad, 0))
	end
	local events = throw(s, 1, 0, 0)
	t.eq(#s.standing[1], 10 - events[1].down)
	t.eq(#s.standing[2], 10)
	t.ok(not Rules.validate(s, 1, { n = 2, x = 0, dir = 0, spin = 0 }, 0.5), "the deck is not ready")
	throw(s, 2, 18, 0.5)
	throw(s, 1, 0)
	t.eq(#s.standing[1], 10, "a new frame is a new rack")
	t.ok(not Rules.validate(s, 1, { n = 3, x = 0, dir = 0, spin = 0 }, Rules.clock(s) + 1))
end)

t.test("time ends a match; solo, best and the view", function()
	local s = Rules.new(1, 1)
	t.eq(Rules.clock(s), 150)
	throw(s, 1, 3, 0)
	t.eq(Rules.result(s), nil)
	Rules.finish(s, 150)
	local result = Rules.result(s)
	t.eq({ result.winner, result.reason }, { 1, "time" })
	t.eq(Rules.best(s, 1), nil)

	local solo = Rules.new(1, 1, { solo = true })
	t.ok(not Rules.validate(solo, 2, { n = 1, x = 0, dir = 0, spin = 0 }, 0))
	local rng, now = Rng.new(1), 0
	while not Rules.result(solo) do
		local wait, action = Cpu.next(solo, 1, "hard", rng, now)
		now += wait
		if action then
			t.ok(Rules.validate(solo, 1, action, now))
			Rules.apply(solo, 1, action, now)
		end
	end
	t.eq(Rules.result(solo).reason, "pins")
	t.eq(Rules.best(solo, 1), Rules.view(solo, 1).score[1])
	t.serialisable(Rules.view(solo, 1))
	t.eq(Rules.view(solo, 1).series.total, 5)
	t.eq(Rules.new(1, 1, { rounds = 10 }).frames, 10)
	t.eq(Rules.new(1, 1, { rounds = 4 }).frames, 5)
end)

t.test("the CPU levels against a sensible player", function()
	local function bell(rng)
		return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
	end
	local rates = {}
	for i, level in { "easy", "medium", "hard" } do
		local rng, wins, total = Rng.new(11), 0, 40
		for m = 1, total do
			local s = Rules.new(m, 1)
			while not Rules.result(s) do
				if not Rules.done(s, 1) then
					local dir = bell(rng) * 0.01
					local x = Cpu.aim(s.standing[1], false) + bell(rng) * 4 - dir * Physics.HEAD
					local action = { n = #s.rolls[1] + 1, x = math.clamp(x, -18, 18), dir = dir, spin = 0 }
					Rules.apply(s, 1, action, s.restAt[1])
				end
				local _, action = Cpu.next(s, 2, level, rng, s.restAt[2])
				if action then
					Rules.apply(s, 2, action, s.restAt[2])
				end
			end
			local winner = Rules.result(s).winner
			wins += if winner == 2 then 1 elseif winner == 0 then 0.5 else 0
		end
		rates[i] = wins / total
	end
	print("bowling CPU win rates", table.unpack(rates))
	t.ok(rates[1] > 0.1 and rates[1] < 0.42, "easy " .. rates[1])
	t.ok(rates[2] > 0.35 and rates[2] < 0.68, "medium " .. rates[2])
	t.ok(rates[3] > 0.6, "hard " .. rates[3])
end)

t.done()
