--!strict
-- The table, the puck and the mallets. The server and both screens run exactly this:
-- only + - * / and sqrt, on a fixed step, so the same inputs give the same puck.
--
-- World units: the table is 1 wide and 1.6 long, seat 1 defends y = 0 and seat 2
-- y = 1.6. A mallet's path is a list of timed points ("keys"); the puck is stepped.
local Physics = {}

Physics.HZ = 120
Physics.WIDTH = 1
Physics.LENGTH = 1.6
Physics.PUCK = 0.06
Physics.MALLET = 0.09
Physics.GOAL = 0.52 -- width of the mouth
Physics.PUCK_SPEED = 2.2 -- slow enough to stay readable over a slow connection
Physics.MALLET_SPEED = 3
Physics.SEND = 0.1 -- seconds between the points a screen sends
Physics.TARGET = 7 -- goals that win
Physics.STALL = 7 -- seconds the puck may stay on one side

local DT = 1 / Physics.HZ
Physics.COUNT = 60 -- steps from over the line to the goal counting
local SERVE = 180 -- and to the puck coming back
local SLOW = 0.997 -- speed kept each step
local BOUNCE = 0.9
local HIT = 0.85

export type Key = { t: number, x: number, y: number }
export type Puck = {
	n: number, -- steps since time 0
	x: number,
	y: number,
	vx: number,
	vy: number,
	score: { number },
	goalAt: number, -- step the puck crossed a line, -1 when in play
	goalBy: number, -- seat that scored it
	side: number, -- whose half the puck is in
	sideAt: number, -- since which step
	hits: number, -- mallet touches, so far
}

-- Where a serve for `seat` rests: in their half, near the middle.
local function serve(s: Puck, seat: number)
	s.x, s.y = 0.5, if seat == 1 then 0.5 else Physics.LENGTH - 0.5
	s.vx, s.vy = 0, 0
	s.side = seat
	s.sideAt = s.n
end

function Physics.new(first: number): Puck
	local s: Puck = {
		n = 0,
		x = 0,
		y = 0,
		vx = 0,
		vy = 0,
		score = { 0, 0 },
		goalAt = -1,
		goalBy = 0,
		side = first,
		sideAt = 0,
		hits = 0,
	}
	serve(s, first)
	return s
end

function Physics.copy(s: Puck): Puck
	local out = table.clone(s)
	out.score = table.clone(s.score)
	return out
end

-- Keeps a mallet on its own half.
function Physics.clamp(seat: number, x: number, y: number): (number, number)
	local r, half = Physics.MALLET, Physics.LENGTH / 2
	local low = if seat == 1 then r else half + r
	local high = if seat == 1 then half - r else Physics.LENGTH - r
	return math.max(r, math.min(Physics.WIDTH - r, x)), math.max(low, math.min(high, y))
end

-- Where a mallet is at time `t`. It holds a point until SEND before the next one,
-- so a mallet that rested does not creep.
function Physics.mallet(keys: { Key }, t: number): (number, number)
	local i = #keys
	while i > 1 and keys[i].t > t do
		i -= 1
	end
	local a, b = keys[i], keys[i + 1]
	if not b or t <= a.t then
		return a.x, a.y
	end
	local from = math.max(a.t, b.t - Physics.SEND)
	if t <= from then
		return a.x, a.y
	end
	local u = math.min(1, (t - from) / (b.t - from))
	return a.x + (b.x - a.x) * u, a.y + (b.y - a.y) * u
end

local function limit(s: Puck)
	local speed = math.sqrt(s.vx * s.vx + s.vy * s.vy)
	if speed > Physics.PUCK_SPEED then
		s.vx *= Physics.PUCK_SPEED / speed
		s.vy *= Physics.PUCK_SPEED / speed
	end
end

local function strike(s: Puck, keys: { Key }, t: number)
	local mx, my = Physics.mallet(keys, t)
	local dx, dy = s.x - mx, s.y - my
	local reach = Physics.PUCK + Physics.MALLET
	local square = dx * dx + dy * dy
	if square >= reach * reach then
		return
	end
	local d = math.sqrt(square)
	local nx, ny = 0, if my < Physics.LENGTH / 2 then 1 else -1
	if d > 1e-6 then
		nx, ny = dx / d, dy / d
	end
	s.x, s.y = mx + nx * reach, my + ny * reach
	local px, py = Physics.mallet(keys, t - DT)
	local ux, uy = (mx - px) / DT, (my - py) / DT
	local speed = math.sqrt(ux * ux + uy * uy)
	if speed > Physics.MALLET_SPEED then
		ux *= Physics.MALLET_SPEED / speed
		uy *= Physics.MALLET_SPEED / speed
	end
	local closing = (s.vx - ux) * nx + (s.vy - uy) * ny
	if closing < 0 then
		s.vx -= (1 + HIT) * closing * nx
		s.vy -= (1 + HIT) * closing * ny
		s.hits += 1
		limit(s)
	end
end

local function walls(s: Puck)
	local r, w, long = Physics.PUCK, Physics.WIDTH, Physics.LENGTH
	if s.x < r then
		s.x, s.vx = r, math.abs(s.vx) * BOUNCE
	elseif s.x > w - r then
		s.x, s.vx = w - r, -math.abs(s.vx) * BOUNCE
	end
	local open = math.abs(s.x - w / 2) <= Physics.GOAL / 2 - r / 2
	if not open then
		if s.y < r then
			s.y, s.vy = r, math.abs(s.vy) * BOUNCE
		elseif s.y > long - r then
			s.y, s.vy = long - r, -math.abs(s.vy) * BOUNCE
		end
	elseif s.y <= 0 or s.y >= long then
		s.goalBy = if s.y <= 0 then 2 else 1
		s.goalAt = s.n
		s.y = if s.y <= 0 then 0 else long
		s.vx, s.vy = 0, 0
	end
end

-- One step. keys[seat] is that seat's mallet.
function Physics.step(s: Puck, keys: { { Key } })
	s.n += 1
	if s.goalAt >= 0 then
		local since = s.n - s.goalAt
		if since == Physics.COUNT then
			s.score[s.goalBy] += 1
		elseif since >= SERVE then
			local against = 3 - s.goalBy
			s.goalAt, s.goalBy = -1, 0
			serve(s, against)
		end
		return
	end
	local t = s.n * DT
	s.vx *= SLOW
	s.vy *= SLOW
	s.x += s.vx * DT
	s.y += s.vy * DT
	strike(s, keys[1], t)
	strike(s, keys[2], t)
	walls(s)
	local side = if s.y < Physics.LENGTH / 2 then 1 else 2
	if side ~= s.side then
		s.side, s.sideAt = side, s.n
	elseif s.n - s.sideAt > Physics.STALL * Physics.HZ and s.goalAt < 0 then
		serve(s, 3 - side)
	end
end

function Physics.run(s: Puck, keys: { { Key } }, t: number)
	local target = math.floor(t * Physics.HZ)
	while s.n < target do
		Physics.step(s, keys)
	end
end

-- Drops points that can no longer matter from time `t` on.
function Physics.prune(keys: { Key }, t: number)
	while keys[2] and keys[2].t <= t - Physics.SEND do
		table.remove(keys, 1)
	end
end

function Physics.home(seat: number): Key
	return { t = -100, x = 0.5, y = if seat == 1 then 0.2 else Physics.LENGTH - 0.2 }
end

return Physics
