--!strict
-- What a finished match changes: XP, records, history and head-to-head.
-- Head-to-head is one shared record per pair, stored from the smaller id's side.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Games = require(script.Parent.Games)
local Leaderboards = require(script.Parent.Leaderboards)
local Profiles = require(script.Parent.Profiles)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Flairs = require(ReplicatedStorage.Shared.Flairs)
local Types = require(ReplicatedStorage.Shared.Types)
local Xp = require(ReplicatedStorage.Shared.Xp)

export type Player = { userId: number, name: string }
export type Summary = {
	gameId: string,
	players: { Player }, -- index = seat
	result: Types.Result,
	seconds: number,
	quitter: number?, -- seat that left or ran out of time twice
	idle: { boolean }?, -- by seat: untimed, and stopped moving almost at once
	values: { number }?, -- by seat: the number to keep, for games that keep one
}
export type Outcome = {
	outcome: "win" | "loss" | "draw",
	xp: Types.XpGain,
	versus: Types.HeadToHead?,
	best: Types.Best?,
}

local Records = {}

local HISTORY = 50
local VERSUS_CACHE = 30
local BACKUP_DAYS = 7
-- What a reset clears, and a restore puts back.
local PROGRESS = {
	"xp",
	"played",
	"total",
	"games",
	"cpu",
	"history",
	"marks",
	"earned",
	"flairs",
	"peopleXp",
	"run",
	"bestRun",
	"perfect21",
	"boards",
	"generation",
}

local headStore: DataStore? = nil
local cache: { [string]: { value: Types.HeadToHead, at: number } } = {}
local writing = 0

local function store(): DataStore?
	if not headStore then
		Cloud.try("head-to-head store", function()
			headStore = DataStoreService:GetDataStore("HeadToHead1")
		end)
	end
	return headStore
end

local function tally(): Types.Tally
	return { w = 0, l = 0, d = 0 }
end

local function count(target: Types.Tally, outcome: string)
	if outcome == "win" then
		target.w += 1
	elseif outcome == "loss" then
		target.l += 1
	else
		target.d += 1
	end
end

-- Last known, for someone who moves servers with a match unfinished.
local generations: { [number]: number } = {}

local function generation(userId: number): number
	local data = Profiles.data(userId)
	if data then
		generations[userId] = data.generation
	end
	return generations[userId] or 0
end

-- A reset starts a new record with everyone, without touching the old one.
local function key(a: number, b: number): string
	local low, high = math.min(a, b), math.max(a, b)
	local first, second = generation(low), generation(high)
	if first == 0 and second == 0 then
		return `{low}_{high}`
	end
	return `{low}_{high}_{first}_{second}`
end

local function blank(): Types.HeadToHead
	return { total = tally(), games = {} }
end

local function clone(head: Types.HeadToHead, flip: boolean): Types.HeadToHead
	local function side(t: Types.Tally): Types.Tally
		return { w = if flip then t.l else t.w, l = if flip then t.w else t.l, d = t.d }
	end
	local games = {}
	for gameId, t in head.games do
		games[gameId] = side(t)
	end
	return { total = side(head.total), games = games }
end

-- `outcome` is the smaller id's.
local function add(head: Types.HeadToHead, gameId: string, outcome: string)
	count(head.total, outcome)
	head.games[gameId] = head.games[gameId] or tally()
	count(head.games[gameId], outcome)
end

local function read(pair: string): Types.HeadToHead?
	local cached = cache[pair]
	if cached and os.clock() - cached.at < VERSUS_CACHE then
		return cached.value
	end
	local headToHead = store()
	if not headToHead then
		return cached and cached.value
	end
	local ok, value = Cloud.try("head-to-head read", function()
		return (headToHead:GetAsync(pair))
	end)
	if not ok then
		return cached and cached.value
	end
	local head = (value or blank()) :: Types.HeadToHead
	head.games = head.games or {}
	cache[pair] = { value = head, at = os.clock() }
	return head
end

local function prune()
	for pair, cached in table.clone(cache) do
		-- Long enough to outlast any match that prefetched it.
		if os.clock() - cached.at > 30 * 60 then
			cache[pair] = nil
		end
	end
end

local function write(pair: string, tagged: { number }, gameId: string, outcome: string)
	prune()
	writing += 1
	task.spawn(function()
		local ok, value = Cloud.retry("head-to-head write", 4, function()
			local headToHead = store()
			assert(headToHead, "no store")
			return (
				headToHead:UpdateAsync(pair, function(old: any)
					local head = old or blank()
					head.games = head.games or {}
					add(head, gameId, outcome)
					-- Tagged with both people, so Roblox can find it for a deletion request.
					return head, tagged
				end)
			)
		end)
		if ok and value then
			value.games = value.games or {}
			cache[pair] = { value = value, at = os.clock() }
		end
		writing -= 1
	end)
