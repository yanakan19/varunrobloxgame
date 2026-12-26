--!strict
-- One match as the match screen sees it, whether the server runs it or this device does.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bests = require(script.Parent.Bests)
local Games = require(script.Parent.Games)
local Net = require(script.Parent.Net)
local Store = require(script.Parent.Store)
local Rng = require(ReplicatedStorage.Shared.Rng)
local Types = require(ReplicatedStorage.Shared.Types)

local TICK = 0.2
local STALE = 2 -- seconds: an aim this old is not played back (shared/Watch)
local BACKLOG = 4
local COUNTDOWN = 3
local CAP = 30 * 60 -- no game with its own clock runs longer

export type Handlers = {
	update: (state: any, events: { Types.Event }) -> (), -- may yield while animating
	applied: () -> (), -- turn, deadline and state have moved on
	ended: (Types.MatchEnd) -> (),
}

export type Session = {
	online: boolean,
	solo: boolean, -- practice: nobody in seat 2
	value: number?, -- practice and CPU: the number this game earned, if it keeps one
	matchId: string,
	gameId: string,
	seat: number,
	players: { Types.PlayerInfo },
	level: Types.Level?,
	state: any,
	turn: number,
	deadline: number?,
	startedAt: number,
	turnSeconds: number?,
	ended: Types.MatchEnd?,
	now: () -> number,
	act: (action: any) -> (),
	run: (handlers: Handlers) -> (),
	-- Against the device only: keeps the start countdown waiting while something is
	-- being read. A match already running is not stopped; online never is.
	hold: (on: boolean) -> (),
	destroy: () -> (),
}

type Item = { update: Types.MatchUpdate?, ending: Types.MatchEnd? }

local Session = {}

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

-- Takes the recording of their aim out of an update.
local function unwatched(update: Types.MatchUpdate)
	for i = #update.events, 1, -1 do
		if update.events[i].kind == "watch" then
			table.remove(update.events, i)
		end
	end
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = copy(item)
	end
	return out
end

-- The part both kinds share: updates reach the view strictly one at a time.
local function base(): (Session, (Item) -> (), () -> boolean)
	local self = { alive = true }
	local queue: { Item } = {}
	local handlers: Handlers? = nil
	local pumping = false
	local session = {} :: Session

	local function pump()
		if pumping or not handlers then
			return
		end
		pumping = true
		task.spawn(function()
			while self.alive and #queue > 0 do
				-- Far behind: skip the animations and redraw from the newest state.
				if #queue > BACKLOG then
					local newest: Types.MatchUpdate? = nil
					while queue[1] and queue[1].update do
						newest = (table.remove(queue, 1) :: Item).update
					end
					if newest then
						local merged = table.clone(newest)
						merged.events = { { kind = "resync" } }
						table.insert(queue, 1, { update = merged })
					end
				end
				local item = table.remove(queue, 1) :: Item
				local current = handlers :: Handlers
				local update = item.update
				if update then
					-- With later news already waiting, catch up instead of watching.
					for _, later in queue do
						if later.update then
							unwatched(update)
							break
						end
					end
					session.state, session.turn, session.deadline = update.state, update.turn, update.deadline
					local ok, err = pcall(current.update, update.state, update.events)
					if not ok then
						warn("view update failed: " .. tostring(err))
					end
					if self.alive then
						current.applied()
					end
				elseif item.ending then
					session.ended = item.ending
					current.ended(item.ending)
				end
			end
			pumping = false
		end)
	end

	function session.run(value: Handlers)
		handlers = value
		pump()
	end

	function session.destroy()
		self.alive = false
		handlers = nil
		table.clear(queue)
	end

	function session.now(): number
		return serverNow() - session.startedAt
	end

	function session.hold(_on: boolean) end

	local function push(item: Item)
		if self.alive then
			table.insert(queue, item)
			pump()
		end
	end

	local function idle(): boolean
		return not pumping and #queue == 0
	end

	return session, push, idle
end

function Session.online(start: Types.MatchStart): Session
	local session, push = base()
	local rules = Games.rules(start.gameId)
	session.online = true
	session.solo = false
	session.matchId = start.matchId
	session.gameId = start.gameId
	session.seat = start.seat
	session.players = start.players
	session.state = start.state
	session.turn = start.turn
	session.deadline = start.deadline
	session.startedAt = start.startedAt
	session.turnSeconds = rules.turnSeconds

	local seq = 0
	local offUpdate = Net.on("update", function(update: Types.MatchUpdate)
		if update.matchId == start.matchId and update.seq > seq then
			seq = update.seq
			-- Back late, from another app perhaps: the board matters, not the aim.
			for _, event in update.events do
				if event.kind == "watch" and serverNow() - event.at > STALE then
					unwatched(update)
					break
				end
			end
			push({ update = update })
		end
	end)
	local offEnd = Net.on("end", function(ending: Types.MatchEnd)
		if ending.matchId == start.matchId then
			push({ ending = ending })
		end
	end)

	function session.act(action: any)
		Net.act(start.matchId, action)
	end

	local stop: () -> () = session.destroy
	function session.destroy()
		offUpdate()
		offEnd()
		stop()
	end

	return session
