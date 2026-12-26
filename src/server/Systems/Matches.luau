--!strict
-- The engine that runs every game between two people. The only authority: it
-- checks each move, keeps the clock, and records the result.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Games = require(script.Parent.Games)
local Net = require(script.Parent.Net)
local Popularity = require(script.Parent.Popularity)
local Profiles = require(script.Parent.Profiles)
local Records = require(script.Parent.Records)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Types = require(ReplicatedStorage.Shared.Types)
local Watch = require(ReplicatedStorage.Shared.Watch)

local COUNTDOWN = 3
local ALLOWANCE = 0.3 -- a move made just in time may still be on its way
local HOLD = 30
local STEP = 0.2
local CAP = 30 * 60 -- no game with its own clock runs longer, a round

export type Match = {
	id: string,
	gameId: string,
	rounds: number?, -- nil = the usual number
	untimed: boolean?,
	limit: number?, -- rules.clock as last sent
	expired: number, -- the last clock reading that has been finished
	rules: Types.Rules,
	state: any,
	players: { Types.PlayerInfo }, -- index = seat
	startedAt: number, -- server time
	turn: number,
	deadline: number?, -- server time; turn games
	seq: { number },
	timeouts: { number }, -- turns in a row played by the clock
	away: { [number]: number }, -- seat -> server time the seat is given up
	sentTo: { Player? }, -- who has been sent the start, by seat
	watch: { seat: number, data: { number } }?, -- a recording on its way out
	seeing: { number }, -- server time each seat's screen has played up to
	typed: { number }, -- when each seat's typing was last passed on
	done: boolean,
	onEnd: (result: Types.Result) -> (),
}

local Matches = {}

local byUser: { [number]: Match } = {}
local active: { [Match]: true } = {}
local seeds = Random.new()
local matchCount = 0
local looping = false
local frozen = false

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function seatOf(match: Match, userId: number): number?
	for seat, player in match.players do
		if player.userId == userId then
			return seat
		end
	end
	return nil
end

local function connected(match: Match, seat: number): boolean
	return match.away[seat] == nil and Net.player(match.players[seat].userId) ~= nil
end

local function push(match: Match, seat: number, kind: string, payload: any)
	if connected(match, seat) then
		Net.push(match.players[seat].userId, kind, payload)
	end
end

-- When a race game's running clock runs out, in match seconds.
local function limitOf(rules: Types.Rules, state: any): number
	return if rules.clock then rules.clock(state) else rules.duration :: number
end

local function deadline(match: Match): number?
	if match.rules.duration then
		return match.startedAt + limitOf(match.rules, match.state)
	end
	return match.deadline
end

local function update(match: Match, seat: number, events: { Types.Event })
	match.seq[seat] += 1
	local visible = {}
	for _, event in events do
		if event.only == nil or event.only == seat then
			table.insert(visible, event)
		end
	end
	local watch = match.watch
	if watch and watch.seat ~= seat then
		table.insert(visible, 1, { kind = "watch", seat = watch.seat, data = watch.data, at = serverNow() })
	end
	push(match, seat, "update", {
		matchId = match.id,
		seq = match.seq[seat],
		state = match.rules.view(match.state, seat),
		events = visible,
		deadline = deadline(match),
		turn = match.turn,
	})
end

local function sendStart(match: Match, seat: number)
	match.seq[seat] = 0
	match.sentTo[seat] = Net.player(match.players[seat].userId)
	push(match, seat, "start", {
		matchId = match.id,
		gameId = match.gameId,
		seat = seat,
		players = match.players,
		state = match.rules.view(match.state, seat),
		startedAt = match.startedAt,
		deadline = deadline(match),
		turn = match.turn,
	})
end

