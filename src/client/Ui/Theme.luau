--!strict
-- Colours and type. Never write a Color3 in a screen or a game view: bind a token
-- here so the light/dark switch reaches it.
local TweenService = game:GetService("TweenService")

export type Token =
	| "bg" -- page
	| "card" -- raised surface
	| "well" -- sunken surface: boards, tracks, empty cells
	| "line" -- hairlines and dots
	| "text"
	| "quiet" -- secondary text
	| "you" -- always the local player
	| "youSoft"
	| "opp" -- always the opponent
	| "oppSoft"
	| "good" -- correct
	| "near" -- almost (word games)
	| "bad" -- wrong
	| "ink" -- strongest fill (game pieces, toasts)
	| "onInk" -- text on `ink`
	| "onColor" -- text on you / opp / good / near / bad
	| "brand" -- the purple of the store pictures
	| "onBrand" -- text on `brand`
	| "accent" -- yellow: the main button
	| "onAccent" -- text on `accent`
	| "edge" -- outlines and bottom edges

local palettes: { [string]: { [Token]: Color3 } } = {
	light = {
		bg = Color3.fromHex("F1EBFF"),
		card = Color3.fromHex("FFFFFF"),
		well = Color3.fromHex("E2D8FA"),
		line = Color3.fromHex("CBBBF0"),
		text = Color3.fromHex("241640"),
		quiet = Color3.fromHex("64558C"),
		you = Color3.fromHex("1F5FC9"),
		youSoft = Color3.fromHex("D3E2FF"),
		opp = Color3.fromHex("BF3328"),
		oppSoft = Color3.fromHex("FFD9D4"),
		good = Color3.fromHex("1A7542"),
		near = Color3.fromHex("8F5600"),
		bad = Color3.fromHex("6B6288"),
		ink = Color3.fromHex("241640"),
		onInk = Color3.fromHex("FFFFFF"),
		onColor = Color3.fromHex("FFFFFF"),
		brand = Color3.fromHex("6638D2"),
		onBrand = Color3.fromHex("FFFFFF"),
		accent = Color3.fromHex("FFD84D"),
		onAccent = Color3.fromHex("241640"),
		edge = Color3.fromHex("241640"),
	},
	dark = {
		bg = Color3.fromHex("1A1130"),
		card = Color3.fromHex("2A1E4C"),
		well = Color3.fromHex("120B24"),
		line = Color3.fromHex("49397A"),
		text = Color3.fromHex("FFFFFF"),
		quiet = Color3.fromHex("BBAEDD"),
		you = Color3.fromHex("5AA5FF"),
		youSoft = Color3.fromHex("24366B"),
		opp = Color3.fromHex("FF7D70"),
		oppSoft = Color3.fromHex("5E2647"),
		good = Color3.fromHex("4FD68A"),
		near = Color3.fromHex("FFB02E"),
		bad = Color3.fromHex("9589B8"),
		ink = Color3.fromHex("FFFFFF"),
		onInk = Color3.fromHex("241640"),
		onColor = Color3.fromHex("1A1130"),
		brand = Color3.fromHex("7B4DF0"),
		onBrand = Color3.fromHex("FFFFFF"),
		accent = Color3.fromHex("FFD84D"),
		onAccent = Color3.fromHex("241640"),
		edge = Color3.fromHex("0C0618"),
	},
}

-- The Shop's themes: the dark or light palette with its own surfaces. The colours
-- that mean something (you, opp, good, near, bad) stay as they are.
local function variant(base: string, surfaces: { [string]: string }): { [Token]: Color3 }
	local out = table.clone(palettes[base])
	for token, hex in surfaces do
		out[token :: Token] = Color3.fromHex(hex)
	end
	return out
end