end

local matches = 0

-- One seed per game per UTC day, the same on every device.
local function daily(gameId: string): number
	local seed = math.floor(serverNow() / 86400)
	for i = 1, #gameId do
		seed = (seed * 31 + string.byte(gameId, i)) % 2 ^ 30
	end
	return seed + 1
end

-- The number to keep from a finished game, for games that keep one.
local function earned(rules: any, gameId: string, state: any, result: Types.Result): number?
	local info = Games.info(gameId)
	if not info or not info.best or result.reason == "timeout" then
		return nil
	end
	local best: ((any, number) -> number?)? = rules.best
	if best then
		return best(state, 1)
	end
	-- A high-score game without the function: its score is the number.
	return if info.best == "high" and result.score then result.score[1] else nil
end

-- The engine loop from docs/ARCHITECTURE.md, run here. The player is seat 1.
-- Without a level there is nobody in seat 2: practice.
local function here(gameId: string, level: Types.Level?, rounds: number?, untimed: boolean?): Session
	local session, push, idle = base()
	local rules = Games.rules(gameId)
	local solo = level == nil
	local cpu = if solo then nil else Games.cpu(gameId)
	matches += 1
	local random = Random.new()
	local seed = random:NextInteger(1, 2 ^ 30)
	local info = Games.info(gameId)
	if solo and info and info.daily then
		seed = daily(gameId)
	end
	local rng = Rng.new(seed + 7)
	local state = if solo
		then rules.new(seed, 1, { solo = true, rounds = rounds, untimed = untimed })
		else rules.new(
			seed,
			random:NextInteger(1, 2),
			if rounds or untimed then { rounds = rounds, untimed = untimed } else nil
		)

	local profile: Types.Profile? = Store.get("profile")
	session.online = false
	session.solo = solo
	session.matchId = (if solo then "practice" else "cpu") .. matches
	session.gameId = gameId
	session.seat = 1
	session.level = level
	session.players = {
		{
			userId = if profile then profile.userId else 0,
			name = if profile then profile.name else "You",
			level = if profile then profile.level else 1,
		},
		{ userId = 0, name = if solo then "" else "CPU", level = 0, cpu = level },
	}
	session.startedAt = serverNow() + COUNTDOWN
	session.turnSeconds = rules.turnSeconds
	session.state = copy(rules.view(state, 1))
	session.turn = rules.turn(state)

	local deadline: number? = nil
	-- When a race game's running clock runs out, in match seconds.
	local clock: ((any) -> number)? = rules.clock
	local function limitOf(): number
		return if clock then clock(state) else rules.duration :: number
	end
	local expired = -math.huge -- the last clock reading that has been finished
	local function setDeadline(now: number, pause: number)
		if rules.duration then
			deadline = session.startedAt + limitOf()
		elseif rules.turnSeconds and rules.turn(state) ~= 0 then
			deadline = session.startedAt + math.max(now, 0) + rules.turnSeconds + pause
		else
			deadline = nil
		end
	end
	setDeadline(0, 0)
	session.deadline = deadline

	local seq = 0
	local done = false
	local misses = { 0, 0 }
	local queued: any = nil
	local thinking = false
	local wake = 0
	local connection: RBXScriptConnection? = nil

	local function halt()
		done = true
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end

	local held = false
	local running = session.now
	function session.now(): number
		return if held then -COUNTDOWN else running()
	end
	function session.hold(on: boolean)
		if on and session.now() < 0 then
			held = true
		elseif not on and held then
			held = false
			session.startedAt = serverNow() + COUNTDOWN
			setDeadline(0, 0)
			session.deadline = deadline
		end
	end

	local function report(result: Types.Result, seconds: number)
		local outcome: "win" | "loss" | "draw" = if solo or result.winner == 0
			then "draw"
			elseif result.winner == 1 then "win"
			else "loss"
		-- A score made without the clock is not a best.
		session.value = if untimed then nil else earned(rules, gameId, state, result)
		seconds = math.min(seconds, 7200)
		task.spawn(function()
			local reply = if solo
				then Net.call("PracticeResult", {
					gameId = gameId,
					seconds = math.floor(seconds),
					value = session.value,
					rounds = rounds,
					untimed = untimed or nil,
				})
				else Net.call("CpuResult", {
					gameId = gameId,
					level = level,
					outcome = outcome,
					seconds = math.floor(seconds),
					score = result.score,
					value = session.value,
					rounds = rounds,
					untimed = untimed or nil,
				})
			local data: any = if reply.ok then reply.data else nil
			local mine: Types.Profile? = Store.get("profile")
			local xp: Types.XpGain = if data
				then data.xp
				else {
					gained = 0,
					xp = if mine then mine.xp else 0,
					level = if mine then mine.level else 1,
					leveledUp = false,
				}
			if mine and data then
				local updated = table.clone(mine)
				updated.xp, updated.level = xp.xp, xp.level
				Store.set("profile", updated)
				Bests.remember(gameId, level or "practice", data.best)
			end
			push({
				ending = {
					matchId = session.matchId,
					result = result,
					outcome = outcome,
					xp = xp,
					best = if data then data.best else nil,
				},
			})
		end)
	end

	local function send(events: { Types.Event }, result: Types.Result?)
		seq += 1
		local mine = {}
		for _, event in events do
			if event.only == nil or event.only == 1 then
				table.insert(mine, copy(event))
			end
		end
		local ending = result or rules.result(state)
		if ending then
			deadline = nil
		end
		push({
			update = {
				matchId = session.matchId,
				seq = seq,
				state = copy(rules.view(state, 1)),
				events = mine,
				deadline = deadline,
				turn = rules.turn(state),
			},
		})
		if ending then
			halt()
			report(ending, session.now())
		end
	end

	local function apply(seat: number, action: any, now: number)
		local events = rules.apply(state, seat, action, now)
		local pause = 0
		for _, event in events do
			pause += event.pause or 0
		end
		setDeadline(now, pause)
		send(events)
	end

	local function think(now: number)
		thinking = true
		task.spawn(function()
			local ok, wait, action = pcall((cpu :: any).next, state, 2, level, rng, now)
			thinking = false
			if done then
				return
			end
			if not ok then
				warn("cpu failed: " .. tostring(wait))
				wait, action = 1, nil
			end
			queued = action
			wake = session.now() + math.max(wait, 0.05)
		end)
	end

	local function cpuStep(now: number)
		local turn = rules.turn(state)
		if not cpu or thinking or now < wake or (turn ~= 0 and turn ~= 2) then
			return
		end
		-- In turn games the CPU lets the player's animations finish first.
		if turn == 2 and not idle() then
			return
		end
		if queued ~= nil then
			local action = queued
			queued = nil
			if rules.validate(state, 2, action, now) then
				misses[2] = 0
				apply(2, action, now)
				return
			end
		end
		think(now)
	end

	local elapsed = 0
	local function step(delta: number)
		if done then
			return
		end
		local now = session.now()
		if now < 0 then
			return
		end
		if not clock or now < limitOf() then
			cpuStep(now)
		end
		elapsed += delta
		if done or elapsed < TICK then
			return
		end
		elapsed = 0
		if rules.tick then
			local before = rules.turn(state)
			local events = (rules.tick :: any)(state, now)
			local was = deadline
			if rules.turn(state) ~= before or (clock and #events > 0) then
				setDeadline(now, 0)
			end
			-- A clock of its own can move without anything to animate.
			if #events > 0 or rules.result(state) or (clock and deadline ~= was) then
				send(events)
			end
		end
		if done then
			return
		end
		if rules.duration and clock then
			-- Untimed rounds have their own cap in the rules, and practice has none.
			if now >= (if not untimed then CAP elseif solo then math.huge else CAP * 3 + 60) then
				local events = rules.finish(state, now)
				send(events, rules.result(state) or { winner = 0, reason = "time" })
				return
			end
			-- Several clocks may have run out at once. Each is finished once, and only
			-- a clock that has moved on is looked at again.
			while not done do
				local limit = clock(state)
				if not (limit > expired and now >= limit) then
					break
				end
				expired = limit
				local events = rules.finish(state, limit)
				setDeadline(now, 0)
				send(events)
			end
			return
		end
		if rules.duration and now >= rules.duration then
			local events = rules.finish(state, now)
			send(events, rules.result(state) or { winner = 0, reason = "time" })
			return
		end
		local turn = rules.turn(state)
		-- The clock only runs once the board has caught up.
		if turn ~= 0 and deadline and serverNow() > deadline and idle() and rules.timeout then
			misses[turn] += 1
			if misses[turn] >= 2 then
				send({}, { winner = 3 - turn, reason = "timeout" })
			else
				apply(turn, (rules.timeout :: any)(state, turn), now)
			end
		end
	end
	connection = RunService.Heartbeat:Connect(step)

	function session.act(action: any)
		local now = session.now()
		if done then
			return
		end
		if now >= 0 and not (clock and now >= limitOf()) and rules.validate(state, 1, action, now) then
			misses[1] = 0
			apply(1, action, now)
		else
			send({ { kind = "resync" } })
		end
	end

	local stop: () -> () = session.destroy
	function session.destroy()
		halt()
		stop()
	end

	return session
end

-- `rounds`: a chosen length, nil for the usual one.
function Session.cpu(gameId: string, level: Types.Level, rounds: number?, untimed: boolean?): Session
	return here(gameId, level, rounds, untimed)
end

function Session.solo(gameId: string, rounds: number?, untimed: boolean?): Session
	return here(gameId, nil, rounds, untimed)
end

return Session
