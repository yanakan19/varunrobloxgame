local Cpu = require("../../src/shared/Games/CupPong/Cpu")
local Physics = require("../../src/shared/Games/CupPong/Physics")
local AimCpu = require("../../src/shared/Games/CupPongAim/Cpu")
local AimRules = require("../../src/shared/Games/CupPongAim/Rules")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/CupPong/Rules")
local t = require("./t")

local function rack(count: number)
	local cups = {}
	for i, spot in Rules.layout(count) do
		cups[i] = { x = spot.x, y = spot.y, up = true }
	end
	return cups
end

-- A flick that lands in the given cup of the rack the player to move faces.
local function at(state, index: number)
	local cup = state.racks[3 - state.turn][index]
	local x, y = Physics.flickAt(cup.x, cup.y)
	return { x = x, y = y }
end

local MISS = { x = 1, y = 0 }

local function throw(state, action)
	local seat = Rules.turn(state)
	local now = state.settled -- the first moment the cups are still
	t.ok(Rules.validate(state, seat, action, now), "illegal throw")
	local events = Rules.apply(state, seat, action, now)
	t.serialisable(events, "events")
	t.serialisable(Rules.view(state, 1), "view")
	return events
end

local function kinds(events)
	local out = {}
	for i, event in events do
		out[i] = event.kind
	end
	return out
end

local function sink(state)
	local owner = 3 - state.turn
	for index, cup in state.racks[owner] do
		if cup.up then
			local events = throw(state, at(state, index))
			t.eq(events[1].hit, index, "aimed flick missed")
			return events
		end
	end
	error("no cups left")
end

t.test("the same flick always flies the same way", function()
	local rng = Rng.new(7)
	local cups = rack(10)
	for _ = 1, 1000 do
		local x, y = rng:range(-1, 1), rng:float()
		local a = Physics.simulate(x, y, cups, true)
		local b = Physics.simulate(x, y, table.clone(cups), true)
		t.eq(a, b)
		t.eq(Physics.simulate(x, y, cups).hit, a.hit, "recording changed the outcome")
		t.ok(a.time > 0 and a.time <= 3)
		t.ok((a.hit > 0) == (a.miss == nil), "hit and miss disagree")
	end
end)

t.test("a perfect flick sinks every cup of every rack shape", function()
	for _, count in { 10, 6, 3, 2, 1 } do
		local cups = rack(count)
		for i, cup in cups do
			local x, y = Physics.flickAt(cup.x, cup.y)
			t.eq(Physics.simulate(x, y, cups).hit, i, `{count} cups, cup {i}`)
		end
	end
end)

t.test("misses say which way", function()
	local cups = rack(10)
	t.eq(Physics.simulate(0, 0, cups).miss, "short")
	t.eq(Physics.simulate(0, 1, cups).miss, "long")
	t.eq(Physics.simulate(1, 0.5, cups).miss, "side")
end)

t.test("rims knock, and some knocked balls still drop", function()
	local rng = Rng.new(3)
	local cups = rack(10)
	local dropped, bounced = 0, 0
	for _ = 1, 600 do
		local f = Physics.simulate(rng:range(-0.7, 0.7), rng:range(0.2, 0.85), cups)
		if #f.knocks > 0 then
			if f.hit > 0 then
				dropped += 1
			else
				bounced += 1
				t.eq(f.miss, "rim")
			end
		end
	end
	t.ok(dropped > 20 and bounced > 20, `dropped {dropped}, bounced {bounced}`)
end)

local function normal(rng): number
	return math.sqrt(-2 * math.log(1 - rng:float())) * math.cos(2 * math.pi * rng:float())
end

local function hitRate(error_: number, count: number): number
	local rng = Rng.new(11)
	local cups = rack(count)
	local aimX, aimY = Physics.flickAt(0, 21.2)
	if count == 1 then
		aimX, aimY = Physics.flickAt(cups[1].x, cups[1].y)
	end
	local hits = 0
	for _ = 1, 3000 do
		local x = math.clamp(aimX + normal(rng) * error_, -1, 1)
		local y = math.clamp(aimY + normal(rng) * error_, 0, 1)
		if Physics.simulate(x, y, cups).hit > 0 then
			hits += 1
		end
	end
	return hits / 3000
end

t.test("careful aim pays: hit rate falls as the error grows", function()
	local careful = hitRate(0.15, 10)
	t.ok(careful > 0.45 and careful < 0.65, "careful full rack " .. careful)
	local sloppy = hitRate(0.45, 10)
	t.ok(sloppy < 0.22, "sloppy " .. sloppy)
	local last = 1
	for _, error_ in { 0.03, 0.06, 0.1, 0.18, 0.3, 0.5 } do
		local rate = hitRate(error_, 1)
		t.ok(rate < last, `one cup, error {error_}: {rate} not below {last}`)
		last = rate
	end
	t.ok(hitRate(0.03, 1) > 0.85)
end)