end

-- The head-to-head as `asker` sees it. nil if it cannot be read.
function Records.versus(asker: number, other: number): Types.HeadToHead?
	generations[other] = Profiles.generation(other)
	local head = read(key(asker, other))
	return head and clone(head, asker > other)
end

-- Call when a match starts, so the result screen never has to wait for it.
function Records.prefetch(a: number, b: number)
	task.spawn(read, key(a, b))
end

local function today(): number
	return math.floor(os.time() / 86400)
end

local function daily(data: Profiles.Data)
	if data.daily.day ~= today() then
		data.daily = { day = today(), first = false, cpuXp = 0, versus = {} }
	end
	return data.daily
end

local function remember(data: Profiles.Data, entry: Types.HistoryEntry)
	table.insert(data.history, 1, entry)
	while #data.history > HISTORY do
		table.remove(data.history)
	end
end

-- Bests ----------------------------------------------------------------------

type Mark = Profiles.Mark

local function beats(a: number, b: number, way: string): boolean
	return if way == "low" then a < b else a > b
end

local function pick(way: string, a: number?, b: number?): number?
	if not a or not b then
		return a or b
	end
	return if beats(b, a, way) then b else a
end

local function mark(data: Profiles.Data, key: string): Mark
	local found: Mark = data.marks[key] or ({} :: Mark)
	data.marks[key] = found
	return found
end

local function todayOf(found: Mark?): number?
	return if found and found.day == today() then found.today else nil
end

local function keep(found: Mark, value: number, way: string)
	found.today = pick(way, todayOf(found), value)
	found.day = today()
	found.all = pick(way, found.all, value)
end

-- Older saves kept a top score in the record, which is the best of a high-score game.
local function seed(data: Profiles.Data, gameId: string)
	local record = data.games[gameId]
	local info = Catalog.byId[gameId]
	if record and record.best and info and info.best == "high" and not data.marks[gameId] then
		data.marks[gameId] = { all = record.best }
	end
end

-- Which best a result just beat. There has to have been one to beat.
local function fresh(value: number?, today_: number?, all: number?, way: string): ("today" | "all")?
	if not value then
		return nil
	elseif all and beats(value, all, way) then
		return "all"
	elseif today_ and beats(value, today_, way) then
		return "today"
	end
	return nil
end

-- A score game: compared with the better of your matches and your practice, and
-- kept under `key`. `value` is nil when nothing was earned.
local function scored(data: Profiles.Data, gameId: string, key: string, value: number?): Types.Best
	local way = (Catalog.byId[gameId] :: any).best :: string
	seed(data, gameId)
	local people, practice = data.marks[gameId], data.marks[gameId .. "/practice"]
	local before = pick(way, todayOf(people), todayOf(practice))
	local ever = pick(way, people and people.all, practice and practice.all)
	if value then
		keep(mark(data, key), value, way)
	end
	-- How often it was practised, for the profile's most played.
	if key ~= gameId then
		local practised = mark(data, key)
		practised.n = (practised.n or 0) + 1
	end
	return {
		kind = "score",
		value = value,
		today = pick(way, before, value),
		all = pick(way, ever, value),
		fresh = fresh(value, before, ever, way),
	}
end

-- A win streak, already moved on to `run`. `ever` is the best there was before.
local function streak(found: Mark, run: number, ever: number?): Types.Best
	local before = todayOf(found)
	found.all = ever
	local beaten = fresh(run, before, ever, "high")
	keep(found, run, "high")
	local function some(value: number?): number?
		return if value and value > 0 then value else nil
	end
	-- A zero is nothing to have beaten.
	if not some(if beaten == "all" then ever else before) then
		beaten = nil
	end
	return { kind = "streak", value = run, today = some(found.today), all = some(found.all), fresh = beaten }
end

local function advance(run: number, outcome: string): number
	-- A draw neither adds to a streak nor ends it.
	return if outcome == "win" then run + 1 elseif outcome == "loss" then 0 else run
end

-- Flairs stay unlocked once earned.
local function earn(data: Profiles.Data)
	for id, state in Flairs.status(data, Games.ids()) do
		if state.unlocked then
			data.earned[id] = true
		end
	end
end

Records.earn = earn

-- Today's and this week's leaderboard values, after a match against a person.
local function boards(data: Profiles.Data, gameId: string, won: boolean, value: number?, gained: number)
	local periods = data.boards
	local day, week = Leaderboards.day(), Leaderboards.week()
	if periods.day ~= day then
		periods.day, periods.today = day, {}
	end
	if periods.week ~= week then
		periods.week, periods.thisWeek = week, {}
	end
	local info = Catalog.byId[gameId]
	local way = info and info.best
	for _, values in { periods.today, periods.thisWeek } do
		if gained > 0 then
			values.xp = (values.xp or 0) + gained
		end
		if way then
			values[gameId] = pick(way, values[gameId], value)
		elseif won then
			values[gameId] = (values[gameId] or 0) + 1
		end
	end
