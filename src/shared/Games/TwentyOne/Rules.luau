--!strict
-- 21 Race: both play at once. Draw number cards to get close to 21; first to win
-- five rounds takes the match.
-- Action: { round = current round, move = "draw" | "stop" }
local Rng = require("../../Rng")
local Types = require("../../Types")

export type State = {
	decks: { { number } }, -- one shuffled set per round, never shown
	round: number,
	phase: "play" | "reveal",
	phaseAt: number,
	hands: { { number } },
	nextCard: number,
	stopped: { boolean }, -- finished for this round, for any reason
	chose: { boolean }, -- pressed Stop: the only kind of finishing the opponent may see
	wins: { number },
	winner: number, -- of the round being revealed, 0 = nobody
	history: { number },
	done: boolean,
}

local Rules = {
	TARGET = 21,
	WINS = 5,
	MAX_ROUNDS = 15,
	PLAY = 15,
	GRACE = 0.3,
	REVEAL = 2.5,
	COPIES = 2, -- of each number 1..11 in a round's set
}

function Rules.total(hand: { number }): number
	local sum = 0
	for _, card in hand do
		sum += card
	end
	return sum
end

local function shuffled(rng: any): { number }
	local deck = {}
	for _ = 1, Rules.COPIES do
		for value = 1, 11 do
			table.insert(deck, value)
		end
	end
	rng:shuffle(deck)
	-- Nobody starts over 21 (two elevens) with no say in it.
	for seat = 1, 2 do
		local i = 5
		while deck[seat] + deck[seat + 2] > Rules.TARGET do
			deck[seat + 2], deck[i] = deck[i], deck[seat + 2]
			i += 1
		end
	end
	return deck
end

local function start(state: State)
	local deck = state.decks[state.round]
	state.hands = { { deck[1], deck[3] }, { deck[2], deck[4] } }
	state.nextCard = 5
	state.chose = { false, false }
	state.stopped = {
		Rules.total(state.hands[1]) == Rules.TARGET,
		Rules.total(state.hands[2]) == Rules.TARGET,
	}
	state.winner = 0
end

function Rules.new(seed: number, _first: number): State
	local rng = Rng.new(seed)
	local decks = {}
	for i = 1, Rules.MAX_ROUNDS do
		decks[i] = shuffled(rng)
	end
	local state: State = {
		decks = decks,
		round = 1,
		phase = "play",
		phaseAt = 0,
		hands = { {}, {} },
		nextCard = 1,
		stopped = { false, false },
		chose = { false, false },
		wins = { 0, 0 },
		winner = 0,
		history = {},
		done = false,
	}
	start(state)
	return state
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or state.phase ~= "play" or type(action) ~= "table" then
		return false
	end
	local round, move = (action :: any).round, (action :: any).move
	return round == state.round
		and (move == "draw" or move == "stop")
		and not state.stopped[seat]
		and now - state.phaseAt <= Rules.PLAY + Rules.GRACE
end

-- Closest to 21 without going over; level, or both over, scores for nobody.
function Rules.winner(a: number, b: number): number
	local x = if a > Rules.TARGET then 0 else a
	local y = if b > Rules.TARGET then 0 else b
	return if x == y then 0 elseif x > y then 1 else 2
end

local function reveal(state: State, now: number): Types.Event
	local winner = Rules.winner(Rules.total(state.hands[1]), Rules.total(state.hands[2]))
	state.winner = winner
	state.history[state.round] = winner
	if winner ~= 0 then
		state.wins[winner] += 1
	end
	state.phase = "reveal"
	state.phaseAt = now
	return { kind = "reveal", winner = winner }
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local events: { Types.Event } = {}
	if action.move == "draw" then
		local card = state.decks[state.round][state.nextCard]
		state.nextCard += 1
		table.insert(state.hands[seat], card)
		events[1] = { kind = "draw", seat = seat }
		-- Finishing this way is kept from the opponent: it would give away the hidden card.
		state.stopped[seat] = Rules.total(state.hands[seat]) >= Rules.TARGET
	else
		state.stopped[seat] = true
		state.chose[seat] = true
		events[1] = { kind = "stop", seat = seat }
	end
	if state.stopped[1] and state.stopped[2] then
		table.insert(events, reveal(state, now))
	end
	return events
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.done then
		return {}
	end
	local elapsed = now - state.phaseAt
	if state.phase == "play" then
		-- Both can start on 21, so give that a moment to be seen.
		if
			elapsed > Rules.PLAY + Rules.GRACE or (state.stopped[1] and state.stopped[2] and elapsed > 1.5)
		then
			state.stopped = { true, true }
			return { reveal(state, now) }
		end
		return {}
	end
	if elapsed < Rules.REVEAL then
		return {}
	end
	if state.wins[1] >= Rules.WINS or state.wins[2] >= Rules.WINS or state.round >= Rules.MAX_ROUNDS then
		state.done = true
		return { { kind = "done" } }
	end
	state.round += 1
	state.phase = "play"
	state.phaseAt = now
	start(state)
	return { { kind = "round" } }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.wins[1], state.wins[2]
	return { winner = if a == b then 0 elseif a > b then 1 else 2, reason = "rounds", score = { a, b } }
end

-- The opponent's first card is 0 until the round is over.
function Rules.view(state: State, seat: number): any
	local shown = state.phase == "reveal"
	local theirs = table.clone(state.hands[3 - seat])
	if not shown then
		theirs[1] = 0
	end
	return {
		round = state.round,
		rounds = Rules.MAX_ROUNDS,
		phase = state.phase,
		phaseAt = state.phaseAt,
		mine = table.clone(state.hands[seat]),
		theirs = theirs,
		stopped = state.stopped[seat],
		theyStopped = state.chose[3 - seat],
		winner = if shown then state.winner else 0,
		history = table.clone(state.history),
		score = table.clone(state.wins),
		done = state.done,
	}
end

return Rules
