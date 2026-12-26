local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Lib = require(ReplicatedStorage.Shared.Lib)

local Remotes = Instance.new("Folder")
Remotes.Name = "Remotes"
local ping = Instance.new("RemoteEvent")
ping.Name = "Ping"
ping.Parent = Remotes
local ask = Instance.new("RemoteFunction")
ask.Name = "Ask"
ask.Parent = Remotes
Remotes.Parent = ReplicatedStorage

ping.OnServerEvent:Connect(function(player, n)
	player:SetAttribute("Last", n)
	ping:FireClient(player, Lib.double(n))
end)
ask.OnServerInvoke = function(player, a, b)
	task.wait(0.1)
	return a + b, player.Name
end
Players.PlayerAdded:Connect(function(player)
	player:SetAttribute("Joined", true)
end)
