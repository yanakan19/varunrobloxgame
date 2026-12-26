--!strict
-- Saved player data through ProfileStore (session locked). In Studio without API
-- access ProfileStore switches to its Mock store by itself.
--
-- Until a player's data has loaded they play on a throwaway copy that is never
-- saved, so a DataStore outage cannot overwrite what they already have.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Net = require(script.Parent.Net)
local ProfileStore = require(script.Parent.Parent.Packages.ProfileStore)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Flairs = require(ReplicatedStorage.Shared.Flairs)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Types = require(ReplicatedStorage.Shared.Types)
local Xp = require(ReplicatedStorage.Shared.Xp)

-- A best: ever, and the best of UTC day `day`. `run` is a CPU win streak.
export type Mark = { all: number?, today: number?, day: number?, run: number?, n: number? }

export type Data = {
	version: number,
	name: string,
	xp: number,
	played: number,
	total: Types.Tally,
	games: { [string]: Types.GameRecord },
	cpu: { [string]: { [string]: Types.Tally } },
	history: { Types.HistoryEntry },
	-- gameId = against people; gameId/practice = reported by the client, so only ever
	-- shown to its owner; gameId/level = a streak against the CPU.
	marks: { [string]: Mark },
	settings: Types.Settings,
	daily: { day: number, first: boolean, cpuXp: number, versus: { [string]: number } },
	favourites: { string },
	flairs: { string }, -- chosen, in order
	earned: { [string]: boolean }, -- flairs once unlocked stay unlocked
	owned: { [string]: boolean }, -- bought; kept through a reset
	firstPlayed: number, -- os.time()
	founder: boolean,
	peopleXp: number, -- XP from matches against people
	run: number, -- wins in a row against people, any game
	bestRun: number,
	perfect21: number,
	-- Leaderboard values of UTC day `day` and week `week`, by "xp" or game id.
	boards: {
		day: number,
		week: number,
		today: { [string]: number },
		thisWeek: { [string]: number },
	},
	published: boolean, -- all-time values from before leaderboards have been sent
	generation: number, -- which set of head-to-head records counts
	resets: number,
	backup: { expires: number, saved: any }?, -- from a reset; never sent to anyone
	styles: { [string]: boolean }, -- bought game styles that are switched on
	purchases: { [string]: number }, -- developer product receipts done, with when
}

type Entry = {
	data: Data,
	session: any?, -- the ProfileStore profile, once loaded
	holds: number, -- matches that still need to write to it
	changes: { { [string]: any } }, -- settings changed before the data loaded
}

local Profiles = {}

local TEMPLATE: Data = {
	version = 2,
	name = "",
	xp = 0,
	played = 0,
	total = { w = 0, l = 0, d = 0 },
	games = {},
	cpu = {},
	history = {},
	marks = {},
	settings = Settings.defaults(),
	daily = { day = 0, first = false, cpuXp = 0, versus = {} },
	favourites = {},
	flairs = {},
	earned = {},
	owned = {},
	firstPlayed = 0,
	founder = false,
	peopleXp = 0,
	run = 0,
	bestRun = 0,
	perfect21 = 0,
	boards = { day = 0, week = 0, today = {}, thisWeek = {} },
	published = false,
	generation = 0,
	resets = 0,
	styles = {},
	purchases = {},
}
local LOOKUP_CACHE = 60
local LOOKUP_TIMEOUT = 8

local store = ProfileStore.New("Players1", TEMPLATE :: any)
local entries: { [number]: Entry } = {}
local lookups: { [number]: { data: Data?, at: number, done: boolean } } = {}
-- Applies something (a match result) that arrived for a player by message.
local applier: ((Data, any, number) -> ())? = nil
local loadedListener: ((number, Data) -> ())? = nil

local function fill(target: any, template: any)
	for key, value in template do
		if target[key] == nil then
			target[key] = if type(value) == "table" then table.clone(value :: any) else value
		end
		if type(value) == "table" then
			fill(target[key], value)
		end
	end
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, child in value do
		result[key] = copy(child)
	end
	return result
end

-- Brings a save made before version 2 up to date. Nothing is removed. Runs after
-- the missing fields have been filled in.
local function upgrade(data: any)
	if (data.version or 1) < 2 then
		data.version = 2
		-- Everyone who was here already is a founder.
		data.founder = true
		-- XP from people was not kept apart: at most what their matches can have
		-- paid without first-of-day bonuses.
		data.peopleXp = math.min(data.xp, data.played * Xp.FINISH + data.total.w * Xp.WIN)
		-- The history holds the last 50 matches, newest first.
		local run = 0
		for index = #data.history, 1, -1 do
			local entry = data.history[index]
			if entry.opponentId ~= 0 then
				if entry.outcome == "win" then
					run += 1
				elseif entry.outcome == "loss" then
					run = 0
				end
				data.bestRun = math.max(data.bestRun, run)
			end
		end
		data.run = run
	end
	if data.firstPlayed == 0 then
		data.firstPlayed = os.time()
		if data.firstPlayed < Flairs.FOUNDER_BEFORE then
			data.founder = true
		end
	end
	if data.backup and os.time() >= data.backup.expires then
		data.backup = nil
	end
