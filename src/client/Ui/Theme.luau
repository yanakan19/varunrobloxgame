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
