--!strict
-- What a finished match changes: XP, records, history and head-to-head.
-- Head-to-head is one shared record per pair, stored from the smaller id's side.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Profiles = require(script.Parent.Profiles)
local Types = require(ReplicatedStorage.Shared.Types)
local Xp = require(ReplicatedStorage.Shared.Xp)

export type Player = { userId: number, name: string }
export type Summary = {
	gameId: string,
	players: { Player }, -- index = seat
	result: Types.Result,
	seconds: number,
	quitter: number?, -- seat that left or ran out of time twice
}
export type Outcome = {
	outcome: "win" | "loss" | "draw",
	xp: Types.XpGain,
	versus: Types.HeadToHead?,
}

local Records = {}

local HISTORY = 50
local VERSUS_CACHE = 30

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

local function key(a: number, b: number): string
	return `{math.min(a, b)}_{math.max(a, b)}`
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

-- One player's side of a match. Also used for results delivered by message.
local function apply(data: Profiles.Data, match: any): number
	local day = daily(data)
	local outcome: string = match.outcome

	data.played += 1
	count(data.total, outcome)
	local record: Types.GameRecord = data.games[match.game]
		or { w = 0, l = 0, d = 0, streak = 0, bestStreak = 0 }
	data.games[match.game] = record
	count(record :: any, outcome)
	record.streak = if outcome == "win" then record.streak + 1 else 0
	record.bestStreak = math.max(record.bestStreak, record.streak)
	local score: { number }? = match.score
	if score and score[1] then
		record.best = math.max(record.best or score[1], score[1])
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
	if not match.quit and match.seconds >= Xp.MIN_MATCH_SECONDS then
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
	return gained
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
		}
		local gained = 0
		local data = Profiles.data(player.userId)
		if data and Profiles.loaded(player.userId) then
			gained = apply(data, match)
		else
			-- Moved servers with the match unfinished: their new session applies it.
			-- (Data that never loaded has no session to receive this either.)
			if not data then
				Profiles.message(player.userId, match)
			end
			data = nil
		end
		outcomes[seat] = { outcome = outcome, xp = gain(data, gained) }
	end

	if bothSaveable then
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

-- A game against the computer. Small capped XP, kept apart from real records.
function Records.cpu(
	userId: number,
	gameId: string,
	level: Types.Level,
	outcome: "win" | "loss" | "draw",
	score: { number }?
): Types.XpGain
	local data = Profiles.data(userId)
	if not data or not Profiles.loaded(userId) then
		return gain(nil, 0)
	end
	local day = daily(data)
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
	local gained = math.clamp(Xp.CPU_DAILY_CAP - day.cpuXp, 0, Xp.CPU)
	day.cpuXp += gained
	data.xp += gained
	return gain(data, gained)
end

function Records.flush(seconds: number)
	local deadline = os.clock() + seconds
	while writing > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

Profiles.onMessage(function(data, match)
	apply(data, match)
end)

return Records
