--!strict
-- "Time limit: Off" for a race game. It wraps one round's rules, under Rounds.
--
-- With `options.untimed` the game's own clock goes: each player plays until their
-- run is over, and a minute without a move that gets somewhere ends it (never in
-- practice). A round still stops after CAP. Without the option nothing changes.
--
-- state.untimed marks such a round and state.limit replaces the game's duration.
-- view().untimed = { ends = match time my run ends if I do not move, out, theirs
-- (whose run is over), won = leaving now would still win }
local Untimed = {}

Untimed.IDLE = 60
Untimed.WARN = 15 -- seconds of warning
Untimed.CAP = 30 * 60 -- a round
Untimed.FAR = 1e9 -- practice: no limit at all
local CPU_WAIT = 50 -- the computer never idles itself out

export type Config = {
	over: (state: any, seat: number) -> boolean, -- their own play ended their run
	-- Did this accepted move get somewhere? Only those hold off the idle limit.
	progress: (state: any, seat: number, action: any, events: { any }) -> boolean,
	-- The other run is over: is this player, still playing, out of their reach?
	ahead: ((state: any, seat: number) -> boolean)?,
	-- Can the result no longer change, though someone is still playing?
	decided: ((state: any) -> boolean)?,
}

function Untimed.wrap<T>(rules: T, config: Config): T
	local base: any = rules
	local out: any = table.clone(base :: { [string]: any })

	local function stopped(state: any, seat: number): boolean
		local u = state.untimed
		return u ~= nil and (u.ended[seat] or config.over(state, seat))
	end
	out.stopped = stopped

	-- Ends the round once nobody has anything left to do.
	local function settle(state: any, now: number, events: { any }): { any }
		local u = state.untimed
		if base.result(state) then
			return events
		end
		local all = stopped(state, 1) and (u.solo or stopped(state, 2))
		if all or (not u.solo and config.decided ~= nil and config.decided(state)) then
			for _, event in base.finish(state, now) do
				table.insert(events, event)
			end
		end
		return events
	end

	function out.new(seed: number, first: number, options: any): any
		local state = base.new(seed, first, options)
		if options and options.untimed then
			local solo = options.solo == true
			state.untimed = {
				solo = solo,
				moved = { 0, 0 }, -- when each last got somewhere
				ended = { false, false }, -- by the idle limit
				short = { false, false }, -- and after less than a minute of play
				tried = { {}, {} },
			}
			state.limit = if solo then Untimed.FAR else Untimed.CAP
		end
		return state
	end

	function out.validate(state: any, seat: number, action: unknown, now: number): boolean
		if state.untimed and stopped(state, seat) then
			return false
		end
		return base.validate(state, seat, action, now)
	end

	function out.apply(state: any, seat: number, action: any, now: number): { any }
		local events = base.apply(state, seat, action, now)
		local u = state.untimed
		if not u then
			return events
		end
		if config.progress(state, seat, action, events) then
			u.moved[seat] = now
		end
		return settle(state, now, events)
	end

	function out.clock(state: any): number
		local u = state.untimed
		if not u then
			local clockOf: ((any) -> number)? = base.clock
			return if clockOf then clockOf(state) else base.duration
		end
		local limit = state.limit
		if not u.solo then
			for seat = 1, 2 do
				if not stopped(state, seat) then
					limit = math.min(limit, u.moved[seat] + Untimed.IDLE)
				end
			end
		end
		return limit
	end

	function out.finish(state: any, now: number): { any }
		local u = state.untimed
		if not u or now >= state.limit - 0.001 then
			return base.finish(state, now)
		end
		local events = {}
		for seat = 1, 2 do
			if not u.solo and not stopped(state, seat) and now >= u.moved[seat] + Untimed.IDLE - 0.001 then
				u.ended[seat] = true
				u.short[seat] = u.moved[seat] < Untimed.IDLE
				table.insert(events, { kind = "idle", seat = seat })
			end
		end
		return settle(state, now, events)
	end

	function out.result(state: any): any
		local result = base.result(state)
		-- "Time is up" would be wrong with no clock.
		if result and state.untimed and (result.reason == "points" or result.reason == "time") then
			result.reason = "most"
		end
		return result
	end

	-- Whether this player, leaving now, has still won.
	local function secured(state: any, seat: number): boolean
		local u = state.untimed
		if not u or u.solo or base.result(state) then
			return false
		end
		return not stopped(state, seat)
			and stopped(state, 3 - seat)
			and config.ahead ~= nil
			and config.ahead(state, seat)
	end
	out.secured = secured

	-- Run ended for not moving, before a minute of play: earns no XP.
	function out.idled(state: any, seat: number): boolean
		return state.untimed ~= nil and state.untimed.short[seat]
	end

	function out.view(state: any, seat: number): any
		local view = base.view(state, seat)
		local u = state.untimed
		if u then
			local mine = stopped(state, seat)
			view.untimed = {
				ends = if u.solo or mine then nil else u.moved[seat] + Untimed.IDLE,
				out = mine,
				theirs = not u.solo and stopped(state, 3 - seat),
				won = secured(state, seat),
			}
		end
		return view
	end

	return out :: any
end

-- The computer player of a wrapped game. It never waits long enough to be ended,
-- and once the other run is over it hurries to the end of its own.
function Untimed.cpu<T>(cpu: T, stopped: (state: any, seat: number) -> boolean, hurry: number): T
	local base: any = cpu
	local out: any = table.clone(base)
	function out.next(state: any, seat: number, level: any, rng: any, now: number): (number, any?)
		local at: any = state
		if at.untimed and stopped(state, seat) then
			return 1, nil
		end
		local wait, action = base.next(state, seat, level, rng, now)
		if at.untimed then
			wait = math.min(wait, if stopped(state, 3 - seat) then hurry else CPU_WAIT)
		end
		return wait, action
	end
	return out :: any
end

return Untimed
