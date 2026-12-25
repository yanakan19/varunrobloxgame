--!strict
-- Your bests as the profile holds them: `marks[key] = { all, today, day }`, keyed
-- by game id (against people), id/practice, or id/level (streaks against the CPU).
local Games = require(script.Parent.Games)
local Store = require(script.Parent.Store)

local Bests = {}

local function today(): number
	return math.floor(workspace:GetServerTimeNow() / 86400)
end

local function pick(way: string?, a: number?, b: number?): number?
	if not a or not b then
		return a or b
	end
	return if way == "low" then math.min(a, b) else math.max(a, b)
end

-- Today's and all-time best to beat: your own practice counts for your own eyes.
function Bests.score(profile: any, gameId: string): (number?, number?)
	local info = Games.info(gameId)
	local way = info and info.best
	local day, all = nil :: number?, nil :: number?
	for _, key in { gameId, gameId .. "/practice" } do
		local mark = profile and profile.marks and profile.marks[key]
		if mark then
			all = pick(way, all, mark.all)
			if mark.day == today() then
				day = pick(way, day, mark.today)
			end
		end
	end
	return day, all
end

-- Today's and all-time value of one mark.
function Bests.mark(profile: any, key: string): (number?, number?)
	local mark = profile and profile.marks and profile.marks[key]
	if not mark then
		return nil, nil
	end
	return if mark.day == today() then mark.today else nil, mark.all
end

-- Keeps the Store in step with what the server just said, so the next game's
-- "best to beat" is right. `from` is "people", "practice" or a CPU level.
function Bests.remember(gameId: string, from: string, best: any)
	local profile = Store.get("profile")
	if not best or not profile then
		return
	end
	local info = Games.info(gameId)
	local key = gameId
	if info and info.best then
		if from ~= "people" then
			key ..= "/practice"
		end
	elseif from ~= "people" then
		key ..= "/" .. from
	end
	local updated = table.clone(profile)
	updated.marks = table.clone(profile.marks or {})
	updated.marks[key] = { all = best.all, today = best.today, day = today() }
	Store.set("profile", updated)
end

return Bests
