--!strict
-- A player's visit: joining, leaving, and the requests about themselves.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Counts = require(script.Parent.Counts)
local Games = require(script.Parent.Games)
local Invites = require(script.Parent.Invites)
local Matches = require(script.Parent.Matches)
local Matchmaking = require(script.Parent.Matchmaking)
local Net = require(script.Parent.Net)
local Profiles = require(script.Parent.Profiles)
local Records = require(script.Parent.Records)
local Rooms = require(script.Parent.Rooms)
local Travel = require(script.Parent.Travel)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Check = require(ReplicatedStorage.Shared.Check)
local Types = require(ReplicatedStorage.Shared.Types)

local PROFILE_WAIT = 8
local ARRIVAL_WAIT = 1
local CPU_MIN_SECONDS = 5
local CPU_GAP = 5
local MAX_VALUE = 100000 -- far above any real score

type Visit = {
	arrived: boolean,
	joinedAt: number,
	notice: string?,
	ready: boolean,
	cpuAt: number?,
	practiceAt: number?,
}

local Session = {}

local visits: { [Player]: Visit } = {}

local function added(player: Player)
	if visits[player] then
		return
	end
	local visit: Visit = { arrived = false, joinedAt = os.clock(), ready = false }
	visits[player] = visit
	Profiles.add(player)
	Rooms.reconnect(player.UserId)
	task.spawn(function()
		local notice = Travel.arrive(player)
		visit.arrived = true
		if notice and visit.ready then
			Net.toast(player.UserId, notice)
		else
			visit.notice = notice
		end
	end)
end

local function removing(player: Player)
	local userId = player.UserId
	Net.forget(player)
	visits[player] = nil
	Travel.forget(player)
	Matchmaking.leave(userId)
	Invites.forget(userId)
	Rooms.disconnect(userId)
	Profiles.release(userId)
end

local function bootstrap(player: Player): (any, string?)
	local visit = visits[player]
	if not visit then
		return nil, "Still joining. Try again."
	end
	local userId = player.UserId
	Profiles.wait(userId, PROFILE_WAIT)
	while not visit.arrived and os.clock() - visit.joinedAt < ARRIVAL_WAIT do
		task.wait(0.1)
	end
	local data = Profiles.data(userId)
	local profile = Profiles.view(userId, true)
	if not data or not profile then
		return nil, "Still joining. Try again."
	end
	local room = Rooms.of(userId)
	local reply: Types.Bootstrap = {
		profile = profile,
		settings = table.clone(data.settings),
		room = if room then Rooms.snapshot(room) else nil,
		counts = Counts.get(),
		notice = visit.notice,
	}
	visit.notice = nil
	visit.ready = true
	-- After the reply, so the client is listening.
	if Matches.busy(userId) then
		task.delay(0.2, Matches.resume, userId)
	end
	return reply
end

-- The number a client says it earned, or false if it could not be real.
local function reported(gameId: string, value: any): (boolean, number?)
	local info = Catalog.byId[gameId]
	if value == nil or not info or not info.best then
		return true, nil
	end
	-- You cannot solve something in no guesses, or finish a course in no strokes.
	if not Check.number(value, if info.best == "low" then 1 else 0, MAX_VALUE) then
		return false, nil
	end
	return true, value
end

local function cpuResult(player: Player, payload: any): (any, string?)
	local visit = visits[player]
	local gameId, level, outcome = payload.gameId, payload.level, payload.outcome
	local score: any = payload.score
	if
		not visit
		or not Games.rules(gameId)
		or (level ~= "easy" and level ~= "medium" and level ~= "hard")
		or (outcome ~= "win" and outcome ~= "loss" and outcome ~= "draw")
		or not Check.number(payload.seconds, CPU_MIN_SECONDS, 7200)
	then
		return nil, "That game didn't count"
	end
	local clean: { number }? = nil
	if score ~= nil then
		if type(score) ~= "table" then
			return nil, "That game didn't count"
		end
		local list: { number } = {}
		for index, value in score do
			if not Check.int(index, 1, 2) or not Check.number(value, -1e9, 1e9) then
				return nil, "That game didn't count"
			end
			list[index] = value
		end
		if list[1] == nil then
			list = {}
		end
		clean = if #list > 0 then list else nil
	end
	local fine, value = reported(gameId, payload.value)
	if not fine then
		return nil, "That game didn't count"
	end
	if visit.cpuAt and os.clock() - visit.cpuAt < CPU_GAP then
		return nil, "That game didn't count"
	end
	visit.cpuAt = os.clock()
	local xp, best = Records.cpu(player.UserId, gameId, level, outcome, clean, value)
	return { xp = xp, best = best }
end

local function practiceResult(player: Player, payload: any): (any, string?)
	local visit = visits[player]
	local gameId: any = payload.gameId
	if not visit or not Games.rules(gameId) then
		return nil, "That game didn't count"
	end
	local info = Catalog.byId[gameId]
	local fine, value = reported(gameId, payload.value)
	if not info.solo or not fine or not Check.number(payload.seconds, CPU_MIN_SECONDS, 7200) then
		return nil, "That game didn't count"
	end
	if visit.practiceAt and os.clock() - visit.practiceAt < CPU_GAP then
		return nil, "That game didn't count"
	end
	visit.practiceAt = os.clock()
	local xp, best = Records.practice(player.UserId, gameId, value)
	return { xp = xp, best = best }
end

function Session.init()
	Net.handle("Bootstrap", bootstrap)
	Net.handle("CpuResult", cpuResult)
	Net.handle("PracticeResult", practiceResult)

	Net.handle("Profile", function(player, payload)
		local userId: any = payload.userId
		if not Check.int(userId, -2 ^ 53, 2 ^ 53) or userId == 0 then
			return nil, "Bad request"
		end
		local profile = Profiles.view(userId, userId == player.UserId)
		if not profile then
			return nil, "No profile to show yet"
		end
		if userId ~= player.UserId then
			profile.versus = Records.versus(player.UserId, userId)
		end
		return profile
	end)

	Net.handle("Settings", function(player, payload)
		local theme, sound, haptics = payload.theme, payload.sound, payload.haptics
		if
			(theme ~= "light" and theme ~= "dark")
			or type(sound) ~= "boolean"
			or type(haptics) ~= "boolean"
		then
			return nil, "Bad request"
		end
		Profiles.setSettings(player.UserId, { theme = theme, sound = sound, haptics = haptics })
		return nil
	end)
end

function Session.start()
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(removing)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
end

function Session.shutdown()
	Matches.freeze()
	Matchmaking.shutdown()
	Rooms.shutdown()
	Counts.shutdown()
	Records.flush(20)
end

return Session
