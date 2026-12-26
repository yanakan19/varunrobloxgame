--!strict
-- The Shop, reached from Personalise: looks only, nothing timed, nothing random and
-- no popups of our own. Try shows an item on this screen until you leave; Buy opens
-- Roblox's own box.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Common = require(script.Parent.Common)
local Confetti = require(script.Parent.Confetti)
local Prices = require(script.Parent.Prices)
local Layout = require(script.Parent.Parent.Core.Layout)
local Net = require(script.Parent.Parent.Core.Net)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local ChessPieces = require(script.Parent.Parent.Games.ChessPieces)
local CupPongArt = require(script.Parent.Parent.Games.CupPongArt)
local LineBoard = require(script.Parent.Parent.Games.LineBoard)
local PoolArt = require(script.Parent.Parent.Games.PoolArt)
local TwentyOneView = require(script.Parent.Parent.Games.TwentyOneView)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Shop = require(game:GetService("ReplicatedStorage").Shared.Shop)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local SAMPLE = 56
local TRIED = 96 -- a sample while it is being tried
local CARD = SAMPLE + 100 -- without the sample's extra height
local GAP = Common.apart(Theme.Gap.s)
local WIDTH = 1280
local LEFT = 352 -- the Supporter pass on wide screens
local SECTIONS = {
	{ "theme", "App themes" },
	{ "style", "Game styles" },
	{ "effect", "Win effect" },
	{ "extra", "Extras" },
}

local ShopScreen = {}

local function state(): Types.ShopState
	return Store.get("shop") or { owned = {}, styles = {} }
end

local function themeInUse(): string
	local settings: Types.Settings? = Store.get("settings")
	return if settings then settings.theme else "light"
end

local function centre(parent: Instance, w: number, h: number, x: number): Frame
	return Kit.group({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, x, 0.5, 0),
		Size = UDim2.fromOffset(w, h),
		Parent = parent,
	})
end

