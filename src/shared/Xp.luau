--!strict
-- XP amounts and the level curve.
local Xp = {
	FINISH = 20,
	WIN = 10,
	FIRST_OF_DAY = 25,
	CPU = 5,
	CPU_DAILY_CAP = 100,
	MIN_MATCH_SECONDS = 20, -- shorter matches earn nothing
	SAME_OPPONENT_FULL = 10, -- per day; after this, half XP
}

-- XP needed to go from `level` to the next one.
function Xp.cost(level: number): number
	return 50 + 25 * (level - 1)
end

-- Total XP -> level, XP into that level, XP the level needs.
function Xp.progress(xp: number): (number, number, number)
	local level, left = 1, math.max(0, xp)
	while left >= Xp.cost(level) do
		left -= Xp.cost(level)
		level += 1
	end
	return level, left, Xp.cost(level)
end

return Xp
