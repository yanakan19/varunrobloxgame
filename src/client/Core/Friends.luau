--!strict
-- Who is online, and Roblox's own invite for people who are not in the game.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

local Friends = {}

export type Friend = { userId: number, name: string, inGame: boolean }

-- Yields. Nil when Roblox could not be asked. People already in the game come first.
function Friends.online(): { Friend }?
	local ok, raw = pcall(function()
		return (Players.LocalPlayer :: any):GetFriendsOnlineAsync(200)
	end)
	if not ok then
		return nil
	end
	local list: { Friend } = {}
	for _, entry in raw :: { any } do
		table.insert(list, {
			userId = entry.VisitorId,
			name = entry.DisplayName or entry.UserName,
			inGame = entry.PlaceId == game.PlaceId,
		})
	end
	table.sort(list, function(a, b)
		if a.inGame ~= b.inGame then
			return a.inGame
		end
		return string.lower(a.name) < string.lower(b.name)
	end)
	return list
end

-- Opens Roblox's invite prompt carrying the room code. Returns false if it cannot.
function Friends.prompt(code: string, userId: number?): boolean
	local ok = pcall(function()
		local player = Players.LocalPlayer
		assert(SocialService:CanSendGameInviteAsync(player, userId or 0))
		local options = Instance.new("ExperienceInviteOptions")
		options.LaunchData = HttpService:JSONEncode({ code = code })
		if userId then
			options.InviteUser = userId
		end
		SocialService:PromptGameInvite(player, options)
	end)
	return ok
end

return Friends