-- The picture at the top of a card, drawn with the game's own art.
local function sample(card: Instance, item: Shop.Item, tall: number)
	local box = Kit.new("Frame", {
		Name = "Sample",
		Position = UDim2.fromOffset(Theme.Gap.s, Theme.Gap.s),
		Size = UDim2.new(1, -2 * Theme.Gap.s, 0, tall),
		Corner = Theme.Corner.button,
		ClipsDescendants = true,
		Theme = { BackgroundColor3 = "well" },
		Parent = card,
	})
	local scale = tall / SAMPLE
	if item.section == "theme" then
		box.BackgroundColor3 = Theme.peek(item.key, "bg")
		Theme.watch(box, function()
			box.BackgroundColor3 = Theme.peek(item.key, "bg")
		end)
		local row = centre(box, 100, math.floor(32 * scale), 0)
		for i, token in { "card", "brand" } :: { Theme.Token } do
			local block = Kit.new("Frame", {
				Position = UDim2.fromScale((i - 1) * 0.54, 0),
				Size = UDim2.fromScale(0.46, 1),
				Corner = 8,
				BackgroundColor3 = Theme.peek(item.key, token),
				Parent = row,
			})
			Kit.outline(block)
		end
	elseif item.key == "chess" then
		local size = math.floor(48 * scale)
		for i, white in { true, false } do
			local holder = centre(box, size, size, (i * 2 - 3) * size * 0.6)
			local piece = ChessPieces.new(if white then 6 else 2, white, nil, holder, true)
			piece.resize(size)
		end
	elseif item.key == "cups" then
		local rx = math.floor(14 * scale)
		for i, token in { "you", "opp" } :: { Theme.Token } do
			local cup = CupPongArt.cup(rx, math.floor(rx * 2.1), token, i == 2, true)
			cup.root.Position = UDim2.new(0.5, (i * 2 - 3) * rx * 1.7, 1, -math.floor(9 * scale))
			cup.root.Parent = box
		end
	elseif item.key == "cloth" then
		box.BackgroundColor3 = PoolArt.PLUM
		Theme.bind(box, {})
		for i, token in { "opp", "accent", "you" } :: { Theme.Token } do
			local ball = centre(box, 16, 16, (i - 2) * 22 - 12)
			ball.BackgroundTransparency = 0
			Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ball })
			Theme.bind(ball, { BackgroundColor3 = token })
			Kit.outline(ball)
		end
		local cue = centre(box, math.floor(52 * scale), 6, 46)
		cue.BackgroundTransparency = 0
		cue.BackgroundColor3 = PoolArt.GOLD
		cue.Rotation = -28
	elseif item.key == "cards" then
		local w = math.floor(28 * scale)
		for i = -1, 1 do
			local face = centre(box, w, math.floor(w * 1.4), i * (w + 8))
			face.BackgroundTransparency = 0
			Kit.new("UICorner", { CornerRadius = UDim.new(0, 4), Parent = face })
			TwentyOneView.back(face, w, true)
		end
	elseif item.key == "discs" then
		local size = math.floor(32 * scale)
		for i, mine in { true, false } do
			local disc = LineBoard.disc(mine, UDim2.fromOffset(size, size), box, "Disc", true)
			disc.Position = UDim2.new(0.5, math.floor((i * 2 - 3) * size * 0.58), 0.5, 0)
		end
	elseif item.key == "stars" then
		for i = -2, 2 do
			local size = math.floor((28 - math.abs(i) * 4) * scale)
			Kit.text("★", size, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, i * 24, 0.5, math.floor((math.abs(i) * 7 - 7) * scale)),
				Size = UDim2.fromOffset(size + 4, size + 4),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.None,
				Theme = { TextColor3 = "near" },
				Parent = box,
			})
		end
	elseif item.key == "messages" then
		local list = if tall > SAMPLE then Shop.PACK else { Shop.PACK[3], Shop.PACK[5] }
		for i, text in list do
			local at = if tall > SAMPLE
				then UDim2.new((i - 1) % 2 / 2, 4, 0, (i - 1) // 2 * 30 + 4)
				else UDim2.new((i - 1) / 2, 4, 0.5, -14)
			Common.chip(text, {
				Position = at,
				Size = UDim2.new(0.5, -8, 0, 28),
				AutomaticSize = Enum.AutomaticSize.None,
				Theme = { TextColor3 = "onBrand", BackgroundColor3 = "brand" },
				Parent = box,
			})
		end
	end
end

local function use(app: any, key: string, on: boolean)
	task.spawn(function()
		local reply = Net.call("ShopUse", { item = key, on = on })
		if reply.ok and reply.data then
			app.applyShop(reply.data)
		else
			app.toast(reply.err or "That did not work. Try again.")
		end
	end)
end

function ShopScreen.open(app: any)
	Router.push("Shop", "side", function(screen)
		local column, scroll = Common.page(screen.frame, if Layout.wide() then WIDTH else 560, 12)
		Common.titleBar(column, "Shop", screen.close, 1)
		local drawn = screen.maid:add(Maid.new())
		local tried: string? = nil
		local draw: () -> ()

		-- A tried theme lasts until you leave.
		local function settle()
			Theme.set(themeInUse())
		end
		screen.maid:add(settle)

		local function try(item: Shop.Item)
			tried = if tried == item.key then nil else item.key
			if item.section == "theme" and tried then
				Theme.set(item.key)
			else
				settle()
			end
			if item.key == "supporter" and tried then
				-- Its themes, one at a time, are on their own cards; this is the flair.
				app.toast("The Supporter flair is by your name below, until you leave.")
			end
			if item.section == "effect" and tried then
				Confetti.stars(app.overlay)
			end
			draw()
		end

		-- Try beside the price, or what you can do with what is yours.
		local function buttons(card: Instance, item: Shop.Item, y: number)
			local row = Kit.group({
				Position = UDim2.fromOffset(Theme.Gap.s, y),
				Size = UDim2.new(1, -2 * Theme.Gap.s, 0, 44),
				Parent = card,
			})
			local shop = state()
			local owned = shop.owned[item.key] == true
			local function main(text: string, kind: Kit.ButtonKind, x: number, onClick: () -> ()): TextButton
				return Common.button(text, kind, onClick, {
					Name = "Main",
					Position = UDim2.fromOffset(x, 0),
					Size = UDim2.new(1, -x, 1, 0),
					TextSize = Theme.Size.Body,
					Parent = row,
				})
			end
			if not owned then
				Common.button(if tried == item.key then "Stop" else "Try", "plain", function()
					try(item)
				end, {
					Name = "Try",
					Size = UDim2.new(0, 52, 1, 0),
					TextSize = Theme.Size.Body,
					Parent = row,
				})
				main(Prices.text(item) or "Buy", "main", 52 + GAP, function()
					local ok = pcall(function()
						MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, item.id)
					end)
					if not ok then
						app.toast("Roblox cannot open the purchase right now.")
					end
				end)
				return
			end
			local on = if item.section == "theme"
				then themeInUse() == item.key
				else shop.styles[item.key] == true
			if item.section == "theme" then
				local button = main(
					if on then "In use" else "Use",
					if on then "plain" else "brand",
					0,
					function()
						if not on then
							tried = nil
							use(app, item.key, true)
						end
					end
				)
				button.Interactable = not on
			elseif item.section == "style" or item.section == "effect" then
				-- Tapping one in use goes back to the usual look.
				main(if on then "In use" else "Use", if on then "plain" else "brand", 0, function()
					use(app, item.key, not on)
				end)
			else
				main("In use", "plain", 0, function() end).Interactable = false
			end
		end

		local function visible(item: Shop.Item): boolean
			return item.id > 0 or state().owned[item.key] == true
		end

		local function itemCard(parent: Instance, item: Shop.Item, props: Kit.Props, tall: number)
			props.Name = "Item_" .. item.key
			props.Corner = Theme.Corner.card
			props.Theme = { BackgroundColor3 = "card" }
			props.Parent = parent
			local card = Kit.new("Frame", props)
			Kit.raise(card)
			sample(card, item, tall)
			Kit.text(item.name, Theme.Size.Body, {
				Position = UDim2.fromOffset(Theme.Gap.s, tall + 16),
				Size = UDim2.new(1, -2 * Theme.Gap.s, 0, 20),
				FontFace = Theme.Title,
				Parent = card,
			})
			buttons(card, item, tall + 44)
		end

		local function supporter(parent: Instance)
			local item = Shop.item("supporter") :: Shop.Item
			if not visible(item) then
				return
			end
			local showing = tried == item.key
			local card = Kit.new("Frame", {
				Name = "Item_supporter",
				Size = UDim2.new(1, 0, 0, if showing then 192 else 148),
				LayoutOrder = 1,
				Corner = Theme.Corner.card,
				Theme = { BackgroundColor3 = "card" },
				Parent = parent,
			})
			Kit.raise(card)
			Common.flair("supporter", 56, { Position = UDim2.fromOffset(12, 14), Parent = card })
			Kit.text("Supporter pass", Theme.Size.Heading, {
				Position = UDim2.fromOffset(80, 12),
				Size = UDim2.new(1, -92, 0, 24),
				FontFace = Theme.Title,
				Parent = card,
			})
			Common.lines("Supporter flair, 4 app themes, a message pack", Theme.Size.Label, "quiet", {
				Position = UDim2.fromOffset(80, 40),
				Size = UDim2.new(1, -92, 0, 40),
				AutomaticSize = Enum.AutomaticSize.None,
				Parent = card,
			})
			if showing then
				Common.nameTag(card, Players.LocalPlayer.DisplayName, { "supporter" }, {
					Position = UDim2.fromOffset(12, 88),
					Size = UDim2.new(1, -24, 0, 32),
				})
			end
			buttons(card, item, if showing then 136 else 92)
		end

		local function section(parent: Instance, id: string, title: string, across: number, order: number)
			local list: { Shop.Item } = {}
			for _, item in Shop.items do
				if item.section == id and visible(item) then
					table.insert(list, item)
				end
			end
			if #list == 0 then
				return
			end
			local box = Kit.group({
				Name = "Section_" .. id,
				Size = UDim2.new(1, 0, 0, 0),
				LayoutOrder = order,
				Parent = parent,
			})
			Common.section(box, title, 0)
			local y = 44
			for first = 1, #list, across do
				local tall = SAMPLE
				for i = first, math.min(#list, first + across - 1) do
					if list[i].key == tried then
						tall = TRIED
					end
				end
				for i = first, math.min(#list, first + across - 1) do
					local at = i - first
					itemCard(box, list[i], {
						Position = UDim2.new(at / across, at * GAP / across, 0, y),
						Size = UDim2.new(1 / across, -GAP * (across - 1) / across, 0, CARD + tall - SAMPLE),
					}, if list[i].key == tried then TRIED else SAMPLE)
				end
				y += CARD + tall - SAMPLE + GAP
			end
			box.Size = UDim2.new(1, 0, 0, y)
		end

		function draw()
			drawn:clean()
			local wide = Layout.wide()
			local body = drawn:add(Kit.group({
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 2,
				Parent = column,
			}))
			local function stack(props: Kit.Props): Frame
				props.BackgroundTransparency = 1
				props.AutomaticSize = Enum.AutomaticSize.Y
				return Kit.new("Frame", props, { Kit.stack("y", Common.apart(Theme.Gap.m)) })
			end
			local left, right
			if wide then
				left = stack({ Size = UDim2.fromOffset(LEFT, 0), Parent = body })
				right = stack({
					Position = UDim2.fromOffset(LEFT + Theme.Gap.xl, 0),
					Size = UDim2.new(1, -LEFT - Theme.Gap.xl, 0, 0),
					Parent = body,
				})
				-- With no Supporter pass on sale the rest takes the whole width.
				if not visible(Shop.item("supporter") :: Shop.Item) then
					right.Position, right.Size = UDim2.new(), UDim2.fromScale(1, 0)
				end
			else
				left = stack({ Size = UDim2.new(1, 0, 0, 0), Parent = body })
				right = left
			end
			supporter(left)
			for order, entry in SECTIONS do
				-- One card a row on a small phone, or a price would not fit its button.
				local across = if wide then 4 elseif Layout.size().X < 360 then 1 else 2
				section(right, entry[1], entry[2], across, order + 1)
			end
		end

		draw()
		screen.maid:add(Store.watch("shop", function()
			if drawn.items[1] then
				draw()
			end
		end))
		screen.maid:add(Store.watch("settings", function()
			if drawn.items[1] then
				draw()
			end
		end))
		screen.maid:add(Layout.watch(function()
			if drawn.items[1] then
				draw()
			end
		end))
		screen.maid:add(Prices.watch(Shop.items, function()
			draw()
		end))
		Common.centreColumn(column, scroll, screen.maid)
		-- Ask again about anything Roblox could not say before.
		task.spawn(function()
			local reply = Net.call("ShopRefresh", {})
			if reply.ok and reply.data then
				Store.set("shop", reply.data)
			end
		end)
	end)
end

return ShopScreen
