--!strict
-- "14 playing now": per game, summed over every server.
--
-- Budget: each server with players writes 1 item and reads one per server every
-- 20 s, so 3 x S x (S + 1) units a minute for S servers, against an allowance of
-- 1000 + 120 x players. With ~50 players a server that holds to ~2000 servers;
-- a read is capped at 200 items, past which the figure is a floor.
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cloud = require(script.Parent.Cloud)
local Games = require(script.Parent.Games)
local Matchmaking = require(script.Parent.Matchmaking)
local Net = require(script.Parent.Net)
local Rooms = require(script.Parent.Rooms)
local Types = require(ReplicatedStorage.Shared.Types)

local PERIOD = 20
local TTL = 60

local Counts = {}

local others: Types.Counts = {}
local pushed: Types.Counts = {}
local pending = false
local map: MemoryStoreSortedMap? = nil

local function here(): Types.Counts
	local playing, waiting = Rooms.playing(), Matchmaking.waiting()
	local counts: Types.Counts = {}
	for _, gameId in Games.ids() do
		counts[gameId] = { playing = playing[gameId] or 0, waiting = waiting[gameId] or 0 }
	end
	return counts
end

function Counts.get(): Types.Counts
	local counts = here()
	for gameId, count in counts do
		local other = others[gameId]
		if other then
			count.playing += other.playing
			count.waiting += other.waiting
		end
	end
	return counts
end

local function push()
	local counts = Counts.get()
	local same = true
	for gameId, count in counts do
		local old = pushed[gameId]
		if not old or old.playing ~= count.playing or old.waiting ~= count.waiting then
			same = false
			break
		end
	end
	if same then
		return
	end
	pushed = counts
	for _, player in Players:GetPlayers() do
		Net.push(player.UserId, "counts", counts)
	end
end

-- Local changes show at once (batched so a burst sends one update).
local function soon()
	if pending then
		return
	end
	pending = true
	task.delay(0.3, function()
		pending = false
		push()
	end)
end

local function shared(): MemoryStoreSortedMap?
	if not map then
		Cloud.try("counts map", function()
			map = MemoryStoreService:GetSortedMap("Counts")
		end)
	end
	return map
end

local function sync()
	local countsMap = shared()
	if not countsMap or #Players:GetPlayers() == 0 then
		return
	end
	Cloud.try("counts write", function()
		countsMap:SetAsync(Cloud.jobId, here(), TTL)
	end)
	local ok, items = Cloud.try("counts read", function()
		return countsMap:GetRangeAsync(Enum.SortDirection.Ascending, 200)
	end)
	if not ok then
		return
	end
	local sum: Types.Counts = {}
	for _, item in items do
		if item.key ~= Cloud.jobId then
			for gameId, count in item.value do
				local total = sum[gameId] or { playing = 0, waiting = 0 }
				total.playing += count.playing
				total.waiting += count.waiting
				sum[gameId] = total
			end
		end
	end
	others = sum
	push()
end

function Counts.start()
	Rooms.onChanged(soon)
	Matchmaking.onChanged(soon)
	task.spawn(function()
		while true do
			sync()
			task.wait(PERIOD)
		end
	end)
end

function Counts.shutdown()
	local countsMap = shared()
	if countsMap then
		Cloud.try("counts remove", function()
			countsMap:RemoveAsync(Cloud.jobId)
		end)
	end
end

return Counts
