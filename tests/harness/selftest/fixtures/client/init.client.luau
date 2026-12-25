local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Board = require("./Client/Ui/Board")
local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
Board.build(player:WaitForChild("PlayerGui"), remotes:WaitForChild("Ping"))
