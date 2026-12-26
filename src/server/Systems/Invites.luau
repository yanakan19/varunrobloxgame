--!strict
-- Inviting someone who is already in the game, on this server or another.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Matches = require(script.Parent.Matches)
local Net = require(script.Parent.Net)
local Profiles = require(script.Parent.Profiles)
local Rooms = require(script.Parent.Rooms)
local Travel = require(script.Parent.Travel)
local Check = require(ReplicatedStorage.Shared.Check)
local Types = require(ReplicatedStorage.Shared.Types)

local EXPIRY = 120
local BUSY = "Finish your match first"
local MAX_OPEN = 5
local MAX_WAITING = 5 -- per person invited
local COOLDOWN = 10 -- between invites from one person to the same person

-- Sent from here, not yet answered.
type Sent = { id: string, code: string, from: number, to: number }
-- Waiting for someone on this server to answer.
type Received = {
	invite: Types.Invite,
	entry: Rooms.Entry,
	job: string?, -- the inviter's server, if not this one
	expires: number,
	shown: boolean,
}

local Invites = {}

local sent: { [string]: Sent } = {}
local received: { [number]: { [string]: Received } } = {}
local cooldowns: { [number]: { [number]: number } } = {}
local delivering = false

local function close(userId: number, id: string)
	local inbox = received[userId]
	local item = inbox and inbox[id]
	if not inbox or not item then
		return
	end
	inbox[id] = nil
	if not next(inbox) then
		received[userId] = nil
	end
	if item.shown then
		Net.push(userId, "inviteClosed", { id = id })
	end
end

-- Takes back an invite, wherever it went.
local function withdraw(item: Sent)
	sent[item.id] = nil
	if received[item.to] and received[item.to][item.id] then
		close(item.to, item.id)
	else
		Cloud.broadcast({ t = "inviteClosed", to = item.to, id = item.id })
	end
end

local function mark(item: Sent, status: Types.InviteStatus)
	local room = Rooms.get(item.code)
	if room then
		Rooms.setInvite(room, item.to, nil, status)
	end
end

-- The answer, on the inviter's server.
local function answered(id: string, status: string)
	local item = sent[id]
	if not item then
		return
	end
	sent[id] = nil
	if status == "declined" or status == "noanswer" then
		mark(item, status :: Types.InviteStatus)
	elseif status == "accepted" then
		-- On this server they are already in the room; elsewhere keep their place.
		local room = Rooms.get(item.code)
		if room and not Net.player(item.to) then
			local name = "Player"
			for _, invite in room.invites do
				if invite.userId == item.to then
					name = invite.name
				end
			end
			Rooms.hold(room, item.to, name)
		end
	end
end

local function reply(item: Received, status: string)
	if item.job then
		Cloud.send(item.job, { t = "inviteReply", id = item.invite.id, status = status })
	else
		answered(item.invite.id, status)
	end
end

-- Shows invites, to people in a match too, and drops stale ones.
local function deliver()
	if delivering then
		return
	end
	delivering = true
	task.spawn(function()
		while next(received) do
			for userId, inbox in table.clone(received) do
				for id, item in table.clone(inbox) do
					if os.clock() >= item.expires then
						close(userId, id)
						reply(item, "noanswer")
					elseif not item.shown then
						item.shown = true
						Net.push(userId, "invite", item.invite)
					end
				end
			end
			task.wait(0.5)
		end
		delivering = false
	end)
end

local function receive(userId: number, item: Received)
	local inbox = received[userId] or {}
	local waiting = 0
	for _ in inbox do
		waiting += 1
	end
	if waiting >= MAX_WAITING then
		reply(item, "noanswer")
		return
	end
	-- Who they let invite them. The room code still works for anyone.
	-- Until their choice has loaded, nobody.
	local data = Profiles.data(userId)
	local who = if data and Profiles.loaded(userId) then data.settings.invites else "nobody"
	local player = Net.player(userId)
	if who == "friends" and player then
		local ok, friend = Cloud.try("friend check", function()
			return player:IsFriendsWithAsync(item.invite.from.userId)
		end)
		if not ok or not friend then
			who = "nobody"
		end
	end
	if who == "nobody" or not Net.player(userId) then
		reply(item, if who == "nobody" then "declined" else "noanswer")
		return
	end
	-- The check may have taken a moment.
	inbox = received[userId] or {}
	inbox[item.invite.id] = item
	received[userId] = inbox
	deliver()
end

