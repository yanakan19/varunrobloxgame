--!strict
-- Finding a stranger. This server is searched first; after a few seconds the
-- entry also goes into a memory store sorted map that every public server reads.
--
-- A pair is made by claiming both entries, one UpdateAsync each, each only if it
-- is unclaimed, so no entry can be in two pairs. The claimant's server hosts.
--
-- Memory store budget (1000 + 120 x players units a minute, game wide): a server
-- with nobody waiting makes no calls. One with a single person waiting polls
-- every 3-5 s: 1 update + up to 20 range items = at most ~21 units x 15 = 315 a
-- minute. Waiting entries in different servers pair off within a poll or two, so
-- the map stays nearly empty and a poll normally costs 2 or 3 units.
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Games = require(script.Parent.Games)
local Matches = require(script.Parent.Matches)
local Net = require(script.Parent.Net)
local Profiles = require(script.Parent.Profiles)
local Rooms = require(script.Parent.Rooms)
local Travel = require(script.Parent.Travel)
local Catalog = require(ReplicatedStorage.Shared.Catalog)

local LOCAL_FIRST = 5 -- seconds before looking at other servers
local TTL = 30
local RANGE = 20

type Entry = {
	userId: number,
	name: string,
	level: number,
	games: { string },
	since: number, -- server time, comparable across servers
	publishedAt: number?, -- os.clock of the last write to the shared map
}
type Claim = { by: string, partner: number, code: string, gameId: string }

local Matchmaking = {}

local queue: { [number]: Entry } = {}
local hosting: { [string]: { entry: Entry, partner: number } } = {} -- by room code
local listeners: { () -> () } = {}
local rng = Random.new()
local map: MemoryStoreSortedMap? = nil
local working = false
local nextPoll = 0

function Matchmaking.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

local function changed()
	for _, listener in listeners do
		task.spawn(listener)
	end
end

function Matchmaking.waiting(): { [string]: number }
	local counts: { [string]: number } = {}
	for _, entry in queue do
		for _, gameId in entry.games do
			counts[gameId] = (counts[gameId] or 0) + 1
		end
	end
	return counts
end

local function shared(): MemoryStoreSortedMap?
	if not map then
		Cloud.try("queue map", function()
			map = MemoryStoreService:GetSortedMap("Queue")
		end)
	end
	return map
end

-- Changes one entry atomically. `edit` returns false to leave it alone.
local function change(userId: number, edit: (value: any) -> boolean): boolean
	local queueMap = shared()
	if not queueMap then
		return false
	end
	local ok, result = Cloud.try("queue update", function()
		return queueMap:UpdateAsync(tostring(userId), function(old: any, sortKey: any)
			if not old or not edit(old) then
				return nil
			end
			return old, sortKey
		end, TTL)
	end)
	return ok and result ~= nil
end

local function claim(userId: number, mine: Claim): boolean
	return change(userId, function(value)
		if value.claim then
			return false
		end
		value.claim = mine
		return true
	end)
end

local function unclaim(userId: number, code: string)
	change(userId, function(value)
		if not value.claim or value.claim.code ~= code then
			return false
		end
		value.claim = nil
		return true
	end)
end

local function unpublish(entry: Entry)
	if not entry.publishedAt then
		return
	end
	entry.publishedAt = nil
	local queueMap = shared()
	if queueMap then
		task.spawn(function()
			Cloud.try("queue remove", function()
				queueMap:RemoveAsync(tostring(entry.userId))
			end)
		end)
	end
end

local function take(entry: Entry)
	queue[entry.userId] = nil
	unpublish(entry)
	changed()
end

function Matchmaking.leave(userId: number)
	local entry = queue[userId]
	if entry then
		take(entry)
		Net.push(userId, "queue", { state = "idle" })
	end
end

local work: () -> ()

local function enqueue(entry: Entry)
	queue[entry.userId] = entry
	Net.push(entry.userId, "queue", { state = "searching", since = entry.since })
	changed()
	work()
end

-- Back in, keeping the original start time and so the front of the line.
local function requeue(entry: Entry)
	local userId = entry.userId
	if Net.player(userId) and not Rooms.of(userId) and not Matches.busy(userId) and not queue[userId] then
		entry.publishedAt = nil
		enqueue(entry)
	end
end

