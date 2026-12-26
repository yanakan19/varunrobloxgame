--!strict
-- Where the app goes next: the actions screens call, and what server pushes do.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Friends = require(script.Parent.Friends)
local Games = require(script.Parent.Games)
local Net = require(script.Parent.Net)
local Router = require(script.Parent.Router)
local Session = require(script.Parent.Session)
local Store = require(script.Parent.Store)

local Screens = script.Parent.Parent.Screens
local AllGames = require(Screens.AllGames)
local Banner = require(Screens.Banner)
local Boot = require(Screens.Boot)
local Common = require(Screens.Common)
local GamePage = require(Screens.GamePage)
local JoinCode = require(Screens.JoinCode)
local Lobby = require(Screens.Lobby)
local Match = require(Screens.Match)
local Profile = require(Screens.Profile)
local QuickMatch = require(Screens.QuickMatch)
local Room = require(Screens.Room)
local Search = require(Screens.Search)
local Sheets = require(Screens.Sheets)
local Shell = require(Screens.Shell)
local Toast = require(Screens.Toast)
local WhatsNew = require(Screens.WhatsNew)

local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Settings = require(game:GetService("ReplicatedStorage").Shared.Settings)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local MEET = 1.5 -- seconds the "match found" moment gets before the board covers it

local App = {}

-- Screens receive this table; typed loosely so they need not require it back.
local app: any = { versus = {} }

local shell: Shell.Shell
local match: Match.Controller? = nil
local room: Room.RoomScreen? = nil
local lobby: Lobby.LobbyScreen? = nil
local search: Search.Search? = nil
local searchSince = 0
local metAt = 0
local busy = false

-- Invites not answered yet, oldest first, and the one on screen.
type Pending = { invite: Types.Invite, at: number, later: boolean, seen: boolean }
type Shown = { entry: Pending, strip: boolean, close: () -> () }
local invites: { Pending } = {}
local shown: Shown? = nil
local answering = false
local asking: { id: string, sheet: Router.Screen }? = nil

function app.toast(text: string)
	Toast.show(app.overlay, text)
end

local function call(op: any, payload: any?): Types.Reply
	local reply = Net.call(op, payload)
	if not reply.ok then
		app.toast(reply.err or "That did not work. Try again.")
	end
	return reply
end

local function closePicker()
	local picker = Router.find("Quick")
	if picker then
		picker.close()
	end
end

local function inLobby(): boolean
	local current: Types.Room? = Store.get("room")
	return current ~= nil and current.lobby ~= nil
end

-- Invites -------------------------------------------------------------------
-- In a game it is a strip over the opponent's bar; anywhere else, the banner.

local showInvite: () -> ()

-- A game on screen that is not over yet.
local function playing(): Match.Controller?
	local current = match
	return if current and current.screen.alive and not current.over() then current else nil
end

local function joined(data: any)
	if data and data.room then
		app.onRoom(data.room)
	elseif data and data.moving then
		app.moving()
	end
end

local function hideInvite()
	local open = shown
	shown = nil
	if open then
		open.close()
		Router.keepClear(0)
	end
end

local function dropInvite(entry: Pending)
	local index = table.find(invites, entry)
	if index then
		table.remove(invites, index)
	end
	if shown and shown.entry == entry then
		hideInvite()
	end
end

-- `leave`: they have been told what it costs.
local function answer(entry: Pending, accept: boolean, leave: boolean)
	if not table.find(invites, entry) then
		return
	end
	answering = true
	dropInvite(entry)
	local old = match
	task.spawn(function()
		local reply = Net.call("InviteReply", { id = entry.invite.id, accept = accept, leave = leave })
		answering = false
		if not reply.ok then
			app.toast(reply.err or "That did not work. Try again.")
			-- A match began meanwhile: the invite is still there.
			if reply.err == "Finish your match first" then
				table.insert(invites, 1, entry)
			end
		elseif accept then
			-- Only now that it worked do we leave what we were in.
			if old and match == old then
				app.closeMatch()
			end
			joined(reply.data)
		end
		showInvite()
	end)
end

