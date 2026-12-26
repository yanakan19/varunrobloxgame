--!strict
-- Finds a game's modules. A game is only offered when its rules and view both exist.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Types = require(ReplicatedStorage.Shared.Types)

local Games = {}

local views = script.Parent.Parent:FindFirstChild("Games") :: Instance
local load: (Instance) -> any = require :: any

local function shared(id: string, name: string): Instance?
	local all = ReplicatedStorage.Shared:FindFirstChild("Games")
	local folder = all and all:FindFirstChild(id)
	return folder and folder:FindFirstChild(name)
end

function Games.has(id: string): boolean
	return Catalog.byId[id] ~= nil
		and shared(id, "Rules") ~= nil
		and views:FindFirstChild(id .. "View") ~= nil
end

-- Played alone to practise; it has no computer opponent.
function Games.solo(id: string): boolean
	local info = Catalog.byId[id]
	return info ~= nil and info.solo == true
end

function Games.hasCpu(id: string): boolean
	return not Games.solo(id) and shared(id, "Cpu") ~= nil
end

function Games.available(): { Types.GameInfo }
	local out = {}
	for _, game in Catalog.list do
		if Games.has(game.id) then
			table.insert(out, game)
		end
	end
	return out
end

-- What grids and tiles list: another way of playing a game lives inside that game.
function Games.listed(): { Types.GameInfo }
	local out = {}
	for _, game in Games.available() do
		if not game.variantOf then
			table.insert(out, game)
		end
	end
	return out
end

-- In the catalogue but not built yet: shown as coming soon, and cannot be opened.
function Games.soon(): { Types.GameInfo }
	local out = {}
	for _, game in Catalog.list do
		if not Games.has(game.id) and not game.variantOf then
			table.insert(out, game)
		end
	end
	return out
end

function Games.base(id: string): string
	local info = Catalog.byId[id]
	return if info and info.variantOf then info.variantOf else id
end

-- Every way of playing `id`'s game that exists here, the usual one first.
function Games.family(id: string): { string }
	local base = Games.base(id)
	local out = { base }
	for _, game in Games.available() do
		if game.variantOf == base then
			table.insert(out, game.id)
		end
	end
	return out
end

-- A name that tells the ways of playing apart, for records.
function Games.title(id: string): string
	local info = Catalog.byId[id]
	if info and not info.variantOf and info.variant and #Games.family(id) > 1 then
		return `{info.name}: {info.variant}`
	end
	return Games.name(id)
end

function Games.name(id: string): string
	local info = Catalog.byId[id]
	return if info then info.name else id
end

function Games.info(id: string): Types.GameInfo?
	return Catalog.byId[id]
end

function Games.rules(id: string): any
	return load(shared(id, "Rules") :: Instance)
end

function Games.cpu(id: string): any
	return load(shared(id, "Cpu") :: Instance)
end

function Games.view(id: string): any
	return load(views:FindFirstChild(id .. "View") :: Instance)
end

return Games