local function send(player: Player, userId: number): (any, string?)
	local me = player.UserId
	local room = Rooms.of(me)
	if not room then
		return nil, "Create a room first"
	end
	if room.phase ~= "waiting" or #room.members >= 2 then
		return nil, "Your room is full"
	end
	local open = 0
	for _, invite in room.invites do
		if invite.status == "invited" or invite.status == "joining" then
			if invite.userId == userId then
				return nil, "Already invited"
			end
			open += 1
		end
	end
	if open >= MAX_OPEN then
		return nil, "Wait for an answer first"
	end
	local times = cooldowns[me] or {}
	cooldowns[me] = times
	if times[userId] and os.clock() - times[userId] < COOLDOWN then
		return nil, "You just invited them"
	end
	times[userId] = os.clock()

	local target = Net.player(userId)
	local name = "Player"
	if target then
		name = target.DisplayName
	else
		-- Strangers can only be invited from the same server.
		local ok, friend = Cloud.try("friend check", function()
			return player:IsFriendsWithAsync(userId)
		end)
		if not ok or not friend then
			return nil, "You can only invite friends or people here"
		end
		local found, username = Cloud.try("name", function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		if found then
			name = username
		end
		if Rooms.of(me) ~= room or room.closed or #room.members >= 2 then
			return nil, "Your room changed"
		end
		target = Net.player(userId)
	end

	local invite: Types.Invite = {
		id = HttpService:GenerateGUID(false),
		from = Profiles.info(player),
		gameId = room.gameId,
		code = room.code,
		lobby = if room.lobby then true else nil,
	}
	local item = { id = invite.id, code = room.code, from = me, to = userId }
	sent[item.id] = item
	Rooms.setInvite(room, userId, name, "invited")
	if target then
		local entry = room.entry
		task.spawn(function()
			receive(userId, { invite = invite, entry = entry, expires = os.clock() + EXPIRY, shown = false })
		end)
	else
		Cloud.broadcast({
			t = "invite",
			to = userId,
			invite = invite,
			entry = room.entry,
			job = Cloud.jobId,
		})
	end
	task.delay(EXPIRY, function()
		if sent[item.id] == item then
			mark(item, "noanswer")
			withdraw(item)
		end
	end)
	return nil
end

-- Why the invite can no longer be taken up; nil if it can. Asked before anything
-- is given up for it. May yield.
local function gone(userId: number, item: Received): string?
	local code = item.invite.code
	local room = Rooms.get(code)
	if room then
		local noun = if room.lobby then "lobby" else "room"
		return if Rooms.full(room, userId) then `That {noun} is full` else nil
	end
	local entry, reachable = Rooms.lookup(code)
	if not entry and not reachable then
		entry = item.entry
	end
	if not entry or entry.closed then
		return "That invite has closed"
	end
	local inside = entry.members
	if entry.lobby and inside and #inside >= 2 and not table.find(inside, userId) then
		return "That lobby is full"
	end
	return nil
end

local function find(userId: number, id: string): Received?
	local inbox = received[userId]
	local item = inbox and inbox[id]
	return if item and os.clock() < item.expires then item else nil
end

-- `leave`: they were told what accepting costs, and may be taken out of a match.
local function answer(player: Player, id: string, accept: boolean, leave: boolean): (any, string?)
	local userId = player.UserId
	local item = find(userId, id)
	if not item then
		return nil, "That invite has expired"
	end
	if accept then
		if Matches.busy(userId) and not leave then
			return nil, BUSY
		end
		local why = gone(userId, item)
		-- The look up took a moment: a match may have begun.
		if Matches.busy(userId) and not leave then
			return nil, BUSY
		end
		if find(userId, id) ~= item then
			return nil, "That invite has expired"
		end
		if why then
			close(userId, id)
			reply(item, "noanswer")
			return nil, why
		end
	end
	close(userId, id)
	if not accept then
		reply(item, "declined")
		return { moving = false }
	end
	if Matches.busy(userId) then
		local mine = Rooms.of(userId)
		if mine and mine.lobby and not Rooms.get(item.invite.code) then
			-- Another server: this game is lost, the lobby is left once they go.
			Matches.forfeit(userId)
		else
			Rooms.leave(userId)
		end
	end
	local data, err = Travel.join(player, item.invite.code, item.entry)
	reply(item, if err then "noanswer" else "accepted")
	return data, err
end

function Invites.forget(userId: number)
	cooldowns[userId] = nil
	for id, item in table.clone(received[userId] or {}) do
		item.shown = false
		close(userId, id)
		reply(item, "noanswer")
	end
end

-- Nobody needs an invite to a room that is full or gone.
local function cancel(code: string)
	for _, item in table.clone(sent) do
		if item.code == code then
			withdraw(item)
		end
	end
end

function Invites.init()
	Net.handle("RoomInvite", function(player, payload)
		local userId: any = payload.userId
		if not Check.int(userId, -2 ^ 53, 2 ^ 53) or userId == 0 or userId == player.UserId then
			return nil, "Bad request"
		end
		return send(player, userId)
	end)

	Net.handle("InviteReply", function(player, payload)
		if
			not Check.text(payload.id, 64)
			or type(payload.accept) ~= "boolean"
			or (payload.leave ~= nil and type(payload.leave) ~= "boolean")
		then
			return nil, "Bad request"
		end
		return answer(player, payload.id, payload.accept, payload.leave == true)
	end)

	Cloud.on("invite", function(message)
		if Net.player(message.to) then
			receive(message.to, {
				invite = message.invite,
				entry = message.entry,
				job = message.job,
				expires = os.clock() + EXPIRY,
				shown = false,
			})
		end
	end)
	Cloud.on("inviteClosed", function(message)
		close(message.to, message.id)
	end)
	Cloud.on("inviteReply", function(message)
		answered(message.id, message.status)
	end)

	Rooms.onEntered(function(userId)
		local room = Rooms.of(userId)
		if room and #room.members == 2 then
			cancel(room.code)
		end
	end)
	Rooms.onClosed(function(room)
		cancel(room.code)
	end)
end

return Invites
