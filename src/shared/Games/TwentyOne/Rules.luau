--!strict
-- 21 Race: draw cards to get close to 21. A is 1 or 11, J Q K are 10. Both over is
-- a tie. An A with a ten-value card as the first two is a Perfect 21, worth 2 points
-- and better than any other 21. First to 5 points (or 3, or 7).
-- Against a person both act at once; the computer waits for the player (see Cpu).
-- Action: { round = current round, move = "draw" | "stop" }
--
-- A card is 1..52: thirteen ranks in each of four shapes. 0 is a face-down card.
local Rng = require("../../Rng")
local Types = require("../../Types")

export type State = {
	s: number, -- random generator position, for each round's shuffle
	deck: { number }, -- this round's, never shown
	nextCard: number,
	round: number,
	phase: "play" | "reveal",
	phaseAt: number,
	stopAt: number, -- when someone last chose Stop this round, -1 before
	hands: { { number } },
	stopped: { boolean }, -- finished for this round, for any reason
	chose: { boolean }, -- pressed Stop: the only kind of finishing the opponent may see
	wins: { number }, -- points
	target: number,
	winner: number, -- of the round being revealed, 0 = nobody
	history: { number },
	perfects: { number }, -- Perfect 21s so far this match, for the flair
	done: boolean,
}

local CHOICES = { 3, 5, 7 }

local Rules = {
	TARGET = 21,
	WINS = 5, -- points, unless the options say otherwise
	PLAY = 15,
	AFTER = 5, -- the least left to one player once the other stops
	GRACE = 0.3,
	REVEAL = 2.5,
	RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" },
	SHAPES = { "circle", "square", "triangle", "hexagon" },
}

function Rules.rank(card: number): number
	return (card - 1) % 13 + 1
end

function Rules.shape(card: number): string
	return Rules.SHAPES[(card - 1) // 13 + 1]
end

-- One ace counts 11 whenever that does not go over. Face-down cards are left out.
function Rules.total(hand: { number }): number
	local sum, ace = 0, false
	for _, card in hand do
		if card > 0 then
			local rank = Rules.rank(card)
			sum += math.min(rank, 10)
			ace = ace or rank == 1
		end
	end
	return if ace and sum + 10 <= Rules.TARGET then sum + 10 else sum
end

function Rules.perfect(hand: { number }): boolean
	return #hand == 2 and Rules.total(hand) == Rules.TARGET
end

-- Who takes the round (0 = nobody) and the points it is worth.
function Rules.winner(a: { number }, b: { number }): (number, number)
	local function strength(hand: { number }): number
		local total = Rules.total(hand)
		return if Rules.perfect(hand) then Rules.TARGET + 1 elseif total > Rules.TARGET then 0 else total
	end
	local x, y = strength(a), strength(b)
	if x == y then
		return 0, 0
	end
	local seat = if x > y then 1 else 2
	return seat, if math.max(x, y) > Rules.TARGET then 2 else 1
end

local function start(state: State)
	local rng = Rng.new(0)
	rng.s = state.s
	local deck = {}
	for card = 1, 52 do
		deck[card] = card
	end
	rng:shuffle(deck)
	state.s = rng.s
	state.deck = deck
	state.hands = { { deck[1], deck[3] }, { deck[2], deck[4] } }
	state.nextCard = 5
	state.stopAt = -1
	state.chose = { false, false }
	state.stopped = {
		Rules.total(state.hands[1]) == Rules.TARGET,
		Rules.total(state.hands[2]) == Rules.TARGET,
	}
	state.winner = 0
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local wanted = options and (options :: any).rounds
	local state: State = {
		s = Rng.new(seed).s,
		deck = {},
		nextCard = 1,
		round = 1,
		phase = "play",
		phaseAt = 0,
		stopAt = -1,
		hands = { {}, {} },
		stopped = { false, false },
		chose = { false, false },
		wins = { 0, 0 },
		target = if table.find(CHOICES, wanted) then wanted :: number else Rules.WINS,
		winner = 0,
		history = {},
		perfects = { 0, 0 },
		done = false,
	}
	start(state)
	return state
end

function Rules.turn(_state: State): number
	return 0
end

-- When this round's clock runs out. Only a chosen Stop moves it, so it tells the
-- other player nothing they cannot see.
function Rules.endsAt(state: State): number
	local ends = state.phaseAt + Rules.PLAY
	return if state.stopAt >= 0 then math.max(ends, state.stopAt + Rules.AFTER) else ends
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or state.phase ~= "play" or type(action) ~= "table" then
		return false
	end
	local round, move = (action :: any).round, (action :: any).move
	return round == state.round
		and (move == "draw" or move == "stop")
		and not state.stopped[seat]
		and now <= Rules.endsAt(state) + Rules.GRACE
end

local function reveal(state: State, now: number, events: { Types.Event })
	local winner, points = Rules.winner(state.hands[1], state.hands[2])
	state.winner = winner
	state.history[state.round] = winner
	if winner ~= 0 then
		state.wins[winner] += points
	end
	state.phase = "reveal"
	state.phaseAt = now
	table.insert(events, { kind = "reveal", winner = winner, points = points } :: Types.Event)
	for seat = 1, 2 do
		if Rules.perfect(state.hands[seat]) then
			state.perfects[seat] += 1
			table.insert(events, { kind = "perfect21", seat = seat } :: Types.Event)
		end
	end
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local events: { Types.Event } = {}
	if action.move == "draw" then
		local card = state.deck[state.nextCard]
		state.nextCard += 1
		table.insert(state.hands[seat], card)
		events[1] = { kind = "draw", seat = seat }
		-- Finishing this way is kept from the opponent: it would give away the hidden card.
		state.stopped[seat] = Rules.total(state.hands[seat]) >= Rules.TARGET
	else
		state.stopped[seat] = true
		state.chose[seat] = true
		state.stopAt = now
		events[1] = { kind = "stop", seat = seat }
	end
	if state.stopped[1] and state.stopped[2] then
		reveal(state, now, events)
	end
	return events
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.done then
		return {}
	end
	local events: { Types.Event } = {}
	local elapsed = now - state.phaseAt
	if state.phase == "play" then
		-- Both can start on 21, so give that a moment to be seen.
		if
			now > Rules.endsAt(state) + Rules.GRACE
			or (state.stopped[1] and state.stopped[2] and elapsed > 1.5)
		then
			state.stopped = { true, true }
			reveal(state, now, events)
		end
		return events
	end
	if elapsed < Rules.REVEAL then
		return events
	end
	-- Ties score nothing, so the rounds are capped.
	if math.max(state.wins[1], state.wins[2]) >= state.target or state.round >= 3 * state.target then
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
		target = state.target,
		phase = state.phase,
		phaseAt = state.phaseAt,
		endsAt = Rules.endsAt(state),
		mine = table.clone(state.hands[seat]),
		theirs = theirs,
		stopped = state.stopped[seat],
		theyStopped = state.chose[3 - seat],
		winner = if shown then state.winner else 0,
		history = table.clone(state.history),
		perfects = table.clone(state.perfects),
		score = table.clone(state.wins),
		series = {
			mode = "points",
			round = state.round,
			total = state.target,
			wins = table.clone(state.wins),
			over = false,
			winner = 0,
		},
		done = state.done,
	}
end

return Rules
