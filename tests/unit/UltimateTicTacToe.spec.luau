local Cpu = require("../../src/shared/Games/UltimateTicTacToe/Cpu")
local Rules = require("../../src/shared/Games/UltimateTicTacToe/Rules")
local Rng = require("../../src/shared/Rng")
local t = require("./t")

local function move(state, board, square)
	local seat = state.turn
	local action = { cell = Rules.cell(board, square) }
	t.ok(Rules.validate(state, seat, action, 0), `illegal {board}/{square}`)
	return Rules.apply(state, seat, action, 0)
end

-- Sets a board up so that seat 1 wins it by playing square 3.
local function nearly(state, board)
	state.cells[Rules.cell(board, 1)] = 1
	state.cells[Rules.cell(board, 2)] = 1
end

t.test("the square names the next board", function()
	local s = Rules.new(1, 1)
	move(s, 5, 2)
	t.eq(s.forced, 2)
	t.ok(not Rules.validate(s, 2, { cell = Rules.cell(3, 1) }, 0), "played elsewhere")
	move(s, 2, 5)
	t.eq(s.forced, 5)
	t.ok(not Rules.validate(s, 1, { cell = Rules.cell(5, 2) }, 0), "taken square")
	t.eq(#Rules.moves(s), 8)
end)

t.test("a won or full target frees the choice", function()
	local s = Rules.new(1, 1)
	s.boards[4] = 2
	move(s, 1, 4)
	t.eq(s.forced, 0)
	t.ok(not Rules.validate(s, 2, { cell = Rules.cell(4, 1) }, 0), "played a won board")
	t.ok(Rules.validate(s, 2, { cell = Rules.cell(9, 9) }, 0))
	t.eq(#Rules.moves(s), 8 * 9 - 1)

	s = Rules.new(1, 1)
	for square, seat in { 1, 2, 1, 1, 2, 2, 2, 1, 0 } do
		s.cells[Rules.cell(9, square)] = seat
	end
	local events = move(s, 9, 9)
	t.eq(s.boards[9], Rules.DRAWN)
	t.eq(events[2].seat, 0)
	t.eq(s.forced, 0, "a move into the board it just filled")
end)

t.test("three small boards in a line win", function()
	local s = Rules.new(1, 1)
	s.boards[1], s.boards[2] = 1, 1
	nearly(s, 3)
	s.forced = 3
	local events = move(s, 3, 3)
	t.eq(events[3].kind, "over")
	t.eq(Rules.result(s), { winner = 1, reason = "line", score = { 3, 0 } })
	t.eq(s.line, { 1, 2, 3 })
	t.ok(not Rules.validate(s, 2, { cell = Rules.cell(5, 5) }, 0), "moved after the end")
end)

t.test("with no line, the most boards win and equal is a draw", function()
	-- Boards 1 to 8 as they stand; the last move settles board 9.
	local s = Rules.new(1, 1)
	s.boards = { 1, 2, 3, 1, 2, 2, 2, 1, 0 }
	s.boards[3], s.boards[7] = 1, 3
	nearly(s, 9)
	move(s, 9, 3)
	t.eq(Rules.result(s), { winner = 1, reason = "boards", score = { 5, 3 } })

	s = Rules.new(1, 1)
	s.boards = { 1, 2, 1, 1, 2, 2, 2, 1, 0 }
	for square, seat in { 1, 2, 1, 1, 2, 2, 2, 1, 0 } do
		s.cells[Rules.cell(9, square)] = seat
	end
	move(s, 9, 9) -- board 9 fills with no line: four each
	t.eq(Rules.result(s), { winner = 0, reason = "boards", score = { 4, 4 } })
end)

t.test("rejects bad moves", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.ok(not Rules.validate(s, 2, { cell = 1 }, 0), "out of turn")
	for _, cell in { 0, 82, 1.5, 0 / 0, math.huge, "1" } :: { any } do
		t.ok(not Rules.validate(s, 1, { cell = cell }, 0))
	end
end)

t.test("time out plays the same legal square", function()
	local s = Rules.new(7, 1)
	move(s, 5, 2)
	local action = Rules.timeout(s, 2)
	t.ok(Rules.validate(s, 2, action, 0))
	t.eq(Rules.timeout(s, 2), action)
	t.eq(Rules.turnSeconds, 25)
end)

t.test("best of three alternates who starts", function()
	local s = Rules.new(3, 1, { rounds = 3 })
	s.boards[1], s.boards[2] = 1, 1
	nearly(s, 3)
	Rules.apply(s, 1, { cell = Rules.cell(3, 3) }, 1)
	t.ok(Rules.result(s) == nil)
	Rules.tick(s, 5)
	t.eq(s.turn, 2)
	t.eq(Rules.count(s.boards, 1), 0)
end)

-- A sensible person: takes a small board, blocks one, and otherwise tries not to
-- hand the opponent a board they can finish.
local function finishes(s, board, seat)
	for _, line in Rules.LINES do
		local mine, empty = 0, nil
		for _, square in line do
			local mark = s.cells[Rules.cell(board, square)]
			if mark == seat then
				mine += 1
			elseif mark == 0 then
				empty = square
			end
		end
		if mine == 2 and empty then
			return empty
		end
	end
	return nil
end

local function sensible(s, seat, rng)
	local moves = Rules.moves(s)
	for _, who in { seat, 3 - seat } do
		for _, cell in moves do
			local board, square = Rules.split(cell)
			if finishes(s, board, who) == square then
				return cell
			end
		end
	end
	local safe = {}
	for _, cell in moves do
		local _, square = Rules.split(cell)
		if s.boards[square] == 0 and not finishes(s, square, 3 - seat) then
			table.insert(safe, cell)
		end
	end
	return rng:pick(if #safe > 0 then safe else moves)
end

t.test("levels against a sensible player", function()
	local GAMES = 200
	for level, band in { easy = { 15, 35 }, medium = { 40, 60 }, hard = { 65, 87 } } do
		local points, slowest = 0, 0
		for seed = 1, GAMES do
			local rng = Rng.new(seed * 31)
			local first = 1 + seed % 2
			local s = Rules.new(seed, first)
			while not Rules.result(s) do
				local seat = s.turn
				local action
				if seat == 1 then
					local started = os.clock()
					local _, chosen = Cpu.next(s, 1, level, rng, 0)
					slowest = math.max(slowest, os.clock() - started)
					action = chosen
				else
					action = { cell = sensible(s, seat, rng) }
				end
				t.ok(Rules.validate(s, seat, action, 0))
				Rules.apply(s, seat, action, 0)
			end
			local winner = Rules.result(s).winner
			points += if winner == 1 then 1 elseif winner == 0 then 0.5 else 0
		end
		local rate = 100 * points / GAMES
		print(string.format("%s %.0f%%, slowest move %.0f ms", level, rate, slowest * 1000))
		t.ok(rate >= band[1] and rate <= band[2], level .. " " .. rate)
	end
end)

t.done()