end

local function here(userId: number): boolean
	return Net.player(userId) ~= nil
end

local function finishSession(userId: number)
	local entry = entries[userId]
	if entry and entry.holds <= 0 and not here(userId) then
		entries[userId] = nil
		if entry.session then
			entry.session:EndSession()
		end
	end
end

local function load(userId: number, entry: Entry)
	local session = store:StartSessionAsync(tostring(userId), {
		Cancel = function()
			return entries[userId] ~= entry or (entry.holds <= 0 and not here(userId))
		end,
	})
	if not session then
		if entries[userId] == entry and here(userId) then
			Net.toast(userId, "Your progress couldn't load, so it won't be saved this visit.")
		end
		return
	end
	if entries[userId] ~= entry then
		session:EndSession()
		return
	end
	session:AddUserId(userId)
	session:Reconcile()
	local data = session.Data :: any
	upgrade(data)
	for _, change in entry.changes do
		Settings.apply(data.settings, change)
	end
	table.clear(entry.changes)
	data.name = entry.data.name
	entry.data = data
	entry.session = session
	session:MessageHandler(function(message: any, processed: () -> ())
		if applier then
			applier(session.Data :: any, message, userId)
		end
		processed()
	end)
	session.OnSessionEnd:Connect(function()
		if entries[userId] == entry then
			entries[userId] = nil
			local player = Net.player(userId)
			if player and not ProfileStore.IsClosing then
				player:Kick("Your data was opened on another server. Please rejoin.")
			end
		end
	end)
	if loadedListener then
		local ok, message = pcall(loadedListener, userId, data)
		if not ok then
			warn(`[Profiles] after load: {message}`)
		end
	end
	finishSession(userId)
end

function Profiles.add(player: Player)
	local userId = player.UserId
	local entry = entries[userId]
	if entry then
		entry.data.name = player.DisplayName
		return
	end
	local data: Data = copy(TEMPLATE)
	data.name = player.DisplayName
	local new: Entry = { data = data, session = nil, holds = 0, changes = {} }
	entries[userId] = new
	lookups[userId] = nil
	task.spawn(load, userId, new)
end

-- Call after the player has left.
function Profiles.release(userId: number)
	finishSession(userId)
end

-- Keeps the data loaded after the player leaves, until unhold.
function Profiles.hold(userId: number)
	local entry = entries[userId]
	if entry then
		entry.holds += 1
	end
end

function Profiles.unhold(userId: number)
	local entry = entries[userId]
	if entry then
		entry.holds = math.max(0, entry.holds - 1)
		finishSession(userId)
	end
end

function Profiles.data(userId: number): Data?
	local entry = entries[userId]
	return entry and entry.data
end

function Profiles.loaded(userId: number): boolean
	local entry = entries[userId]
	return entry ~= nil and entry.session ~= nil and entry.session:IsActive()
end

-- Waits for the real data for up to `seconds`.
function Profiles.wait(userId: number, seconds: number)
	local deadline = os.clock() + seconds
	while entries[userId] and not Profiles.loaded(userId) and os.clock() < deadline do
		task.wait(0.1)
	end
end

-- Saves now and waits for up to `seconds` for a save that `has` accepts. false: what
-- it looks for is not known to be stored.
function Profiles.saved(userId: number, has: (any) -> boolean, seconds: number): boolean
	local entry = entries[userId]
	local session = entry and entry.session
	if not session or not session:IsActive() then
		return false
	end
	local deadline = os.clock() + seconds
	local again = 0
	while os.clock() < deadline do
		if session.LastSavedData and has(session.LastSavedData) then
			return true
		end
		if not session:IsActive() then
			break
		end
		if os.clock() >= again then
			again = os.clock() + 10
			session:Save()
		end
		task.wait(0.1)
	end
	return session.LastSavedData ~= nil and has(session.LastSavedData)
end

function Profiles.onLoaded(listener: (number, Data) -> ())
	loadedListener = listener
end

-- A match still has to write to it.
function Profiles.held(userId: number): boolean
	local entry = entries[userId]
	return entry ~= nil and entry.holds > 0
end

function Profiles.onMessage(apply: (Data, any, number) -> ())
	applier = apply
end

-- For a player whose session has already moved on; their new one applies it.
function Profiles.message(userId: number, message: any)
	task.spawn(function()
		Cloud.try("profile message", function()
			store:MessageAsync(tostring(userId), message)
		end)
	end)
end

-- `change` has been through Settings.check.
function Profiles.changeSettings(userId: number, change: { [string]: any })
	local entry = entries[userId]
	if entry then
		Settings.apply(entry.data.settings, change)
		if not entry.session then
			table.insert(entry.changes, change)
		end
	end
end

function Profiles.level(userId: number): number
	local data = Profiles.data(userId)
	return if data then (Xp.progress(data.xp)) else 1
end

