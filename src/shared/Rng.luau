--!strict
-- Small seeded random generator. Same seed, same numbers, on every device.
local Rng = {}
Rng.__index = Rng

export type Rng = typeof(setmetatable({} :: { s: number }, Rng))

function Rng.new(seed: number): Rng
	local s = bit32.bxor(math.floor(seed) % 4294967296, 0x9E3779B9)
	return setmetatable({ s = if s == 0 then 1 else s }, Rng)
end

-- [0, 1)
function Rng.float(self: Rng): number
	local s = self.s
	s = bit32.bxor(s, bit32.lshift(s, 13))
	s = bit32.bxor(s, bit32.rshift(s, 17))
	s = bit32.bxor(s, bit32.lshift(s, 5))
	self.s = s
	return s / 4294967296
end

-- low..high, both included
function Rng.int(self: Rng, low: number, high: number): number
	return low + math.floor(self:float() * (high - low + 1))
end

function Rng.range(self: Rng, low: number, high: number): number
	return low + self:float() * (high - low)
end

function Rng.chance(self: Rng, probability: number): boolean
	return self:float() < probability
end

function Rng.pick<T>(self: Rng, list: { T }): T
	return list[self:int(1, #list)]
end

-- Shuffles in place and returns the list.
function Rng.shuffle<T>(self: Rng, list: { T }): { T }
	for i = #list, 2, -1 do
		local j = self:int(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

return Rng