end

-- One player's side of a match. Also used for results delivered by message.
local function apply(data: Profiles.Data, match: any, userId: number): (number, Types.Best?)
	local day = daily(data)
	local outcome: string = match.outcome

	data.played += 1
	count(data.total, outcome)
	seed(data, match.game)
	local record: Types.GameRecord = data.games[match.game]
		or { w = 0, l = 0, d = 0, streak = 0, bestStreak = 0 }
	data.games[match.game] = record
	count(record :: any, outcome)
	local ever = record.bestStreak
	record.streak = advance(record.streak, outcome)
	record.bestStreak = math.max(record.bestStreak, record.streak)
	local score: { number }? = match.score
	local info = Catalog.byId[match.game]
	local best: Types.Best? = nil
	if info and info.best then
		best = scored(data, match.game, match.game, match.value)
		record.best = mark(data, match.game).all
	elseif info then
		best = streak(mark(data, match.game), record.streak, ever)
	end

	remember(data, {
		game = match.game,
		opponentId = match.opponentId,
		opponent = match.opponent,
		outcome = outcome :: any,
		score = score,
		at = match.at,
	})

	local opponent = tostring(match.opponentId)
	local times = (day.versus[opponent] or 0) + 1
	day.versus[opponent] = times

	local gained = 0
	if not match.quit and not match.idle and match.seconds >= Xp.MIN_MATCH_SECONDS then
		gained = Xp.FINISH + (if outcome == "win" then Xp.WIN else 0)
		if times > Xp.SAME_OPPONENT_FULL then
			gained //= 2
		end
		if not day.first then
			day.first = true
			gained += Xp.FIRST_OF_DAY
		end
	end
	data.xp += gained
	data.peopleXp += gained
	data.run = advance(data.run, outcome)
	data.bestRun = math.max(data.bestRun, data.run)
	boards(data, match.game, outcome == "win", match.value, gained)
	earn(data)
	Leaderboards.update(userId, data, { "xp", match.game })
	return gained, best
end

local function gain(data: Profiles.Data?, gained: number): Types.XpGain
	local xp = if data then data.xp else 0
	local level = Xp.progress(xp)
	return {
		gained = gained,
		xp = xp,
		level = level,
		leveledUp = level > (Xp.progress(xp - gained)),
	}
end

-- Never yields. Returns one outcome per seat.
function Records.record(summary: Summary): { Outcome }
	local outcomes: { Outcome } = {}
	local result = summary.result
	local a, b = summary.players[1], summary.players[2]
	-- False only for data that never loaded. (No data at all means they moved on.)
	local function saveable(userId: number): boolean
		return Profiles.data(userId) == nil or Profiles.loaded(userId)
	end
	-- Given up before there was a game to speak of. A real finish always counts.
	local quick = summary.quitter ~= nil and summary.seconds < Xp.MIN_MATCH_SECONDS
	local bothSaveable = saveable(a.userId) and saveable(b.userId)

	for seat, player in summary.players do
		local opponent = summary.players[3 - seat]
		local outcome: "win" | "loss" | "draw" = if result.winner == 0
			then "draw"
			elseif result.winner == seat then "win"
			else "loss"
		local score = result.score
		local match = {
			game = summary.gameId,
			opponentId = opponent.userId,
			opponent = opponent.name,
			outcome = outcome,
			score = if score then { score[seat], score[3 - seat] } else nil,
			at = os.time(),
			seconds = summary.seconds,
			quit = summary.quitter == seat,
			value = summary.values and summary.values[seat],
			-- Sitting out an untimed game is no quicker way to XP than a timed one.
			idle = summary.idle ~= nil and summary.idle[seat] or nil,
		}
		local gained = 0
		local best: Types.Best? = nil
		local data = Profiles.data(player.userId)
		if quick and summary.quitter ~= seat then
			-- Nothing was played: no win, streak, board or flair from it.
			data = nil
		elseif data and Profiles.loaded(player.userId) then
			gained, best = apply(data, match, player.userId)
		else
			-- Moved servers with the match unfinished: their new session applies it.
			-- (Data that never loaded has no session to receive this either.)
			if not data then
				Profiles.message(player.userId, match)
			end
			data = nil
		end
		outcomes[seat] = { outcome = outcome, xp = gain(data, gained), best = best }
	end

	if bothSaveable and not quick then
		local pair = key(a.userId, b.userId)
		local smaller = if a.userId < b.userId then 1 else 2
		local outcome = outcomes[smaller].outcome
		local cached = cache[pair]
		if cached then
			local next = clone(cached.value, false)
			add(next, summary.gameId, outcome)
			cache[pair] = { value = next, at = os.clock() }
			for seat, player in summary.players do
				outcomes[seat].versus = clone(next, player.userId > summary.players[3 - seat].userId)
			end
		end
		write(pair, { a.userId, b.userId }, summary.gameId, outcome)
	end
	return outcomes
