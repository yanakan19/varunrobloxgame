--!strict
-- Leaderboards over every server. Only matches against people reach them.
--
-- All Time: an OrderedDataStore per board. Today and This Week: a memory store
-- sorted map per board and period, which expires by itself. A memory store hash
-- map keeps a small summary of each recent player (name, level, flairs, values),
-- which is what rows and the friends list are built from.
--
-- Budget, estimated at one match per player every 2 minutes:
--   writes  per player and match: 2 ordered-store, 4 sorted-map and 1 summary,
--           so about 1 ordered write a player a minute (allowance 60 + 10 a
--           player) and 3 memory units (allowance 1000 + 100 a player). Writes
--           are merged and sent every 10 s, at most 60 ordered ones at a time.
--   reads   a board is read once a minute per server at most, a summary once
--           a minute; a friends list costs one memory unit per friend,
--           and at most 30 data store reads (All Time, friends not seen lately).
local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Net = require(script.Parent.Net)
local Profiles = require(script.Parent.Profiles)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Types = require(ReplicatedStorage.Shared.Types)
local Xp = require(ReplicatedStorage.Shared.Xp)

local TOP = 50
local MAX_FRIENDS = 200
local FLUSH = 10
local ORDERED_PER_FLUSH = 60
local CACHE = 60
local SUMMARY_CACHE = 60
local OLD_CACHE = 10 * 60
local OLD_READS = 30
local TOGETHER = 20
-- A summary lasts as long as Roblox counts its player towards the memory quota.
local SUMMARY_TTL = 8 * 86400
local TTL: { [string]: number } = { today = 2 * 86400, week = 8 * 86400 }
local FAILED = "Couldn't load the leaderboard. Try again."

type Period = "today" | "week" | "all"
type Write = { period: Period, number: number, board: string, userId: number, value: number? }
type Summary = {
	name: string,
	level: number,
	flairs: { string },
	on: boolean,
	all: { [string]: number },
	day: number,
	today: { [string]: number },
	week: number,
	thisWeek: { [string]: number },
}
type Value = { userId: number, value: number }

local Leaderboards = {}

local writes: { [string]: Write } = {} -- newest value wins; nil value removes
local summaries: { [number]: Summary } = {} -- waiting to be written
local boardCache: { [string]: { at: number, rows: { Value } } } = {}
local summaryCache: { [number]: { at: number, summary: Summary? } } = {}
local oldCache: { [string]: { at: number, value: number? } } = {}
local friends: { [number]: { [number]: boolean } } = {}
local stores: { [string]: any } = {}
local maps: { [string]: any } = {}
local flushing = false

function Leaderboards.day(): number
	return math.floor(os.time() / 86400)
end

-- Weeks start on Monday; day 0 was a Thursday.
function Leaderboards.week(): number
	return math.floor((Leaderboards.day() + 3) / 7)
end

local function number(period: Period): number
	return if period == "today" then Leaderboards.day() elseif period == "week" then Leaderboards.week() else 0
end

local function low(board: string): boolean
	local info = Catalog.byId[board]
	return info ~= nil and info.best == "low"
end

local function kind(board: string): "xp" | "score" | "wins"
	if board == "xp" then
		return "xp"
	end
	return if Catalog.byId[board].best then "score" else "wins"
end

local function whole(value: number?): number?
	return if value then math.floor(value + 0.5) else nil
end

local function allTime(data: Profiles.Data, board: string): number?
	if board == "xp" then
		return if data.peopleXp > 0 then data.peopleXp else nil
	end
	local info = Catalog.byId[board]
	local record = data.games[board]
	if info and info.best then
		local mark = data.marks[board]
		if mark then
			return whole(mark.all)
		end
		-- Older saves kept a high score in the record.
		return if info.best == "high" and record then whole(record.best) else nil
	end
	return if record and record.w > 0 then record.w else nil
end

local function current(data: Profiles.Data, board: string, period: Period): number?
	if period == "all" then
		return allTime(data, board)
	end
	local periods = data.boards
	if period == "today" then
		return if periods.day == Leaderboards.day() then whole(periods.today[board]) else nil
	end
	return if periods.week == Leaderboards.week() then whole(periods.thisWeek[board]) else nil
end

local function boardsOf(data: Profiles.Data): { string }
	local list = { "xp" }
	for gameId in data.games do
		if Catalog.byId[gameId] then
			table.insert(list, gameId)
		end
	end
	return list
end

