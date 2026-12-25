--!strict
-- The small pictures next to a name, and how each one is earned. Pure data and
-- logic: the server decides with it, the client draws the list from it.
local Catalog = require("./Catalog")
local Xp = require("./Xp")

export type Kind = "level" | "game" | "achievement" | "founder" | "supporter"
export type Flair = {
	id: string,
	name: string,
	kind: Kind,
	text: string, -- what to do
	need: number,
	gameId: string?, -- kind "game"
}
export type Status = { unlocked: boolean, have: number, need: number }

local Flairs = {
	MAX = 3, -- shown at once
	FAN_MATCHES = 25,
	FOUNDER_BEFORE = 1800835200, -- 25 January 2027, 00:00 UTC
}

local list: { Flair } = {}

local function add(id: string, name: string, kind: Kind, text: string, need: number, gameId: string?)
	table.insert(list, { id = id, name = name, kind = kind, text = text, need = need, gameId = gameId })
end

local function medal(id: string, name: string, level: number)
	add(id, name, "level", `Reach level {level}`, level)
end

medal("bronze", "Bronze", 5)
medal("silver", "Silver", 10)
medal("gold", "Gold", 20)
medal("platinum", "Platinum", 35)
medal("diamond", "Diamond", 50)
medal("ruby", "Ruby", 75)
medal("legend", "Legend", 100)
for _, game in Catalog.list do
	-- Another way of playing counts towards the game it belongs to.
	if not game.variantOf then
		add(
			"fan:" .. game.id,
			game.name .. " Fan",
			"game",
			`Finish {Flairs.FAN_MATCHES} matches of {game.name}`,
			Flairs.FAN_MATCHES,
			game.id
		)
	end
end
add("hotStreak", "Hot Streak", "achievement", "Win 10 in a row against people", 10)
add("champion", "Champion", "achievement", "Win 100 matches against people", 100)
add("explorer", "Explorer", "achievement", "Play every game", 1)
add("cpuCrusher", "CPU Crusher", "achievement", "Beat the hard CPU in 5 different games", 5)
add("cardAce", "Card Ace", "achievement", "Get 10 Perfect 21s", 10)
add("founder", "Founder", "founder", "Played during the first month", 1)
add("supporter", "Supporter", "supporter", "Comes with the Supporter pass", 1)

local byId: { [string]: Flair } = {}
for _, flair in list do
	byId[flair.id] = flair
end
Flairs.list = list
Flairs.byId = byId

local function sum(tally: any): number
	return tally.w + tally.l + tally.d
end

local function parent(gameId: string): string
	local info = Catalog.byId[gameId]
	return if info and info.variantOf then info.variantOf else gameId
end

-- Every flair's state, from a saved profile. `available`: the games that can be
-- played now. Anything in data.earned stays unlocked.
function Flairs.status(data: any, available: { string }): { [string]: Status }
	local matches: { [string]: number } = {}
	local played: { [string]: boolean } = {}
	local hard: { [string]: boolean } = {}
	for gameId, record in data.games or {} do
		local id = parent(gameId)
		matches[id] = (matches[id] or 0) + sum(record)
		played[id] = true
	end
	for gameId, levels in data.cpu or {} do
		local id = parent(gameId)
		for level, tally in levels do
			matches[id] = (matches[id] or 0) + sum(tally)
			played[id] = true
			if level == "hard" and tally.w > 0 then
				hard[id] = true
			end
		end
	end
	for key in data.marks or {} do
		local gameId = string.match(key, "^(.-)/practice$")
		if gameId then
			played[parent(gameId)] = true
		end
	end
	local all, seen = 0, 0
	local counted: { [string]: boolean } = {}
	for _, gameId in available do
		local id = parent(gameId)
		if not counted[id] then
			counted[id] = true
			all += 1
			seen += if played[id] then 1 else 0
		end
	end
	local crushed = 0
	for _ in hard do
		crushed += 1
	end
	local level = Xp.progress(data.xp or 0)

	local out: { [string]: Status } = {}
	for _, flair in list do
		local have, need = 0, flair.need
		if flair.kind == "level" then
			have = level
		elseif flair.kind == "game" then
			have = matches[flair.gameId :: string] or 0
		elseif flair.id == "hotStreak" then
			have = data.bestRun or 0
		elseif flair.id == "champion" then
			have = if data.total then data.total.w else 0
		elseif flair.id == "explorer" then
			have, need = seen, math.max(1, all)
		elseif flair.id == "cpuCrusher" then
			have = crushed
		elseif flair.id == "cardAce" then
			have = data.perfect21 or 0
		elseif flair.id == "founder" then
			have = if data.founder then 1 else 0
		elseif flair.id == "supporter" then
			have = if data.owned and data.owned.supporter then 1 else 0
		end
		local unlocked = have >= need or (data.earned ~= nil and data.earned[flair.id] == true)
		out[flair.id] = { unlocked = unlocked, have = if unlocked then need else have, need = need }
	end
	return out
end

-- A choice sent by a client: up to three different flairs they own, in order.
function Flairs.choice(value: unknown, status: { [string]: Status }): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local count = 0
	for _ in value :: any do
		count += 1
	end
	if count > Flairs.MAX then
		return nil
	end
	local out: { string } = {}
	for index = 1, count do
		local id = (value :: any)[index]
		if type(id) ~= "string" or not status[id] or not status[id].unlocked or table.find(out, id) then
			return nil
		end
		table.insert(out, id)
	end
	return out
end

return Flairs
