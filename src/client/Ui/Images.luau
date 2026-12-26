--!strict
-- The game icons as pictures. Each sheet is docs/art/icons/<name>.png, 4 x 4 cells
-- of 256 px. Upload it and put its "rbxassetid://..." here; until then the icons
-- are drawn from frames.
local Images = {}

Images.sheets = {
	["games-1"] = "rbxassetid://82913098771104",
	["games-2"] = "rbxassetid://106433308721645",
	["games-3"] = "rbxassetid://132374486972873",
	["games-4"] = "rbxassetid://88538054778712",
	["play-shuffle"] = "",
	["play-archery"] = "rbxassetid://93194865691523",
	["play-knockout"] = "rbxassetid://102127255821088",
	["play-airhockey"] = "rbxassetid://84676514472101",
	["play-blocktower"] = "rbxassetid://129319275799780",
	["play-darts"] = "rbxassetid://107885398577199",
	["play-bowling"] = "rbxassetid://136102034050266",
	["play-cup"] = "rbxassetid://84153571020748",
	["play-goal"] = "rbxassetid://98728750299699",
	["play-golf"] = "rbxassetid://72133928057089",
	["play-map"] = "rbxassetid://125326797223634",
	["play-pool"] = "rbxassetid://97892681549085",
	["play-sea"] = "rbxassetid://105274657637288",
	["play-soil"] = "rbxassetid://72642912571088", -- Tank Duel's ground, a tile that repeats (play-tanks.js)
	["play-tanks"] = "rbxassetid://105553696282050",
	["shapes-1"] = "rbxassetid://119325753099998", -- Country Shapes' outlines: 4 x 4 cells of 256 px (shapes.js)
	["shapes-2"] = "rbxassetid://71585037491006",
	["shapes-3"] = "rbxassetid://138688676940001",
	["shapes-4"] = "rbxassetid://80704674851502",
	["shapes-5"] = "rbxassetid://139810112660879",
	["shapes-6"] = "rbxassetid://138365019246976",
	["shapes-7"] = "rbxassetid://89440705891176",
	["shapes-8"] = "rbxassetid://106844248254864",
	["flairs-1"] = "rbxassetid://139346256787720",
}

Images.cell = 256

export type Place = { sheet: string, cell: number }

