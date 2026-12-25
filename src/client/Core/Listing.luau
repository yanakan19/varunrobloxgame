--!strict
-- The orders games are listed in.
local Games = require(script.Parent.Games)
local Store = require(script.Parent.Store)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local Listing = {}

-- Latest release first. A game not named here is newer than all of them.
local RELEASED = {
	"FiveInARow",
	"StackUp",
	"TwentyOne",
	"Filler",
	"Chess",
	"Pool",
	"MiniGolf",
	"SeaBattle",
	"Anagrams",
	"CupPong",
	"Flags",
	"MathBattle",
	"WordHunt",
	"WordGuess",
	"DotsAndBoxes",
	"TicTacToe",
	"FourInARow",
}

local function sorted(rank: (Types.GameInfo) -> number): { Types.GameInfo }
	local list = Games.listed()
	local at: { [string]: number } = {}
	for i, info in list do
		at[info.id] = i
	end
	table.sort(list, function(a, b)
		local first, second = rank(a), rank(b)
		if first ~= second then
			return first < second
		end
		return at[a.id] < at[b.id]
	end)
	return list
end

-- The order the server sent: most played first.
function Listing.popular(): { Types.GameInfo }
	local order: { string } = Store.get("popular") or {}
	return sorted(function(info)
		return table.find(order, info.id) or #order + 1
	end)
end

function Listing.alphabetical(): { Types.GameInfo }
	local list = Games.listed()
	table.sort(list, function(a, b)
		return string.lower(a.name) < string.lower(b.name)
	end)
	return list
end

function Listing.newest(): { Types.GameInfo }
	return sorted(function(info)
		return table.find(RELEASED, info.id) or 0
	end)
end

-- Your favourites in the order you chose them, then the rest by popularity.
function Listing.favouritesFirst(): { Types.GameInfo }
	local profile = Store.get("profile")
	local mine: { string } = (profile and profile.favourites) or {}
	local popular = Listing.popular()
	local out = {}
	for _, id in mine do
		for _, info in popular do
			if info.id == id then
				table.insert(out, info)
			end
		end
	end
	for _, info in popular do
		if not table.find(mine, info.id) then
			table.insert(out, info)
		end
	end
	return out
end

return Listing
