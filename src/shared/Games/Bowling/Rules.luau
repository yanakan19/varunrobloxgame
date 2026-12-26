--!strict
-- Ten-pin bowling: five frames (or three, or ten), both bowl at once, each on their
-- own lane. Most points wins. Nothing is hidden or random: a ball's fall depends only
-- on the pins standing and how it was let go.
-- Action: { n = my ball number, x = where it is let go, dir = sideways per step
-- forwards, spin = -1 to 1 (right is positive) }
local Check = require("../../Check")
local Types = require("../../Types")
local Physics = require("./Physics")

export type Card = {
	marks: { { string } }, -- by frame: "X", "/", "-" or a count
	totals: { number }, -- running score, for the frames that can be counted
	total: number, -- every point so far
	frame: number, -- the one being bowled
	ball: number, -- the next one in it
	fresh: boolean, -- the next ball faces all ten
	done: boolean,
}
export type State = {
	frames: number,
	rolls: { { number } }, -- per seat: pins felled by each ball
	standing: { { number } }, -- per seat: pins the next ball faces
	restAt: { number }, -- match time the deck is ready again
	doneAt: { number }, -- match time the seat finished, -1 while bowling
	solo: boolean,
	over: boolean, -- time ran out
}

local FRAMES, CHOICES = 5, { 3, 5, 10 }
local PER_FRAME = 30 -- seconds
local SETTLE = 1 -- after the last pin stops, while the deck is cleared
local EARLY = 0.45 -- the next ball may arrive this much before that

local Rules = { duration = FRAMES * PER_FRAME, FRAMES = FRAMES, SETTLE = SETTLE }

local function mark(pins: number): string
	return if pins == 0 then "-" else tostring(pins)
end

function Rules.card(rolls: { number }, frames: number): Card
	local marks: { { string } }, totals: { number } = {}, {}
	local total, at = 0, 1
	local function card(frame: number, ball: number, fresh: boolean, done: boolean): Card
		return {
			marks = marks,
			totals = totals,
			total = total,
			frame = frame,
			ball = ball,
			fresh = fresh,
			done = done,
		}
	end
	local open = true -- no earlier frame is still waiting for bonus balls
	local function count(points: number, settled: boolean)
		total += points
		open = open and settled
		if open then
			table.insert(totals, total)
		end
	end
	for frame = 1, frames - 1 do
		local a, b, c = rolls[at], rolls[at + 1], rolls[at + 2]
		if not a then
			return card(frame, 1, true, false)
		elseif a == 10 then
			marks[frame] = { "X" }
			count(10 + (b or 0) + (c or 0), c ~= nil)
			at += 1
		elseif not b then
			marks[frame] = { mark(a) }
			total += a
			return card(frame, 2, false, false)
		else
			local spare = a + b == 10
			marks[frame] = { mark(a), if spare then "/" else mark(b) }
			count(a + b + (if spare then c or 0 else 0), not spare or c ~= nil)
			at += 2
		end
	end
	local a, b, c = rolls[at], rolls[at + 1], rolls[at + 2]
	if not a then
		return card(frames, 1, true, false)
	end
	local line = { if a == 10 then "X" else mark(a) }
	marks[frames] = line
	if not b then
		total += a
		return card(frames, 2, a == 10, false)
	end
	line[2] = if a ~= 10 and a + b == 10 then "/" elseif b == 10 then "X" else mark(b)
	if a ~= 10 and a + b < 10 then
		count(a + b, true)
		return card(frames, 2, true, true)
	end
	if not c then
		total += a + b
		return card(frames, 3, (a == 10 and b == 10) or (a ~= 10 and a + b == 10), false)
	end
	line[3] = if a == 10 and b ~= 10 and b + c == 10 then "/" elseif c == 10 then "X" else mark(c)
	count(a + b + c, true)
	return card(frames, 3, true, true)
end

local function rack(): { number }
	return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }
end

function Rules.clock(state: any): number
	return state.frames * PER_FRAME
