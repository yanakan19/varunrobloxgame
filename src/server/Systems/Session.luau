--!strict
-- A player's visit: joining, leaving, and the requests about themselves.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Counts = require(script.Parent.Counts)
local Games = require(script.Parent.Games)
local Invites = require(script.Parent.Invites)
local Leaderboards = require(script.Parent.Leaderboards)
local Matches = require(script.Parent.Matches)
local Matchmaking = require(script.Parent.Matchmaking)
local Net = require(script.Parent.Net)
local Popularity = require(script.Parent.Popularity)
local Profiles = require(script.Parent.Profiles)
local Records = require(script.Parent.Records)
local Rooms = require(script.Parent.Rooms)
local Shop = require(script.Parent.Shop)
local Travel = require(script.Parent.Travel)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Check = require(ReplicatedStorage.Shared.Check)
local Flairs = require(ReplicatedStorage.Shared.Flairs)
local ShopList = require(ReplicatedStorage.Shared.Shop)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Types = require(ReplicatedStorage.Shared.Types)

local PROFILE_WAIT = 8
local ARRIVAL_WAIT = 1
local CPU_MIN_SECONDS = 5
local CPU_GAP = 5
local BOARD_GAP = 60 -- seconds between leaving and joining the leaderboards again
local PUBLISH_SETTLES = 60
local boardChange: { [number]: thread } = {}
local boardChanged: { [number]: number } = {}
local MAX_VALUE = 100000 -- far above any real score
local MAX_FAVOURITES = 60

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
	Shop.join(player.UserId)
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
	Leaderboards.forget(userId)
	if not boardChange[userId] then
		boardChanged[userId] = nil
	end
	Rooms.disconnect(userId)
	Shop.forget(userId)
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
	-- Flair progress is worked out here, not saved.
	profile.flairStatus = Flairs.status(data, Games.ids())
	local reply: Types.Bootstrap = {
		profile = profile,
		settings = table.clone(data.settings),
		room = if room then Rooms.snapshot(room) else nil,
		counts = Counts.get(),
		shop = Shop.view(userId),
		popular = Popularity.order(),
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

-- Puts them on the leaderboards or takes them off, as their setting says. The first
-- change is immediate; flipping it back and forth costs one round of writes a minute.
local function showOnBoards(player: Player, data: Profiles.Data)
	local userId = player.UserId
	if boardChange[userId] then
		return -- the one that is waiting reads the setting when it runs
	end
	local wait = math.max(0, (boardChanged[userId] or -math.huge) + BOARD_GAP - os.clock())
	local function apply()
		boardChange[userId] = nil
		boardChanged[userId] = os.clock()
		if data.settings.leaderboards then
			Leaderboards.publish(userId, data)
		else
			Leaderboards.remove(userId, data)
		end
	end
	if wait <= 0 then
		apply()
	else
		boardChange[userId] = task.delay(wait, apply)
	end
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
	local allowed, rounds = Settings.round(gameId, payload.rounds)
	if rounds or payload.untimed then
		value = nil -- bests only count at the usual length, with the clock
	end
	if not fine or not allowed or not Settings.untimed(gameId, payload.untimed) then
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
	local allowed, rounds = Settings.round(gameId, payload.rounds)
	if rounds or payload.untimed then
		value = nil
	end
	if
		not info.solo
		or not fine
		or not allowed
		or not Settings.untimed(gameId, payload.untimed)
		or not Check.number(payload.seconds, CPU_MIN_SECONDS, 7200)
	then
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
		if userId == player.UserId then
			local data = Profiles.data(userId)
			profile.flairStatus = if data then Flairs.status(data, Games.ids()) else nil
		else
			profile.versus = Records.versus(player.UserId, userId)
		end
		return profile
	end)

	Net.handle("Settings", function(player, payload)
		local change = Settings.check(payload, function(gameId)
			return Catalog.byId[gameId] ~= nil
		end)
		if not change then
			return nil, "Bad request"
		end
		local userId = player.UserId
		local data = Profiles.data(userId)
		if not data then
			return nil, "Still joining. Try again."
		end
		local theme: any = change.theme
		if ShopList.isTheme(theme) and theme ~= data.settings.theme and not Shop.owns(userId, theme) then
			return nil, "That theme is in the Shop"
		end
		local shown = data.settings.leaderboards
		Profiles.changeSettings(userId, change)
		if Profiles.loaded(userId) and data.settings.leaderboards ~= shown then
			showOnBoards(player, data)
		end
		return nil
	end)

	Net.handle("Favourite", function(player, payload)
		local gameId: any, on = payload.gameId, payload.on
		if type(gameId) ~= "string" or not Catalog.byId[gameId] or type(on) ~= "boolean" then
			return nil, "Bad request"
		end
		local data = Profiles.data(player.UserId)
		if not data or not Profiles.loaded(player.UserId) then
			return nil, "Still joining. Try again."
		end
		local at = table.find(data.favourites, gameId)
		if on and not at then
			if #data.favourites >= MAX_FAVOURITES then
				return nil, "That's as many favourites as you can have"
			end
			table.insert(data.favourites, gameId)
		elseif not on and at then
			table.remove(data.favourites, at)
		end
		return { favourites = table.clone(data.favourites) }
	end)

	Net.handle("SetFlairs", function(player, payload)
		local userId = player.UserId
		local data = Profiles.data(userId)
		if not data or not Profiles.loaded(userId) then
			return nil, "Still joining. Try again."
		end
		local chosen = Flairs.choice(payload.flairs, Flairs.status(data, Games.ids()))
		if not chosen then
			return nil, "Bad request"
		end
		data.flairs = chosen
		Records.earn(data)
		Leaderboards.summary(userId, data)
		Rooms.refresh(userId)
		return { flairs = table.clone(chosen) }
	end)

	Profiles.onLoaded(function(userId, data)
		Shop.loaded(userId, data)
		Records.earn(data)
		if data.published then
			Leaderboards.summary(userId, data)
		else
			-- Once: what an older save already had.
			Leaderboards.publish(userId, data)
			-- Marked only once the writes have had time to go out, so a server that
			-- closes first leaves it for their next visit.
			task.delay(PUBLISH_SETTLES, function()
				if Profiles.data(userId) == data then
					data.published = true
				end
			end)
		end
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
	Leaderboards.flush()
	Popularity.flush()
end

return Session
