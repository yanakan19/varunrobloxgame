--!strict
-- Getting a player into a room that may be on another server.
--
-- Normally that is a teleport to the host's server. If that server is full or
-- cannot be joined by id (private or reserved), both players move to a new
-- reserved server and the room is re-formed there under the same code.
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local Cloud = require(script.Parent.Cloud)
local Matches = require(script.Parent.Matches)
local Net = require(script.Parent.Net)
local Rooms = require(script.Parent.Rooms)

local ATTEMPTS = 3
local GIVE_UP = 45 -- a teleport that neither happens nor reports failure
local LAUNCH_WAIT = 5
local CLOSED = "That room has closed"

type Trip = {
	code: string,
	entry: Rooms.Entry,
	hops: number, -- teleports already spent getting here
	tries: number,
	onFail: (() -> ())?,
}

local Travel = {}

local trips: { [Player]: Trip } = {}
local departing: { (userId: number) -> () } = {}

function Travel.onDepart(listener: (userId: number) -> ())
	table.insert(departing, listener)
end

local function fail(player: Player, trip: Trip, text: string)
	if trips[player] ~= trip then
		return
	end
	trips[player] = nil
	Net.toast(player.UserId, text)
	if trip.onFail then
		trip.onFail()
	end
end

local function teleport(player: Player, trip: Trip)
	local options = Instance.new("TeleportOptions")
	local access = trip.entry.access
	if access then
		options.ReservedServerId = access
	else
		options.ServerInstanceId = trip.entry.jobId
	end
	options:SetTeleportData({ code = trip.code, reserved = access ~= nil, hops = trip.hops + 1 })
	local ok = Cloud.retry("teleport", ATTEMPTS, function()
		if trips[player] == trip then
			TeleportService:TeleportAsync(game.PlaceId, { player }, options)
		end
		return nil
	end)
	if not ok then
		fail(player, trip, "Couldn't move you. Try again.")
	end
end

-- Moves this player, and tells the host's server to send the host after them.
local function reserve(player: Player, trip: Trip)
	local code = trip.code
	local current = Rooms.lookup(code) or trip.entry
	if current.access then
		trip.entry = current
	else
		local moved: Rooms.Entry = {
			jobId = "",
			hostId = current.hostId,
			gameId = current.gameId,
			reserved = true,
			access = HttpService:GenerateGUID(false),
			lobby = current.lobby,
			members = current.members,
		}
		Rooms.publish(code, moved)
		Cloud.send(current.jobId, { t = "move", code = code, access = moved.access })
		trip.entry = moved
	end
	teleport(player, trip)
end

local function go(player: Player, code: string, entry: Rooms.Entry, hops: number, onFail: (() -> ())?)
	if trips[player] then
		return
	end
	local trip: Trip = { code = code, entry = entry, hops = hops, tries = 0, onFail = onFail }
	trips[player] = trip
	for _, listener in departing do
		listener(player.UserId)
	end
	task.delay(GIVE_UP, fail, player, trip, "Couldn't move you. Try again.")
	task.spawn(function()
		if entry.private and not entry.access then
			reserve(player, trip)
		else
			if entry.jobId ~= "" then
				Cloud.send(
					entry.jobId,
					{ t = "joining", code = code, userId = player.UserId, name = player.DisplayName }
				)
			end
			teleport(player, trip)
		end
	end)
end

Travel.go = function(player: Player, code: string, entry: Rooms.Entry, onFail: (() -> ())?)
	go(player, code, entry, 0, onFail)
end

local function initFailed(player: Player, result: Enum.TeleportResult)
	local trip = trips[player]
	if not trip or result == Enum.TeleportResult.IsTeleporting then
		return
	end
	if result == Enum.TeleportResult.GameEnded or result == Enum.TeleportResult.GameNotFound then
		fail(player, trip, CLOSED)
	elseif
		not trip.entry.access
		and (result == Enum.TeleportResult.GameFull or result == Enum.TeleportResult.Unauthorized)
	then
		reserve(player, trip)
	else
		trip.tries += 1
		if trip.tries >= ATTEMPTS then
			fail(player, trip, "Couldn't move you. Try again.")
			return
		end
		task.wait(2 ^ trip.tries)
		if trips[player] == trip then
			teleport(player, trip)
		end
	end
end

type Arrival = { reserved: boolean, hops: number }

