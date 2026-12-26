--!strict
-- Which games have been played most in the last 7 days, over all servers.
--
-- One sorted map with a bucket per UTC day: {[gameId] = matches started}. Budget
-- per server: one update a minute when it has started matches, and 7 reads every
-- 5 minutes, whatever the number of players.
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Games = require(script.Parent.Games)
local Catalog = require(ReplicatedStorage.Shared.Catalog)

local DAYS = 7
local TTL = (DAYS + 1) * 86400
local WRITE_EVERY = 60
local READ_EVERY = 5 * 60
local ENOUGH = 200 -- fewer matches than this in the week says nothing
-- Until there are enough, and to settle ties. Games not named follow in catalog order.
local PICKED = {
	"FourInARow",
	"TicTacToe",
	"Pool",
	"CupPong",
	"WordHunt",
	"SeaBattle",
	"DotsAndBoxes",
	"MiniGolf",
	"WordGuess",
	"Chess",
	"Darts",
	"Anagrams",
}

local Popularity = {}

local pending: { [string]: number } = {}
local totals: { [string]: number } = {}
local map: MemoryStoreSortedMap? = nil

local function shared(): MemoryStoreSortedMap?
	if not map then
		Cloud.try("popularity map", function()
			map = MemoryStoreService:GetSortedMap("Popular")
		end)
	end
	return map
end

local function today(): number
	return math.floor(os.time() / 86400)
end

function Popularity.started(gameId: string)
	pending[gameId] = (pending[gameId] or 0) + 1
end

function Popularity.flush()
	local buckets = shared()
	if not buckets or not next(pending) then
		return
	end
	local adding = pending
	pending = {}
	local ok = Cloud.try("popularity write", function()
		buckets:UpdateAsync(tostring(today()), function(old: any)
			local counts = old or {}
			for gameId, count in adding do
				counts[gameId] = (counts[gameId] or 0) + count
			end
			return counts, today()
		end, TTL)
	end)
	if not ok then
		for gameId, count in adding do
			pending[gameId] = (pending[gameId] or 0) + count
		end
	end
end

function Popularity.refresh()
	local buckets = shared()
	if not buckets then
		return
	end
	local sum: { [string]: number } = {}
	for back = 0, DAYS - 1 do
		local ok, counts = Cloud.try("popularity read", function()
			return (buckets:GetAsync(tostring(today() - back)))
		end)
		if not ok then
			return -- keep what we had
		end
		for gameId, count in (counts or {}) :: { [string]: number } do
			sum[gameId] = (sum[gameId] or 0) + count
		end
	end
	totals = sum
end

-- Every playable game, most played first.
function Popularity.order(): { string }
	local rank: { [string]: number } = {}
	for index, gameId in PICKED do
		rank[gameId] = index
	end
	for index, info in Catalog.list do
		rank[info.id] = rank[info.id] or #PICKED + index
	end
	local all = 0
	for _, count in totals do
		all += count
	end
	local ids = Games.ids()
	table.sort(ids, function(a: string, b: string)
		if all >= ENOUGH then
			local first, second = totals[a] or 0, totals[b] or 0
			if first ~= second then
				return first > second
			end
		end
		return rank[a] < rank[b]
	end)
	return ids
end

function Popularity.start()
	task.spawn(Popularity.refresh)
	task.spawn(function()
		local waited = 0
		while true do
			task.wait(WRITE_EVERY)
			Popularity.flush()
			waited += WRITE_EVERY
			if waited >= READ_EVERY then
				waited = 0
				Popularity.refresh()
			end
		end
	end)
end

return Popularity
