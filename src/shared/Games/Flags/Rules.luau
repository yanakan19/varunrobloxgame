--!strict
-- Flags: ten questions (or five, or fifteen), both see the same flag and four names, in step.
-- Action: { round = current round, choice = 1..4 }
-- Solo (practice): seat 1 alone, so its answer is what ends a round.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Countries = require("./Countries")

export type Round = { id: string, choices: { string }, answer: number }
export type State = {
	rounds: { Round },
	round: number,
	phase: "ask" | "reveal",
	phaseAt: number, -- when this phase began
	picks: { number }, -- 0 = not yet
	pickedAt: { number },
	gains: { number },
	score: { number },
	marks: { { boolean } }, -- [seat][round] right or not
	done: boolean,
	solo: boolean,
	ask: number?, -- seconds a question stays open, where not ASK
}

local Rules = {
	ROUNDS = 10, -- questions, unless the options say otherwise
	CHOICES = { 5, 10, 15 },
	ASK = 8,
	GRACE = 0.3, -- for the trip from the screen to the server
	REVEAL = 1.5,
}

-- Too alike to offer side by side.
local TWINS = { { "nl", "lu" } }

local function twins(a: string, b: string): boolean
	for _, pair in TWINS do
		if (pair[1] == a and pair[2] == b) or (pair[1] == b and pair[2] == a) then
			return true
		end
	end
	return false
end

-- Flags people mix up, whatever their colours say.
local ALIKE = {
	"dk se no fi is ch",
	"fr it ie ci ml gn ro be ng pe sn cm",
	"nl ru lu fr th cr",
	"de be ee lt am co",
	"at lv pe pl id",
	"gh sn cm bf ml gn gw mm",
	"jp bd pw la ne vn cn ma",
	"tr tn mv",
	"jo sd ae kw",
	"cu cz cl pa lr us tg tl bs dj",
	"tz cg cd tt jm",
	"qa bh",
}
local alike: { [string]: { [string]: boolean } } = {}
for _, group in ALIKE do
	local ids: { string } = {}
	for id in string.gmatch(group, "%a+") do
		table.insert(ids, id :: string)
	end
	for _, a in ids do
		alike[a] = alike[a] or {}
		for _, b in ids do
			alike[a][b] = true
		end
	end
end

-- Rough colour family, so "looks like" can be judged by eye-level colours.
local function family(hex: string): string
	local r = (tonumber(string.sub(hex, 2, 3), 16) :: number) / 255
	local g = (tonumber(string.sub(hex, 4, 5), 16) :: number) / 255
	local b = (tonumber(string.sub(hex, 6, 7), 16) :: number) / 255
	local high, low = math.max(r, g, b), math.min(r, g, b)
	if high < 0.2 then
		return "black"
	elseif low > 0.85 then
		return "white"
	elseif high == r then
		return if g - low > 0.6 * (high - low)
			then "yellow"
			elseif g - low > 0.3 * (high - low) then "orange"
			else "red"
	elseif high == g then
		return "green"
	end
	return if g > 0.55 then "sky" else "blue"
end

local function traits(country: Countries.Country): { [string]: boolean }
	local set: { [string]: boolean } = { [family(country.spec.bg)] = true }
	for _, part in country.spec.parts do
		set[family(part.c)] = true
	end
	return set
end

-- How easily one flag is mistaken for another: a known mix-up, shared colours,
-- the same sort of shapes, then neighbours.
local function likeness(a: Countries.Country, b: Countries.Country): number
	local ta, tb = traits(a), traits(b)
	local shared, all = 0, 0
	for colour in ta do
		all += 1
		shared += if tb[colour] then 1 else 0
	end
	for colour in tb do
		all += if ta[colour] then 0 else 1
	end
	local shapesA: { [string]: boolean } = {}
	for _, part in a.spec.parts do
		shapesA[part.k] = true
	end
	local shape = 0
	for _, part in b.spec.parts do
		if shapesA[part.k] then
			shape = 1
		end
	end
	local known = if alike[a.id] and alike[a.id][b.id] then 2.5 else 0
	return known + 4 * shared / all + shape + (if a.region == b.region then 1.2 else 0)
end