-- Joins by code. `hint` is used if the registry cannot be read.
function Travel.join(player: Player, code: string, hint: Rooms.Entry?, arrival: Arrival?): (any, string?)
	local userId = player.UserId
	if Matches.busy(userId) then
		return nil, "Finish your match first"
	end
	local room = Rooms.get(code)
	if not room then
		local entry, reachable = Rooms.lookup(code)
		entry = entry or hint
		if not entry then
			return nil, if reachable then "No room with that code" else "Can't reach other servers right now"
		end
		if entry.closed then
			return nil, "That lobby has closed"
		end
		local inside = entry.members
		if entry.lobby and inside and #inside >= 2 and not table.find(inside, userId) then
			return nil, "That lobby is full"
		end
		if not Net.player(userId) then
			return nil, CLOSED
		end
		-- The registry read took a moment; the room may be here by now.
		room = Rooms.get(code)
		if not room then
			-- The first of the two to land in the reserved server re-forms the room.
			if
				arrival
				and arrival.reserved
				and entry.reserved
				and Cloud.private
				and game.PrivateServerOwnerId == 0
			then
				room = Rooms.open(entry.gameId, entry.hostId, { code = code, entry = entry })
			elseif entry.jobId == Cloud.jobId or (entry.jobId == "" and not entry.access) then
				return nil, CLOSED
			else
				local hops = if arrival then arrival.hops else 0
				if hops >= 2 then
					return nil, "That room is full"
				end
				-- Still in their lobby if it fails; the push puts it back on screen.
				local mine = Rooms.of(userId)
				go(
					player,
					code,
					entry,
					hops,
					if mine and mine.lobby
						then function()
							local still = Rooms.of(userId)
							if still then
								Rooms.push(still)
							end
						end
						else nil
				)
				return { moving = true }
			end
		end
	end
	local target = room :: Rooms.Room
	local ok, err = Rooms.add(target, player)
	if not ok then
		return nil, err
	end
	return { room = Rooms.snapshot(target), moving = false }
end

-- The code and teleport details a player arrived with. All of it is untrusted.
local function joinData(player: Player): (unknown, Arrival?, boolean)
	local data = player:GetJoinData()
	local sent: any = data.TeleportData
	if type(sent) == "table" and sent.code ~= nil then
		local hops = if type(sent.hops) == "number" and sent.hops >= 0 then sent.hops else 1
		return sent.code, { reserved = sent.reserved == true, hops = hops }, true
	end
	local launch = data.LaunchData
	if type(launch) == "string" and launch ~= "" then
		if #launch > 200 then
			return nil, nil, true
		end
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, launch)
		return if ok and type(decoded) == "table" then decoded.code else nil, nil, true
	end
	return nil, nil, false
end

-- Follows whatever brought this player here. Returns text to show if it failed.
function Travel.arrive(player: Player): string?
	local deadline = os.clock() + LAUNCH_WAIT
	local code, arrival, found = joinData(player)
	-- Launch data can take a few seconds to show up.
	while not found and os.clock() < deadline do
		task.wait(0.25)
		if not Net.player(player.UserId) then
			return nil
		end
		code, arrival, found = joinData(player)
	end
	local tidy = Rooms.code(code)
	local room = Rooms.of(player.UserId)
	if not tidy or (room and room.code == tidy) or not Net.player(player.UserId) then
		return nil
	end
	local _, err = Travel.join(player, tidy, nil, arrival)
	return err
end

-- Gone while on the way to another room: they have left this lobby, not dropped.
function Travel.forget(player: Player)
	local trip = trips[player]
	trips[player] = nil
	local room = Rooms.of(player.UserId)
	if trip and room and room.lobby and room.code ~= trip.code then
		Rooms.leave(player.UserId)
	end
end

function Travel.init()
	Net.handle("RoomJoin", function(player, payload)
		local code = Rooms.code(payload.code)
		if not code then
			return nil, "Codes are 5 letters and numbers"
		end
		return Travel.join(player, code)
	end)

	Cloud.on("joining", function(message)
		local room = Rooms.get(message.code)
		if room then
			Rooms.hold(room, message.userId, message.name)
		end
	end)

	-- Our room is wanted but nobody can join this server: go to them instead.
	Cloud.on("move", function(message)
		local room = Rooms.get(message.code)
		if not room then
			return
		end
		local host = #room.members == 1 and room.phase == "waiting" and Net.player(room.members[1].userId)
		if not host then
			Rooms.publish(room.code, room.entry)
			return
		end
		room.moved = true
		local entry: Rooms.Entry = {
			jobId = "",
			hostId = room.hostId,
			gameId = room.gameId,
			reserved = true,
			access = message.access,
			lobby = room.entry.lobby,
			members = room.entry.members,
		}
		-- We know the newest choices; the mover only read what was last written.
		if entry.lobby then
			Rooms.publish(room.code, entry)
		end
		go(host, room.code, entry, 0, function()
			room.moved = false
			Rooms.publish(room.code, room.entry)
		end)
	end)
end

function Travel.start()
	TeleportService.TeleportInitFailed:Connect(initFailed)
end

return Travel
