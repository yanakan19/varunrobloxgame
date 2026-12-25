local Cpu = require("../../src/shared/Games/MathBattle/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/MathBattle/Rules")
local t = require("./t")

local function answerOf(s, seat)
	return Rules.solve(Rules.question(s, s.index[seat]))
end

local function send(s, seat, right, now)
	local action = { index = s.index[seat], answer = answerOf(s, seat) + (if right then 0 else 1) }
	t.ok(Rules.validate(s, seat, action, now), "refused at " .. now)
	return Rules.apply(s, seat, action, now)
end

t.test("questions across many seeds are whole, never negative and get harder", function()
	for seed = 1, 400 do
		local s = Rules.new(seed, 1, { rounds = 1 })
		for index = 1, 80 do
			local q = Rules.question(s, index)
			local value = Rules.solve(q)
			t.ok(value >= 0 and value == math.floor(value), "bad answer " .. Rules.text(q))
			t.ok(value <= Rules.MAX_ANSWER, "too big " .. Rules.text(q))
			local stage = Rules.stage(index)
			if stage == 1 then
				t.ok(q.op == "+" and value <= 10, Rules.text(q))
			elseif stage == 2 then
				t.ok(q.op == "+" and value > 10 and value <= 20, Rules.text(q))
			elseif stage == 3 then
				t.ok(q.op == "-" and q.a <= 20 and value >= 1, Rules.text(q))
			elseif stage == 4 then
				t.ok(q.op == "+" and q.a >= 11 and q.b >= 11, Rules.text(q))
			elseif stage == 5 then
				t.ok(q.op == "*", Rules.text(q))
			elseif stage == 6 then
				t.ok(q.op == "/" and q.a % q.b == 0, Rules.text(q))
			end
			if index > 1 then
				t.ok(Rules.text(q) ~= Rules.text(s.questions[index - 1]), "repeated")
			end
		end
	end
end)

t.test("answers are worked out correctly", function()
	t.eq(Rules.solve({ a = 7, op = "*", b = 8, op2 = "+", c = 5 }), 61)
	t.eq(Rules.solve({ a = 7, op = "*", b = 8, op2 = "-", c = 5 }), 51)
	t.eq(Rules.solve({ a = 42, op = "/", b = 6 }), 7)
	t.eq(Rules.text({ a = 7, op = "*", b = 8, op2 = "-", c = 5 }), "7 × 8 − 5")
end)

t.test("the same seed gives both players the same list", function()
	local a, b = Rules.new(9, 1), Rules.new(9, 2)
	for i = 1, 50 do
		t.eq(Rules.question(a, i), Rules.question(b, i))
	end
end)

t.test("right adds a point, wrong takes one but never below zero", function()
	local s = Rules.new(3, 1, { rounds = 1 })
	send(s, 1, false, 0)
	t.eq(s.score, { 0, 0 })
	t.eq(s.index, { 2, 1 })
	send(s, 1, true, 1)
	send(s, 1, true, 2)
	send(s, 1, false, 3)
	t.eq(s.score, { 1, 0 })
end)

t.test("a wrong answer locks you out, and answers are rate limited", function()
	local s = Rules.new(3, 1, { rounds = 1 })
	send(s, 1, false, 5)
	local action = { index = 2, answer = answerOf(s, 1) }
	t.ok(not Rules.validate(s, 1, action, 5.3), "answered during the lockout")
	t.ok(not Rules.validate(s, 1, action, 5.59))
	t.ok(Rules.validate(s, 1, action, 5.6))
	Rules.apply(s, 1, action, 5.6)
	action = { index = 3, answer = answerOf(s, 1) }
	t.ok(not Rules.validate(s, 1, action, 5.8), "faster than 0.25 s")
	t.ok(Rules.validate(s, 1, action, 5.85))
	t.ok(Rules.validate(s, 2, { index = 1, answer = 3 }, 5.8), "the other player is not locked")
end)

t.test("rejects hostile input, stale indexes and late answers", function()
	local s = Rules.new(3, 1, { rounds = 1 })
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { -1, 1.5, 1000, 0 / 0, math.huge, "7" } do
		t.ok(not Rules.validate(s, 1, { index = 1, answer = bad }, 1), "accepted " .. tostring(bad))
	end
	send(s, 1, true, 1)
	t.ok(not Rules.validate(s, 1, { index = 1, answer = 4 }, 2), "double tap")
	t.ok(not Rules.validate(s, 1, { index = 3, answer = 4 }, 2), "skipped ahead")
	t.ok(not Rules.validate(s, 1, { index = 2, answer = 4 }, 30), "after time")
end)

t.test("time up ends it and the higher score wins", function()
	local s = Rules.new(3, 1, { rounds = 1 })
	t.eq(Rules.result(s), nil)
	send(s, 2, true, 1)
	Rules.finish(s, 30)
	t.eq(Rules.result(s), { winner = 2, reason = "time", score = { 0, 1 } })
	t.ok(not Rules.validate(s, 1, { index = 1, answer = 1 }, 10))
end)

t.test("the view holds only the current and next question", function()
	local s = Rules.new(3, 1, { rounds = 1 })
	send(s, 2, true, 1)
	Rules.question(s, 40)
	local view = Rules.view(s, 1)
	t.eq(view.index, 1)
	t.eq(view.question, s.questions[1])
	t.eq(view.next, s.questions[2])
	t.eq(view.questions, nil)
	t.eq(view.s, nil)
	t.serialisable(view)
end)

t.test("CPU levels are ordered and roughly on target", function()
	local totals = {}
	for _, level in { "easy", "medium", "hard" } do
		local sum, right = 0, 0
		for seed = 1, 60 do
			local s = Rules.new(seed, 1, { solo = true })
			local rng = Rng.new(seed * 7)
			local now = 0
			while true do
				local wait, action = Cpu.next(s, 1, level, rng, now)
				now += wait
				if now >= 60 then
					break
				end
				t.ok(Rules.validate(s, 1, action, now), "CPU move refused")
				local events = Rules.apply(s, 1, action, now)
				right += if events[1].kind == "right" then 1 else 0
			end
			sum += s.score[1]
		end
		totals[level] = sum / 60
		print(`  {level}: {right / 60} right, score {sum / 60}`)
	end
	t.ok(totals.easy >= 6 and totals.easy <= 12, "easy")
	t.ok(totals.medium >= 14 and totals.medium <= 21, "medium")
	t.ok(totals.hard >= 25 and totals.hard <= 35, "hard")
end)

t.test("CPU matches finish", function()
	for seed = 1, 20 do
		local result = t.playout(Rules, Cpu, { "hard", "easy" }, seed)
		t.eq(result.winner, 1)
	end
end)

t.test("solo: seat 1 alone, a streak, ends at time", function()
	local s = Rules.new(3, 1, { solo = true })
	t.ok(not Rules.validate(s, 2, { index = 1, answer = 1 }, 1))
	t.eq(Rules.best(s, 1), nil)
	send(s, 1, true, 1)
	send(s, 1, true, 2)
	t.eq(Rules.view(s, 1).streak, 2)
	send(s, 1, false, 3)
	t.eq(Rules.view(s, 1).streak, 0)
	t.eq(Rules.view(s, 1).solo, true)
	t.eq(Rules.view(s, 1).score, { 1, 0 })
	t.eq(Rules.view(Rules.new(3, 1), 1).streak, nil)
	Rules.finish(s, 60)
	t.eq(Rules.result(s), { winner = 1, reason = "time", score = { 1, 0 } })
	t.eq(Rules.best(s, 1), 1)
end)

t.done()
