--!strict
--!optimize 2
-- Alpha-beta search and evaluation, used by the CPU and by the clock running out.
local Breathe = require("../../Breathe")
local Board = require("./Board")

local Search = {}

local MATE = 100000
Search.MATE = MATE
local MAX_PLY = 40
local SLICE = 0.005 -- seconds of thinking between frames

local VALUE = { 100, 320, 330, 500, 900, 0 }
Search.VALUE = VALUE

-- Piece-square tables, written as White sees the board (rank 8 first).
local function table8(text: string): { number }
	local rows: { number } = {}
	for number in string.gmatch(text, "-?%d+") do
		table.insert(rows, tonumber(number) :: number)
	end
	local out: { number } = table.create(64, 0)
	for square = 1, 64 do
		out[square] = rows[(7 - (square - 1) // 8) * 8 + (square - 1) % 8 + 1]
	end
	return out
end

local TABLES = {
	table8([[
  0  0  0  0  0  0  0  0  50 50 50 50 50 50 50 50  10 10 20 30 30 20 10 10
  5  5 10 25 25 10  5  5   0  0  0 20 20  0  0  0   5 -5 -10 0  0 -10 -5 5
  5 10 10 -20 -20 10 10 5   0  0  0  0  0  0  0  0]]),
	table8([[
 -50 -40 -30 -30 -30 -30 -40 -50  -40 -20 0 0 0 0 -20 -40  -30 0 10 15 15 10 0 -30
 -30 5 15 20 20 15 5 -30  -30 0 15 20 20 15 0 -30  -30 5 10 15 15 10 5 -30
 -40 -20 0 5 5 0 -20 -40  -50 -40 -30 -30 -30 -30 -40 -50]]),
	table8([[
 -20 -10 -10 -10 -10 -10 -10 -20  -10 0 0 0 0 0 0 -10  -10 0 5 10 10 5 0 -10
 -10 5 5 10 10 5 5 -10  -10 0 10 10 10 10 0 -10  -10 10 10 10 10 10 10 -10
 -10 5 0 0 0 0 5 -10  -20 -10 -10 -10 -10 -10 -10 -20]]),
	table8([[
 0 0 0 0 0 0 0 0  5 10 10 10 10 10 10 5  -5 0 0 0 0 0 0 -5  -5 0 0 0 0 0 0 -5
 -5 0 0 0 0 0 0 -5  -5 0 0 0 0 0 0 -5  -5 0 0 0 0 0 0 -5  0 0 0 5 5 0 0 0]]),
	table8([[
 -20 -10 -10 -5 -5 -10 -10 -20  -10 0 0 0 0 0 0 -10  -10 0 5 5 5 5 0 -10
 -5 0 5 5 5 5 0 -5  0 0 5 5 5 5 0 -5  -10 5 5 5 5 5 0 -10  -10 0 5 0 0 0 0 -10
 -20 -10 -10 -5 -5 -10 -10 -20]]),
	table8([[
 -30 -40 -40 -50 -50 -40 -40 -30  -30 -40 -40 -50 -50 -40 -40 -30
 -30 -40 -40 -50 -50 -40 -40 -30  -30 -40 -40 -50 -50 -40 -40 -30
 -20 -30 -30 -40 -40 -30 -30 -20  -10 -20 -20 -20 -20 -20 -20 -10
 20 20 0 0 0 0 20 20  20 30 10 0 0 10 30 20]]),
}
local KING_END = table8([[
 -50 -40 -30 -20 -20 -30 -40 -50  -30 -20 -10 0 0 -10 -20 -30
 -30 -10 20 30 30 20 -10 -30  -30 -10 30 40 40 30 -10 -30
 -30 -10 30 40 40 30 -10 -30  -30 -10 20 30 30 20 -10 -30
 -30 -30 0 0 0 0 -30 -30  -50 -30 -30 -30 -30 -30 -30 -50]])

local PASSED = { 0, 5, 10, 20, 35, 60, 100, 0 }
local PHASE = { 0, 1, 1, 2, 4, 0 }

-- Scratch for evaluate: pawns per file, and the rearmost rank of each side's.
local wCount, bCount = table.create(10, 0), table.create(10, 0)
local wLow, bHigh = table.create(10, 9), table.create(10, -1)
local pawns: { number } = {}
local rooks: { number } = {}

-- Centipawns from the point of view of the side to move.
local function evaluate(pos: Board.Position): number
	local b = pos.b
	local score, phase = 0, 0
	local wMaterial, bMaterial, wBishops, bBishops = 0, 0, 0, 0
	table.clear(pawns)
	table.clear(rooks)
	for i = 1, 10 do
		wCount[i], bCount[i], wLow[i], bHigh[i] = 0, 0, 9, -1
	end
	for square = 1, 64 do
		local piece = b[square]
		if piece == 0 then
			continue
		end
		local kind = if piece > 0 then piece else -piece
		if kind == 6 then
			continue
		end
		-- A black piece reads the table with the ranks flipped.
		local seen = if piece > 0 then square else bit32.bxor(square - 1, 56) + 1
		local value = VALUE[kind] + TABLES[kind][seen]
		phase += PHASE[kind]
		if piece > 0 then
			score += value
		else
			score -= value
		end
		if kind == 1 then
			table.insert(pawns, square)
			local file, rank = (square - 1) % 8 + 2, (square - 1) // 8
			if piece > 0 then
				wCount[file] += 1
				wLow[file] = math.min(wLow[file], rank)
			else
				bCount[file] += 1
				bHigh[file] = math.max(bHigh[file], rank)
			end
		else
			if piece > 0 then
				wMaterial += VALUE[kind]
				wBishops += if kind == 3 then 1 else 0
			else
				bMaterial += VALUE[kind]
				bBishops += if kind == 3 then 1 else 0
			end
			if kind == 4 then
				table.insert(rooks, square)
			end
		end
	end

	local late = 1 - math.min(phase, 24) / 24
	for _, square in pawns do
		local white = b[square] > 0
		local file, rank = (square - 1) % 8 + 2, (square - 1) // 8
		local own = if white then wCount else bCount
		local bonus = 0
		if own[file] > 1 then
			bonus -= 10
		end
		if own[file - 1] == 0 and own[file + 1] == 0 then
			bonus -= 12
		end
		local passed
		if white then
			passed = bHigh[file - 1] <= rank and bHigh[file] <= rank and bHigh[file + 1] <= rank
		else
			passed = wLow[file - 1] >= rank and wLow[file] >= rank and wLow[file + 1] >= rank
		end
		if passed then
			local advanced = if white then rank + 1 else 8 - rank
			bonus += PASSED[advanced] * (0.5 + late)
		end
		score += if white then bonus else -bonus
	end
	for _, square in rooks do
		local white = b[square] > 0
		local file = (square - 1) % 8 + 2
		if (if white then wCount else bCount)[file] == 0 then
			local bonus = if (if white then bCount else wCount)[file] == 0 then 20 else 10
			score += if white then bonus else -bonus
		end
	end
	if wBishops >= 2 then
		score += 35
	end
	if bBishops >= 2 then
		score -= 35
	end

	local wSeen, bSeen = pos.wk, bit32.bxor(pos.bk - 1, 56) + 1
	score += (TABLES[6][wSeen] - TABLES[6][bSeen]) * (1 - late)
	score += (KING_END[wSeen] - KING_END[bSeen]) * late

	-- Winning with nothing left to promote against: drive the king to the edge
	-- and bring ours up, or won endings drift into a draw.
	local lead = wMaterial - bMaterial
	if math.abs(lead) >= 300 then
		local weak = if lead > 0 then -1 else 1
		local theirs = if weak > 0 then wCount else bCount
		local bare = true
		for i = 2, 9 do
			bare = bare and theirs[i] == 0
		end
		if bare then
			local hunted = if weak > 0 then pos.wk else pos.bk
			local hunter = if weak > 0 then pos.bk else pos.wk
			local file, rank = (hunted - 1) % 8, (hunted - 1) // 8
			local edge = math.abs(file - 3.5) + math.abs(rank - 3.5)
			local apart = math.abs(file - (hunter - 1) % 8) + math.abs(rank - (hunter - 1) // 8)
			score -= weak * (edge * 12 + (14 - apart) * 6)
		end
	end

	return math.floor(score * pos.side) + 10
end
Search.evaluate = evaluate

export type Options = {
	depth: number, -- deepest iteration
	nodes: number, -- stop deepening after this many positions
	seconds: number?, -- and after this long, for slow devices
	quiet: boolean?, -- false: look through captures at the end of each line
	noise: number?, -- root scores are blurred by up to this much
	margin: number?, -- pick among root moves this close to the best
	rng: any?,
	history: { number }?, -- keys of earlier positions, for repetition
}

local BOUND_EXACT, BOUND_LOWER, BOUND_UPPER = 0, 1, 2

-- Returns the move (0 if there is none), its score, the depth finished and nodes used.
function Search.best(pos: Board.Position, options: Options): (number, number, number, number)
	local nodes, stopped, canStop = 0, false, false
	local began = os.clock()
	local slice = began
	local seen: { [number]: number } = {}
	for _, key in options.history or {} do
		seen[key] = (seen[key] or 0) + 1
	end
	local path: { number } = {}
	local table_: { [number]: { number } } = {} -- key -> {depth, score, bound, move}
	local killers: { { number } } = {}
	local history: { [number]: number } = {}
	local lists: { { number } } = {}
	local ranks: { { number } } = {}
	local quiet = options.quiet == true

	local function tick()
		nodes += 1
		if nodes % 128 == 0 then
			local now = os.clock()
			if canStop and options.seconds and now - began > options.seconds then
				stopped = true
			end
			if now - slice > SLICE then
				Breathe()
				slice = os.clock()
			end
		end
		if canStop and nodes >= options.nodes then
			stopped = true
		end
	end

	local function order(ply: number, loud: boolean, first: number): ({ number }, { number }, number)
		local list, rank = lists[ply], ranks[ply]
		if not list then
			list, rank = {}, {}
			lists[ply], ranks[ply] = list, rank
		end
		local count = Board.generate(pos, list, loud)
		local b = pos.b
		local killer = killers[ply]
		for i = 1, count do
			local move = list[i]
			local from, to = move % 128, move // 128 % 128
			local taken = b[to]
			local value
			if move == first then
				value = 1e9
			elseif taken ~= 0 then
				value = 1e8 + VALUE[math.abs(taken)] * 10 - math.abs(b[from])
			elseif move >= 16384 then
				value = 1e8 + VALUE[move // 16384]
			elseif killer and (killer[1] == move or killer[2] == move) then
				value = 1e7
			else
				value = history[from * 64 + to] or 0
			end
			rank[i] = value
		end
		return list, rank, count
	end

	-- Brings the most promising remaining move to slot i.
	local function pick(list: { number }, rank: { number }, count: number, i: number): number
		local top = i
		for j = i + 1, count do
			if rank[j] > rank[top] then
				top = j
			end
		end
		list[i], list[top] = list[top], list[i]
		rank[i], rank[top] = rank[top], rank[i]
		return list[i]
	end

	-- Plays out captures so that a half finished exchange is not judged.
	local function quiesce(alpha: number, beta: number, ply: number): number
		tick()
		local stand = evaluate(pos)
		if quiet or ply >= MAX_PLY or stand >= beta then
			return stand
		end
		local best = stand
		alpha = math.max(alpha, stand)
		local list, rank, count = order(ply, true, 0)
		for i = 1, count do
			local move = pick(list, rank, count, i)
			local taken = math.abs(pos.b[move // 128 % 128])
			if move < 16384 and taken > 0 and stand + VALUE[taken] + 200 < alpha then
				continue
			end
			if Board.make(pos, move) then
				local score = -quiesce(-beta, -alpha, ply + 1)
				Board.unmake(pos)
				if score > best then
					best = score
					if score >= beta then
						break
					end
					alpha = math.max(alpha, score)
				end
			end
		end
		return best
	end

	local function search(depth: number, alpha: number, beta: number, ply: number, mayPass: boolean): number
		if pos.half >= 100 or seen[pos.key] then
			return 0
		end
		for i = ply - 2, math.max(1, ply - pos.half), -2 do
			if path[i] == pos.key then
				return 0
			end
		end
		local check = Board.inCheck(pos)
		if check and ply < 20 and not quiet then
			depth += 1
		end
		if depth <= 0 or ply >= MAX_PLY then
			return quiesce(alpha, beta, ply)
		end
		tick()
		if stopped then
			return 0
		end

		local first = 0
		local entry = table_[pos.key]
		if entry then
			first = entry[4]
			local score, bound = entry[2], entry[3]
			-- Mate scores depend on how far from the root they were found.
			if entry[1] >= depth and math.abs(score) < MATE - 1000 then
				if
					bound == BOUND_EXACT
					or (bound == BOUND_LOWER and score >= beta)
					or (bound == BOUND_UPPER and score <= alpha)
				then
					return score
				end
			end
		end

		-- If passing still beats beta, a real move will too. Not safe with only pawns.
		if mayPass and not check and depth >= 3 and beta < MATE - 1000 then
			local pieces = false
			for _, piece in pos.b do
				local kind = piece * pos.side
				if kind > 1 and kind < 6 then
					pieces = true
					break
				end
			end
			if pieces and evaluate(pos) >= beta then
				path[ply] = pos.key
				Board.makeNull(pos)
				local score = -search(depth - 3, -beta, -beta + 1, ply + 1, false)
				Board.unmakeNull(pos)
				if score >= beta then
					return beta
				end
			end
		end

		path[ply] = pos.key
		local list, rank, count = order(ply, false, first)
		local best, bestMove, bound, tried = -MATE, 0, BOUND_UPPER, 0
		for i = 1, count do
			local move = pick(list, rank, count, i)
			local ordinary = move < 16384 and pos.b[move // 128 % 128] == 0
			local interesting = rank[i] >= 1e7
			if Board.make(pos, move) then
				tried += 1
				local score
				if tried == 1 then
					score = -search(depth - 1, -beta, -alpha, ply + 1, true)
				else
					-- Later moves are looked at less deeply unless they surprise.
					local less = if depth >= 3
							and tried > 3
							and ordinary
							and not interesting
							and not check
							and not Board.inCheck(pos)
						then 1
						else 0
					score = -search(depth - 1 - less, -alpha - 1, -alpha, ply + 1, true)
					if score > alpha and (less > 0 or score < beta) then
						score = -search(depth - 1, -beta, -alpha, ply + 1, true)
					end
				end
				Board.unmake(pos)
				if stopped then
					return 0
				end
				if score > best then
					best, bestMove = score, move
				end
				if score > alpha then
					alpha, bound = score, BOUND_EXACT
					if score >= beta then
						bound = BOUND_LOWER
						if ordinary then
							local killer = killers[ply]
							if not killer then
								killer = { 0, 0 }
								killers[ply] = killer
							end
							if killer[1] ~= move then
								killer[1], killer[2] = move, killer[1]
							end
							local slot = (move % 128) * 64 + move // 128 % 128
							history[slot] = (history[slot] or 0) + depth * depth
						end
						break
					end
				end
			end
		end
		if tried == 0 then
			return if check then -MATE + ply else 0
		end
		table_[pos.key] = { depth, best, bound, bestMove }
		return best
	end

	local roots = Board.legal(pos)
	if #roots == 0 then
		return 0, 0, 0, 0
	end
	if options.rng then
		options.rng:shuffle(roots)
	end
	-- Captures first, so even the shallowest pass is ordered sensibly.
	table.sort(roots, function(x: number, y: number)
		return math.abs(pos.b[x // 128 % 128]) > math.abs(pos.b[y // 128 % 128])
	end)

	local noise, margin = options.noise or 0, options.margin or 0
	local chosen, chosenScore, reached = roots[1], 0, 0
	local scores: { [number]: number } = {}
	for depth = 1, options.depth do
		local alpha = -MATE
		local top, topScore = 0, -MATE - 1
		local found: { [number]: number } = {}
		path[1] = pos.key
		for i, move in roots do
			if not Board.make(pos, move) then
				continue
			end
			local score
			if noise > 0 then
				-- Every move needs an honest score to be blurred.
				score = -search(depth - 1, -MATE, MATE, 2, true)
			elseif i == 1 then
				score = -search(depth - 1, -MATE, -alpha + margin, 2, true)
			else
				score = -search(depth - 1, -alpha + margin - 1, -alpha + margin, 2, true)
				if score > alpha - margin then
					score = -search(depth - 1, -MATE, -alpha + margin, 2, true)
				end
			end
			Board.unmake(pos)
			if stopped then
				break
			end
			found[move] = score
			if score > topScore then
				top, topScore = move, score
			end
			alpha = math.max(alpha, score)
		end
		-- A cut short pass still counts: the old best was searched first.
		if top ~= 0 then
			chosen, chosenScore = top, topScore
			scores = found
		end
		if stopped then
			break
		end
		reached = depth
		canStop = true
		if math.abs(chosenScore) > MATE - 1000 or nodes >= options.nodes * 0.6 then
			break
		end
		-- Best first next time.
		local at = table.find(roots, chosen) :: number
		table.remove(roots, at)
		table.insert(roots, 1, chosen)
	end

	if (noise > 0 or margin > 0) and options.rng and math.abs(chosenScore) < MATE - 1000 then
		local best = -math.huge
		local pool: { number } = {}
		for _, move in roots do
			local score = scores[move]
			if not score then
				continue
			end
			if noise > 0 then
				local blurred = score + options.rng:range(-noise, noise)
				if blurred > best then
					best, chosen = blurred, move
				end
			-- A move cut off early reports exactly the edge, so the edge is out.
			elseif score > chosenScore - margin then
				table.insert(pool, move)
			end
		end
		if #pool > 0 then
			chosen = options.rng:pick(pool)
		end
	end
	return chosen, chosenScore, reached, nodes
end

return Search
