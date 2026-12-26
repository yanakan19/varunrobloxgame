--!strict
-- What a player can choose: their settings, and how long a game lasts. Pure data
-- and logic, used by both sides.
local Types = require("./Types")

local Settings = {}

function Settings.defaults(): Types.Settings
	return {
		theme = "light",
		sound = true,
		music = false,
		haptics = true, -- "vibration" on screen
		lessMovement = false,
		colourBlind = false,
		invites = "everyone",
		leaderboards = true,
		quickMessages = true,
		howToSeen = {},
		whatsNew = "",
		mix = {},
	}
end

local SWITCHES =
	{ "sound", "music", "haptics", "lessMovement", "colourBlind", "leaderboards", "quickMessages" }
local CHOICES: { [string]: { string } } = {
	theme = { "light", "dark", "device", "midnight", "ocean", "candy", "forest" },
	invites = { "everyone", "friends", "nobody" },
}

-- Checks a change sent by a client: any of the settings, plus `seen` = a game id
-- whose How to Play has been shown, or `clearSeen` = true. A `howToSeen` or `mix`
-- echoed back with the rest is ignored. nil if any part of it is wrong.
function Settings.check(payload: any, isGame: (string) -> boolean): { [string]: any }?
	local clean: { [string]: any } = {}
	local found = false
	for key, value in payload do
		if key == "howToSeen" or key == "mix" then -- only the server writes these
			found = true
			continue
		elseif table.find(SWITCHES, key) then
			if type(value) ~= "boolean" then
				return nil
			end
		elseif CHOICES[key] then
			if not table.find(CHOICES[key], value) then
				return nil
			end
		elseif key == "whatsNew" then
			if type(value) ~= "string" or #value > 20 then
				return nil
			end
		elseif key == "seen" then
			if type(value) ~= "string" or not isGame(value) then
				return nil
			end
		elseif key == "clearSeen" then
			if value ~= true then
				return nil
			end
		else
			return nil
		end
		clean[key] = value
		found = true
	end
	return if found then clean else nil
end

-- Applies a checked change in place.
function Settings.apply(settings: Types.Settings, change: { [string]: any })
	local target = settings :: any
	if change.clearSeen then
		target.howToSeen = {}
	end
	for key, value in change do
		if key == "seen" then
			target.howToSeen = target.howToSeen or {}
			target.howToSeen[value] = true
		elseif key ~= "clearSeen" then
			target[key] = value
		end
	end
end

-- Rounds ----------------------------------------------------------------------

export type Rounds = { usual: number, choices: { number } }

local byGame: { [string]: Rounds } = {}

local function rounds(usual: number, choices: { number }, ids: { string })
	for _, id in ids do
		byGame[id] = { usual = usual, choices = choices }
	end
end

rounds(3, { 1, 3, 5 }, { "MathBattle", "TicTacToe" })
rounds(10, { 5, 10, 15 }, {
	"Flags",
	"Capitals",
	"CountryShapes",
	"EmojiRiddles",
	"MysteryAnimal",
	"HigherLower",
	"OddOneOut",
	"ElementSymbols",
})
rounds(5, { 3, 5, 10 }, { "MapPin", "Bowling", "Archery", "PenaltyShootout" })
rounds(1, { 1, 3 }, { "Darts" })
rounds(1, { 1, 3 }, { "TankDuel" })
rounds(3, { 3, 6, 9 }, { "MiniGolf" })
rounds(1, { 1, 3, 5 }, { "FourInARow", "FiveInARow", "Filler", "DotsAndBoxes" })
rounds(1, { 1, 3 }, { "WordGuess", "WordHunt", "Anagrams", "WordBits", "WordCross", "ColourConnect" })
rounds(1, { 1, 3 }, { "Backwords" })
rounds(5, { 3, 5, 7 }, { "TwentyOne" })
rounds(
	1,
	{ 1, 3 },
	{ "UltimateTicTacToe", "CupPong", "CupPongAim", "Pool", "SeaBattle", "StackUp", "Game2048" }
)
rounds(1, { 1 }, { "Chess" })
rounds(1, { 1, 3, 5 }, { "NameThemAll" })
rounds(6, { 4, 6, 9 }, { "Sudoku" }) -- the grid's size: easy, medium, hard

-- rounds Shuffleboard
rounds(1, { 1, 3 }, { "ColourSort" })
-- rounds MemoryMatch
-- rounds Checkers
-- rounds Reversi
rounds(3, { 3, 5, 10 }, { "Archery" }) -- turns of three arrows: nine usually
-- rounds EmojiRiddles
-- rounds MysteryAnimal
-- rounds WordBits
-- rounds WordRescue
-- rounds Minesweeper
rounds(1, { 1, 3 }, { "Knockout" })
-- rounds ReactionDuel
-- rounds Mancala
rounds(1, { 1, 3 }, { "BlockTower" })

-- Games with a choice of length. A game not listed has only one.
Settings.rounds = byGame

-- Games whose practice is played at the chosen setting too, not just the usual.
Settings.practised = { Sudoku = true } :: { [string]: boolean }

-- Games whose time limit can be switched off. The others need their clock.
Settings.untimable = {
	Game2048 = true,
	StackUp = true,
	ColourConnect = true,
	Sudoku = true,
	Backwords = true,
	WordGuess = true,
} :: { [string]: boolean }

-- A client's "no time limit" choice. Returns whether it is allowed.
function Settings.untimed(gameId: string, value: unknown): boolean
	return value == nil or value == false or (value == true and Settings.untimable[gameId] == true)
end

-- A choice sent by a client. Returns whether it is allowed, and the number to
-- keep: nil for the usual one.
function Settings.round(gameId: string, value: unknown): (boolean, number?)
	if value == nil then
		return true, nil
	end
	local game = byGame[gameId]
	if not game or type(value) ~= "number" or not table.find(game.choices, value) then
		return false, nil
	end
	return true, if value == game.usual then nil else value
end

return Settings
