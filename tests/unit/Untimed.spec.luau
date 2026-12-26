-- "Time limit: Off": the idle limit, the cap, what counts as a move, and best of 3.
local t = require("./t")
local Untimed = require("../../src/shared/Untimed")
local Game2048 = require("../../src/shared/Games/Game2048/Rules")
local StackUp = require("../../src/shared/Games/StackUp/Rules")
local ColourConnect = require("../../src/shared/Games/ColourConnect/Rules")
local Sudoku = require("../../src/shared/Games/Sudoku/Rules")
local Backwords = require("../../src/shared/Games/Backwords/Rules")
local WordGuess = require("../../src/shared/Games/WordGuess/Rules")

local OFF = { untimed = true }

local function swipes(state, seat)
	local moving, still = nil, nil
	for dir = 1, 4 do
		local _, _, changed = Game2048.slide(state.boards[seat].cells, dir)
		if changed then
			moving = dir
		else
			still = dir
		end
	end
	return moving, still
end

local function swipe(state, seat, dir, now)
	local action = { dir = dir, n = state.boards[seat].moves + 1 }
	t.ok(Game2048.validate(state, seat, action, now), "refused at " .. now)
	return Game2048.apply(state, seat, action, now)
end

t.test("timed games are as they were", function()
	local state = Game2048.new(1, 1)
	t.eq(Game2048.clock(state), 120)
	t.eq(Game2048.view(state, 1).untimed, nil)
	t.ok(not Game2048.validate(state, 1, { dir = 1, n = 1 }, 121))
	t.ok(not Game2048.secured(state, 1))
end)

t.test("no clock, but a minute without a move ends that run alone", function()
	local state = Game2048.new(5, 1, OFF)
	t.eq(Game2048.clock(state), Untimed.IDLE)
	swipe(state, 1, (swipes(state, 1)), 50)
	t.eq(Game2048.view(state, 1).untimed.ends, 110)
	local events = Game2048.finish(state, 60)
	t.eq({ events[1].kind, events[1].seat }, { "idle", 2 })
	t.eq(Game2048.result(state), nil)
	t.ok(not Game2048.validate(state, 2, { dir = 1, n = 1 }, 61))
	t.ok(Game2048.view(state, 1).untimed.theirs)
	t.ok(Game2048.view(state, 2).untimed.out)
	t.ok(Game2048.idled(state, 2), "no XP for never starting")
	swipe(state, 1, (swipes(state, 1)), 100)
	t.eq(Game2048.clock(state), 160)
	-- far past two minutes
	swipe(state, 1, (swipes(state, 1)), 159)
	swipe(state, 1, (swipes(state, 1)), 215)
	Game2048.finish(state, 275)
	local result = Game2048.result(state)
	t.eq(result.reason, "most")
	t.ok(not Game2048.idled(state, 1), "they played")
end)

t.test("a swipe that moves nothing does not hold the limit off", function()
	for seed = 1, 40 do
		local state = Game2048.new(seed, 1, OFF)
		local _, still = swipes(state, 1)
		if still then
			swipe(state, 1, still, 40)
			t.eq(Game2048.view(state, 1).untimed.ends, 60)
			return
		end
	end
	error("no board with a swipe that does nothing")
end)

t.test("leaving keeps a win only when the other can no longer catch up", function()
	local state = Game2048.new(2, 1, OFF)
	swipe(state, 1, (swipes(state, 1)), 30)
	state.boards[1].score = 100
	t.ok(not Game2048.secured(state, 1), "they are still playing")
	Game2048.finish(state, 60)
	t.ok(Game2048.secured(state, 1) and Game2048.view(state, 1).untimed.won)
	t.ok(not Game2048.secured(state, 2))
	state.boards[2].score = 200
	t.ok(not Game2048.secured(state, 1))
end)