-- The number each seat keeps, only from a game played to its end: an abandoned one
-- could leave, say, a very low stroke count.
local function values(match: Match, result: Types.Result): { number }?
	local info = Catalog.byId[match.gameId]
	local way = info and info.best
	-- Bests only count at the usual length, with the clock.
	if not way or match.rounds or match.untimed then
		return nil
	end
	local out: { number } = {}
	for seat = 1, 2 do
		if match.rules.best then
			local ok, value = pcall(match.rules.best, match.state, seat)
			if ok then
				(out :: any)[seat] = value
			end
		elseif way == "high" and result.score then
			-- A high-score game without the function: its score is the number.
			out[seat] = result.score[seat]
		end
	end
	return out
end

local function finish(match: Match, result: Types.Result, quitter: number?)
	if match.done then
		return
	end
	match.done = true
	active[match] = nil
	for _, player in match.players do
		if byUser[player.userId] == match then
			byUser[player.userId] = nil
		end
	end

	local recorded, outcomes = pcall(Records.record, {
		gameId = match.gameId,
		players = match.players :: any,
		result = result,
		seconds = math.max(0, serverNow() - match.startedAt),
		quitter = quitter,
		idle = if match.rules.idled
			then { match.rules.idled(match.state, 1), match.rules.idled(match.state, 2) }
			else nil,
		values = if quitter or result.reason == "error" then nil else values(match, result),
	})
	if recorded then
		for seat, outcome in outcomes do
			push(match, seat, "end", {
				matchId = match.id,
				result = result,
				outcome = outcome.outcome,
				xp = outcome.xp,
				versus = outcome.versus,
				best = outcome.best,
			})
		end
	else
		warn(`[Matches] could not record {match.gameId}: {outcomes}`)
	end
	for _, player in match.players do
		Profiles.unhold(player.userId)
	end
	match.onEnd(result)
end

local function forfeit(match: Match, seat: number, reason: string)
	local ok, view = pcall(match.rules.view, match.state, 1)
	-- No time limit, the other's run over and already beaten: leaving costs nothing.
	local secured = match.rules.secured
	if secured then
		local read, safe = pcall(secured, match.state, seat)
		if read and safe then
			finish(
				match,
				{ winner = seat, reason = "ahead", score = if ok and view then view.score else nil }
			)
			return
		end
	end
	finish(match, {
		winner = 3 - seat,
		reason = reason,
		score = if ok and view then view.score else nil,
	}, seat)
end

-- A rules module that errors must not leave two people stuck.
local function abort(match: Match, message: any)
	warn(`[Matches] {match.gameId} failed: {message}`)
	finish(match, { winner = 0, reason = "error" })
end

local function checkResult(match: Match)
	local result = match.rules.result(match.state)
	if result then
		finish(match, result)
	end
end

local function broadcast(match: Match, events: { Types.Event }, acted: boolean)
	-- A game says so with an event {kind = "perfect21", seat = n}.
	for _, event in events do
		local scorer = event.kind == "perfect21" and event.seat and match.players[event.seat]
		if scorer then
			Records.perfect21(scorer.userId)
		end
	end
	local turn = match.rules.turn(match.state)
	local changed = turn ~= match.turn
	if match.rules.clock then
		local limit = match.rules.clock(match.state)
		changed = changed or limit ~= match.limit
		match.limit = limit
	end
	if not acted and not changed and #events == 0 then
		return
	end
	match.turn = turn
	if match.rules.turnSeconds and (acted or changed) then
		local pause = 0
		for _, event in events do
			pause += event.pause or 0
		end
		-- The clock of someone still watching the other's aim and shot waits for them.
		local time = serverNow()
		for seat = 1, 2 do
			local watch = match.watch
			if watch and watch.seat ~= seat then
				local replay = Watch.seconds(match.gameId, watch.data)
				match.seeing[seat] = math.max(match.seeing[seat], time) + replay + pause
			elseif match.seeing[seat] > time then
				match.seeing[seat] += pause
			end
		end
		local seeing = match.seeing[turn] or 0
		local from = if seeing > time then seeing else time + pause
		match.deadline = if turn == 0
			then nil
			else math.max(from, match.startedAt + pause) + match.rules.turnSeconds
	end
	update(match, 1, events)
	update(match, 2, events)
end

