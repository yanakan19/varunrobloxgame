local Cpu = require("../../src/shared/Games/TicTacToe/Cpu")
local Rules = require("../../src/shared/Games/TicTacToe/Rules")
local t = require("./t")

local function play(state, moves)
	local events
	for _, cell in moves do
		local seat = Rules.turn(state)
		t.ok(Rules.validate(state, seat, { cell = cell }, 0), "illegal " .. cell)
		events = Rules.apply(state, seat, { cell = cell }, 0)
	end
	return events
end

t.test("a line wins the round and the other player opens the next", function()
	local s = Rules.new(1, 1)
	local events = play(s, { 1, 4, 2, 5, 3 })
	t.eq(events[2].line, { 1, 2, 3 })
	t.eq(s.wins, { 1, 0 })
	t.eq(s.turn, 2)
	t.eq(s.cells, table.create(9, 0))
end)

t.test("a full board with no line is a drawn round", function()
	local s = Rules.new(1, 1)
	local events = play(s, { 1, 2, 3, 5, 4, 6, 8, 7, 9 })
	t.eq(events[2].seat, 0)
	t.eq(s.wins, { 0, 0 })
end)

t.test("three rounds win the match", function()
	local s = Rules.new(1, 1)
	play(s, { 1, 4, 2, 5, 3 })
	play(s, { 9, 1, 8, 2, 5, 3 })
	play(s, { 1, 4, 2, 5, 3 })
	t.eq(Rules.result(s), { winner = 1, reason = "rounds", score = { 3, 0 } })
	t.ok(not Rules.validate(s, 2, { cell = 1 }, 0), "moved after the end")
end)

t.test("rejects bad moves", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.ok(not Rules.validate(s, 2, { cell = 1 }, 0), "out of turn")
	play(s, { 1 })
	t.ok(not Rules.validate(s, 2, { cell = 1 }, 0), "taken cell")
end)

t.test("hard never loses a round; stronger levels win more", function()
	local hardWins, mediumWins = 0, 0
	for seed = 1, 15 do
		local r = t.playout(Rules, Cpu, { "hard", "medium" }, seed)
		t.eq(r.score[2], 0, "hard lost a round")
		hardWins += if r.winner == 1 then 1 else 0
		mediumWins += if t.playout(Rules, Cpu, { "medium", "easy" }, seed).winner == 1 then 1 else 0
	end
	t.ok(hardWins >= 8, "hard won only " .. hardWins)
	t.ok(mediumWins >= 11, "medium won only " .. mediumWins)
end)

t.done()
