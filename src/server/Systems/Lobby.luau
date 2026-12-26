--!strict
-- A lobby is a room with a mode: two people stay together and play one game or a mix
-- of games. The server decides everything; see docs/UI-PLAN.md section 13.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Games = require(script.Parent.Games)
local Matches = require(script.Parent.Matches)
local Net = require(script.Parent.Net)
local Profiles = require(script.Parent.Profiles)
local Rooms = require(script.Parent.Rooms)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Types = require(ReplicatedStorage.Shared.Types)

local IDLE = 10 * 60 -- alone, or waiting with nothing happening
local WARNING = 60
local SHOW_BOARD = 2 -- the finished board is seen before the countdown is
local COUNTDOWN = 10
local WRITE_EVERY = 5 -- seconds between writes of the choices to the code registry
local KEPT = 60 -- a lost player's place: 30 s for the game, then a little longer
local MOST = 10
local SURPRISE = 6

type State = {
	play: "one" | "mix",
	gameId: string,
	rounds: number?,
	untimed: boolean?,
	picks: { string },
	order: "shuffled" | "picked",
	length: "usual" | "short",
	rev: number, -- goes up with every change of games
	stage: "setup" | "game" | "between" | "final",
	ready: { [number]: boolean },
	skip: { [number]: boolean },
	queue: { string },
	at: number,
	results: { Types.LobbyGame },
	nextAt: number?,
	paused: boolean,
	ticket: number, -- only the newest countdown may start a game
	away: { [number]: number }, -- userId -> server time their place is given up
	note: Types.LobbyNote?,
	activity: number,
	aloneSince: number,
	warned: boolean,
	who: string?, -- host, members and code as last written
	what: string?, -- the choices as last written
	wroteAt: number,
	writing: boolean, -- a later write is waiting
}

local Lobby = {}

-- Made when first needed, so a server with no lobby draws nothing from it.
local made: Random? = nil
local function rng(): Random
	local mine = made or Random.new()
	made = mine
	return mine
end

local function state(room: Rooms.Room): State
	return room.lobby :: any
end

local function connected(room: Rooms.Room): number
	local count = 0
	for _, member in room.members do
		if Net.player(member.userId) then
			count += 1
		end
	end
	return count
end

local function memberOf(room: Rooms.Room, userId: number): Types.PlayerInfo?
	for _, member in room.members do
		if member.userId == userId then
			return member
		end
	end
	return nil
end

local function playing(room: Rooms.Room): boolean
	return room.match ~= nil and not room.match.done
end

local function base(gameId: string): string
	local info = Catalog.byId[gameId]
	return if info and info.variantOf then info.variantOf else gameId
end

local function config(lobby: State): Rooms.LobbyConfig
	return {
		play = lobby.play,
		gameId = lobby.gameId,
		rounds = lobby.rounds,
		untimed = lobby.untimed,
		picks = table.clone(lobby.picks),
		order = lobby.order,
		length = lobby.length,
	}
end

local function stir(lobby: State)
	lobby.activity = os.clock()
	lobby.warned = false
end

-- The game the room is showing: the one on, or coming.
local function current(lobby: State): string
	if lobby.stage ~= "setup" and lobby.queue[lobby.at] then
		return lobby.queue[lobby.at]
	end
	return if lobby.play == "mix" then lobby.picks[1] or lobby.gameId else lobby.gameId
end

local function choices(room: Rooms.Room): string
	local lobby = state(room)
	return `{room.entry.gameId} {lobby.play} {lobby.gameId} {lobby.rounds} {lobby.untimed} {table.concat(
		lobby.picks,
		","
	)} {lobby.order} {lobby.length}`
end

-- Keeps what is published under the code up to date. Who is in it, the host and the
-- code go at once; choices at most every few seconds, always ending with the newest.
local function write(room: Rooms.Room)
	local lobby = state(room)
	if room.closed then
		return
	end
	local who = `{room.code} {room.hostId} {table.concat(room.entry.members or {}, ",")}`
	local what = choices(room)
	if who == lobby.who then
		if what == lobby.what or lobby.writing then
			return
		end
		local wait = lobby.wroteAt + WRITE_EVERY - os.clock()
		if wait > 0 then
			lobby.writing = true
			task.delay(wait, function()
				lobby.writing = false
				write(room)
			end)
			return
		end
	end
	lobby.who, lobby.what, lobby.wroteAt = who, what, os.clock()
	Rooms.register(room)
end