-- Says first what joining gives up, if anything.
local function acceptInvite(entry: Pending)
	local current: Types.Room? = Store.get("room")
	local party = current ~= nil and current.lobby ~= nil
	local game = playing()
	local title, line, yes
	if game and game.session.online then
		local them = game.session.players[3 - game.session.seat]
		title = "Leave the match?"
		line = `It counts as a loss, and {them.name} wins.`
		if party then
			line ..= " You leave your lobby too."
		end
		yes = "Leave and Join"
	elseif game then
		title = "End this game?"
		line = if party then "This game ends, and you leave your lobby." else "This game ends."
		yes = "End and Join"
	elseif party then
		title, line, yes = "Leave the lobby?", "You leave it for their invite.", "Leave Lobby"
	else
		answer(entry, true, false)
		return
	end
	local confirmed = false
	local sheet = Sheets.confirm(title, line, yes, "Stay", function()
		confirmed = true
		answer(entry, true, true)
	end)
	asking = { id = entry.invite.id, sheet = sheet }
	sheet.maid:add(function()
		-- Still unanswered: put it back where it was.
		task.defer(function()
			if not confirmed then
				showInvite()
			end
		end)
	end)
end

function showInvite()
	for i = #invites, 1, -1 do
		if os.clock() - invites[i].at >= Banner.LIFE then
			dropInvite(invites[i])
		end
	end
	local game = playing()
	local strip = game ~= nil
	local entry: Pending? = nil
	for _, each in invites do
		if not (strip and each.later) then
			entry = each
			break
		end
	end
	if shown and (shown.entry ~= entry or shown.strip ~= strip) then
		hideInvite()
	end
	if shown or not entry or answering or (asking and asking.sheet.alive) then
		return
	end
	local found: Pending = entry
	found.seen = true
	if game then
		local close = game.invite(found.invite, function()
			acceptInvite(found)
		end, function()
			found.later = true
			showInvite()
		end)
		shown = { entry = found, strip = true, close = close }
		return
	end
	local mine: Shown
	local banner = Banner.show(
		app.overlay,
		found.invite,
		Banner.LIFE - (os.clock() - found.at),
		function(accept: boolean)
			-- The banner has put itself away.
			if shown == mine then
				shown = nil
				Router.keepClear(0)
			end
			if accept then
				acceptInvite(found)
			else
				answer(found, false, false)
			end
		end
	)
	mine = { entry = found, strip = false, close = banner.close }
	shown = mine
	Router.keepClear(Banner.HEIGHT)
end

-- Gone before it was answered: the inviter left, the room filled or time ran out.
local function inviteClosed(id: string)
	for _, entry in table.clone(invites) do
		if entry.invite.id == id then
			dropInvite(entry)
			local open = asking
			if open and open.id == id and open.sheet.alive then
				open.sheet.close()
			end
			if entry.seen then
				task.delay(0.3, function()
					-- Not worth saying if we are in that room anyway.
					if app.roomCode() ~= entry.invite.code then
						app.toast(`{entry.invite.from.name}'s invite is no longer open.`)
					end
				end)
			end
		end
	end
	showInvite()
end

-- The game just ended: what was a strip, or put off, is shown properly.
function app.matchEnded()
	task.defer(showInvite)
end

-- Matches -------------------------------------------------------------------

function app.closeMatch()
	if shown and shown.strip then
		hideInvite() -- it lives on the match screen
	end
	local open = match
	match = nil
	if open then
		open.close()
	end
	task.defer(showInvite)
end

local function openMatch(session: any, warmup: string?)
	hideInvite()
	local opened: Match.Controller
	opened = Match.open(app, session, warmup)
	match = opened
	-- However it closes (Escape, a new screen), forget it.
	opened.screen.maid:add(function()
		if match == opened then
			match = nil
			task.defer(showInvite)
		end
	end)
	task.defer(showInvite)
end

function app.practice(gameId: string, warmup: string?)
	if not Games.has(gameId) then
		app.toast("This game is not available here.")
		return
	end
	Router.dismiss()
	local rounds = if Settings.practised[gameId] then GamePage.rounds(gameId) else nil
	openMatch(Session.solo(gameId, rounds, GamePage.untimed(gameId)), warmup)
end