-- stylua: ignore
do
	palettes.midnight = variant("dark", {
		bg = "0B1026", card = "1A2346", well = "060A18", line = "34447E", quiet = "AFC0EE",
		youSoft = "1C3470", oppSoft = "4E2340", brand = "3F62D9", edge = "03050F",
	})
	palettes.ocean = variant("dark", {
		bg = "04262C", card = "0A3840", well = "02171B", line = "1B6670", quiet = "A5D8DA",
		youSoft = "123A66", oppSoft = "542B38", brand = "0B7A75", edge = "010F12",
	})
	palettes.candy = variant("light", {
		bg = "FFE9F5", card = "FFFFFF", well = "FFD6EC", line = "F5AFD3", quiet = "7D3F66",
		brand = "B5246F", edge = "3A1630", ink = "3A1630", text = "3A1630", onAccent = "3A1630",
	})
	palettes.forest = variant("dark", {
		bg = "0F2115", card = "1B3524", well = "08150D", line = "3D6B48", quiet = "B9D8B4",
		youSoft = "183A62", oppSoft = "56303A", brand = "35783F", edge = "050D07",
	})
end
local DARK = { dark = true, midnight = true, ocean = true, forest = true }

local TITLE = "rbxasset://fonts/families/FredokaOne.json"
local READ = "rbxasset://fonts/families/Nunito.json"

local Theme = {
	name = "dark" :: string,
	-- Titles, buttons and scores.
	Title = Font.new(TITLE),
	-- Everything that is read.
	Regular = Font.new(READ, Enum.FontWeight.Regular),
	Medium = Font.new(READ, Enum.FontWeight.Medium),
	Bold = Font.new(READ, Enum.FontWeight.Bold),
	-- The only text sizes, gaps and corners outside the game boards.
	Size = { Display = 40, Title = 28, Heading = 20, Body = 16, Label = 14, Tag = 12 },
	Gap = { xs = 4, s = 8, m = 12, l = 16, xl = 24, xxl = 32 },
	Corner = { button = 16, card = 20, key = 12 }, -- key: keys and tiles in games
	Outline = 3,
	Edge = 5, -- the thick bottom edge of cards and buttons
}

-- Strong keys: a weak entry can vanish while its instance is still on screen,
-- because the engine's own hold on an instance does not count.
local bound: { [Instance]: { [string]: Token } } = {}

local function tokensOf(instance: Instance): { [string]: Token }
	local current = bound[instance]
	if not current then
		current = {}
		bound[instance] = current
		instance.Destroying:Once(function()
			bound[instance] = nil
		end)
	end
	return current
end

local watchers: { [Instance]: () -> () } = {}

-- Calls `fn` after every theme change, for as long as `instance` lives.
function Theme.watch(instance: Instance, fn: () -> ())
	watchers[instance] = fn
	instance.Destroying:Once(function()
		watchers[instance] = nil
	end)
end

-- Whether the theme in use is a dark one.
function Theme.isDark(): boolean
	return DARK[Theme.name] == true
end

-- A colour from a theme that may not be the one in use, to show a sample of it.
function Theme.peek(name: string, token: Token): Color3
	return (palettes[name] or palettes.light)[token]
end

function Theme.color(token: Token): Color3
	return palettes[Theme.name][token]
end

-- Theme.bind(label, { TextColor3 = "text" }). Call again to change a token.
function Theme.bind(instance: Instance, tokens: { [string]: Token })
	local current = tokensOf(instance)
	local target: any = instance
	for property, token in tokens do
		current[property] = token
		target[property] = Theme.color(token)
	end
end

-- Same as bind, but glides to the new colour.
function Theme.glide(instance: Instance, tokens: { [string]: Token }, seconds: number?)
	local current = tokensOf(instance)
	local goal: { [string]: any } = {}
	for property, token in tokens do
		current[property] = token
		goal[property] = Theme.color(token)
	end
	TweenService:Create(instance, TweenInfo.new(seconds or 0.2), goal):Play()
end

function Theme.set(name: string)
	if name == Theme.name or not palettes[name] then
		return
	end
	Theme.name = name
	for instance, tokens in bound do
		Theme.glide(instance, tokens)
	end
	for _, fn in watchers do
		fn()
	end
end

return Theme