t.test("a throw takes well under a millisecond to simulate", function()
	local rng = Rng.new(5)
	local cups = rack(10)
	local started = os.clock()
	for _ = 1, 2000 do
		Physics.simulate(rng:range(-1, 1), rng:float(), cups, true)
	end
	local each = (os.clock() - started) / 2000
	t.ok(each < 0.001, "seconds per throw " .. each)
end)

t.test("rejects anything that is not a flick", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in
		{
			{ x = 0 },
			{ y = 0 },
			{ x = 0 / 0, y = 0.5 },
			{ x = 0, y = 0 / 0 },
			{ x = math.huge, y = 0.5 },
			{ x = 0, y = -math.huge },
			{ x = 1e300, y = 0.5 },
			{ x = 0, y = -0.01 },
			{ x = "0", y = 0.5 },
		}
	do
		t.ok(not Rules.validate(s, 1, bad, 0), "accepted a bad flick")
	end
	t.ok(not Rules.validate(s, 2, MISS, 0), "out of turn")
	t.ok(Rules.validate(s, 1, { x = -1, y = 1, extra = "ignored" }, 0))
end)

t.test("two throws, then the other player", function()
	local s = Rules.new(1, 2)
	t.eq(Rules.turn(s), 2)
	local events = throw(s, MISS)
	t.eq(kinds(events), { "throw" })
	t.eq(Rules.view(s, 1).left, 1)
	t.eq(s.turn, 2)
	throw(s, MISS)
	t.eq(s.turn, 1)
	t.eq(Rules.view(s, 1).left, 2)
end)

t.test("one hit and one miss passes the turn", function()
	local s = Rules.new(1, 1)
	sink(s)
	throw(s, MISS)
	t.eq(s.turn, 2)
	t.eq(Rules.view(s, 1).score, { 1, 0 })
end)

t.test("two hits bring the balls back, but only once a turn", function()
	local s = Rules.new(1, 1)
	sink(s)
	local events = sink(s)
	t.eq(kinds(events), { "throw", "bonus" })
	t.eq(s.turn, 1)
	t.eq(Rules.view(s, 1).bonus, true)
	sink(s)
	events = sink(s)
	t.eq(s.turn, 2)
	t.eq(s.racks[2][1].up, false, "four cups went")
	t.eq(Rules.view(s, 1).bonus, false)
end)

-- A match with `seat` to throw at a rack of `count` cups, standing where the
-- last tightening left them.
local function down(seat: number, count: number)
	local shape = ({ [7] = 10, [5] = 6, [4] = 6 })[count] or count
	local s = Rules.new(1, seat)
	local spots = Rules.layout(shape)
	for i, cup in s.racks[3 - seat] do
		cup.up = i <= count
		if cup.up then
			cup.x, cup.y = spots[i].x, spots[i].y
		end
	end
	s.tightened[3 - seat] = shape
	return s
end

local function tight(s, owner: number, count: number)
	t.eq(Rules.count(s.racks[owner]), count)
	local spots = Rules.layout(count)
	local i = 1
	for _, cup in s.racks[owner] do
		if cup.up then
			t.eq({ cup.x, cup.y }, { spots[i].x, spots[i].y })
			i += 1
		end
	end
end

t.test("two cups sit side by side and one sits in the middle", function()
	local two, one = Rules.layout(2), Rules.layout(1)
	t.eq(two[1].y, two[2].y)
	t.eq(two[1].x, -two[2].x)
	t.ok(two[2].x - two[1].x >= 2, "cups overlap")
	t.eq(one[1].x, 0)
	t.eq(one[1].y, two[1].y)
end)

t.test("a rack tightens the moment it reaches 6, 3, 2 or 1, for both seats", function()
	for seat = 1, 2 do
		local owner = 3 - seat
		for _, from in { 7, 4, 3, 2 } do
			-- first ball of the turn, with a throw still left
			local s = down(seat, from)
			local events = sink(s)
			t.eq(kinds(events), { "throw", "rerack" }, `seat {seat} from {from}, first ball`)
			t.eq(events[2].rack, owner)
			tight(s, owner, from - 1)
			t.eq(s.turn, seat)

			-- last ball of the turn
			s = down(seat, from)
			throw(s, MISS)
			events = sink(s)
			t.eq(kinds(events), { "throw", "rerack" }, `seat {seat} from {from}, last ball`)
			tight(s, owner, from - 1)
			t.eq(s.turn, 3 - seat)
		end
	end
end)