local function summarise(data: Profiles.Data): Summary
	local summary: Summary = {
		name = data.name,
		level = (Xp.progress(data.xp)),
		flairs = table.clone(data.flairs),
		on = data.settings.leaderboards,
		all = {},
		day = Leaderboards.day(),
		today = {},
		week = Leaderboards.week(),
		thisWeek = {},
	}
	if summary.on then
		for _, board in boardsOf(data) do
			summary.all[board] = allTime(data, board)
			summary.today[board] = current(data, board, "today")
			summary.thisWeek[board] = current(data, board, "week")
		end
	end
	return summary
end

-- Writing ---------------------------------------------------------------------

local function queue(userId: number, board: string, period: Period, value: number?)
	local at = number(period)
	writes[`{period}/{at}/{board}/{userId}`] =
		{ period = period, number = at, board = board, userId = userId, value = value }
end

function Leaderboards.summary(userId: number, data: Profiles.Data)
	summaries[userId] = summarise(data)
	summaryCache[userId] = nil
end

-- After a match. Nothing is listed for someone who has switched leaderboards off.
function Leaderboards.update(userId: number, data: Profiles.Data, boards: { string })
	Leaderboards.summary(userId, data)
	if not data.settings.leaderboards then
		return
	end
	for _, board in boards do
		for _, period in { "today", "week", "all" } :: { Period } do
			local value = current(data, board, period)
			if value then
				queue(userId, board, period, value)
			end
		end
	end
end

-- Everything they have, e.g. after switching leaderboards back on.
function Leaderboards.publish(userId: number, data: Profiles.Data)
	Leaderboards.update(userId, data, boardsOf(data))
	table.clear(boardCache)
end

function Leaderboards.remove(userId: number, data: Profiles.Data)
	for _, board in boardsOf(data) do
		for _, period in { "today", "week", "all" } :: { Period } do
			queue(userId, board, period, nil)
		end
		oldCache[`{board}/{userId}`] = nil
	end
	Leaderboards.summary(userId, data)
	table.clear(boardCache)
end

local function ordered(board: string): OrderedDataStore
	local found = stores[board]
	if not found then
		found = DataStoreService:GetOrderedDataStore("LB1_" .. board)
		stores[board] = found
	end
	return found
end

local function sorted(period: Period, at: number, board: string): MemoryStoreSortedMap
	local name = `LB_{period}_{at}_{board}`
	local found = maps[name]
	if not found then
		found = MemoryStoreService:GetSortedMap(name)
		maps[name] = found
	end
	return found
end

local function summaryMap(): MemoryStoreHashMap
	if not maps.summaries then
		maps.summaries = MemoryStoreService:GetHashMap("Summaries")
	end
	return maps.summaries
end

local function send(write: Write): boolean
	local userKey = tostring(write.userId)
	return (
		Cloud.try("leaderboard write", function()
			local value = write.value
			if write.period == "all" then
				local store = ordered(write.board)
				if value then
					store:SetAsync(userKey, value)
				else
					store:RemoveAsync(userKey)
				end
			else
				local map = sorted(write.period, write.number, write.board)
				if value then
					map:SetAsync(userKey, value, TTL[write.period], value)
				else
					map:RemoveAsync(userKey)
				end
			end
		end)
	)
end

-- Sends what is waiting. What fails waits for the next round.
function Leaderboards.flush()
	while flushing do
		task.wait(0.1)
	end
	flushing = true
	for userId, summary in table.clone(summaries) do
		summaries[userId] = nil
		local ok = Cloud.try("summary write", function()
			summaryMap():SetAsync(tostring(userId), summary, SUMMARY_TTL)
		end)
		if not ok and not summaries[userId] then
			summaries[userId] = summary
		end
	end
	local sent = 0
	for id, write in table.clone(writes) do
		if write.period ~= "all" or sent < ORDERED_PER_FLUSH then
			sent += if write.period == "all" then 1 else 0
			-- A newer value may have replaced it while earlier ones were being sent.
			local latest = writes[id]
			if latest then
				writes[id] = nil
				if not send(latest) and not writes[id] then
					writes[id] = latest
				end
			end
		end
	end
	flushing = false
end

-- Reading ----------------------------------------------------------------------

