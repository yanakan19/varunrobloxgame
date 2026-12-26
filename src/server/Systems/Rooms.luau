--!strict
-- A room holds two people and outlives a single match. It lives on this server;
-- its code is published so other servers can find it.
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Games = require(script.Parent.Games)
local Matches = require(script.Parent.Matches)
local Net = require(script.Parent.Net)
local Profiles = require(script.Parent.Profiles)
local Check = require(ReplicatedStorage.Shared.Check)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Types = require(ReplicatedStorage.Shared.Types)

-- No 0 O 1 I L, and no vowels, so no accidental words.
local ALPHABET = "23456789BCDFGHJKMNPQRSTVWXZ"
local CODE_LENGTH = 5
local CODE_TTL = 12 * 60
local CODE_REFRESH = 5 * 60
local WAIT_LIMIT = 10 * 60
local HOLD = 40

-- What a lobby is set to; published with the code so it survives a move of server.
export type LobbyConfig = {
	play: "one" | "mix",
	gameId: string,
	rounds: number?,
	untimed: boolean?,
	picks: { string },
	order: "shuffled" | "picked",
	length: "usual" | "short",
}
export type Entry = {
	jobId: string,
	hostId: number,
	gameId: string,
	private: boolean?, -- cannot be joined by server id
	reserved: boolean?, -- a reserved server made for this room
	access: string?, -- its ReservedServerId
	lobby: LobbyConfig?,
	members: { number }?, -- lobbies only, so another server can say it is full
	closed: boolean?, -- lobbies only: the code has been given up
}
export type InviteState = { userId: number, name: string, status: Types.InviteStatus }
export type Hold = { name: string, expires: number }
export type Room = {
	code: string,
	gameId: string,
	rounds: number?,
	untimed: boolean?, -- "Time limit: Off"
	phase: "waiting" | "starting" | "playing" | "after",
	members: { Types.PlayerInfo },
	invites: { InviteState },
	holds: { [number]: Hold }, -- people on their way from another server
	startsAt: number?,
	match: Matches.Match?,
	nextFirst: number?,
	rematch: { [number]: boolean },
	random: boolean,
	quiet: boolean, -- matchmade and not started: the client is still "searching"
	hostId: number,
	waitingSince: number,
	refreshedAt: number,
	entry: Entry, -- what is published under the code
	moved: boolean, -- now lives elsewhere: leave the published code alone
	closed: boolean,
	lobby: any?, -- Lobby's own state, when the room is one
}

-- What a room asks of the lobby system.
export type LobbyHooks = {
	new: (room: Room, config: LobbyConfig) -> (),
	snapshot: (room: Room) -> Types.Lobby,
	entered: (room: Room, userId: number) -> (),
	leave: (room: Room, userId: number) -> (),
	disconnect: (room: Room, userId: number) -> (),
	reconnect: (room: Room, userId: number) -> (),
	holdExpired: (room: Room, userId: number) -> (),
	sweep: (room: Room) -> (),
}

local Rooms = {}
Rooms.lobby = nil :: LobbyHooks?

local rooms: { [string]: Room } = {}
local byUser: { [number]: Room } = {}
local codes: MemoryStoreHashMap? = nil
local rng = Random.new()

-- Set by the systems built on top of rooms.
local listeners = {
	entered = {} :: { (userId: number) -> () },
	changed = {} :: { () -> () },
	closed = {} :: { (room: Room) -> () },
	holdExpired = {} :: { (room: Room, userId: number) -> () },
}

function Rooms.onEntered(listener: (userId: number) -> ())
	table.insert(listeners.entered, listener)
end

function Rooms.onChanged(listener: () -> ())
	table.insert(listeners.changed, listener)
end

function Rooms.onClosed(listener: (room: Room) -> ())
	table.insert(listeners.closed, listener)
end

function Rooms.onHoldExpired(listener: (room: Room, userId: number) -> ())
	table.insert(listeners.holdExpired, listener)
end

local function changed()
	for _, listener in listeners.changed do
		task.spawn(listener)
	end
end

Rooms.changed = changed

-- The code registry ---------------------------------------------------------

local function map(): MemoryStoreHashMap?
	if not codes then
		Cloud.try("code map", function()
			codes = MemoryStoreService:GetHashMap("RoomCodes")
		end)
	end
	return codes
end