-- `level` is ignored for games you practise instead.
function app.playCpu(gameId: string, level: Types.Level, warmup: string?)
	if Games.solo(gameId) then
		app.practice(gameId, warmup)
		return
	end
	if not Games.has(gameId) or not Games.hasCpu(gameId) then
		app.toast("The CPU cannot play that one yet.")
		return
	end
	Router.dismiss()
	openMatch(Session.cpu(gameId, level, GamePage.rounds(gameId), GamePage.untimed(gameId)), warmup)
end

function app.warmupKind(): string?
	return if match then match.warmup else nil
end

function app.react(index: number)
	task.spawn(Net.call, "React", { emoji = index })
end

local function onStart(start: Types.MatchStart)
	if not Games.has(start.gameId) then
		app.toast("This game is not available here.")
		return
	end
	if match and match.session.matchId == start.matchId then
		return
	end
	app.endSearch()
	closePicker()
	Router.dismiss()
	app.closeMatch()
	local session = Session.online(start) -- listens straight away
	-- Let the two cards meet first, if there is time before the match begins.
	local wait = math.min(MEET - (os.clock() - metAt), start.startedAt - workspace:GetServerTimeNow())
	if wait > 0 then
		task.wait(wait)
		if not Store.get("room") then
			session.destroy() -- left while the cards were meeting
			return
		end
	end
	openMatch(session, nil)
end

-- Rooms ---------------------------------------------------------------------

function app.roomCode(): string?
	local current: Types.Room? = Store.get("room")
	return if current then current.code else nil
end

local function closeRoom()
	local open = room
	room = nil
	if open then
		open.screen.close()
	end
	local party = lobby
	lobby = nil
	if party then
		local picking = Router.find("LobbyPicker")
		if picking then
			picking.close()
		end
		party.screen.close()
	end
end

local function showRoom(value: Types.Room)
	if value.lobby then
		if lobby and lobby.screen.alive then
			lobby.update(value)
		else
			closeRoom()
			lobby = Lobby.open(app, value)
		end
		return
	end
	if lobby then
		closeRoom()
	end
	if room and room.screen.alive then
		room.update(value)
	else
		room = Room.open(app, value)
	end
end