-- Tells both, and the registry.
local function publish(room: Rooms.Room)
	if room.closed then
		return
	end
	local lobby = state(room)
	room.gameId = current(lobby)
	local ids = {}
	for _, member in room.members do
		table.insert(ids, member.userId)
	end
	local entry = room.entry
	entry.gameId, entry.hostId = room.gameId, room.hostId
	entry.members, entry.lobby = ids, config(lobby)
	write(room)
	Rooms.push(room)
	Rooms.changed()
end

-- Back to choosing games, with the score gone.
local function reset(room: Rooms.Room)
	local lobby = state(room)
	lobby.stage = "setup"
	lobby.queue, lobby.results, lobby.at = {}, {}, 1
	lobby.nextAt, lobby.paused = nil, false
	lobby.ticket += 1
	table.clear(lobby.ready)
	table.clear(lobby.skip)
	room.phase = "waiting"
	room.startsAt = nil
	stir(lobby)
end

local function roundsFor(lobby: State, gameId: string): number?
	if lobby.play == "one" and lobby.rounds then
		return lobby.rounds
	end
	local game = Settings.rounds[gameId]
	if lobby.length == "short" and game then
		local _, rounds = Settings.round(gameId, game.choices[1])
		return rounds
	end
	return nil
end

local finished: (Rooms.Room, Matches.Match, Types.Result) -> ()

local function startGame(room: Rooms.Room)
	local lobby = state(room)
	lobby.nextAt, lobby.paused = nil, false
	lobby.ticket += 1
	table.clear(lobby.ready)
	table.clear(lobby.skip)
	if room.closed or playing(room) then
		return
	end
	-- Someone is not here: it waits for them to press Ready.
	if #room.members ~= 2 or connected(room) ~= 2 then
		publish(room)
		return
	end
	for _, member in room.members do
		member.level = Profiles.level(member.userId)
		local data = Profiles.data(member.userId)
		member.flairs = if data then table.clone(data.flairs) else member.flairs
	end
	local first = room.nextFirst or rng():NextInteger(1, 2)
	room.nextFirst = 3 - first
	lobby.stage = "game"
	lobby.note = nil
	local gameId = lobby.queue[lobby.at]

	local match: Matches.Match
	match = Matches.start(gameId, table.clone(room.members), first, function(result)
		finished(room, match, result)
	end, roundsFor(lobby, gameId), lobby.untimed and Settings.untimable[gameId])
	room.match = match
	room.phase = "starting"
	room.startsAt = match.startedAt
	publish(room)
	Matches.begin(match)
	task.delay(match.startedAt - workspace:GetServerTimeNow(), function()
		if room.match == match and not match.done and room.phase == "starting" then
			room.phase = "playing"
			room.startsAt = nil
			Rooms.push(room)
		end
	end)
end

local function countdown(room: Rooms.Room)
	local lobby = state(room)
	lobby.ticket += 1
	local ticket = lobby.ticket
	lobby.nextAt = workspace:GetServerTimeNow() + SHOW_BOARD + COUNTDOWN
	task.delay(SHOW_BOARD + COUNTDOWN, function()
		if not room.closed and lobby.ticket == ticket and lobby.stage == "between" then
			startGame(room)
		end
	end)
end

-- One game of the run is over; `wait` holds the next one until both are Ready.
local function advance(room: Rooms.Room, game: Types.LobbyGame)
	local lobby = state(room)
	table.insert(lobby.results, game)
	room.match = nil
	room.startsAt = nil
	room.phase = "after"
	table.clear(lobby.ready)
	table.clear(lobby.skip)
	stir(lobby)
	if connected(room) == 0 then
		Rooms.close(room)
		return
	end
	if lobby.at >= #lobby.queue then
		lobby.stage = "final"
	else
		lobby.at += 1
		lobby.stage = "between"
		if (game.how == "played" or game.how == "skipped") and next(lobby.away) == nil then
			countdown(room)
		end
	end
	publish(room)
end

function finished(room: Rooms.Room, match: Matches.Match, result: Types.Result)
	if room.closed or room.match ~= match then
		return
	end
	local winner, how = 0, "played"
	if result.winner ~= 0 then
		winner = match.players[result.winner].userId
		local loser = match.players[3 - result.winner].userId
		if result.reason == "timeout" then
			how = "timeout"
		elseif result.reason == "left" then
			how = if state(room).away[loser] then "lost" else "forfeit"
		end
	end
	advance(room, { gameId = match.gameId, winner = winner, how = how :: any })
end