t.test("a round stops after half an hour, and practice has no limit", function()
	local state = Game2048.new(3, 1, OFF)
	for now = 50, Untimed.CAP - 1, 50 do
		-- as if both went on moving
		state.untimed.moved = { now, now }
	end
	t.eq(Game2048.clock(state), Untimed.CAP)
	Game2048.finish(state, Untimed.CAP)
	t.ok(Game2048.result(state))
	local solo = Game2048.new(3, 1, { solo = true, untimed = true })
	t.eq(Game2048.clock(solo), Untimed.FAR)
	t.ok(Game2048.validate(solo, 1, { dir = 1, n = 1 }, 100000))
	t.eq(Game2048.view(solo, 1).untimed.ends, nil)
end)

t.test("Sudoku: rubbing out and writing the same numbers is not playing", function()
	local state = Sudoku.new(4, 1, OFF)
	local cell = 0
	for i, given in state.puzzle do
		if given == 0 then
			cell = i
			break
		end
	end
	Sudoku.apply(state, 1, { cell = cell, value = 1 }, 10)
	Sudoku.apply(state, 1, { cell = cell, value = 2 }, 20)
	for now = 25, 55, 10 do
		Sudoku.apply(state, 1, { cell = cell, value = 0 }, now)
		Sudoku.apply(state, 1, { cell = cell, value = 1 }, now + 2)
		Sudoku.apply(state, 1, { cell = cell, value = 2 }, now + 4)
	end
	t.eq(Sudoku.view(state, 1).untimed.ends, 80)
	t.ok(Sudoku.validate(state, 1, { cell = cell, value = 1 }, 700), "past the usual limit")
end)

t.test("Word Guess: a word that is no word does not count, and ending both finishes it", function()
	local state = WordGuess.new(8, 1, OFF)
	WordGuess.apply(state, 1, { word = "xqzvk" }, 40)
	t.eq(WordGuess.view(state, 1).untimed.ends, 60)
	WordGuess.finish(state, 60)
	t.ok(WordGuess.result(state))
end)

t.test("Colour Connect ends after the last board, or once it is decided", function()
	local state = ColourConnect.new(4, 1, OFF)
	local function solve(seat, now)
		local lines = state.boards[state.at[seat]].solution
		ColourConnect.apply(state, seat, { board = state.at[seat], lines = lines }, now)
	end
	for i = 1, ColourConnect.LAST do
		solve(1, i)
	end
	t.eq(ColourConnect.view(state, 1).board, ColourConnect.LAST)
	t.ok(not ColourConnect.validate(state, 1, { board = state.at[1], skip = true }, 50))
	t.eq(ColourConnect.result(state), nil, "the other can still draw level and be judged on time")
	ColourConnect.apply(state, 2, { board = 1, skip = true }, 40)
	t.eq(ColourConnect.result(state).winner, 1, "out of reach")
end)

t.test("Stack Up: an idle run already passed ends the match", function()
	local state = StackUp.new(9, 1, OFF)
	state.towers[2].count = 3
	state.untimed.moved[2] = 30
	StackUp.finish(state, 60)
	t.eq(StackUp.result(state).winner, 2)
end)

t.test("best of 3 stays untimed, and leaving counts wins of rounds", function()
	local state = Backwords.new(3, 1, { untimed = true, rounds = 3 })
	Backwords.finish(state, 60)
	t.ok(state.series.over, "both sat out round 1")
	Backwords.tick(state, 70)
	t.eq(state.series.round, 2)
	t.ok(state.untimed, "round 2 has no clock either")
	t.eq(Backwords.clock(state), 70 + Untimed.IDLE)
	t.eq(Backwords.view(state, 1).untimed.ends, 130)
	t.ok(Backwords.idled(state, 1), "remembered from round 1")

	local two = Game2048.new(2, 1, { untimed = true, rounds = 3 })
	two.untimed.moved[1] = 30
	two.boards[1].score = 100
	Game2048.finish(two, 60)
	t.ok(not Game2048.secured(two, 1), "one round is not the match")
	two.series.wins, two.series.round = { 1, 0 }, 2
	t.ok(Game2048.secured(two, 1))
end)

t.done()
