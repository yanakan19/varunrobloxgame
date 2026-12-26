--!strict
-- Watching their turn: the last few seconds of aiming, recorded on the thrower's
-- device, sent along with the move and played back on the other one. It is for the
-- eyes only: the server checks its shape, passes it on and never reads it.
-- A recording is a flat array of small whole numbers, a few per sample.
--
-- A new game needs a line in GAMES, a recorder while it is aimed (`watch` in the
-- action) and Replay.play before its shot is drawn.
local Check = require("./Check")

local Watch = {}

Watch.HZ = 10 -- samples a second
Watch.MAX = 30 -- samples kept: the last three seconds
Watch.LIMIT = 2000 -- every number is within this

-- Numbers in one sample, by game id.
Watch.GAMES = {
	Pool = 5, -- aim x, aim y, power, cue ball x, cue ball y
	Darts = 2, -- the ring
	CupPong = 4, -- the ball under the finger, and which way it points
	CupPongAim = 2, -- aim, power bar (-1 before it runs)
	Bowling = 3, -- spot, slant, whether the slant counts
	MiniGolf = 3, -- direction x, y, power
} :: { [string]: number }

-- A clean copy of a recording that may be played back, or nil. Safe on anything.
function Watch.check(gameId: string, data: unknown): { number }?
	local size = Watch.GAMES[gameId]
	if not size or type(data) ~= "table" then
		return nil
	end
	local list = data :: { [unknown]: unknown }
	local count = 0
	for _ in list do
		count += 1
		if count > size * Watch.MAX then
			return nil
		end
	end
	if count == 0 or count % size ~= 0 then
		return nil
	end
	local out = table.create(count, 0)
	for i = 1, count do
		local value = list[i]
		if not Check.int(value, -Watch.LIMIT, Watch.LIMIT) then
			return nil
		end
		out[i] = value :: number
	end
	return out
end

-- How long a (checked) recording plays.
function Watch.seconds(gameId: string, data: { number }): number
	return (#data // Watch.GAMES[gameId] - 1) / Watch.HZ
end

-- The sample at `time` seconds into a recording, blended between its neighbours.
function Watch.read(gameId: string, data: { number }, time: number): { number }
	local size = Watch.GAMES[gameId]
	local last = #data // size - 1
	local at = math.clamp(time * Watch.HZ, 0, last)
	local i = math.floor(at)
	local f = at - i
	local j = math.min(i + 1, last)
	local out = table.create(size, 0)
	for k = 1, size do
		local a, b = data[i * size + k], data[j * size + k]
		out[k] = a + (b - a) * f
	end
	return out
end

export type Recorder = {
	add: (now: number, sample: { number }) -> (), -- call while aiming, as often as liked
	take: (last: { number }) -> { number }, -- what was shot; returns all and starts over
	clear: () -> (),
}

local function whole(value: number): number
	if value ~= value then
		return 0
	end
	return math.clamp(math.floor(value + 0.5), -Watch.LIMIT, Watch.LIMIT)
end

-- Only time spent aiming is kept: a rest between two goes at it closes up.
function Watch.recorder(gameId: string): Recorder
	local size = Watch.GAMES[gameId]
	local samples: { { number } } = {}
	local clock, seen, kept = 0, nil :: number?, -1

	local function clear()
		table.clear(samples)
		clock, seen, kept = 0, nil, -1
	end

	local function keep(sample: { number })
		local copy = table.create(size, 0)
		for k = 1, size do
			copy[k] = whole(sample[k])
		end
		table.insert(samples, copy)
		if #samples > Watch.MAX then
			table.remove(samples, 1)
		end
	end

	return {
		add = function(now: number, sample: { number })
			if seen then
				clock += math.clamp(now - seen, 0, 1 / Watch.HZ)
			end
			seen = now
			if kept < 0 or clock - kept >= 1 / Watch.HZ - 1e-6 then
				kept = clock
				keep(sample)
			end
		end,
		take = function(last: { number }): { number }
			keep(last)
			local out = {}
			for _, sample in samples do
				table.move(sample, 1, size, #out + 1, out)
			end
			clear()
			return out
		end,
		clear = clear,
	}
end

return Watch