end

function Rules.new(_seed: number, _first: number, options: Types.Options?): State
	local wanted = options and (options :: any).rounds
	return {
		frames = if table.find(CHOICES, wanted) then wanted :: number else FRAMES,
		rolls = { {}, {} },
		standing = { rack(), rack() },
		restAt = { 0, 0 },
		doneAt = { -1, -1 },
		solo = options ~= nil and options.solo == true,
		over = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.done(state: State, seat: number): boolean
	return state.doneAt[seat] >= 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.over or (state.solo and seat ~= 1) or Rules.done(state, seat) then
		return false
	end
	if now > Rules.clock(state) or now < state.restAt[seat] - EARLY or type(action) ~= "table" then
		return false
	end
	local a = action :: any
	return a.n == #state.rolls[seat] + 1
		and Check.number(a.x, -Physics.SPOT, Physics.SPOT)
		and Check.number(a.dir, -Physics.ANGLE, Physics.ANGLE)
		and Check.number(a.spin, -1, 1)
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local rolls = state.rolls[seat]
	local before = Rules.card(rolls, state.frames)
	local pins = state.standing[seat]
	local roll = Physics.roll(pins, action.x, action.dir, action.spin)
	local down = #roll.fallen
	table.insert(rolls, down)
	local card = Rules.card(rolls, state.frames)
	local left = {}
	for _, pin in pins do
		if not table.find(roll.fallen, pin) then
			table.insert(left, pin)
		end
	end
	state.standing[seat] = if card.fresh and not card.done then rack() else left
	state.restAt[seat] = now + roll.time + SETTLE
	if card.done then
		state.doneAt[seat] = now + roll.time
	end
	return {
		{
			kind = "ball",
			seat = seat,
			n = #rolls,
			frame = before.frame,
			x = action.x,
			dir = action.dir,
			spin = action.spin,
			pins = table.clone(pins),
			down = down,
			gutter = roll.gutter,
			strike = before.fresh and down == 10,
			spare = not before.fresh and down == #pins,
			time = roll.time,
		},
	}
end

-- Time is up: what has been knocked down is what counts.
function Rules.finish(state: State, _now: number): { Types.Event }
	for seat = 1, 2 do
		if not Rules.done(state, seat) then
			state.doneAt[seat] = Rules.clock(state)
		end
	end
	state.over = true
	return { { kind = "time" } }
end

local function score(state: State, seat: number): number
	return Rules.card(state.rolls[seat], state.frames).total
end

function Rules.result(state: State): Types.Result?
	if not (Rules.done(state, 1) and (state.solo or Rules.done(state, 2))) then
		return nil
	end
	local a, b = score(state, 1), score(state, 2)
	local reason = if state.over then "time" else "pins"
	if state.solo then
		return { winner = 1, reason = reason, score = { a, 0 } }
	end
	return { winner = if a == b then 0 elseif a > b then 1 else 2, reason = reason, score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	-- Only a finished game of the usual length compares fairly.
	local card = Rules.card(state.rolls[seat], state.frames)
	return if state.frames == FRAMES and card.done then card.total else nil
end

-- Both lanes are in the open: the two seats differ only in what is "mine".
function Rules.view(state: State, seat: number): any
	local cards = { Rules.card(state.rolls[1], state.frames), Rules.card(state.rolls[2], state.frames) }
	return {
		series = {
			mode = "frames",
			round = cards[seat].frame,
			total = state.frames,
			wins = { 0, 0 },
			over = false,
			winner = 0,
		},
		frames = state.frames,
		cards = cards,
		standing = { table.clone(state.standing[1]), table.clone(state.standing[2]) },
		balls = #state.rolls[seat],
		restAt = state.restAt[seat], -- when my deck is ready
		done = { Rules.done(state, 1), Rules.done(state, 2) },
		score = { cards[1].total, cards[2].total },
		solo = state.solo,
		over = state.over,
	}
end

return Rules