-- Another server picked this entry: go and play there.
local function claimed(userId: number, theirs: Claim)
	local entry = queue[userId]
	local player = Net.player(userId)
	if not entry or not player then
		return
	end
	take(entry)
	Net.push(userId, "queue", { state = "moving" })
	Travel.go(player, theirs.code, {
		jobId = theirs.by,
		hostId = theirs.partner,
		gameId = theirs.gameId,
	}, function()
		requeue(entry)
	end)
end

local function sharedGame(a: { string }, b: { string }): string?
	local both: { string } = {}
	for _, gameId in a do
		if table.find(b, gameId) and Games.rules(gameId) then
			table.insert(both, gameId)
		end
	end
	return if #both > 0 then both[rng:NextInteger(1, #both)] else nil
end

-- Similar levels first; the longer either has waited, the wider the net.
local function compatible(a: Entry, level: number, games: { string }, since: number): string?
	local waited = workspace:GetServerTimeNow() - math.min(a.since, since)
	if math.abs(a.level - level) > 3 + math.max(0, waited // 5) * 3 then
		return nil
	end
	return sharedGame(a.games, games)
end

local function oldestFirst(): { Entry }
	local list: { Entry } = {}
	for _, entry in queue do
		table.insert(list, entry)
	end
	table.sort(list, function(a: Entry, b: Entry)
		return if a.since == b.since then a.userId < b.userId else a.since < b.since
	end)
	return list
end

local function visible(entry: Entry): boolean
	return entry.publishedAt ~= nil and os.clock() - entry.publishedAt < TTL
end

local function pairHere(a: Entry, b: Entry, gameId: string)
	local code = Rooms.newCode()
	local mark = { by = Cloud.jobId, partner = b.userId, code = code, gameId = gameId }
	-- Published entries could be claimed from elsewhere at this very moment.
	if visible(a) and not claim(a.userId, mark) then
		return
	end
	if visible(b) and not claim(b.userId, mark) then
		unclaim(a.userId, code)
		return
	end
	local first, second = Net.player(a.userId), Net.player(b.userId)
	if queue[a.userId] ~= a or queue[b.userId] ~= b or not first or not second then
		unclaim(a.userId, code)
		unclaim(b.userId, code)
		return
	end
	take(a)
	take(b)
	Net.push(a.userId, "queue", { state = "found" })
	Net.push(b.userId, "queue", { state = "found" })
	local room = Rooms.open(gameId, a.userId, { code = code, random = true })
	Rooms.add(room, first)
	Rooms.add(room, second)
end

local function matchHere()
	for _, a in oldestFirst() do
		if queue[a.userId] == a then
			for _, b in oldestFirst() do
				if a ~= b and queue[a.userId] == a and queue[b.userId] == b then
					local gameId = compatible(a, b.level, b.games, b.since)
					if gameId then
						pairHere(a, b, gameId)
					end
				end
			end
		end
	end
end

-- Writes our entry, unless another server has claimed it.
local function publish(entry: Entry)
	local queueMap = shared()
	if not queueMap then
		return
	end
	local theirs: Claim? = nil
	local ok = Cloud.try("queue publish", function()
		queueMap:UpdateAsync(tostring(entry.userId), function(old: any)
			theirs = nil
			if old and old.jobId == Cloud.jobId and old.claim and old.claim.by ~= Cloud.jobId then
				theirs = old.claim
				return nil
			end
			return {
				userId = entry.userId,
				name = entry.name,
				level = entry.level,
				games = entry.games,
				jobId = Cloud.jobId,
				since = entry.since,
			},
				entry.since
		end, TTL)
	end)
	if theirs then
		claimed(entry.userId, theirs)
	elseif ok then
		entry.publishedAt = os.clock()
		-- Left while we were writing.
		if queue[entry.userId] ~= entry then
			unpublish(entry)
		end
	end
end

local function claimRemote(entry: Entry, other: any, gameId: string)
	local code = Rooms.newCode()
	if
		not claim(entry.userId, { by = Cloud.jobId, partner = other.userId, code = code, gameId = gameId })
	then
		return
	end
	local theirs = { by = Cloud.jobId, partner = entry.userId, code = code, gameId = gameId }
	if not claim(other.userId, theirs) then
		unclaim(entry.userId, code)
		return
	end
	local player = Net.player(entry.userId)
	if queue[entry.userId] ~= entry or not player then
		unclaim(other.userId, code)
		return
	end
	take(entry)
	Net.push(entry.userId, "queue", { state = "found" })
	local room = Rooms.open(gameId, entry.userId, { code = code, random = true })
	hosting[code] = { entry = entry, partner = other.userId }
	Rooms.add(room, player)
	Rooms.hold(room, other.userId, other.name)
	Cloud.send(other.jobId, { t = "matched", userId = other.userId, claim = theirs })
end

local function poll()
	local ready = {}
	for _, entry in oldestFirst() do
		if workspace:GetServerTimeNow() - entry.since >= LOCAL_FIRST then
			publish(entry)
			if queue[entry.userId] == entry then
				table.insert(ready, entry)
			end
		end
	end
	local queueMap = shared()
	if #ready == 0 or not queueMap then
		return
	end
	local ok, items = Cloud.try("queue read", function()
		return queueMap:GetRangeAsync(Enum.SortDirection.Ascending, RANGE)
	end)
	if not ok then
		return
	end
	for _, entry in ready do
		for _, item in items do
			local other = item.value
			-- A local userId here is a stale entry from a server they have left.
			if
				queue[entry.userId] == entry
				and other.jobId ~= Cloud.jobId
				and not other.claim
				and other.userId ~= entry.userId
				and not Net.player(other.userId)
			then
				local gameId = compatible(entry, other.level, other.games, other.since)
				if gameId then
					claimRemote(entry, other, gameId)
				end
			end
		end
	end
end

-- One coroutine does all pairing, so two attempts never overlap on this server.
work = function()
	if working then
		return
	end
	working = true
	task.spawn(function()
		while next(queue) do
			local ok, err = pcall(function()
				matchHere()
				if not Cloud.private and os.clock() >= nextPoll then
					nextPoll = os.clock() + rng:NextNumber(3, 5)
					poll()
				end
			end)
			if not ok then
				warn(`[Matchmaking] {err}`)
			end
			task.wait(1)
		end
		working = false
	end)
end

-- The list of game ids from a client, or nil if it is not a sensible one.
local function games(value: unknown): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local list = value :: any
	local count = 0
	for _ in list do
		count += 1
	end
	if count == 0 or count ~= #list or count > #Catalog.list then
		return nil
	end
	local result: { string } = {}
	for _, gameId in ipairs(list :: { any }) do
		if not Games.rules(gameId) or table.find(result, gameId) then
			return nil
		end
		table.insert(result, gameId)
	end
	return result
end

function Matchmaking.init()
	Net.handle("QueueJoin", function(player, payload)
		local userId = player.UserId
		local wanted = games(payload.gameIds)
		if not wanted then
			return nil, "That game isn't ready yet"
		end
		if Matches.busy(userId) then
			return nil, "Finish your match first"
		end
		Rooms.leave(userId)
		local previous = queue[userId]
		enqueue({
			userId = userId,
			name = player.DisplayName,
			level = Profiles.level(userId),
			games = wanted,
			since = if previous then previous.since else workspace:GetServerTimeNow(),
			publishedAt = previous and previous.publishedAt,
		})
		return nil
	end)

	Net.handle("QueueLeave", function(player)
		local userId = player.UserId
		Matchmaking.leave(userId)
		-- Cancelled while the other player was still on the way.
		local room = Rooms.of(userId)
		local made = room and hosting[room.code]
		if room and made then
			unclaim(made.partner, room.code)
			Rooms.leave(userId)
		end
		return nil
	end)

	Cloud.on("matched", function(message)
		claimed(message.userId, message.claim)
	end)

	Rooms.onEntered(Matchmaking.leave)
	Travel.onDepart(Matchmaking.leave)

	Rooms.onHoldExpired(function(room, userId)
		local made = hosting[room.code]
		if made and made.partner == userId then
			hosting[room.code] = nil
			unclaim(userId, room.code)
			Rooms.close(room)
			requeue(made.entry)
		end
	end)

	Rooms.onEntered(function(userId)
		local room = Rooms.of(userId)
		if room and #room.members == 2 then
			hosting[room.code] = nil
		end
	end)

	Rooms.onClosed(function(room)
		hosting[room.code] = nil
	end)
end

-- Server shutting down.
function Matchmaking.shutdown()
	for _, entry in table.clone(queue) do
		take(entry)
	end
end

return Matchmaking