function Profiles.styles(data: Data): { string }
	local out = {}
	for key, on in data.styles do
		if on then
			table.insert(out, key)
		end
	end
	table.sort(out)
	return out
end

function Profiles.info(player: Player): Types.PlayerInfo
	local data = Profiles.data(player.UserId)
	return {
		userId = player.UserId,
		name = player.DisplayName,
		level = Profiles.level(player.UserId),
		flairs = if data then table.clone(data.flairs) else {},
		styles = if data then Profiles.styles(data) else {},
	}
end

local function rate(tally: Types.Tally): number?
	local all = tally.w + tally.l + tally.d
	return if all > 0 then math.floor(tally.w / all * 100 + 0.5) else nil
end

local function add(into: Types.Tally, from: any)
	into.w += from.w
	into.l += from.l
	into.d += from.d
end

-- Against people and against the CPU, from what has always been saved.
function Profiles.stats(data: Data, own: boolean?): Types.Stats
	local people: Types.Tally = { w = 0, l = 0, d = 0 }
	local cpu: Types.Tally = { w = 0, l = 0, d = 0 }
	add(people, data.total)
	local games: { [string]: Types.Split } = {}
	local function game(gameId: string): Types.Split
		local found: Types.Split = games[gameId]
			or { matches = 0, people = { w = 0, l = 0, d = 0 }, cpu = { w = 0, l = 0, d = 0 } }
		games[gameId] = found
		return found
	end
	for gameId, record in data.games do
		add(game(gameId).people, record)
	end
	if own then
		for gameId, levels in data.cpu do
			for _, tally in levels do
				add(game(gameId).cpu, tally)
				add(cpu, tally)
			end
		end
	end
	local function count(tally: Types.Tally): number
		return tally.w + tally.l + tally.d
	end
	for _, each in games do
		each.matches = count(each.people) + count(each.cpu)
		each.peopleRate = rate(each.people)
		each.cpuRate = rate(each.cpu)
	end
	return {
		matches = count(people) + count(cpu),
		people = people,
		cpu = cpu,
		peopleRate = rate(people),
		cpuRate = rate(cpu),
		games = games,
	}
end

-- What others see is only results against people: everything else could be faked.
local function public(userId: number, data: Data, own: boolean?): Types.Profile
	local favourite, most = nil :: string?, 0
	for gameId, record in data.games do
		local count = record.w + record.l + record.d
		if count > most or (count == most and favourite and gameId < favourite) then
			favourite, most = gameId, count
		end
	end
	local games: any = copy(data.games)
	for gameId, record in games do
		local info = Catalog.byId[gameId]
		local mark = data.marks[gameId]
		-- Older saves kept a top score for every game; only high-score games keep one now.
		record.best = if mark
				and info
				and info.best
			then mark.all
			elseif info and info.best == "high" then record.best
			else nil
	end
	local marks: { [string]: Mark } = {}
	for key, mark in data.marks do
		if own or not string.find(key, "/", 1, true) then
			marks[key] = copy(mark)
		end
	end
	local history: { Types.HistoryEntry } = {}
	for _, entry in data.history do
		if own or entry.opponentId ~= 0 then
			table.insert(history, copy(entry))
		end
	end
	return {
		userId = userId,
		name = data.name,
		xp = data.xp,
		level = (Xp.progress(data.xp)),
		played = data.played,
		favourite = favourite,
		total = copy(data.total),
		games = games,
		cpu = if own then copy(data.cpu) else {},
		history = history,
		marks = marks,
		stats = Profiles.stats(data, own),
		flairs = table.clone(data.flairs),
		favourites = if own then table.clone(data.favourites) else {},
	} :: any
end

-- Reads someone who is not on this server without taking their session.
local function lookup(userId: number): Data?
	local cached = lookups[userId]
	if not cached or (cached.done and os.clock() - cached.at > LOOKUP_CACHE) then
		for id, old in table.clone(lookups) do
			if old.done and os.clock() - old.at > LOOKUP_CACHE then
				lookups[id] = nil
			end
		end
		local new = { data = nil :: Data?, at = os.clock(), done = false }
		cached = new
		lookups[userId] = new
		task.spawn(function()
			Cloud.try("profile read", function()
				local found = store:GetAsync(tostring(userId))
				if found then
					local data = found.Data :: any
					fill(data, TEMPLATE)
					upgrade(data)
					new.data = data
				end
			end)
			new.at, new.done = os.clock(), true
		end)
	end
	local entry = cached :: { data: Data?, at: number, done: boolean }
	local deadline = os.clock() + LOOKUP_TIMEOUT
	while not entry.done and os.clock() < deadline do
		task.wait(0.1)
	end
	return entry.data
end

-- Which set of head-to-head records counts for someone.
function Profiles.generation(userId: number): number
	local data = Profiles.data(userId) or lookup(userId)
	return if data then data.generation else 0
end

-- nil if this person has never played, or their data cannot be read right now.
function Profiles.view(userId: number, own: boolean?): Types.Profile?
	local data = Profiles.data(userId) or lookup(userId)
	return data and public(userId, data, own)
end

return Profiles
