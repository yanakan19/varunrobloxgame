--!strict
-- Friends who are online, those in the game first.
local Common = require(script.Parent.Common)
local Friends = require(script.Parent.Parent.Core.Friends)
local Layout = require(script.Parent.Parent.Core.Layout)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)

local REFRESH = 30

local Screen = {}

function Screen.build(parent: Frame, app: any, maid: Maid.Maid)
	local column = Common.page(parent, math.min(Layout.COLUMN, 560), 10)
	Kit.text("Friends", 28, { Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 1, Parent = column })
	local body = Kit.group({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = column,
	}, { Kit.stack("y", 8) })

	local rows = maid:add(Maid.new())
	local function draw(list: { Friends.Friend }?, loaded: boolean)
		rows:clean()
		if not loaded then
			rows:add(Common.empty(body, "Finding your friends", "One moment."))
			return
		end
		if not list then
			local box = rows:add(Common.empty(body, "Could not load friends", "Roblox did not answer."))
			Common.button("Try again", "soft", function()
				draw(nil, false)
				task.spawn(function()
					draw(Friends.online(), true)
				end)
			end, { LayoutOrder = 3, Parent = box })
			return
		end
		if #list == 0 then
			local box =
				rows:add(Common.empty(body, "No friends online", "Start a room and send them an invite."))
			Common.button("Invite friends", "primary", function()
				app.inviteFriend(nil)
			end, { LayoutOrder = 3, Parent = box })
			return
		end
		for i, friend in list do
			local row = rows:add(Kit.new("TextButton", {
				Name = "Friend",
				Size = UDim2.new(1, 0, 0, 72),
				LayoutOrder = i,
				Corner = 16,
				Theme = { BackgroundColor3 = "card" },
				Parent = body,
			}))
			Common.tappable(row, function()
				app.showProfile(friend.userId, friend.name)
			end)
			Kit.avatar(friend.userId, 48, { Position = UDim2.fromOffset(12, 12), Parent = row })
			Kit.text(friend.name, 17, {
				Position = UDim2.fromOffset(72, 14),
				Size = UDim2.new(1, -184, 0, 22),
				FontFace = Theme.Bold,
				Parent = row,
			})
			local versus = app.versus[friend.userId]
			local detail = if friend.inGame then "In this game" else "Online"
			if versus and Common.played(versus.total) > 0 then
				detail = Common.headline(versus.total, friend.name)
			end
			Kit.text(detail, 13, {
				Position = UDim2.fromOffset(72, 40),
				Size = UDim2.new(1, -184, 0, 18),
				Theme = { TextColor3 = if friend.inGame then "good" else "quiet" },
				Parent = row,
			})
			Common.button("Invite", "soft", function()
				app.inviteFriend(friend)
			end, {
				Name = "Invite",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -12, 0.5, 0),
				Size = UDim2.fromOffset(92, 44),
				TextSize = 15,
				Parent = row,
			})
		end
	end

	draw(nil, false)
	-- The thread is cancelled when the tab is left.
	maid:add(task.spawn(function()
		local list = Friends.online()
		draw(list, true)
		while true do
			task.wait(REFRESH)
			list = Friends.online() or list
			draw(list, true)
		end
	end))
end

return Screen