-- Three wrong names for `answer`, drawn from the ones that look most like it.
function Rules.distractors(answer: string, rng: any): { string }
	local target = Countries.byId[answer]
	local scored: { { id: string, score: number } } = {}
	for _, country in Countries.list do
		if country.id ~= answer and not twins(answer, country.id) then
			table.insert(scored, { id = country.id, score = likeness(target, country) + rng:float() * 0.6 })
		end
	end
	table.sort(scored, function(x: { score: number }, y: { score: number })
		return x.score > y.score
	end)
	local pool = {}
	for i = 1, 8 do
		pool[i] = scored[i].id
	end
	rng:shuffle(pool)
	local chosen: { string } = {}
	for _, id in pool do
		local clash = false
		for _, other in chosen do
			clash = clash or twins(id, other)
		end
		if not clash then
			table.insert(chosen, id)
			if #chosen == 3 then
				break
			end
		end
	end
	return chosen
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local rng = Rng.new(seed)
	local byDifficulty: { { string } } = { {}, {}, {} }
	for _, country in Countries.list do
		table.insert(byDifficulty[country.difficulty], country.id)
	end
	for _, pool in byDifficulty do
		rng:shuffle(pool)
	end
	local wanted = options and (options :: any).rounds
	local total: number = if table.find(Rules.CHOICES, wanted) then wanted :: number else Rules.ROUNDS
	local split = if total == 5 then { 2, 2, 1 } elseif total == 15 then { 6, 5, 4 } else { 4, 3, 3 }
	local rounds: { Round } = {}
	for difficulty, count in split do
		for i = 1, count do
			local id = byDifficulty[difficulty][i]
			local choices = Rules.distractors(id, rng)
			local answer = rng:int(1, 4)
			table.insert(choices, answer, id)
			table.insert(rounds, { id = id, choices = choices, answer = answer })
		end
	end
	return {
		rounds = rounds,
		round = 1,
		phase = "ask",
		phaseAt = 0,
		picks = { 0, 0 },
		pickedAt = { 0, 0 },
		gains = { 0, 0 },
		score = { 0, 0 },
		marks = { {}, {} },
		done = false,
		solo = options ~= nil and options.solo == true,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or (state.solo and seat ~= 1) or state.phase ~= "ask" or type(action) ~= "table" then
		return false
	end
	local round, choice = (action :: any).round, (action :: any).choice
	return round == state.round
		and Check.int(choice, 1, 4)
		and state.picks[seat] == 0
		and now - state.phaseAt <= (state.ask or Rules.ASK) + Rules.GRACE
end

-- 100 for right, plus up to 50 for speed.
function Rules.points(seconds: number, ask: number?): number
	local slow = math.clamp((seconds - Rules.GRACE) / ((ask or Rules.ASK) - Rules.GRACE), 0, 1)
	return 100 + math.floor(50 * (1 - slow) + 0.5)
end

-- Scores only move here, so a score can never give away a pick early.
local function reveal(state: State, now: number): Types.Event
	local round = state.rounds[state.round]
	for seat = 1, 2 do
		local right = state.picks[seat] == round.answer
		state.gains[seat] = if right then Rules.points(state.pickedAt[seat] - state.phaseAt, state.ask) else 0
		state.score[seat] += state.gains[seat]
		state.marks[seat][state.round] = right
	end
	state.phase = "reveal"
	state.phaseAt = now
	return { kind = "reveal" }
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	state.picks[seat] = action.choice
	state.pickedAt[seat] = now
	local events: { Types.Event } = { { kind = "pick", seat = seat } }
	if state.solo or state.picks[3 - seat] ~= 0 then
		table.insert(events, reveal(state, now))
	end
	return events
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.done then
		return {}
	end
	if state.phase == "ask" then
		if now - state.phaseAt > (state.ask or Rules.ASK) + Rules.GRACE then
			return { reveal(state, now) }
		end
		return {}
	end
	if now - state.phaseAt < Rules.REVEAL then
		return {}
	end
	if state.round >= #state.rounds then
		state.done = true
		return { { kind = "done" } }
	end
	state.round += 1
	state.phase = "ask"
	state.phaseAt = now
	state.picks = { 0, 0 }
	state.gains = { 0, 0 }
	return { { kind = "round" } }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.score[1], state.score[2]
	local winner = if state.solo then 1 elseif a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "rounds", score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	-- Only the usual length compares fairly.
	local usual = #state.rounds == Rules.ROUNDS
	return if usual and state.score[seat] > 0 then state.score[seat] else nil
end

-- What every picture quiz shows; the picture and the names are the game's own.
function Rules.board(state: State, seat: number): any
	local round = state.rounds[state.round]
	local shown = state.phase == "reveal"
	local right = { 0, 0 }
	for s = 1, 2 do
		for _, mark in state.marks[s] do
			right[s] += if mark then 1 else 0
		end
	end
	return {
		round = state.round,
		rounds = #state.rounds,
		series = {
			mode = "questions",
			round = state.round,
			total = #state.rounds,
			wins = right,
			over = false,
			winner = 0,
		},
		phase = state.phase,
		phaseAt = state.phaseAt,
		pick = state.picks[seat],
		opponentPicked = state.picks[3 - seat] ~= 0,
		marks = table.clone(state.marks[seat]),
		score = table.clone(state.score),
		reveal = if shown
			then { answer = round.answer, picks = table.clone(state.picks), gains = table.clone(state.gains) }
			else nil,
		done = state.done,
		solo = if state.solo then true else nil,
	}
end

function Rules.view(state: State, seat: number): any
	local round = state.rounds[state.round]
	local view = Rules.board(state, seat)
	local names = {}
	for i, id in round.choices do
		names[i] = Countries.byId[id].name
	end
	view.flag = Countries.byId[round.id].spec -- shapes only, never the name
	view.choices = names
	return view
end

return Rules