local function shuffled(list: { string }): { string }
	local out = table.clone(list)
	for i = #out, 2, -1 do
		local j = rng():NextInteger(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

local function run(room: Rooms.Room, games: { string })
	local lobby = state(room)
	lobby.queue, lobby.at, lobby.results = games, 1, {}
	startGame(room)
end

local function remember(userId: number, lobby: State)
	if lobby.play == "mix" and #lobby.picks >= 2 then
		Profiles.changeSettings(userId, { mix = table.clone(lobby.picks) })
	end
end

local function bothReady(room: Rooms.Room)
	local lobby = state(room)
	if #room.members ~= 2 then
		return
	end
	for _, member in room.members do
		if not lobby.ready[member.userId] then
			return
		end
	end
	if lobby.stage == "setup" then
		remember(room.hostId, lobby)
		if lobby.play == "one" then
			run(room, { lobby.gameId })
		else
			run(room, if lobby.order == "shuffled" then shuffled(lobby.picks) else table.clone(lobby.picks))
		end
	elseif lobby.stage == "between" then
		startGame(room)
	elseif lobby.stage == "final" then
		-- The same games in a new order.
		local games = shuffled(lobby.queue)
		if #games > 1 and table.concat(games) == table.concat(lobby.queue) then
			table.insert(games, table.remove(games, 1) :: string)
		end
		run(room, games)
	end
end

-- Someone goes for good: their game is lost, the other stays and is host.
local function depart(room: Rooms.Room, userId: number, why: "left" | "lost" | "removed")
	local lobby = state(room)
	local member = memberOf(room, userId)
	if not member then
		return
	end
	local midGame = playing(room)
	if midGame then
		-- The mix is over: the end of this match must not move it on.
		room.match = nil
		Matches.forfeit(userId)
	end
	Rooms.remove(room, userId)
	lobby.away[userId] = nil
	if connected(room) == 0 then
		Rooms.close(room)
		return
	end
	local last = lobby.results[#lobby.results]
	-- A game given up just before still says why they are gone.
	local lost = why == "lost" or (last ~= nil and last.how == "lost" and last.winner ~= userId)
	room.hostId = room.members[1].userId
	room.nextFirst = nil
	lobby.aloneSince = os.clock()
	reset(room)
	lobby.note = if why == "removed"
		then nil
		else { kind = if lost then "lost" else "left", name = member.name, midGame = midGame }
	publish(room)
end

-- What Rooms asks of a lobby ------------------------------------------------

local hooks: Rooms.LobbyHooks = {} :: any

function hooks.new(room, from)
	local lobby: State = {
		play = from.play,
		gameId = from.gameId,
		rounds = from.rounds,
		untimed = from.untimed,
		picks = table.clone(from.picks),
		order = from.order,
		length = from.length,
		rev = 1,
		stage = "setup",
		ready = {},
		skip = {},
		queue = {},
		at = 1,
		results = {},
		paused = false,
		ticket = 0,
		away = {},
		activity = os.clock(),
		aloneSince = os.clock(),
		warned = false,
		wroteAt = -math.huge,
		writing = false,
	}
	room.lobby = lobby
end

function hooks.snapshot(room): Types.Lobby
	local lobby = state(room)
	local function ids(set: { [number]: boolean }): { number }
		local out = {}
		for userId in set do
			table.insert(out, userId)
		end
		return out
	end
	local away = {}
	for userId, untilTime in lobby.away do
		-- The 30 seconds they have to save the game.
		table.insert(away, { userId = userId, ["until"] = untilTime - KEPT + 30 })
	end
	return {
		hostId = room.hostId,
		play = lobby.play,
		gameId = lobby.gameId,
		rounds = lobby.rounds,
		untimed = lobby.untimed,
		picks = table.clone(lobby.picks),
		order = lobby.order,
		length = lobby.length,
		rev = lobby.rev,
		stage = lobby.stage,
		ready = ids(lobby.ready),
		skip = ids(lobby.skip),
		queue = table.clone(lobby.queue),
		at = lobby.at,
		results = table.clone(lobby.results),
		nextAt = lobby.nextAt,
		paused = lobby.paused,
		away = away,
		note = lobby.note,
	}
end

function hooks.entered(room, userId)
	local lobby = state(room)
	lobby.note = nil
	stir(lobby)
	-- They arrived in a new server before the host did.
	if userId ~= room.hostId and not memberOf(room, room.hostId) then
		Rooms.hold(room, room.hostId, "Your friend")
	end
	publish(room)
end

function hooks.leave(room, userId)
	depart(room, userId, "left")
end

function hooks.disconnect(room, userId)
	local lobby = state(room)
	local untilTime = workspace:GetServerTimeNow() + KEPT
	lobby.away[userId] = untilTime
	lobby.ready[userId] = nil
	table.clear(lobby.skip)
	if lobby.stage == "between" then
		lobby.nextAt = nil
		lobby.ticket += 1
	end
	if Matches.busy(userId) then
		Matches.disconnect(userId)
	elseif connected(room) == 0 then
		Rooms.close(room)
		return
	end
	task.delay(KEPT, function()
		if not room.closed and lobby.away[userId] == untilTime then
			depart(room, userId, "lost")
		end
	end)
	publish(room)
end

function hooks.reconnect(room, userId)
	local lobby = state(room)
	if lobby.away[userId] then
		lobby.away[userId] = nil
		stir(lobby)
		publish(room)
	end
end

function hooks.holdExpired(room, userId)
	if userId == room.hostId and room.members[1] then
		room.hostId = room.members[1].userId
		publish(room)
	end
end

function hooks.sweep(room)
	local lobby = state(room)
	if lobby.stage == "game" or lobby.nextAt then
		lobby.activity = os.clock()
		return
	end
	local since = if #room.members < 2 then lobby.aloneSince else lobby.activity
	local idle = os.clock() - since
	if idle >= IDLE then
		for _, member in room.members do
			Net.toast(member.userId, "Your lobby closed after waiting too long")
		end
		Rooms.close(room)
	elseif idle >= IDLE - WARNING and not lobby.warned then
		lobby.warned = true
		for _, member in room.members do
			Net.toast(member.userId, "Your lobby closes in a minute")
		end
	end
end

-- Ops -----------------------------------------------------------------------

local function mine(player: Player): (Rooms.Room?, string?)
	local room = Rooms.of(player.UserId)
	if not room or not room.lobby then
		return nil, "You're not in a lobby"
	end
	return room, nil
end

local function hosted(player: Player): (Rooms.Room?, string?)
	local room, err = mine(player)
	if room and room.hostId ~= player.UserId then
		return nil, "Only the host can do that"
	end
	return room, err
end

local function listed(): { string }
	local out = {}
	for _, id in Games.ids() do
		local info = Catalog.byId[id]
		if info and not info.variantOf then
			table.insert(out, id)
		end
	end
	return out
end

local function surprise(): { string }
	local all = shuffled(listed())
	while #all > SURPRISE do
		table.remove(all)
	end
	return all
end

-- A list of games a client sent: real ones, each game once, at most ten.
local function picks(value: any): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local count = 0
	for _ in value do
		count += 1
	end
	if count > MOST or count ~= #value then
		return nil
	end
	local out, seen = {}, {}
	for _, id in value do
		if type(id) ~= "string" or not Games.rules(id) or seen[base(id)] then
			return nil
		end
		seen[base(id)] = true
		table.insert(out, id)
	end
	return out
end

local function change(room: Rooms.Room)
	local lobby = state(room)
	lobby.rev += 1
	table.clear(lobby.ready)
	lobby.note = nil
	stir(lobby)
	remember(room.hostId, lobby)
	publish(room)
end

local function create(player: Player): (any, string?)
	local userId = player.UserId
	if Matches.busy(userId) then
		return nil, "Finish your match first"
	end
	Rooms.leave(userId)
	local data = Profiles.data(userId)
	local last: { string } = {}
	for _, id in (data and data.settings.mix) or {} do
		if Games.rules(id) and #last < MOST then
			table.insert(last, id)
		end
	end
	if #last < 2 then
		last = surprise()
	end
	local room = Rooms.open(last[1], userId, {
		lobby = { play = "mix", gameId = last[1], picks = last, order = "shuffled", length = "usual" },
	})
	local ok, err = Rooms.add(room, player)
	if not ok then
		return nil, err
	end
	return Rooms.snapshot(room)
end

local function set(player: Player, payload: any): (any, string?)
	local room, err = hosted(player)
	if not room then
		return nil, err
	end
	local lobby = state(room)
	if lobby.stage ~= "setup" then
		return nil, "Finish this mix first"
	end
	local play: any, order: any, length: any = payload.play, payload.order, payload.length
	local gameId: any = payload.gameId
	local untimed: any = payload.untimed
	local list: { string }? = nil
	if
		(play ~= nil and play ~= "one" and play ~= "mix")
		or (order ~= nil and order ~= "shuffled" and order ~= "picked")
		or (length ~= nil and length ~= "usual" and length ~= "short")
		or (untimed ~= nil and type(untimed) ~= "boolean")
	then
		return nil, "Bad request"
	end
	if payload.picks ~= nil then
		list = picks(payload.picks)
		if not list then
			return nil, "Pick 2 to 10 different games"
		end
	end
	if gameId ~= nil and (type(gameId) ~= "string" or not Games.rules(gameId)) then
		return nil, "That game isn't ready yet"
	end
	local game = gameId or lobby.gameId
	local rounds = if game == lobby.gameId then lobby.rounds else nil
	if payload.rounds ~= nil then
		local fine, value = Settings.round(game, payload.rounds)
		if not fine then
			return nil, "Bad request"
		end
		rounds = value
	end
	lobby.gameId, lobby.rounds = game, rounds
	if untimed ~= nil then
		lobby.untimed = untimed or nil
	end
	lobby.play = play or lobby.play
	lobby.order = order or lobby.order
	-- A length picked for the mix replaces the rounds picked for one game.
	if length then
		lobby.length = length
		lobby.rounds = nil
	end
	lobby.picks = list or lobby.picks
	change(room)
	return nil
end

local function ready(player: Player, payload: any): (any, string?)
	local room, err = mine(player)
	if not room then
		return nil, err
	end
	local lobby = state(room)
	if type(payload.on) ~= "boolean" then
		return nil, "Bad request"
	end
	-- The game has begun under their thumb: nothing to say.
	if lobby.stage == "game" then
		return nil
	end
	if payload.on then
		if #room.members < 2 then
			return nil, "Wait for your friend"
		end
		if lobby.stage == "setup" then
			if payload.rev ~= nil and payload.rev ~= lobby.rev then
				return nil, "The games changed. Look again."
			end
			if lobby.play == "mix" and #lobby.picks < 2 then
				return nil, "Pick at least 2 games"
			end
		end
	end
	lobby.ready[player.UserId] = payload.on or nil
	lobby.note = nil
	stir(lobby)
	publish(room)
	bothReady(room)
	return nil
end

function Lobby.init()
	Rooms.lobby = hooks

	Net.handle("LobbyCreate", create)
	Net.handle("LobbySet", set)
	Net.handle("LobbyReady", ready)

	Net.handle("LobbySurprise", function(player)
		local room, err = hosted(player)
		if not room then
			return nil, err
		end
		local lobby = state(room)
		if lobby.stage ~= "setup" then
			return nil, "Finish this mix first"
		end
		lobby.play, lobby.picks = "mix", surprise()
		change(room)
		return nil
	end)

	Net.handle("LobbyPause", function(player)
		local room, err = mine(player)
		if not room then
			return nil, err
		end
		local lobby = state(room)
		if lobby.stage == "between" then
			lobby.paused, lobby.nextAt = true, nil
			lobby.ticket += 1
			table.clear(lobby.ready)
			stir(lobby)
			publish(room)
		end
		return nil
	end)

	Net.handle("LobbyEnd", function(player)
		local room, err = hosted(player)
		if not room then
			return nil, err
		end
		local lobby = state(room)
		if lobby.stage == "between" then
			lobby.stage, lobby.nextAt, lobby.paused = "final", nil, false
			lobby.ticket += 1
			table.clear(lobby.ready)
			stir(lobby)
			publish(room)
		end
		return nil
	end)

	Net.handle("LobbyChoose", function(player)
		local room, err = mine(player)
		if not room then
			return nil, err
		end
		if state(room).stage == "final" then
			reset(room)
			publish(room)
		end
		return nil
	end)

	Net.handle("LobbyKick", function(player)
		local room, err = hosted(player)
		if not room then
			return nil, err
		end
		if state(room).stage == "game" then
			return nil, "Wait until this game is over"
		end
		for _, member in table.clone(room.members) do
			if member.userId ~= player.UserId then
				Net.toast(member.userId, "The host removed you from the lobby")
				depart(room, member.userId, "removed")
				Rooms.recode(room)
				publish(room)
			end
		end
		return nil
	end)

	-- Leave Game: this one is lost, the lobby goes on.
	Net.handle("LobbyForfeit", function(player)
		local room, err = mine(player)
		if not room then
			return nil, err
		end
		if playing(room) then
			Matches.forfeit(player.UserId)
		end
		return nil
	end)

	Net.handle("LobbySkip", function(player, payload)
		local room, err = mine(player)
		if not room then
			return nil, err
		end
		if type(payload.on) ~= "boolean" then
			return nil, "Bad request"
		end
		local lobby = state(room)
		local match = room.match
		if not match or match.done then
			return nil
		end
		lobby.skip[player.UserId] = payload.on or nil
		local all = #room.members == 2
		for _, member in room.members do
			all = all and lobby.skip[member.userId] == true
		end
		if all then
			Matches.cancel(player.UserId)
			advance(room, { gameId = match.gameId, winner = 0, how = "skipped" })
		else
			Rooms.push(room)
		end
		return nil
	end)
end

return Lobby
