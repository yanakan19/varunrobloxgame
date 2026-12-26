--!strict
-- The remotes. Every client call comes through here: rate limited, shape checked,
-- and a handler that errors answers politely instead of hanging the caller.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

-- Returns the reply data, or nil plus text the player can read.
export type Handler = (player: Player, payload: any) -> (any, string?)

local Net = {}

-- { tokens per second, burst }
local DEFAULT_RATE = { 5, 10 }
local RATES: { [string]: { number } } = {
	Profile = { 0.5, 8 }, -- each one can cost a DataStore read, which saves need too
	RoomCreate = { 1, 5 },
	RoomJoin = { 1, 5 },
	LobbyCreate = { 1, 5 },
	LobbySet = { 4, 12 },
	LobbySurprise = { 1, 5 },
	LobbyReady = { 3, 8 },
	LobbySkip = { 1, 5 },
	RoomInvite = { 1, 6 },
	QueueJoin = { 2, 5 },
	React = { 1, 3 },
	SetFlairs = { 1, 5 },
	Summaries = { 0.2, 6 },
	Leaderboard = { 0.3, 8 },
	CpuResult = { 1, 3 },
	PracticeResult = { 1, 3 },
	Act = { 30, 40 },
}

local handlers: { [string]: Handler } = {}
local actHandler: ((Player, string, unknown) -> ())? = nil
local buckets: { [Player]: { [string]: { tokens: number, at: number } } } = {}
local push: RemoteEvent
-- A leaving player can still be found in Players while PlayerRemoving runs.
local gone: { [Player]: true } = {}

local function allow(player: Player, key: string): boolean
	local rate = RATES[key] or DEFAULT_RATE
	local mine = buckets[player]
	if not mine then
		mine = {}
		buckets[player] = mine
	end
	local now = os.clock()
	local bucket = mine[key]
	if not bucket then
		bucket = { tokens = rate[2], at = now }
		mine[key] = bucket
	end
	bucket.tokens = math.min(rate[2], bucket.tokens + (now - bucket.at) * rate[1])
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- Ops that carry a list of people, or the whole of the settings.
local ROOMY: { [string]: number } = { Leaderboard = 450, Summaries = 150, Settings = 450 }

-- Real payloads are tiny. Refuse anything big or deep before looking at it further.
local function small(value: unknown, limit: number?): boolean
	local left = limit or 200
	local function walk(item: unknown, depth: number): boolean
		left -= 1
		if left < 0 or depth > 5 then
			return false
		end
		if type(item) == "string" then
			return #item <= 256
		elseif type(item) == "table" then
			for key, child in item :: { [any]: any } do
				if not walk(key, depth + 1) or not walk(child, depth + 1) then
					return false
				end
			end
		end
		return true
	end
	return walk(value, 0)
end

local function call(player: Player, op: unknown, payload: unknown): Types.Reply
	if type(op) ~= "string" or not handlers[op] then
		return { ok = false, err = "Unknown request" }
	end
	if not allow(player, op) then
		return { ok = false, err = "Slow down a little" }
	end
	if (payload ~= nil and type(payload) ~= "table") or not small(payload, ROOMY[op]) then
		return { ok = false, err = "Bad request" }
	end
	local ran, data, err = pcall(handlers[op], player, payload or {})
	if not ran then
		warn(`[Net] {op} failed: {data}`)
		return { ok = false, err = "Something went wrong. Try again." }
	end
	if err then
		return { ok = false, err = err }
	end
	return { ok = true, data = data }
end

function Net.handle(op: string, handler: Handler)
	handlers[op] = handler
end

function Net.onAct(handler: (Player, string, unknown) -> ())
	actHandler = handler
end

-- The player, unless they are not here or are on their way out.
function Net.player(userId: number): Player?
	local player = Players:GetPlayerByUserId(userId)
	return if player and not gone[player] then player else nil
end

-- Safe to call for someone who has gone: nothing happens.
function Net.push(userId: number, kind: string, payload: any)
	local player = Net.player(userId)
	if player then
		push:FireClient(player, kind, payload)
	end
end

function Net.toast(userId: number, text: string)
	Net.push(userId, "toast", { text = text })
end

function Net.forget(player: Player)
	gone[player] = true
	task.delay(10, function()
		gone[player] = nil
	end)
	buckets[player] = nil
end

-- Handlers must be registered first: clients call as soon as the remotes exist.
function Net.start()
	local folder = Instance.new("Folder")
	folder.Name = Remotes.Folder

	local callRemote = Instance.new("RemoteFunction")
	callRemote.Name = Remotes.Call
	callRemote.OnServerInvoke = call
	callRemote.Parent = folder

	local act = Instance.new("RemoteEvent")
	act.Name = Remotes.Act
	act.OnServerEvent:Connect(function(player, matchId: unknown, action: unknown)
		if type(matchId) ~= "string" or #matchId > 64 then
			return
		end
		local handler = actHandler
		if not handler or not allow(player, "Act") then
			return
		end
		-- A recording to watch (shared/Watch) is measured on its own, by the match:
		-- a bad one must not cost the player their move.
		local watch: unknown = nil
		if type(action) == "table" then
			watch = (action :: any).watch;
			(action :: any).watch = nil
		end
		if small(action) then
			if watch ~= nil then
				(action :: any).watch = watch
			end
			handler(player, matchId, action)
		end
	end)
	act.Parent = folder

	push = Instance.new("RemoteEvent")
	push.Name = Remotes.Push
	push.Parent = folder

	folder.Parent = ReplicatedStorage
end

return Net
