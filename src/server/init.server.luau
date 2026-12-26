--!strict
-- Boots the server: every system registers its handlers, then they all start.
local Players = game:GetService("Players")

-- There are no characters in this game.
Players.CharacterAutoLoads = false

local Systems = script.Systems
local Cloud = require(Systems.Cloud)
local Counts = require(Systems.Counts)
local Invites = require(Systems.Invites)
local Leaderboards = require(Systems.Leaderboards)
local Lobby = require(Systems.Lobby)
local Matchmaking = require(Systems.Matchmaking)
local Net = require(Systems.Net)
local Popularity = require(Systems.Popularity)
local Rooms = require(Systems.Rooms)
local Session = require(Systems.Session)
local Shop = require(Systems.Shop)
local Travel = require(Systems.Travel)

Rooms.init()
Travel.init()
Lobby.init()
Invites.init()
Matchmaking.init()
Leaderboards.init()
Session.init()
Shop.init()

Cloud.start()
Rooms.start()
Travel.start()
Counts.start()
Leaderboards.start()
Popularity.start()
Session.start()
-- Last: clients call as soon as the remotes exist.
Net.start()

game:BindToClose(Session.shutdown)