local function step(match: Match)
	local time = serverNow()
	for seat = 1, 2 do
		local givenUp = match.away[seat]
		if givenUp and time >= givenUp then
			forfeit(match, seat, "left")
			return
		end
	end

	local rules = match.rules
	local now = time - match.startedAt
	if now < 0 then
		return
	end
	if rules.tick then
		local events = rules.tick(match.state, now)
		broadcast(match, events, rules.result(match.state) ~= nil)
		checkResult(match)
		if match.done then
			return
		end
	end

	if rules.duration and rules.clock then
		-- An untimed round has its own cap in the rules; this one is for all of them.
		if now >= (if match.untimed then CAP * 3 + 60 else CAP) then
			if rules.finish then
				broadcast(match, rules.finish(match.state, now), true)
				checkResult(match)
			end
			finish(match, { winner = 0, reason = "time" })
			return
		end
		-- Several clocks may have run out since the last step. Each is finished once,
		-- and only a clock that has moved on is looked at again.
		while not match.done and rules.finish do
			local limit = rules.clock(match.state)
			if not (limit > match.expired and now >= limit + ALLOWANCE) then
				break
			end
			match.expired = limit
			broadcast(match, rules.finish(match.state, limit), true)
			checkResult(match)
		end
		return
	end
	if rules.duration then
		if now >= rules.duration + ALLOWANCE and rules.finish then
			-- Always sent: the final view reveals what was hidden during play.
			broadcast(match, rules.finish(match.state, rules.duration), true)
			checkResult(match)
			if not match.done then
				finish(match, { winner = 0, reason = "time" })
			end
		end
		return
	end

	local turn = match.turn
	if not match.deadline or turn == 0 or time < match.deadline + ALLOWANCE then
		return
	end
	-- Someone who has dropped is judged by the seat hold instead.
	if not match.away[turn] then
		match.timeouts[turn] += 1
	end
	local action = rules.timeout and rules.timeout(match.state, turn)
	if match.timeouts[turn] >= 2 or not action or not rules.validate(match.state, turn, action, now) then
		forfeit(match, turn, "timeout")
		return
	end
	broadcast(match, rules.apply(match.state, turn, action, now), true)
	checkResult(match)
end

-- Runs only while there are matches.
local function loop()
	if looping then
		return
	end
	looping = true
	task.spawn(function()
		while next(active) do
			task.wait(STEP)
			if frozen then
				break
			end
			for match in table.clone(active) do
				if not match.done then
					local ok, message = pcall(step, match)
					if not ok then
						abort(match, message)
					end
				end
			end
		end
		looping = false
	end)
end

-- `players[seat]`. Errors if the game is unavailable; callers check first.
function Matches.start(
	gameId: string,
	players: { Types.PlayerInfo },
	first: number,
	onEnd: (result: Types.Result) -> (),
	rounds: number?,
	untimed: boolean?
): Match
	local rules = assert(Games.rules(gameId), "game unavailable")
	local state = rules.new(
		seeds:NextInteger(1, 2 ^ 31 - 1),
		first,
		if rounds or untimed then { rounds = rounds, untimed = untimed } else nil
	)
	local startedAt = serverNow() + COUNTDOWN
	local turn = rules.turn(state)
	matchCount += 1
	local match: Match = {
		id = `{matchCount}-{seeds:NextInteger(100000, 999999)}`,
		gameId = gameId,
		rounds = rounds,
		untimed = untimed,
		limit = if rules.clock then rules.clock(state) else nil,
		expired = -math.huge,
		rules = rules,
		state = state,
		players = players,
		startedAt = startedAt,
		turn = turn,
		deadline = if rules.turnSeconds and turn ~= 0 then startedAt + rules.turnSeconds else nil,
		seq = { 0, 0 },
		timeouts = { 0, 0 },
		away = {},
		sentTo = {},
		seeing = { 0, 0 },
		typed = { -math.huge, -math.huge },
		done = false,
		onEnd = onEnd,
	}
	active[match] = true
	for _, player in players do
		byUser[player.userId] = match
		Profiles.hold(player.userId)
	end
	Records.prefetch(players[1].userId, players[2].userId)
	Popularity.started(gameId)
	loop()
	return match
