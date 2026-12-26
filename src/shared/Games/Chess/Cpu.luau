--!strict
-- easy: looks one move ahead and often just moves something.
-- medium: three moves ahead with a little fuzziness.
-- hard: an opening book, then as deep as the budget allows.
local Board = require("./Board")
local Rules = require("./Rules")
local Search = require("./Search")

local Cpu = {}

local HARD_NODES = 90000
local HARD_SECONDS = 2.8 -- cut off on a slow phone

local LINES = {
	"e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6",
	"e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6",
	"e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4",
	"e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6",
	"e2e4 c7c5 b1c3 b8c6 g2g3 g7g6",
	"e2e4 e7e6 d2d4 d7d5 b1c3 g8f6",
	"e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5",
	"d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7",
	"d2d4 d7d5 c2c4 c7c6 g1f3 g8f6",
	"d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6",
	"d2d4 g8f6 c2c4 e7e6 g1f3 b7b6",
	"d2d4 d7d5 c1f4 g8f6 e2e3 c7c5",
	"c2c4 e7e5 b1c3 g8f6 g1f3 b8c6",
	"g1f3 d7d5 g2g3 g8f6 f1g2 g7g6",
}

local book: { [number]: { number } }? = nil

local function openings(): { [number]: { number } }
	if book then
		return book
	end
	local made: { [number]: { number } } = {}
	for _, line in LINES do
		local pos = Board.fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
		for _, text in string.split(line, " ") do
			local move =
				Board.move(Board.square(string.sub(text, 1, 2)), Board.square(string.sub(text, 3, 4)))
			local known = made[pos.key] or {}
			made[pos.key] = known
			table.insert(known, move)
			Board.make(pos, move)
		end
	end
	book = made
	return made
end
Cpu.openings = openings

local function think(state: Rules.State, level: string, rng: any): number
	local pos = Rules.position(state)
	if level == "hard" then
		local known = openings()[pos.key]
		if known then
			return rng:pick(known)
		end
		return (
			Search.best(pos, {
				depth = 32,
				nodes = HARD_NODES,
				seconds = HARD_SECONDS,
				margin = 6,
				rng = rng,
				history = state.keys,
			})
		)
	elseif level == "medium" then
		return (
			Search.best(pos, {
				depth = 3,
				nodes = 15000,
				seconds = 2,
				noise = 40,
				rng = rng,
				history = state.keys,
			})
		)
	end
	if rng:chance(0.4) then
		return rng:pick(Board.legal(pos))
	end
	return (
		Search.best(pos, {
			depth = 1,
			nodes = 5000,
			quiet = true,
			noise = 120,
			rng = rng,
			history = state.keys,
		})
	)
end

function Cpu.next(state: Rules.State, _seat: number, level: string, rng: any, _now: number): (number, any?)
	local wait = rng:range(0.5, 1.2)
	local began = os.clock()
	local move = think(state, level, rng)
	local promo = Board.promo(move)
	return math.max(0.2, wait - (os.clock() - began)),
		{
			from = Board.from(move),
			to = Board.to(move),
			promo = if promo > 0 then string.sub("?nbrq", promo, promo) else nil,
		}
end

return Cpu
