--!strict
-- Math Battle: rounds of 30 seconds (practice: 60) on the same endless list of sums, each at their own pace.
-- Action: { index = my current question, answer = whole number }
-- Solo (practice): seat 1 alone for the same minute, with a run of right answers.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type Op = "+" | "-" | "*" | "/"
-- `a op b`, or `a op b op2 c` where `op` binds first.
export type Question = { a: number, op: Op, b: number, op2: Op?, c: number? }
export type State = {
	s: number, -- random generator position, so questions can be made as needed
	questions: { Question },
	index: { number },
	score: { number },
	lockedUntil: { number },
	lastAt: { number },
	done: boolean,
	solo: boolean,
	streak: { number }, -- right answers in a row
	limit: number, -- seconds this game lasts
}

local Rules = {
	duration = 60, -- practice
	ROUND = 30, -- each round of a match
	LOCKOUT = 0.6, -- after a wrong answer
	MIN_GAP = 0.25, -- between any two answers
	MAX_ANSWER = 999,
}

local SYMBOL: { [string]: string } = { ["+"] = "+", ["-"] = "−", ["*"] = "×", ["/"] = "÷" }

local function calc(x: number, op: Op, y: number): number
	if op == "+" then
		return x + y
	elseif op == "-" then
		return x - y
	elseif op == "*" then
		return x * y
	end
	return x / y
end

function Rules.solve(q: Question): number
	local value = calc(q.a, q.op, q.b)
	if q.op2 then
		value = calc(value, q.op2, q.c :: number)
	end
	return value
end

function Rules.text(q: Question): string
	local text = `{q.a} {SYMBOL[q.op]} {q.b}`
	if q.op2 then
		text ..= ` {SYMBOL[q.op2]} {q.c}`
	end
	return text
end

-- 1 sums to 10, 2 to 20, 3 take away, 4 two-digit, 5 times, 6 divide, 7 mixed.
function Rules.stage(index: number): number
	local ends = { 4, 8, 12, 17, 22, 27 }
	for stage, last in ends do
		if index <= last then
			return stage
		end
	end
	return 7
end

local function make(rng: any, stage: number): Question
	if stage == 1 then
		local sum = rng:int(3, 10)
		local a = rng:int(1, sum - 1)
		return { a = a, op = "+", b = sum - a }
	elseif stage == 2 then
		local sum = rng:int(11, 20)
		local a = rng:int(2, sum - 2)
		return { a = a, op = "+", b = sum - a }
	elseif stage == 3 then
		local a = rng:int(5, 20)
		return { a = a, op = "-", b = rng:int(1, a - 1) }
	elseif stage == 4 then
		return { a = rng:int(11, 79), op = "+", b = rng:int(11, 69) }
	elseif stage == 5 then
		return { a = rng:int(2, 10), op = "*", b = rng:int(2, 10) }
	elseif stage == 6 then
		local b, answer = rng:int(2, 10), rng:int(2, 10)
		return { a = b * answer, op = "/", b = b }
	end
	local kind = rng:int(1, 4)
	if kind == 1 then
		return { a = rng:int(2, 9), op = "*", b = rng:int(3, 9), op2 = "+", c = rng:int(2, 20) }
	elseif kind == 2 then
		local a, b = rng:int(3, 9), rng:int(3, 9)
		return { a = a, op = "*", b = b, op2 = "-", c = rng:int(2, a * b - 1) }
	elseif kind == 3 then
		local a = rng:int(41, 99)
		return { a = a, op = "-", b = rng:int(12, a - 3) }
	end
	return { a = rng:int(11, 12), op = "*", b = rng:int(3, 12) }
end

-- Makes sure questions 1..count exist.
local function extend(state: State, count: number)
	local rng = Rng.new(0)
	rng.s = state.s
	while #state.questions < count do
		local index = #state.questions + 1
		local last = state.questions[index - 1]
		local q = make(rng, Rules.stage(index))
		-- The same sum twice in a row looks like the tap did nothing.
		while last and Rules.text(last) == Rules.text(q) do
			q = make(rng, Rules.stage(index))
		end
		state.questions[index] = q
	end
	state.s = rng.s
end

function Rules.question(state: State, index: number): Question
	extend(state, index)
	return state.questions[index]
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local state: State = {
		s = Rng.new(seed).s,
		questions = {},
		index = { 1, 1 },
		score = { 0, 0 },
		lockedUntil = { 0, 0 },
		lastAt = { -1, -1 },
		done = false,
		solo = options ~= nil and options.solo == true,
		streak = { 0, 0 },
		limit = 0,
	}
	state.limit = if state.solo then Rules.duration else Rules.ROUND
	extend(state, 2)
	return state
end

function Rules.clock(state: State): number
	return state.limit
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or (state.solo and seat ~= 1) or now >= state.limit or type(action) ~= "table" then
		return false
	end
	local index, answer = (action :: any).index, (action :: any).answer
	return index == state.index[seat]
		and Check.int(answer, 0, Rules.MAX_ANSWER)
		and now >= state.lockedUntil[seat] - 1e-6
		and now - state.lastAt[seat] >= Rules.MIN_GAP - 1e-6
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local index = state.index[seat]
	local right = action.answer == Rules.solve(state.questions[index])
	if right then
		state.score[seat] += 1
		state.streak[seat] += 1
	else
		state.score[seat] = math.max(0, state.score[seat] - 1)
		state.lockedUntil[seat] = now + Rules.LOCKOUT
		state.streak[seat] = 0
	end
	state.lastAt[seat] = now
	state.index[seat] = index + 1
	extend(state, index + 2)
	return { { kind = if right then "right" else "wrong", seat = seat, index = index } }
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.done = true
	return { { kind = "done" } }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.score[1], state.score[2]
	local winner = if state.solo then 1 elseif a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "time", score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	return if state.score[seat] > 0 then state.score[seat] else nil
end

function Rules.view(state: State, seat: number): any
	local index = state.index[seat]
	return {
		index = index,
		question = state.questions[index],
		next = state.questions[index + 1],
		score = table.clone(state.score),
		lockedUntil = state.lockedUntil[seat],
		done = state.done,
		solo = if state.solo then true else nil,
		streak = if state.solo then state.streak[1] else nil,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3, 5 }, usual = 3 })