-- Cells count from 1, left to right, then down.
Images.map = {
	Chess = { sheet = "games-1", cell = 1 },
	CupPong = { sheet = "games-1", cell = 2 },
	Pool = { sheet = "games-1", cell = 3 },
	FourInARow = { sheet = "games-1", cell = 4 },
	StackUp = { sheet = "games-1", cell = 5 },
	MiniGolf = { sheet = "games-1", cell = 6 },
	WordHunt = { sheet = "games-1", cell = 7 },
	TicTacToe = { sheet = "games-1", cell = 8 },
	SeaBattle = { sheet = "games-1", cell = 9 },
	MathBattle = { sheet = "games-1", cell = 10 },
	FiveInARow = { sheet = "games-1", cell = 11 },
	TwentyOne = { sheet = "games-1", cell = 12 },
	DotsAndBoxes = { sheet = "games-1", cell = 13 },
	Flags = { sheet = "games-1", cell = 14 },
	Filler = { sheet = "games-1", cell = 15 },
	WordGuess = { sheet = "games-1", cell = 16 },
	Anagrams = { sheet = "games-2", cell = 1 },
	Game2048 = { sheet = "games-2", cell = 2 },
	UltimateTicTacToe = { sheet = "games-2", cell = 3 },
	ColourConnect = { sheet = "games-2", cell = 4 },
	PenaltyShootout = { sheet = "games-3", cell = 1 },
	MapPin = { sheet = "games-3", cell = 2 },
	CountryShapes = { sheet = "games-3", cell = 4 },
	Darts = { sheet = "games-3", cell = 3 },
	HigherLower = { sheet = "games-3", cell = 5 },
	TankDuel = { sheet = "games-3", cell = 6 },
	Capitals = { sheet = "games-3", cell = 7 },
	NameThemAll = { sheet = "games-3", cell = 8 },
	Sudoku = { sheet = "games-3", cell = 10 },
	Bowling = { sheet = "games-3", cell = 9 },
	Backwords = { sheet = "games-3", cell = 11 },
	OddOneOut = { sheet = "games-3", cell = 12 },
	ElementSymbols = { sheet = "games-3", cell = 13 },
	Shuffleboard = { sheet = "games-3", cell = 14 },
	ColourSort = { sheet = "games-3", cell = 15 },
	MemoryMatch = { sheet = "games-3", cell = 16 },
	Checkers = { sheet = "games-4", cell = 1 },
	Reversi = { sheet = "games-4", cell = 2 },
	Archery = { sheet = "games-4", cell = 3 },
	EmojiRiddles = { sheet = "games-4", cell = 4 },
	MysteryAnimal = { sheet = "games-4", cell = 5 },
	WordBits = { sheet = "games-4", cell = 6 },
	WordCross = { sheet = "games-4", cell = 7 },
	WordRescue = { sheet = "games-4", cell = 8 },
	Minesweeper = { sheet = "games-4", cell = 9 },
	Knockout = { sheet = "games-4", cell = 10 },
	AirHockey = { sheet = "games-4", cell = 11 },
	ReactionDuel = { sheet = "games-4", cell = 12 },
	Mancala = { sheet = "games-4", cell = 13 },
	BlockTower = { sheet = "games-4", cell = 14 },
	-- Plain white interface icons, tinted with ImageColor3.
	["ui:play"] = { sheet = "games-2", cell = 5 },
	["ui:social"] = { sheet = "games-2", cell = 6 },
	["ui:profile"] = { sheet = "games-2", cell = 7 },
	["ui:settings"] = { sheet = "games-2", cell = 8 },
	["ui:back"] = { sheet = "games-2", cell = 9 },
	["ui:close"] = { sheet = "games-2", cell = 10 },
	["ui:star"] = { sheet = "games-2", cell = 11 },
	["ui:starOutline"] = { sheet = "games-2", cell = 12 },
	["ui:arrowLeft"] = { sheet = "games-2", cell = 13 },
	["ui:arrowRight"] = { sheet = "games-2", cell = 14 },
	["ui:check"] = { sheet = "games-2", cell = 15 },
	["ui:search"] = { sheet = "games-2", cell = 16 },
	-- Flairs, by their id in shared/Flairs. Game fans use the game's own icon.
	["flair:bronze"] = { sheet = "flairs-1", cell = 1 },
	["flair:silver"] = { sheet = "flairs-1", cell = 2 },
	["flair:gold"] = { sheet = "flairs-1", cell = 3 },
	["flair:platinum"] = { sheet = "flairs-1", cell = 4 },
	["flair:diamond"] = { sheet = "flairs-1", cell = 5 },
	["flair:ruby"] = { sheet = "flairs-1", cell = 6 },
	["flair:legend"] = { sheet = "flairs-1", cell = 7 },
	["flair:hotStreak"] = { sheet = "flairs-1", cell = 8 },
	["flair:champion"] = { sheet = "flairs-1", cell = 9 },
	["flair:explorer"] = { sheet = "flairs-1", cell = 10 },
	["flair:cpuCrusher"] = { sheet = "flairs-1", cell = 11 },
	["flair:cardAce"] = { sheet = "flairs-1", cell = 12 },
	["flair:founder"] = { sheet = "flairs-1", cell = 13 },
	["flair:supporter"] = { sheet = "flairs-1", cell = 14 },
} :: { [string]: Place }

-- The picture for `name`, or nil while its sheet has no asset id.
function Images.icon(name: string): (string?, Vector2, Vector2)
	local size = Vector2.new(Images.cell, Images.cell)
	local place = Images.map[name]
	local id = place and (Images.sheets :: { [string]: string })[place.sheet]
	if not place or not id or id == "" then
		return nil, Vector2.zero, size
	end
	local at = place.cell - 1
	return id, Vector2.new(at % 4, at // 4) * Images.cell, size
end

return Images
