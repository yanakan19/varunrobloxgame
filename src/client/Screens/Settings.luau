--!strict
-- The Settings tab. Every change works at once and is saved.
local Common = require(script.Parent.Common)
local Leaderboard = require(script.Parent.Leaderboard)
local Prices = require(script.Parent.Prices)
local Reset = require(script.Parent.Reset)
local WhatsNew = require(script.Parent.WhatsNew)
local Layout = require(script.Parent.Parent.Core.Layout)
local Net = require(script.Parent.Parent.Core.Net)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Shop = require(game:GetService("ReplicatedStorage").Shared.Shop)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local THEMES = { "dark", "light" }
local INVITES = { "everyone", "friends", "nobody" }

local Screen = {}

local function current(): Types.Settings
	return Store.get("settings")
end

-- A line of words with something at its right.
local function line(parent: Instance, label: string, order: number, right: number): Frame
	local row = Kit.group({ Size = UDim2.new(1, 0, 0, 48), LayoutOrder = order, Parent = parent })
	Kit.text(label, Theme.Size.Body, { Size = UDim2.new(1, -right, 1, 0), Parent = row })
	return row
end

local function draw(parent: Frame, app: any, maid: Maid.Maid)
	local wide = Layout.wide()
	local column, scroll = Common.page(parent, if wide then 1040 else 560, Common.apart(Theme.Gap.l))

	local function change(key: string, value: any)
		local settings: any = table.clone(current() :: any)
		settings[key] = value
		app.saveSettings(settings)
	end
	local function switch(panel: Instance, label: string, key: string, order: number)
		Common.switch(panel, label, (current() :: any)[key], function(value)
			change(key, value)
			if key == "leaderboards" then
				Leaderboard.forget()
			end
		end, order)
	end
	local function heading(panel: Instance, label: string, order: number)
		Common.lines(label, Theme.Size.Label, "quiet", { LayoutOrder = order, Parent = panel })
	end
	-- Choices under a heading, with room for their outlines.
	local function choice(panel: Instance, labels: { string }, at: number?, pick: (number) -> ())
		local room =
			Kit.group({ Size = UDim2.new(1, 0, 0, 44 + Common.apart(0)), LayoutOrder = 2, Parent = panel })
		Common.pills(room, labels, at, pick, { Position = UDim2.fromOffset(0, Theme.Outline) })
	end

	local left: Instance = column
	local right: Instance = column
	if wide then
		local row = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = column,
		})
		local gap = Common.apart(Theme.Gap.l)
		local function half(x: number, offset: number): Frame
			return Kit.group({
				Position = UDim2.new(x, offset, 0, 0),
				Size = UDim2.new(0.5, -gap / 2, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Parent = row,
			}, { Kit.stack("y", Common.apart(Theme.Gap.l)) })
		end
		left = half(0, 0)
		right = half(0.5, gap / 2)
	end

	local first = Common.panel(left, 8, 1)
	heading(first, "Theme", 1)
	choice(first, { "Dark", "Light" }, table.find(THEMES, current().theme), function(i)
		change("theme", THEMES[i])
	end)
	switch(first, "Sound", "sound", 3)
	switch(first, "Vibration", "haptics", 4)
	switch(first, "Less movement", "lessMovement", 5)
	switch(first, "Colour-blind symbols", "colourBlind", 6)

	local second = Common.panel(right, 8, 2)
	heading(second, "Who can invite me", 1)
	Common.pills(
		second,
		{ "Everyone", "Friends", "Nobody" },
		table.find(INVITES, current().invites),
		function(i)
			change("invites", INVITES[i])
		end,
		{ LayoutOrder = 2 }
	)
	switch(second, "Show me on leaderboards", "leaderboards", 3)
	switch(second, "Quick messages from opponents", "quickMessages", 4)
	local again = line(second, "How to Play popups", 5, 132)
	Common.button("Show again", "plain", function()
		local settings: any = table.clone(current() :: any)
		settings.howToSeen = {}
		Store.set("settings", settings)
		task.spawn(function()
			local reply = Net.call("Settings", { clearSeen = true })
			app.toast(if reply.ok then "How to Play will show again." else reply.err or "Try again.")
		end)
	end, {
		Name = "ShowAgain",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Theme.Outline, 0, 0),
		Size = UDim2.fromOffset(120, 44),
		TextSize = Theme.Size.Body,
		Parent = again,
	})

	local third = Common.panel(right, 8, 3)
	local news = line(third, `Version {WhatsNew.latest()}`, 1, 140)
	Common.button("What's New", "plain", function()
		WhatsNew.open()
	end, {
		Name = "WhatsNew",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Theme.Outline, 0, 0),
		Size = UDim2.fromOffset(128, 44),
		TextSize = Theme.Size.Body,
		Parent = news,
	})

	Reset.rows(right, app, 4)

	Common.centreColumn(column, scroll, maid)
end

function Screen.build(parent: Frame, app: any, maid: Maid.Maid)
	local page = maid:add(Maid.new())
	local drawn: boolean? = nil
	local function redraw()
		drawn = Layout.wide()
		page:clean()
		draw(page:add(Kit.group({ Parent = parent })), app, page)
	end
	maid:add(Layout.watch(function()
		if drawn ~= Layout.wide() then
			redraw()
		end
	end))
	-- The reset rows follow what the server says.
	local shown = Store.get("shop")
	maid:add(Store.watch("shop", function(shop)
		if shop ~= shown then
			shown = shop
			redraw()
		end
	end))
	maid:add(Prices.watch({ Shop.item("reset") :: Shop.Item }, redraw))
end

return Screen