-- Returns the entry, or nil. The second value is false if the registry is down.
function Rooms.lookup(code: string): (Entry?, boolean)
	local registry = map()
	if not registry then
		return nil, false
	end
	local ok, entry = Cloud.try("code lookup", function()
		return registry:GetAsync(code)
	end)
	return if ok then entry else nil, ok
end

function Rooms.publish(code: string, entry: Entry)
	local registry = map()
	if registry then
		Cloud.try("code publish", function()
			registry:SetAsync(code, entry, CODE_TTL)
		end)
	end
end

local function register(room: Room)
	room.refreshedAt = os.clock()
	task.spawn(function()
		local registry = map()
		if not registry or room.closed or room.moved then
			return
		end
		Cloud.try("code register", function()
			registry:UpdateAsync(room.code, function(old: any)
				-- A move to a reserved server has taken the code over.
				if old and old.reserved and not room.entry.reserved then
					return nil
				end
				return room.entry
			end, CODE_TTL)
		end)
		-- Closed while we were writing.
		if room.closed and not room.moved then
			Cloud.try("code remove", function()
				registry:RemoveAsync(room.code)
			end)
		end
	end)
end

Rooms.register = register

-- A lobby's code that is no longer good says so, rather than that there is none.
local function retire(code: string, entry: Entry)
	task.spawn(function()
		local registry = map()
		if registry then
			local gone = table.clone(entry)
			gone.closed, gone.members, gone.lobby = true, nil, nil
			Cloud.try("code retire", function()
				registry:SetAsync(code, gone, CODE_TTL)
			end)
		end
	end)
end