local function together(ids: { number }, work: (number) -> ())
	for first = 1, #ids, TOGETHER do
		local left = 0
		for index = first, math.min(#ids, first + TOGETHER - 1) do
			left += 1
			task.spawn(function()
				local ok, message = pcall(work, ids[index])
				if not ok then
					warn(`[Leaderboards] {message}`)
				end
				left -= 1
			end)
		end
		while left > 0 do
			task.wait(0.05)
		end
	end
end

-- The second value is false if it could not be read.
local function summaryOf(userId: number): (Summary?, boolean)
	local data = Profiles.data(userId)
	if data and Profiles.loaded(userId) then
		return summarise(data), true
	end
	local cached = summaryCache[userId]
	if cached and os.clock() - cached.at < SUMMARY_CACHE then
		return cached.summary, true
	end
	local ok, found = Cloud.try("summary read", function()
		return (summaryMap():GetAsync(tostring(userId)))
	end)
	if not ok then
		return nil, false
	end
	summaryCache[userId] = { at = os.clock(), summary = found }
	return found, true
end

-- Who someone is, for a list of people. Those not seen lately are left out.
function Leaderboards.players(ids: { number }): { Types.PlayerInfo }
	local found: { [number]: Types.PlayerInfo } = {}
	together(ids, function(userId)
		local summary = summaryOf(userId)
		if summary then
			found[userId] = {
				userId = userId,
				name = summary.name,
				level = summary.level,
				flairs = summary.flairs or {},
			}
		end
	end)
	local out = {}
	for _, userId in ids do
		if found[userId] then
			table.insert(out, found[userId])
		end
	end
	return out
end

local function top(board: string, period: Period): { Value }?
	local at = number(period)
	local id = `{period}/{at}/{board}`
	local cached = boardCache[id]
	if cached and os.clock() - cached.at < CACHE then
		return cached.rows
	end
	local ascending = low(board)
	local ok, rows = Cloud.try("leaderboard read", function()
		local out: { Value } = {}
		if period == "all" then
			for _, item in ordered(board):GetSortedAsync(ascending, TOP):GetCurrentPage() do
				table.insert(out, { userId = tonumber(item.key) :: number, value = item.value })
			end
		else
			local direction = if ascending
				then Enum.SortDirection.Ascending
				else Enum.SortDirection.Descending
			for _, item in sorted(period, at, board):GetRangeAsync(direction, TOP) do
				table.insert(out, { userId = tonumber(item.key) :: number, value = item.value })
			end
		end
		return out
	end)
	if not ok then
		return nil
	end
	boardCache[id] = { at = os.clock(), rows = rows }
	return rows
end

local function valueIn(summary: Summary, board: string, period: Period): number?
	if period == "all" then
		return (summary.all or {})[board]
	elseif period == "today" then
		return if summary.day == Leaderboards.day() then (summary.today or {})[board] else nil
	end
	return if summary.week == Leaderboards.week() then (summary.thisWeek or {})[board] else nil
end

local MAX_CHECKS = 400 -- friend checks per player and visit

-- Which of `ids` really are their friends. Asked once a visit.
local function checked(player: Player, ids: { number }): { number }
	local known = friends[player.UserId] or {}
	friends[player.UserId] = known
	local unknown = {}
	local asked = 0
	for _ in known do
		asked += 1
	end
	for _, userId in ids do
		if known[userId] == nil and asked < MAX_CHECKS then
			asked += 1
			table.insert(unknown, userId)
		end
	end
	together(unknown, function(userId)
		local ok, friend = Cloud.try("friend check", function()
			return player:IsFriendsWithAsync(userId)
		end)
		if ok then
			known[userId] = friend == true
		end
	end)
	local out = {}
	for _, userId in ids do
		if known[userId] then
			table.insert(out, userId)
		end
	end
	return out
end

local function friendValues(ids: { number }, board: string, period: Period): { Value }?
	local values: { Value } = {}
	local failed, reads = false, 0
	together(ids, function(userId)
		local summary, ok = summaryOf(userId)
		if not ok then
			failed = true
			return
		end
		local value: number? = nil
		if summary then
			if not summary.on then
				return
			end
			value = valueIn(summary, board, period)
		elseif period == "all" then
			-- Not seen lately: their value is still in the data store.
			local id = `{board}/{userId}`
			local cached = oldCache[id]
			if cached and os.clock() - cached.at < OLD_CACHE then
				value = cached.value
			elseif reads < OLD_READS then
				reads += 1
				local read, found = Cloud.try("leaderboard friend read", function()
					return (ordered(board):GetAsync(tostring(userId)))
				end)
				if not read then
					failed = true
					return
				end
				value = found
				oldCache[id] = { at = os.clock(), value = found }
			end
		end
		if value then
			table.insert(values, { userId = userId, value = value })
		end
	end)
	return if failed then nil else values
end

local function read(
	player: Player,
	board: string,
	period: Period,
	scope: "everyone" | "friends",
	ids: { number }
): (Types.Leaderboard?, string?)
	local me = player.UserId
	local data = Profiles.data(me)
	if not data then
		return nil, FAILED
	end
	local stored = if board == "all" then "xp" else board
	local shown = data.settings.leaderboards
	local mine = current(data, stored, period)

	local found: { Value }?
	if scope == "everyone" then
		found = top(stored, period)
	else
		found = friendValues(checked(player, ids), stored, period)
	end
	if not found then
		return nil, FAILED
	end
	local values: { Value } = {}
	for _, item in found do
		if item.userId ~= me then
			table.insert(values, item)
		end
	end
	-- Their own row comes from their data here, which is never behind.
	if shown and mine then
		table.insert(values, { userId = me, value = mine })
	end
	local ascending = low(stored)
	table.sort(values, function(a: Value, b: Value)
		if a.value ~= b.value then
			if ascending then
				return a.value < b.value
			end
			return a.value > b.value
		end
		return a.userId < b.userId
	end)
	local limit = if scope == "everyone" then TOP else MAX_FRIENDS + 1
	while #values > limit do
		table.remove(values)
	end

	local people: { number } = {}
	for _, item in values do
		table.insert(people, item.userId)
	end
	local known: { [number]: any } = {}
	together(people, function(userId)
		local summary: any = summaryOf(userId)
		if not summary then
			local ok, name = Cloud.try("name", function()
				return Players:GetNameFromUserIdAsync(userId)
			end)
			summary = { name = if ok then name else "Player", level = 1, flairs = {}, on = true }
		end
		known[userId] = summary
	end)

	local rows: { Types.LeaderboardRow } = {}
	local rank: number? = nil
	for _, item in values do
		local who = known[item.userId]
		if who and who.on then
			table.insert(rows, {
				rank = #rows + 1,
				userId = item.userId,
				name = who.name,
				level = who.level,
				flairs = who.flairs or {},
				value = item.value,
			})
			if item.userId == me then
				rank = #rows
			end
		end
	end
	return {
		board = board,
		period = period,
		scope = scope,
		kind = kind(stored),
		low = ascending,
		rows = rows,
		me = if shown then { rank = rank, value = mine } else { hidden = true },
	},
		nil
end

local function userIds(value: unknown, limit: number): { number }?
	if type(value) ~= "table" then
		return nil
	end
	local out: { number } = {}
	local seen: { [number]: boolean } = {}
	local count = 0
	for _, id in value :: any do
		count += 1
		if count > limit or type(id) ~= "number" or id % 1 ~= 0 or math.abs(id) > 2 ^ 53 or id == 0 then
			return nil
		end
		if not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return out
end

function Leaderboards.forget(userId: number)
	friends[userId] = nil
end

function Leaderboards.init()
	Net.handle("Leaderboard", function(player, payload)
		local board: any, period: any, scope: any = payload.board, payload.period, payload.scope
		if
			(board ~= "all" and not (type(board) == "string" and Catalog.byId[board]))
			or (period ~= "today" and period ~= "week" and period ~= "all")
			or (scope ~= "everyone" and scope ~= "friends")
		then
			return nil, "Bad request"
		end
		local ids: { number }? = {}
		if scope == "friends" then
			ids = userIds(payload.friends or {}, MAX_FRIENDS)
			local own = if ids then table.find(ids, player.UserId) else nil
			if ids and own then
				table.remove(ids, own)
			end
		end
		if not ids then
			return nil, "Bad request"
		end
		return read(player, board, period, scope, ids)
	end)

	Net.handle("Summaries", function(_, payload)
		local ids = userIds(payload.userIds, 50)
		if not ids then
			return nil, "Bad request"
		end
		return { players = Leaderboards.players(ids) }
	end)
end

function Leaderboards.start()
	task.spawn(function()
		while true do
			task.wait(FLUSH)
			Leaderboards.flush()
			for id, cached in table.clone(summaryCache) do
				if os.clock() - cached.at >= SUMMARY_CACHE then
					summaryCache[id] = nil
				end
			end
			for id, cached in table.clone(oldCache) do
				if os.clock() - cached.at >= OLD_CACHE then
					oldCache[id] = nil
				end
			end
		end
	end)
end

return Leaderboards
