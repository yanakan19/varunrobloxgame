--!strict
-- easy: always draws up to 20, far too greedy. medium: stops somewhere sensible but
-- changes its mind from round to round. hard: works out the odds from the cards it
-- has seen: its own and the opponent's face-up ones.
local Rules = require("./Rules")

local Cpu = {}

local TARGET = Rules.TARGET
local OVER = TARGET + 1
local MEDIUM_STOPS = { 13, 17, 15, 18, 14 }

-- Chance of each card being next, going by what has not been seen.
local function odds(mine: { number }, theirs: { number }): { number }
	local left = table.create(11, Rules.COPIES)
	for _, card in mine do
		left[card] -= 1
	end
	for i = 2, #theirs do
		left[theirs[i]] -= 1
	end
	local total = 0
	for _, n in left do
		total += n
	end
	for card, n in left do
		left[card] = n / total
	end
	return left
end

-- Where the opponent is likely to finish. Index OVER = too many.
local function opponent(theirs: { number }, stopped: boolean, p: { number }): { number }
	local shown = Rules.total(theirs) - theirs[1]
	local out = table.create(OVER, 0)
	local function play(total: number, weight: number)
		if total > TARGET then
			out[OVER] += weight
		elseif stopped or total >= 17 then
			out[total] += weight
		else
			for card = 1, 11 do
				if p[card] > 0 then
					play(total + card, weight * p[card])
				end
			end
		end
	end
	for hidden = 1, 11 do
		local total = shown + hidden
		if p[hidden] > 0 then
			-- Someone who chose to stop is not over, and rarely stopped very low.
			local likely = if not stopped then 1 elseif total > TARGET then 0 elseif total < 13 then 0.15 else 1
			play(total, p[hidden] * likely)
		end
	end
	local sum = 0
	for _, w in out do
		sum += w
	end
	for i, w in out do
		out[i] = if sum > 0 then w / sum else 0
	end
	return out
end

-- Wins minus losses if it finishes on `total`.
local function stand(total: number, them: { number }): number
	local value = 0
	for other = 1, OVER do
		local winner = Rules.winner(total, other)
		value += if winner == 1 then them[other] elseif winner == 2 then -them[other] else 0
	end
	return value
end

function Cpu.shouldDraw(mine: { number }, theirs: { number }, theyStopped: boolean): boolean
	local p = odds(mine, theirs)
	local them = opponent(theirs, theyStopped, p)
	local memo: { number } = {}
	local drawValue: (number) -> number
	local function best(total: number): number
		if total > TARGET then
			return stand(total, them)
		end
		if not memo[total] then
			memo[total] = math.max(stand(total, them), if total < TARGET then drawValue(total) else -1)
		end
		return memo[total]
	end
	function drawValue(total: number): number
		local value = 0
		for card = 1, 11 do
			if p[card] > 0 then
				value += p[card] * best(total + card)
			end
		end
		return value
	end
	local total = Rules.total(mine)
	return drawValue(total) > stand(total, them)
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	if state.done or state.phase ~= "play" or state.stopped[seat] then
		return 0.2, nil
	end
	local mine = state.hands[seat]
	local total = Rules.total(mine)
	local draw
	if level == "easy" then
		draw = total < 20
	elseif level == "medium" then
		draw = total < MEDIUM_STOPS[state.round % #MEDIUM_STOPS + 1]
	else
		-- The same view a person gets, so the hidden card cannot leak in.
		local seen = Rules.view(state, seat)
		draw = Cpu.shouldDraw(seen.mine, table.clone(seen.theirs), seen.theyStopped)
	end
	return rng:range(0.6, 1.2), { round = state.round, move = if draw then "draw" else "stop" }
end

return Cpu
