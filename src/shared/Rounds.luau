--!strict
-- Best-of matches around any game's rules.
--
-- A match of one round is the game untouched. With more, the state gains `series`,
-- and between rounds the finished board stays up for PAUSE seconds before `tick`
-- swaps a fresh game into the same table. Each round sees its own clock from 0.
-- A drawn round counts for nobody; level when the rounds run out is a draw.
-- view().series = { mode, round, total, wins, over, winner, at }
local Rounds = {}

Rounds.PAUSE = 3

export type Config = {
	choices: { number },
	usual: number,
	low: boolean?, -- a smaller best is better
}

-- The number of rounds these options ask for. Anything odd means the usual.
function Rounds.count(config: Config, options: any): number
	local wanted = options and options.rounds
	return if table.find(config.choices, wanted) then wanted else config.usual
end

function Rounds.wrap<T>(rules: T, config: Config): T
	-- Typed as any throughout: the optional parts differ from game to game.
	local base: any = rules
	local out: any = table.clone(base :: { [string]: any })
	local bestOf: ((any, number) -> number?)? = base.best
	local tickOf: ((any, number) -> { any })? = base.tick
	local lengthOf: ((any) -> number)? = base.clock
	local securedOf: ((any, number) -> boolean)? = base.secured
	local idledOf: ((any, number) -> boolean)? = base.idled

	local function since(state: any, now: number): number
		return if state.series then now - state.series.at else now
	end

	local function settle(state: any, now: number, events: { any }): { any }
		local series = state.series
		if not series or series.over or series.done then
			return events
		end
		local result = base.result(state)
		if idledOf then
			for seat = 1, 2 do
				series.idled[seat] = series.idled[seat] or idledOf(state, seat)
			end
		end
		if not result then
			return events
		end
		local wins = series.wins
		if result.winner ~= 0 then
			wins[result.winner] += 1
		end
		if bestOf then
			for seat = 1, 2 do
				local value, kept = bestOf(state, seat), series.best[seat]
				if value and (kept < 0 or (if config.low then value < kept else value > kept)) then
					series.best[seat] = value
				end
			end
		end
		series.winner = result.winner
		local left = series.total - series.round
		if left == 0 or math.abs(wins[1] - wins[2]) > left then
			series.done = true
		else
			series.over = true
			series.nextAt = now + Rounds.PAUSE
		end
		table.insert(events, { kind = "roundEnd", winner = result.winner, round = series.round })
		return events
	end

	function out.new(seed: number, first: number, options: any): any
		-- Practising alone there is nobody to win rounds from.
		local total = if options and options.solo then 1 else Rounds.count(config, options)
		local state = base.new(seed, first, options)
		if total > 1 then
			state.series = {
				seed = seed,
				first = first,
				total = total,
				round = 1,
				wins = { 0, 0 },
				best = { -1, -1 },
				at = 0,
				nextAt = 0,
				winner = 0,
				over = false,
				done = false,
				untimed = options and options.untimed,
				idled = { false, false },
			}
		end
		return state
	end

	function out.turn(state: any): number
		return if state.series and state.series.over then 0 else base.turn(state)
	end

	function out.validate(state: any, seat: number, action: unknown, now: number): boolean
		local series = state.series
		if series and (series.over or series.done) then
			return false
		end
		return base.validate(state, seat, action, since(state, now))
	end

	function out.apply(state: any, seat: number, action: any, now: number): { any }
		return settle(state, now, base.apply(state, seat, action, since(state, now)))
	end

	function out.tick(state: any, now: number): { any }
		local series = state.series
		if series then
			if series.done then
				return {}
			elseif series.over then
				if now < series.nextAt then
					return {}
				end
				series.round += 1
				-- Who starts alternates from round to round.
				local first = if series.round % 2 == 1 then series.first else 3 - series.first
				local fresh = base.new(
					(series.seed + (series.round - 1) * 7919) % 2 ^ 31,
					first,
					if series.untimed then { untimed = true } else nil
				)
				table.clear(state)
				for key, value in fresh do
					state[key] = value
				end
				state.series = series
				series.at, series.over, series.winner = now, false, 0
				return { { kind = "round", round = series.round } }
			end
		end
		return if tickOf then settle(state, now, tickOf(state, since(state, now))) else {}
	end

	if base.duration then
		-- When the clock of the round in hand (or the next one) runs out.
		function out.clock(state: any): number
			local length = if lengthOf then lengthOf(state) else base.duration
			local series = state.series
			if not series then
				return length
			end
			return length + (if series.over then series.nextAt else series.at)
		end

		function out.finish(state: any, now: number): { any }
			local series = state.series
			if series and (series.over or series.done) then
				return {}
			end
			return settle(state, now, base.finish(state, since(state, now)))
		end
	end

	function out.result(state: any): any
		local series = state.series
		if not series then
			return base.result(state)
		elseif not series.done then
			return nil
		end
		local a, b = series.wins[1], series.wins[2]
		local winner = if a == b then 0 elseif a > b then 1 else 2
		return { winner = winner, reason = "rounds", score = { a, b } }
	end

	if bestOf then
		function out.best(state: any, seat: number): number?
			local series = state.series
			if not series then
				return bestOf(state, seat)
			end
			return if series.best[seat] >= 0 then series.best[seat] else nil
		end
	end

	if securedOf then
		-- Winning the round is only winning the match if it cannot be caught up.
		function out.secured(state: any, seat: number): boolean
			local series = state.series
			if not series then
				return securedOf(state, seat)
			elseif series.over or series.done or not securedOf(state, seat) then
				return false
			end
			return series.wins[seat] + 1 > series.wins[3 - seat] + series.total - series.round
		end
	end

	if idledOf then
		function out.idled(state: any, seat: number): boolean
			local series = state.series
			return idledOf(state, seat) or (series ~= nil and series.idled[seat])
		end
	end

	function out.view(state: any, seat: number): any
		local view = base.view(state, seat)
		local series = state.series
		if series then
			if view.untimed then
				view.untimed.won = out.secured(state, seat)
				if view.untimed.ends then
					view.untimed.ends += series.at
				end
			end
			view.series = {
				mode = "bestOf",
				round = series.round,
				total = series.total,
				wins = table.clone(series.wins),
				over = series.over,
				winner = series.winner,
				at = series.at,
			}
		end
		return view
	end

	return out :: any
end

-- The computer player of a wrapped game: idle between rounds, on the round's clock.
function Rounds.cpu<T>(cpu: T): T
	local base: any = cpu
	local out: any = table.clone(base)
	function out.next(state: any, seat: number, level: any, rng: any, now: number): (number, any?)
		local series = state.series
		if series then
			if series.over or series.done then
				return 0.3, nil
			end
			now -= series.at
		end
		return base.next(state, seat, level, rng, now)
	end
	return out :: any
end

return Rounds
