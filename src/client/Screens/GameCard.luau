--!strict
-- A game as a card: picture, name, one line, and the star that makes it a favourite.
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Store = require(script.Parent.Parent.Core.Store)
local Images = require(script.Parent.Parent.Ui.Images)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local GameCard = {}

-- What a card needs besides its width and its picture.
local TEXT = 87

function GameCard.height(icon: number): number
	return icon + TEXT
end

function GameCard.favourite(gameId: string): boolean
	local profile = Store.get("profile")
	return profile ~= nil and profile.favourites ~= nil and table.find(profile.favourites, gameId) ~= nil
end

-- A 44 px button holding the star. It follows the profile until `maid` is cleaned.
-- `small` draws a smaller star, so that on a card it stays clear of the picture.
function GameCard.star(
	app: any,
	gameId: string,
	maid: Maid.Maid,
	props: Kit.Props,
	small: boolean?
): TextButton
	local all: Kit.Props = { Name = "Star", Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1 }
	for key, value in props do
		all[key] = value
	end
	local button: TextButton = Kit.new("TextButton", all)
	-- Filled or outline picture where the sheet is in; a glyph until then.
	local picture = Icons.ui("star", if small then 18 else 24, "line", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = button,
	})
	local _, outline = Images.icon("ui:starOutline")
	local _, filled = Images.icon("ui:star")
	local star = not picture
		and Kit.text("★", if small then Theme.Size.Heading else Theme.Size.Title, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			Theme = { TextColor3 = "line" },
			Parent = button,
		})
	if star then
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "edge" }, Parent = star })
	end
	local function paint()
		local on = GameCard.favourite(gameId)
		button:SetAttribute("On", on)
		if picture then
			picture.ImageRectOffset = if on then filled else outline
			Theme.bind(picture, { ImageColor3 = if on then "accent" else "quiet" })
		elseif star then
			Theme.bind(star, { TextColor3 = if on then "accent" else "line" })
		end
	end
	paint()
	maid:add(Store.watch("profile", paint))
	Common.tappable(button, function()
		app.favourite(gameId, not GameCard.favourite(gameId))
	end)
	return button
end

function GameCard.new(
	app: any,
	info: Types.GameInfo,
	width: number,
	icon: number,
	maid: Maid.Maid,
	parent: Instance
): TextButton
	local card: TextButton = Kit.new("TextButton", {
		Name = info.id,
		Size = UDim2.fromOffset(width, GameCard.height(icon)),
		Corner = Theme.Corner.card,
		Theme = { BackgroundColor3 = "card" },
		Parent = parent,
	})
	Kit.outline(card)
	Kit.sink(card, Kit.lip(card))
	Icons.draw(info.id, icon, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, Theme.Gap.l),
		Parent = card,
	})
	local function line(text: string, size: number, y: number, props: Kit.Props)
		props.Position = UDim2.fromOffset(Theme.Gap.s, y)
		props.Size = UDim2.new(1, -Theme.Gap.l, 0, math.ceil(size * 1.3))
		props.TextXAlignment = Enum.TextXAlignment.Center
		props.Parent = card
		Kit.text(text, size, props)
	end
	line(info.name, Theme.Size.Body, icon + 28, { FontFace = Theme.Title })
	line(info.blurb, Theme.Size.Label, icon + 53, { Theme = { TextColor3 = "quiet" } })
	GameCard.star(app, info.id, maid, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = card,
	}, true)
	Common.tappable(card, function()
		app.openGame(info.id)
	end)
	return card
end

-- A game that is not built yet: blacked out, and nothing happens when tapped.
function GameCard.soon(info: Types.GameInfo, width: number, icon: number, parent: Instance): Frame
	local card: Frame = Kit.new("Frame", {
		Name = info.id,
		Size = UDim2.fromOffset(width, GameCard.height(icon)),
		Corner = Theme.Corner.card,
		Theme = { BackgroundColor3 = "edge" },
		Parent = parent,
	})
	Kit.outline(card)
	local function line(name: string, text: string, size: number, y: number, fade: number)
		Kit.text(text, size, {
			Name = name,
			Position = UDim2.new(0, Theme.Gap.s, 0, y),
			Size = UDim2.new(1, -Theme.Gap.l, 0, math.ceil(size * 1.3)),
			TextXAlignment = Enum.TextXAlignment.Center,
			Theme = { TextColor3 = "onBrand" },
			TextTransparency = fade,
			Parent = card,
		})
	end
	line("Mark", "?", Theme.Size.Display, Theme.Gap.l + icon // 2 - 26, 0.6)
	line("Game", info.name, Theme.Size.Body, icon + 28, 0.35)
	line("Soon", "Coming soon", Theme.Size.Label, icon + 53, 0.2)
	return card
end

return GameCard