end

-- Small XP for games nobody else saw, capped a day.
local function small(data: Profiles.Data): Types.XpGain
	local day = daily(data)
	local gained = math.clamp(Xp.CPU_DAILY_CAP - day.cpuXp, 0, Xp.CPU)
	day.cpuXp += gained
	data.xp += gained
	return gain(data, gained)
end

-- A game against the computer. Small capped XP, kept apart from real records.
function Records.cpu(
	userId: number,
	gameId: string,
	level: Types.Level,
	outcome: "win" | "loss" | "draw",
	score: { number }?,
	value: number?
): (Types.XpGain, Types.Best?)
	local data = Profiles.data(userId)
	if not data or not Profiles.loaded(userId) then
		return gain(nil, 0), nil
	end
	local levels = data.cpu[gameId] or {}
	data.cpu[gameId] = levels
	levels[level] = levels[level] or tally()
	count(levels[level], outcome)
	remember(data, {
		game = gameId,
		opponentId = 0,
		opponent = "CPU",
		outcome = outcome,
		score = score,
		at = os.time(),
		level = level,
	})
	local best: Types.Best
	local info = Catalog.byId[gameId]
	if info and info.best then
		-- The number came from the client, like practice.
		best = scored(data, gameId, gameId .. "/practice", value)
	else
		local found = mark(data, gameId .. "/" .. level)
		local run = found.run or 0
		found.run = advance(run, outcome)
		best = streak(found, found.run :: number, found.all)
	end
	local xp = small(data)
	earn(data)
	return xp, best
end

-- Practice on a game played alone. Reported by the client, so it is only ever shown
-- back to them: no match history, no records others can see.
function Records.practice(userId: number, gameId: string, value: number?): (Types.XpGain, Types.Best?)
	local data = Profiles.data(userId)
	if not data or not Profiles.loaded(userId) then
		return gain(nil, 0), nil
	end
	local best = scored(data, gameId, gameId .. "/practice", value)
	local xp = small(data)
	earn(data)
	return xp, best
end

-- For the Card Ace flair: a Perfect 21 in a match between people.
function Records.perfect21(userId: number)
	local data = Profiles.data(userId)
	if data and Profiles.loaded(userId) then
		data.perfect21 += 1
		earn(data)
	end
end

-- Starting again --------------------------------------------------------------
-- No client can reach these yet: the shop will call them.

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for name, child in value do
		result[name] = copy(child)
	end
	return result
end

local function ready(userId: number): Profiles.Data?
	local data = Profiles.data(userId)
	if not data or not Profiles.loaded(userId) or Profiles.held(userId) then
		return nil
	end
	return data
end

-- Favourites, settings, purchases and when they first played are kept. false if
-- their data is not loaded or a match is unfinished.
function Records.reset(userId: number): boolean
	local data = ready(userId)
	if not data then
		return false
	end
	local saved: any = {}
	for _, name in PROGRESS do
		saved[name] = copy((data :: any)[name])
	end
	Leaderboards.remove(userId, data)
	data.backup = { expires = os.time() + BACKUP_DAYS * 86400, saved = saved }
	data.resets += 1
	data.generation = data.resets
	data.xp, data.played, data.peopleXp = 0, 0, 0
	data.run, data.bestRun, data.perfect21 = 0, 0, 0
	data.total = tally()
	data.games, data.cpu, data.history, data.marks, data.earned = {}, {}, {}, {}, {}
	data.boards = { day = 0, week = 0, today = {}, thisWeek = {} }
	local status = Flairs.status(data, Games.ids())
	local kept = {}
	for _, id in data.flairs do
		if status[id] and status[id].unlocked then
			table.insert(kept, id)
		end
	end
	data.flairs = kept
	Leaderboards.summary(userId, data)
	return true
end

-- Puts back what the last reset cleared, once, within a week. Anything done since
-- the reset is replaced. The day's XP limits are not.
function Records.restore(userId: number): boolean
	local data = ready(userId)
	local backup = data and data.backup
	if not data or not backup or os.time() >= backup.expires then
		return false
	end
	Leaderboards.remove(userId, data)
	for _, name in PROGRESS do
		(data :: any)[name] = copy(backup.saved[name])
	end
	data.backup = nil
	Leaderboards.publish(userId, data)
	return true
end

function Records.flush(seconds: number)
	local deadline = os.clock() + seconds
	while writing > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

Profiles.onMessage(function(data, match, userId)
	apply(data, match, userId)
end)

return Records