t.test("four to two in one turn tightens at two, and balls coming back change nothing", function()
	for seat = 1, 2 do
		local s = down(seat, 4)
		local events = sink(s)
		t.eq(kinds(events), { "throw", "rerack" }) -- 3
		events = sink(s)
		t.eq(kinds(events), { "throw", "rerack", "bonus" }) -- 2, and the balls are back
		tight(s, 3 - seat, 2)
		t.eq(s.turn, seat)
		events = sink(s)
		t.eq(kinds(events), { "throw", "rerack" }) -- 1
		tight(s, 3 - seat, 1)
		t.eq(kinds(sink(s)), { "throw" })
		t.eq(Rules.result(s).winner, seat)
	end
end)

t.test("five or four cups stay where they are", function()
	for _, from in { 6, 5 } do
		t.eq(kinds(sink(down(1, from))), { "throw" })
	end
end)

t.test("no throw is taken while the cups are moving", function()
	for seat = 1, 2 do
		local s = down(seat, 3)
		local x, y = Physics.flickAt(s.racks[3 - seat][1].x, s.racks[3 - seat][1].y)
		Rules.apply(s, seat, { x = x, y = y }, 10)
		t.ok(not Rules.validate(s, seat, MISS, 10.3), "threw into moving cups")
		t.ok(Rules.validate(s, seat, MISS, 10.6))
		t.ok(Rules.validate(s, seat, Rules.timeout(s, seat), 35))
	end
end)

t.test("a whole game tightens at each step", function()
	local s = Rules.new(1, 1)
	local seen = {}
	while not Rules.result(s) do
		local events = if s.turn == 2 then throw(s, MISS) else sink(s)
		for _, event in events do
			if event.kind == "rerack" then
				table.insert(seen, Rules.count(s.racks[2]))
				tight(s, 2, Rules.count(s.racks[2]))
			end
		end
	end
	t.eq(seen, { 6, 3, 2, 1 })
	t.eq(Rules.result(s), { winner = 1, reason = "cups", score = { 10, 0 } })
end)

t.test("clearing the rack wins at once, even on the first throw", function()
	local s = Rules.new(1, 1)
	for index = 1, 9 do
		s.racks[2][index].up = false
	end
	local events = throw(s, at(s, 10))
	t.eq(kinds(events), { "throw" })
	t.eq(Rules.result(s), { winner = 1, reason = "cups", score = { 10, 0 } })
	t.ok(not Rules.validate(s, 1, MISS, 0), "threw after the end")
end)

t.test("a match cannot run for ever", function()
	local s = Rules.new(1, 1)
	sink(s)
	local throws = 1
	while not Rules.result(s) do
		throw(s, MISS)
		throws += 1
		t.ok(throws <= Rules.MAX_TURNS * 2 + 2)
	end
	t.eq(Rules.result(s), { winner = 1, reason = "limit", score = { 1, 0 } })
	local even = Rules.new(1, 1)
	while not Rules.result(even) do
		throw(even, MISS)
	end
	t.eq(Rules.result(even).winner, 0)
end)

t.test("running out of time throws short", function()
	for _, count in { 10, 6, 3, 2, 1 } do
		local s = Rules.new(1, 1)
		local action = Rules.timeout(s, 1)
		t.ok(Rules.validate(s, 1, action, 0))
		local f = Physics.simulate(action.x, action.y, rack(count))
		t.eq(f.hit, 0)
		t.eq(f.miss, "short")
	end
end)

local function cpuRate(level: string): number
	local rng = Rng.new(21)
	local hits = 0
	for _ = 1, 2000 do
		local s = Rules.new(1, 1)
		local wait, action = Cpu.next(s, 1, level, rng, 0)
		t.ok(wait >= 0.9 and wait <= 1.8, "wait " .. wait)
		t.ok(Rules.validate(s, 1, action, 0))
		if Rules.apply(s, 1, action, 0)[1].hit > 0 then
			hits += 1
		end
	end
	return hits / 2000
end

t.test("each CPU level hits about as often as it should", function()
	local easy, medium, hard = cpuRate("easy"), cpuRate("medium"), cpuRate("hard")
	print(`CPU full rack: easy {easy}, medium {medium}, hard {hard}`)
	t.ok(easy > 0.14 and easy < 0.27, "easy " .. easy)
	t.ok(medium > 0.33 and medium < 0.48, "medium " .. medium)
	t.ok(hard > 0.57 and hard < 0.73, "hard " .. hard)
end)

t.test("CPU games finish, and the stronger level wins more", function()
	local function wins(a: string, b: string): number
		local n = 0
		for seed = 1, 40 do
			local result = t.playout(Rules, Cpu, { a, b }, seed)
			t.eq(result.reason, "cups", "hit the turn limit")
			n += if result.winner == 1 then 1 else 0
		end
		return n
	end
	local hard, medium = wins("hard", "medium"), wins("medium", "easy")
	t.ok(hard >= 28, "hard won " .. hard)
	t.ok(medium >= 28, "medium won " .. medium)
	wins("easy", "easy")
end)

t.test("the aim version is the same game", function()
	t.ok(AimRules == Rules and AimCpu == Cpu)
end)

t.done()