end

-- Tells both players. Separate from start so the room can announce itself first.
function Matches.begin(match: Match)
	sendStart(match, 1)
	sendStart(match, 2)
end

function Matches.busy(userId: number): boolean
	return byUser[userId] ~= nil
end

function Matches.act(userId: number, matchId: string, action: unknown)
	local match = byUser[userId]
	if not match or match.id ~= matchId then
		return
	end
	local seat = seatOf(match, userId) :: number
	local rules = match.rules
	local now = serverNow() - match.startedAt

	-- Never seen by the rules: a recording to watch, and the typing sign.
	local recording: unknown = nil
	if type(action) == "table" then
		local sent = action :: any
		recording, sent.watch = sent.watch, nil
		if sent.typing == true and (rules :: any).typing then
			if now >= 0 and serverNow() - match.typed[seat] >= 0.8 then
				match.typed[seat] = serverNow()
				push(match, 3 - seat, "typing", { matchId = match.id })
			end
			return
		end
	end

	local open = now >= 0 and (match.turn == 0 or match.turn == seat)
	if rules.duration then
		-- Count a move sent just before time ran out as made in time.
		local read, limit = pcall(limitOf, rules, match.state)
		if not read or now >= limit + ALLOWANCE then
			open = false
		else
			now = math.min(now, limit - 0.001)
		end
	end

	local ran, valid = true, false
	if open then
		ran, valid = pcall(rules.validate, match.state, seat, action, now)
	end
	if not ran then
		warn(`[Matches] {match.gameId} validate failed: {valid}`)
		valid = false
	end
	if not valid then
		update(match, seat, { { kind = "resync" } })
		return
	end

	local ok, message = pcall(function()
		match.timeouts[seat] = 0
		match.seeing[seat] = 0 -- they have moved, so they are up to date
		local data = Watch.check(match.gameId, recording)
		match.watch = if data then { seat = seat, data = data } else nil
		broadcast(match, rules.apply(match.state, seat, action, now), true)
		match.watch = nil
		checkResult(match)
	end)
	if not ok then
		abort(match, message)
	end
end

-- Leaving on purpose: an immediate loss.
function Matches.forfeit(userId: number)
	local match = byUser[userId]
	if match then
		forfeit(match, seatOf(match, userId) :: number, "left")
	end
end

-- Ends a match as if it had not been played: nothing is recorded.
function Matches.cancel(userId: number)
	local match = byUser[userId]
	if not match then
		return
	end
	match.done = true
	active[match] = nil
	for _, player in match.players do
		if byUser[player.userId] == match then
			byUser[player.userId] = nil
		end
		Profiles.unhold(player.userId)
	end
end

-- Dropped: the seat is held for a while.
function Matches.disconnect(userId: number)
	local match = byUser[userId]
	if not match then
		return
	end
	local seat = seatOf(match, userId) :: number
	match.away[seat] = serverNow() + HOLD
	push(match, 3 - seat, "opponentAway", { away = true, ["until"] = match.away[seat] })
end

function Matches.reconnect(userId: number)
	local match = byUser[userId]
	if not match then
		return
	end
	local seat = seatOf(match, userId) :: number
	if match.away[seat] then
		match.away[seat] = nil
		push(match, 3 - seat, "opponentAway", { away = false })
	end
end

-- Sends the whole match to someone who has rejoined since it started.
function Matches.resume(userId: number)
	local match = byUser[userId]
	if not match then
		return
	end
	local seat = seatOf(match, userId) :: number
	-- Anyone here since the start already has it (remotes queue until heard).
	if match.sentTo[seat] == Net.player(userId) then
		return
	end
	sendStart(match, seat)
	local away = match.away[3 - seat]
	if away then
		push(match, seat, "opponentAway", { away = true, ["until"] = away })
	end
end

-- The server is closing: nobody forfeits for that.
function Matches.freeze()
	frozen = true
end

return Matches
