--!strict
-- Loads rules for the games in the catalog. A game whose folder is not there yet
-- is simply unavailable.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Catalog = require(Shared.Catalog)
local Types = require(Shared.Types)

local Games = {}

local loaded: { [string]: Types.Rules | false } = {}

function Games.rules(gameId: unknown): Types.Rules?
	if type(gameId) ~= "string" or not Catalog.byId[gameId] then
		return nil
	end
	local cached = loaded[gameId]
	if cached ~= nil then
		return cached or nil
	end
	local folder = Shared.Games:FindFirstChild(gameId)
	local module = folder and folder:FindFirstChild("Rules")
	local ok, rules = false, nil :: any
	if module and module:IsA("ModuleScript") then
		ok, rules = pcall(require, module)
	end
	if not ok then
		warn(`[Games] {gameId} is unavailable: {rules or "no Rules module"}`)
		loaded[gameId] = false
		return nil
	end
	loaded[gameId] = rules :: Types.Rules
	return rules :: Types.Rules
end

function Games.ids(): { string }
	local ids = {}
	for _, info in Catalog.list do
		if Games.rules(info.id) then
			table.insert(ids, info.id)
		end
	end
	return ids
end

return Games