function app.onRoom(value: Types.Room?)
	local before: Types.Room? = Store.get("room")
	Store.set("room", value)
	local current = match
	if not value then
		closeRoom()
		if current then
			current.roomChanged(nil)
		end
		return
	end
	local party = value.lobby
	if not party and value.phase == "starting" and (not before or before.phase ~= "starting") then
		metAt = os.clock()
	end
	app.endSearch()
	closePicker()
	Router.dismissJoin()
	if party and current and current.screen.alive then
		if not current.session.online then
			-- A warm-up goes on while you are still alone.
			if #value.members > 1 or party.stage ~= "setup" then
				app.closeMatch()
			end
			showRoom(value)
			return
		end
		current.roomChanged(value)
		if lobby and lobby.screen.alive then
			lobby.update(value)
		end
		if party.stage ~= "game" then
			local last = party.results[#party.results]
			-- A moment to see the finished board first.
			local wait = if party.stage == "setup" or (last and last.how == "skipped") then 0 else 2
			task.delay(wait, function()
				local now: Types.Room? = Store.get("room")
				if match == current and now and now.lobby and now.lobby.stage ~= "game" then
					app.closeMatch()
					showRoom(now)
				end
			end)
		end
		return
	end
	if current and current.screen.alive then
		if not current.session.online then
			if value.phase ~= "starting" and current.warmup == "room" then
				showRoom(value)
				return
			end
			app.closeMatch()
		elseif current.over() and value.phase == "starting" then
			app.closeMatch()
		else
			current.roomChanged(value)
			if room and room.screen.alive then
				room.update(value)
			end
			return
		end
	end
	showRoom(value)
end

-- What was chosen for a game, as a room is asked for it.
local function roomChoice(gameId: string): { [string]: any }
	return { gameId = gameId, rounds = GamePage.rounds(gameId), untimed = GamePage.untimed(gameId) }
end

-- `after` runs once the room for it exists.
function app.playFriend(gameId: string, after: (() -> ())?)
	if inLobby() then
		app.confirmLeaveRoom(function()
			app.playFriend(gameId, after)
		end)
		return
	end
	if busy then
		return
	end
	busy = true
	Router.dismiss()
	task.spawn(function()
		if Store.get("room") then
			if call("RoomGame", roomChoice(gameId)).ok and after then
				after()
			end
		else
			local reply = call("RoomCreate", roomChoice(gameId))
			if reply.ok and reply.data then
				app.onRoom(reply.data)
				if after then
					after()
				end
			end
		end
		busy = false
	end)
end

function app.changeGame()
	Sheets.pick("Change game", function(gameId: string)
		task.spawn(function()
			call("RoomGame", { gameId = gameId })
			if match and match.over() then
				match.showResult()
			end
		end)
	end)
end

-- The lobby's choice of length. The usual one is sent as a number too, so it can
-- be chosen back.
function app.setRoomRounds(gameId: string, rounds: number)
	task.spawn(call, "RoomGame", { gameId = gameId, rounds = rounds })
end

function app.setRoomTime(gameId: string, untimed: boolean)
	task.spawn(call, "RoomGame", { gameId = gameId, untimed = untimed })
end

function app.rematch()
	task.spawn(call, "Rematch", {})
end

function app.roomInvite(userId: number)
	task.spawn(call, "RoomInvite", { userId = userId })
end

function app.leaveRoom()
	Router.dismiss()
	app.closeMatch()
	closeRoom()
	Store.set("room", nil)
	task.spawn(call, "RoomLeave", {})
end

function app.confirmLeaveRoom(after: (() -> ())?)
	local current: Types.Room? = Store.get("room")
	if current and current.lobby then
		Sheets.confirm(
			"Leave the lobby?",
			if current.lobby.stage == "game"
				then "This game counts as a loss."
				else "Its code will stop working for you.",
			"Leave Lobby",
			"Stay",
			function()
				app.leaveLobby(after)
			end
		)
	elseif current and (#current.members > 1 or #current.invites > 0) then
		Sheets.confirm("Leave this room?", "Its code will stop working for you.", "Leave", "Stay", function()
			app.leaveRoom()
			if after then
				after()
			end
		end)
	else
		app.leaveRoom()
		if after then
			after()
		end
	end
end

-- Leaves, and only then does what comes next, so the server sees it in that order.
function app.leaveLobby(after: (() -> ())?)
	Router.dismiss()
	app.closeMatch()
	closeRoom()
	Store.set("room", nil)
	task.spawn(function()
		call("RoomLeave", {})
		if after then
			after()
		end
	end)
end

function app.createLobby()
	if busy then
		return
	end
	busy = true
	Router.dismiss()
	task.spawn(function()
		local reply = call("LobbyCreate", {})
		if reply.ok and reply.data then
			app.onRoom(reply.data)
		end
		busy = false
	end)
end

function app.lobbyCall(op: any, payload: any?)
	call(op, payload)
end

local function home()
	if search then
		app.cancelQueue()
	end
	app.closeMatch()
	app.tab("Play")
end

function app.mainMenu()
	local online = match ~= nil and match.session.online
	if online then
		app.leaveRoom()
		home()
	elseif Store.get("room") then
		-- A warm-up: leaving also gives up the room, which may have someone waiting on it.
		app.confirmLeaveRoom(home)
	else
		home()
	end
end

-- A way to play was picked, from a game's sheet or after a match. What we were in
-- is only left now that there is somewhere else to go.
function app.play(
	how: "friend" | "find" | "cpu" | "practice",
	gameId: string,
	level: Types.Level?,
	after: (() -> ())?
)
	local warmup = app.warmupKind()
	local online = match ~= nil and match.session.online
	if inLobby() and (how == "friend" or how == "find") then
		app.confirmLeaveRoom(function()
			app.play(how, gameId, level, after)
		end)
		return
	end
	if how == "cpu" or how == "practice" then
		if online then
			app.leaveRoom()
		end
		if how == "cpu" then
			app.playCpu(gameId, level :: Types.Level, warmup)
		else
			app.practice(gameId, warmup)
		end
		return
	end
	if search then
		app.cancelQueue()
	end
	-- A friend can join the room you warmed up in; a stranger cannot.
	if online or (how == "find" and Store.get("room")) then
		app.leaveRoom()
	else
		app.closeMatch()
	end
	if how == "friend" then
		app.playFriend(gameId, after)
	else
		app.quickMatch({ gameId })
	end
end

function app.changeOpponent(gameId: string)
	Sheets.changeOpponent(app, gameId)
end

-- Asks `friend` into the room we are in; Roblox's own invite if they are not here.
local function sendInvite(friend: Friends.Friend?)
	local code = app.roomCode()
	if not code then
		return
	end
	if friend and friend.inGame then
		app.roomInvite(friend.userId)
	elseif not Friends.prompt(code, if friend then friend.userId else nil) then
		app.toast("Roblox invites are not available here. Share the code instead.")
	end
end

-- "Invite" in the change opponent popup.
function app.inviteTo(gameId: string, friend: Friends.Friend)
	app.play("friend", gameId, nil, function()
		sendInvite(friend)
	end)
end

-- Invite from the Friends tab: make a room first if there is none.
function app.inviteFriend(friend: Friends.Friend?)
	Sheets.pick("What do you want to play?", function(gameId: string)
		task.spawn(function()
			local reply = call("RoomCreate", { gameId = gameId })
			if reply.ok and reply.data then
				app.onRoom(reply.data)
				sendInvite(friend)
			end
		end)
	end)
end

function app.joinScreen()
	JoinCode.open(app)
end

-- Returns the text to show when it did not work. Yields.
function app.joinCode(code: string): string?
	local reply = Net.call("RoomJoin", { code = code })
	if not reply.ok then
		return reply.err
	end
	joined(reply.data)
	return nil
end

-- Shown while Roblox teleports us to the room's server.
function app.moving()
	Router.push("Moving", "none", function(screen)
		local column = Common.page(screen.frame, 420, 12, 180)
		Common.centered("Moving you over", 28, nil, { LayoutOrder = 1, Parent = column })
		Common.centered("Joining your friend's server.", 16, "quiet", { LayoutOrder = 2, Parent = column })
		screen.maid:add(task.delay(40, function()
			screen.close()
			app.toast("Could not move servers. Try the code again.")
		end))
	end)
end

-- Matchmaking ---------------------------------------------------------------

function app.searchSince(): number
	return searchSince
end

function app.endSearch()
	local open = search
	search = nil
	if open then
		open.screen.close()
	end
end

local function openSearch(gameIds: { string })
	searchSince = os.clock()
	search = Search.open(app, gameIds, searchSince)
end

function app.quickPicker()
	QuickMatch.open(app)
end

function app.quickMatch(gameIds: { string })
	if search then
		return
	end
	if inLobby() then
		app.confirmLeaveRoom(function()
			app.quickMatch(gameIds)
		end)
		return
	end
	Router.dismiss()
	openSearch(gameIds)
	local mine = search
	task.spawn(function()
		local reply = call("QueueJoin", { gameIds = gameIds })
		if not reply.ok and search == mine then
			app.endSearch()
		end
	end)
end

function app.cancelQueue()
	app.endSearch()
	task.spawn(call, "QueueLeave", {})
end

local function onQueue(data: any)
	if data.state == "idle" then
		app.endSearch()
		return
	end
	if not search then
		return
	end
	if data.state == "found" or data.state == "moving" then
		search.status(if data.state == "found" then "Found someone" else "Joining their server")
		if match and match.warmup == "queue" then
			app.closeMatch()
		end
	end
end

-- Everything else -----------------------------------------------------------

function app.openGame(gameId: string)
	GamePage.open(app, gameId)
end

function app.allGames(group: string?, sort: string?)
	AllGames.open(app, group, sort)
end

-- The star answers at once and goes back if the server says no.
function app.favourite(gameId: string, on: boolean)
	local function set(value: boolean)
		local profile: Types.Profile? = Store.get("profile")
		if not profile then
			return
		end
		local list = table.clone(profile.favourites or {})
		local at = table.find(list, gameId)
		if value and not at then
			table.insert(list, gameId)
		elseif not value and at then
			table.remove(list, at)
		else
			return
		end
		local updated = table.clone(profile)
		updated.favourites = list
		Store.set("profile", updated)
	end
	set(on)
	task.spawn(function()
		if not call("Favourite", { gameId = gameId, on = on }).ok then
			set(not on)
		end
	end)
end

function app.tab(name: string)
	Router.closeAll()
	shell.show(name)
end

function app.showProfile(userId: number, name: string?)
	if userId == Players.LocalPlayer.UserId then
		app.tab("Profile")
	else
		Profile.open(app, userId, name)
	end
end

local function applySettings(settings: Types.Settings)
	Sound.enabled = settings.sound
	Motion.less = settings.lessMovement == true
	Theme.set(settings.theme)
	Store.set("settings", settings)
end

-- The server's answer to switching a theme or style on: show it.
function app.applyShop(reply: any)
	Store.set("shop", reply)
	local settings: Types.Settings? = Store.get("settings")
	if settings and reply.theme then
		local updated = table.clone(settings)
		updated.theme = reply.theme
		applySettings(updated)
	end
end

function app.saveSettings(settings: Types.Settings)
	applySettings(settings)
	task.spawn(call, "Settings", settings)
end

local function listen()
	Net.on("counts", function(counts)
		Store.set("counts", counts)
	end)
	Net.on("room", function(data)
		app.onRoom(data.room)
	end)
	Net.on("start", onStart)
	Net.on("queue", onQueue)
	Net.on("invite", function(invite: Types.Invite)
		table.insert(invites, { invite = invite, at = os.clock(), later = false, seen = false })
		showInvite()
	end)
	Net.on("inviteClosed", function(data)
		inviteClosed(data.id)
	end)
	Net.on("shop", function(data)
		Store.set("shop", data)
		if data.progress then
			-- A reset or its undo: everything about progress is new.
			task.spawn(function()
				local reply = Net.call("Profile", { userId = Players.LocalPlayer.UserId })
				if reply.ok and reply.data then
					Store.set("profile", reply.data)
				end
			end)
		end
	end)
	Net.on("toast", function(data)
		app.toast(data.text)
	end)
	Net.on("react", function(data)
		if match and match.session.online then
			match.react(data.userId, data.emoji)
		elseif lobby and lobby.screen.alive then
			lobby.react(data.userId, data.emoji)
		end
	end)
	Net.on("opponentAway", function(data)
		if match and match.session.online then
			match.away(data.away, data["until"])
		end
	end)
end

local function keys()
	UserInputService.InputBegan:Connect(function(input: InputObject, taken: boolean)
		local key = input.KeyCode
		if key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB then
			Router.back()
		elseif
			(key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter)
			and not taken
			and not UserInputService:GetFocusedTextBox()
		then
			Router.enter()
		end
	end)
end

-- `root` holds the app; `overlay` sits above it for banners and toasts.
function App.start(root: Frame, overlay: Frame)
	app.overlay = overlay
	local boot = Boot.open(overlay)

	local function load()
		local reply = Net.call("Bootstrap", {})
		if not reply.ok or not reply.data then
			boot.fail(reply.err or "Could not load. Try again.", function()
				task.spawn(load)
			end)
			return
		end
		local data: Types.Bootstrap = reply.data
		applySettings(data.settings)
		Store.set("profile", data.profile)
		Store.set("shop", data.shop)
		Store.set("counts", data.counts)
		Store.set("popular", data.popular)
		local tabs = Kit.group({ Name = "Tabs", Parent = root })
		Router.start(root, tabs)
		shell = Shell.build(tabs, app)
		keys()
		-- Only now is there somewhere to draw what the server says. Anything it sent
		-- while we loaded (a link can drop you straight into a match) waits in the remote.
		listen()
		Net.start()
		boot.done()
		-- Never over a match, a room or an invite.
		WhatsNew.start(function()
			return match == nil
				and shown == nil
				and Store.get("room") == nil
				and Router.top() == nil
				and Router.sheetName() == nil
				and shell.current() == "Play"
		end)
		if data.room then
			app.onRoom(data.room)
		end
		if data.notice then
			app.toast(data.notice)
		end
	end
	load()
end

return App
