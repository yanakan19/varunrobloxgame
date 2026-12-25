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

function Games.hasCpu(id: string): boolean
	return shared(id, "Cpu") ~= nil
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
