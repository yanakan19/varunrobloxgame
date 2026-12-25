--!strict
-- Colours and type. Never write a Color3 in a screen or a game view: bind a token
-- here so the light/dark switch reaches it.
local TweenService = game:GetService("TweenService")

export type Token =
	"bg" -- page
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
	| "ink" -- primary button fill
	| "onInk" -- text on `ink`
	| "onColor" -- text on you / opp / good / near / bad

local palettes: { [string]: { [Token]: Color3 } } = {
	light = {
		bg = Color3.fromHex("F6F7F9"),
		card = Color3.fromHex("FFFFFF"),
		well = Color3.fromHex("E9ECF1"),
		line = Color3.fromHex("D5DAE2"),
		text = Color3.fromHex("14171C"),
		quiet = Color3.fromHex("5D6675"),
		you = Color3.fromHex("2F6FE4"),
		youSoft = Color3.fromHex("D3E1FB"),
		opp = Color3.fromHex("D94F37"),
		oppSoft = Color3.fromHex("F9DAD4"),
		good = Color3.fromHex("22874F"),
		near = Color3.fromHex("A87008"),
		bad = Color3.fromHex("6B7482"),
		ink = Color3.fromHex("14171C"),
		onInk = Color3.fromHex("FFFFFF"),
		onColor = Color3.fromHex("FFFFFF"),
	},
	dark = {
		bg = Color3.fromHex("0F1115"),
		card = Color3.fromHex("1A1D24"),
		well = Color3.fromHex("252A33"),
		line = Color3.fromHex("39404C"),
		text = Color3.fromHex("F2F4F7"),
		quiet = Color3.fromHex("98A1B0"),
		you = Color3.fromHex("5B93F5"),
		youSoft = Color3.fromHex("22355A"),
		opp = Color3.fromHex("F57A63"),
		oppSoft = Color3.fromHex("552B24"),
		good = Color3.fromHex("45B87A"),
		near = Color3.fromHex("DBA63A"),
		bad = Color3.fromHex("7D8796"),
		ink = Color3.fromHex("F2F4F7"),
		onInk = Color3.fromHex("0F1115"),
		onColor = Color3.fromHex("0F1115"),
	},
}

local FAMILY = "rbxasset://fonts/families/BuilderSans.json"

local Theme = {
	name = "dark" :: string,
	Regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	Medium = Font.new(FAMILY, Enum.FontWeight.Medium),
	Bold = Font.new(FAMILY, Enum.FontWeight.Bold),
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
end

return Theme
