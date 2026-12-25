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
local Types = require(ReplicatedStorage.Shared.Types)
local Xp = require(ReplicatedStorage.Shared.Xp)

-- A best: ever, and the best of UTC day `day`. `run` is a CPU win streak.
export type Mark = { all: number?, today: number?, day: number?, run: number? }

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
}

type Entry = {
	data: Data,
	session: any?, -- the ProfileStore profile, once loaded
	holds: number, -- matches that still need to write to it
	settingsChanged: boolean,
}

local Profiles = {}

local TEMPLATE: Data = {
	version = 1,
	name = "",
	xp = 0,
	played = 0,
	total = { w = 0, l = 0, d = 0 },
	games = {},
	cpu = {},
	history = {},
	marks = {},
	settings = { theme = "light", sound = true, haptics = true },
	daily = { day = 0, first = false, cpuXp = 0, versus = {} },
}
local LOOKUP_CACHE = 60
local LOOKUP_TIMEOUT = 8

local store = ProfileStore.New("Players1", TEMPLATE :: any)
local entries: { [number]: Entry } = {}
local lookups: { [number]: { data: Data?, at: number, done: boolean } } = {}
-- Applies something (a match result) that arrived for a player by message.
local applier: ((Data, any) -> ())? = nil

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
	if entry.settingsChanged then
		data.settings = entry.data.settings
	end
	data.name = entry.data.name
	entry.data = data
	entry.session = session
	session:MessageHandler(function(message: any, processed: () -> ())
		if applier then
			applier(session.Data :: any, message)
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
	local new: Entry = { data = data, session = nil, holds = 0, settingsChanged = false }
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

function Profiles.onMessage(apply: (Data, any) -> ())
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

function Profiles.setSettings(userId: number, settings: Types.Settings)
	local entry = entries[userId]
	if entry then
		entry.data.settings = settings
		entry.settingsChanged = true
	end
end

function Profiles.level(userId: number): number
	local data = Profiles.data(userId)
	return if data then (Xp.progress(data.xp)) else 1
end

function Profiles.info(player: Player): Types.PlayerInfo
	return { userId = player.UserId, name = player.DisplayName, level = Profiles.level(player.UserId) }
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

-- nil if this person has never played, or their data cannot be read right now.
function Profiles.view(userId: number, own: boolean?): Types.Profile?
	local data = Profiles.data(userId) or lookup(userId)
	return data and public(userId, data, own)
end

return Profiles