function Rooms.newCode(): string
	while true do
		local code = ""
		for _ = 1, CODE_LENGTH do
			local at = rng:NextInteger(1, #ALPHABET)
			code ..= string.sub(ALPHABET, at, at)
		end
		if not rooms[code] then
			return code
		end
	end
end

-- A code a person typed, tidied up; nil if it cannot be one.
function Rooms.code(value: unknown): string?
	if not Check.text(value, 16) then
		return nil
	end
	local code = string.upper((string.gsub(value :: string, "%s", "")))
	if #code ~= CODE_LENGTH or string.find(code, "[^" .. ALPHABET .. "]") then
		return nil
	end
	return code
end

-- Reading -------------------------------------------------------------------

function Rooms.of(userId: number): Room?
	return byUser[userId]
end

function Rooms.get(code: string): Room?
	return rooms[code]
end

function Rooms.snapshot(room: Room): Types.Room
	local rematch = {}
	for userId in room.rematch do
		table.insert(rematch, userId)
	end
	return {
		code = room.code,
		gameId = room.gameId,
		phase = room.phase,
		members = table.clone(room.members),
		invites = table.clone(room.invites),
		startsAt = room.startsAt,
		rematch = rematch,
		random = room.random,
		rounds = room.rounds,
		untimed = room.untimed,
		lobby = if room.lobby and Rooms.lobby then Rooms.lobby.snapshot(room) else nil,
	}
end

function Rooms.push(room: Room)
	if room.quiet then
		return
	end
	local snapshot = Rooms.snapshot(room)
	for _, member in room.members do
		Net.push(member.userId, "room", { room = snapshot })
	end
end

-- People in a game right now, per game id.
function Rooms.playing(): { [string]: number }
	local counts: { [string]: number } = {}
	for _, room in rooms do
		if room.phase == "starting" or room.phase == "playing" then
			counts[room.gameId] = (counts[room.gameId] or 0) + #room.members
		end
	end
	return counts
end

-- Invites and holds ---------------------------------------------------------

-- status nil removes the invite.
function Rooms.setInvite(room: Room, userId: number, name: string?, status: Types.InviteStatus?)
	for index, invite in room.invites do
		if invite.userId == userId then
			if status then
				room.invites[index] = { userId = userId, name = name or invite.name, status = status }
			else
				table.remove(room.invites, index)
			end
			Rooms.push(room)
			return
		end
	end
	if status then
		table.insert(room.invites, { userId = userId, name = name or "Player", status = status })
		Rooms.push(room)
	end
end

local function held(room: Room, except: number): number
	local count = 0
	for userId in room.holds do
		if userId ~= except then
			count += 1
		end
	end
	return count
end

-- No place for this person: two inside, or on their way.
function Rooms.full(room: Room, userId: number): boolean
	return byUser[userId] ~= room and #room.members + held(room, userId) >= 2
end

-- Keeps a place for someone travelling here. false if there is none.
function Rooms.hold(room: Room, userId: number, name: string): boolean
	if byUser[userId] == room then
		return true
	end
	if #room.members + held(room, userId) >= 2 then
		return false
	end
	local hold = { name = name, expires = os.clock() + HOLD }
	room.holds[userId] = hold
	Rooms.setInvite(room, userId, name, "joining")
	task.delay(HOLD, function()
		if room.holds[userId] == hold and not room.closed then
			room.holds[userId] = nil
			Rooms.setInvite(room, userId, nil, nil)
			if room.lobby and Rooms.lobby then
				Rooms.lobby.holdExpired(room, userId)
			end
			for _, member in room.members do
				Net.toast(member.userId, `{hold.name} didn't make it`)
			end
			for _, listener in listeners.holdExpired do
				task.spawn(listener, room, userId)
			end
		end
	end)
	return true
end

-- Life cycle ----------------------------------------------------------------

local function close(room: Room)
	if room.closed then
		return
	end
	room.closed = true
	rooms[room.code] = nil
	for _, member in table.clone(room.members) do
		byUser[member.userId] = nil
		Net.push(member.userId, "room", {})
	end
	table.clear(room.members)
	for _, listener in listeners.closed do
		task.spawn(listener, room)
	end
	if room.lobby and not room.moved then
		retire(room.code, room.entry)
	elseif not room.moved then
		task.spawn(function()
			local registry = map()
			if registry then
				Cloud.try("code remove", function()
					registry:RemoveAsync(room.code)
				end)
			end
		end)
	end
	changed()
end

Rooms.close = close

-- Anyone who dropped and did not come back gives up their place.
local function dropAbsent(room: Room)
	for index = #room.members, 1, -1 do
		local userId = room.members[index].userId
		if not Net.player(userId) then
			table.remove(room.members, index)
			byUser[userId] = nil
		end
	end
end

local function startMatch(room: Room)
	if room.closed or #room.members ~= 2 or (room.match and not room.match.done) then
		return
	end
	for _, member in room.members do
		if not Net.player(member.userId) then
			return
		end
		member.level = Profiles.level(member.userId)
		local data = Profiles.data(member.userId)
		member.flairs = if data then table.clone(data.flairs) else member.flairs
	end
	local first = room.nextFirst or rng:NextInteger(1, 2)
	room.nextFirst = 3 - first
	table.clear(room.rematch)
	table.clear(room.holds)
	table.clear(room.invites)

	local match: Matches.Match
	match = Matches.start(room.gameId, table.clone(room.members), first, function()
		if room.closed or room.match ~= match then
			return
		end
		room.match = nil
		room.startsAt = nil
		dropAbsent(room)
		if #room.members == 0 then
			close(room)
			return
		end
		room.phase = if #room.members == 2 then "after" else "waiting"
		room.waitingSince = os.clock()
		Rooms.push(room)
		changed()
	end, room.rounds, not room.random and room.untimed and Settings.untimable[room.gameId])
	room.match = match
	room.phase = "starting"
	room.startsAt = match.startedAt
	room.quiet = false
	Rooms.push(room)
	Matches.begin(match)
	changed()
	task.delay(match.startedAt - workspace:GetServerTimeNow(), function()
		if room.match == match and not match.done and room.phase == "starting" then
			room.phase = "playing"
			room.startsAt = nil
			Rooms.push(room)
		end
	end)
end

-- Takes a lobby member out; what happens next is the lobby's business.
function Rooms.remove(room: Room, userId: number)
	byUser[userId] = nil
	for index, member in room.members do
		if member.userId == userId then
			table.remove(room.members, index)
			break
		end
	end
	Net.push(userId, "room", {})
end

-- A new code, so someone who was removed cannot walk back in.
function Rooms.recode(room: Room)
	local old = room.code
	rooms[old] = nil
	room.code = Rooms.newCode()
	rooms[room.code] = room
	retire(old, room.entry)
	register(room)
end

function Rooms.leave(userId: number)
	local room = byUser[userId]
	if not room then
		return
	end
	if room.lobby and Rooms.lobby then
		Rooms.lobby.leave(room, userId)
		return
	end
	byUser[userId] = nil
	-- A match in progress is lost. Its end must not touch the room we are changing.
	room.match = nil
	Matches.forfeit(userId)
	for index, member in room.members do
		if member.userId == userId then
			table.remove(room.members, index)
			break
		end
	end
	Net.push(userId, "room", {})
	dropAbsent(room)
	if #room.members == 0 then
		close(room)
		return
	end
	room.startsAt = nil
	room.phase = "waiting"
	room.waitingSince = os.clock()
	room.nextFirst = nil
	table.clear(room.rematch)
	Rooms.push(room)
	changed()
end

-- Their flairs changed.
-- Whether someone may send quick message `index`. The Shop answers for its pack.
function Rooms.mayReact(_userId: number, index: number): boolean
	return index <= 6
end

function Rooms.refresh(userId: number)
	local room = byUser[userId]
	local data = Profiles.data(userId)
	if not room or not data then
		return
	end
	for _, member in room.members do
		if member.userId == userId then
			member.flairs = table.clone(data.flairs)
			member.styles = Profiles.styles(data)
			member.level = Profiles.level(userId)
		end
	end
	Rooms.push(room)
end

-- Puts a player in a room on this server. Leaves any other room first.
function Rooms.add(room: Room, player: Player): (boolean, string?)
	local userId = player.UserId
	if byUser[userId] == room then
		return true, nil
	end
	if Matches.busy(userId) then
		return false, "Finish your match first"
	end
	if room.closed then
		return false, "That room has closed"
	end
	local noun = if room.lobby then "lobby" else "room"
	if #room.members + held(room, userId) >= 2 then
		return false, `That {noun} is full`
	end
	Rooms.leave(userId)
	room.holds[userId] = nil
	table.insert(room.members, Profiles.info(player))
	byUser[userId] = room
	room.nextFirst = nil
	room.waitingSince = os.clock()
	Rooms.setInvite(room, userId, nil, nil)
	for _, listener in listeners.entered do
		listener(userId)
	end
	if room.lobby and Rooms.lobby then
		Rooms.lobby.entered(room, userId)
	elseif #room.members == 2 then
		startMatch(room)
	else
		Rooms.push(room)
		changed()
	end
	return true, nil
end

export type Options = { code: string?, random: boolean?, entry: Entry?, lobby: LobbyConfig? }

-- An empty room, ready for Rooms.add.
function Rooms.open(gameId: string, hostId: number, options: Options?): Room
	local settings = options or {} :: Options
	local code = settings.code or Rooms.newCode()
	local previous = settings.entry
	local room: Room = {
		code = code,
		gameId = gameId,
		phase = "waiting",
		members = {},
		invites = {},
		holds = {},
		rematch = {},
		random = settings.random or false,
		quiet = settings.random or false,
		hostId = hostId,
		waitingSince = os.clock(),
		refreshedAt = os.clock(),
		entry = {
			jobId = Cloud.jobId,
			hostId = hostId,
			gameId = gameId,
			private = Cloud.private,
			reserved = previous and previous.reserved,
			access = previous and previous.access,
			lobby = settings.lobby or (previous and previous.lobby),
		},
		moved = false,
		closed = false,
	}
	rooms[code] = room
	if room.entry.lobby and Rooms.lobby then
		Rooms.lobby.new(room, room.entry.lobby)
	end
	register(room)
	return room
end

-- The client reconnected while its seat was held.
function Rooms.reconnect(userId: number)
	local room = byUser[userId]
	if room then
		Matches.reconnect(userId)
		if room.lobby and Rooms.lobby then
			Rooms.lobby.reconnect(room, userId)
		end
	end
end

function Rooms.disconnect(userId: number)
	local room = byUser[userId]
	if room and room.lobby and Rooms.lobby then
		Rooms.lobby.disconnect(room, userId)
	elseif Matches.busy(userId) then
		Matches.disconnect(userId)
	else
		Rooms.leave(userId)
	end
end

local function sweep()
	while true do
		task.wait(5)
		for _, room in table.clone(rooms) do
			local hooks = Rooms.lobby
			if room.lobby and hooks then
				hooks.sweep(room)
				if not room.closed and os.clock() - room.refreshedAt >= CODE_REFRESH then
					register(room)
				end
			elseif room.phase == "waiting" and os.clock() - room.waitingSince >= WAIT_LIMIT then
				for _, member in room.members do
					Net.toast(member.userId, "Your room closed after waiting too long")
				end
				close(room)
			elseif os.clock() - room.refreshedAt >= CODE_REFRESH then
				register(room)
			end
		end
	end
end

-- Server shutting down.
function Rooms.shutdown()
	for _, room in table.clone(rooms) do
		close(room)
	end
end

-- Ops -----------------------------------------------------------------------

local function mine(player: Player): (Room?, string?)
	local room = byUser[player.UserId]
	if not room then
		return nil, "You're not in a room"
	end
	return room, nil
end

function Rooms.init()
	Net.handle("RoomCreate", function(player, payload)
		local gameId: any = payload.gameId
		if not Games.rules(gameId) then
			return nil, "That game isn't ready yet"
		end
		local fine, rounds = Settings.round(gameId, payload.rounds)
		if not fine or not Settings.untimed(gameId, payload.untimed) then
			return nil, "Bad request"
		end
		if Matches.busy(player.UserId) then
			return nil, "Finish your match first"
		end
		Rooms.leave(player.UserId)
		local room = Rooms.open(gameId, player.UserId)
		room.rounds = rounds
		room.untimed = payload.untimed == true or nil
		Rooms.add(room, player)
		return Rooms.snapshot(room)
	end)

	Net.handle("RoomLeave", function(player)
		Rooms.leave(player.UserId)
		return nil
	end)

	Net.handle("RoomGame", function(player, payload)
		local room, err = mine(player)
		if not room then
			return nil, err
		end
		local gameId: any = payload.gameId
		if room.lobby then
			return nil, "Choose games in the lobby"
		end
		if not Games.rules(gameId) then
			return nil, "That game isn't ready yet"
		end
		if room.phase ~= "waiting" and room.phase ~= "after" then
			return nil, "Finish this match first"
		end
		local fine, rounds = Settings.round(gameId, payload.rounds)
		if not fine or not Settings.untimed(gameId, payload.untimed) then
			return nil, "Bad request"
		end
		-- The time limit is the host's to choose; it stays while the game does.
		local untimed = room.untimed
		if room.gameId ~= gameId then
			untimed = nil
		end
		if payload.untimed ~= nil and room.members[1].userId == player.UserId then
			untimed = payload.untimed == true or nil
		end
		if payload.rounds == nil and room.gameId == gameId then
			rounds = room.rounds
		end
		if room.random then
			rounds, untimed = nil, nil -- quick match always plays the usual length, timed
		end
		if room.gameId ~= gameId or room.rounds ~= rounds or room.untimed ~= untimed then
			room.gameId = gameId
			room.entry.gameId = gameId
			room.rounds = rounds
			room.untimed = untimed
			table.clear(room.rematch)
			register(room)
		end
		if room.phase == "after" then
			room.rematch[player.UserId] = true
			if room.rematch[room.members[1].userId] and room.rematch[room.members[2].userId] then
				startMatch(room)
				return nil
			end
		end
		Rooms.push(room)
		return nil
	end)

	Net.handle("Rematch", function(player)
		local room, err = mine(player)
		if not room then
			return nil, err
		end
		if room.lobby or room.phase ~= "after" then
			return nil, "There's nothing to rematch"
		end
		room.rematch[player.UserId] = true
		if room.rematch[room.members[1].userId] and room.rematch[room.members[2].userId] then
			startMatch(room)
		else
			Rooms.push(room)
		end
		return nil
	end)

	Net.handle("React", function(player, payload)
		local room, err = mine(player)
		if not room then
			return nil, err
		end
		if not Check.int(payload.emoji, 1, 12) then
			return nil, "Bad request"
		end
		if not Rooms.mayReact(player.UserId, payload.emoji) then
			return nil, "That message is in the Shop"
		end
		for _, member in room.members do
			local data = Profiles.data(member.userId)
			if member.userId ~= player.UserId and (not data or data.settings.quickMessages) then
				Net.push(member.userId, "react", { userId = player.UserId, emoji = payload.emoji })
			end
		end
		return nil
	end)

	Net.onAct(function(player, matchId, action)
		Matches.act(player.UserId, matchId, action)
	end)
end

function Rooms.start()
	task.spawn(sweep)
end

return Rooms
