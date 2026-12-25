--!strict
-- Every game in the app. Adding a game = one entry here, a folder in shared/Games
-- with Rules and Cpu, and a view in client/Games named <id>View.
local Types = require("./Types")

local games: { Types.GameInfo } = {
	{
		id = "FourInARow",
		name = "Four in a Row",
		category = "board",
		blurb = "Drop discs, connect four",
		howTo = { "Tap a column to drop a disc.", "Line up four in any direction to win." },
	},
	{
		id = "TicTacToe",
		name = "Tic-Tac-Toe",
		category = "board",
		blurb = "First to three rounds",
		howTo = {
			"Tap a square to place your mark.",
			"Three in a line wins the round.",
			"First to win three rounds takes it.",
		},
	},
	{
		id = "DotsAndBoxes",
		name = "Dots & Boxes",
		category = "board",
		blurb = "Close the most boxes",
		howTo = {
			"Tap between two dots to draw a line.",
			"Close a box to claim it and go again.",
			"Most boxes wins.",
		},
	},
	{
		id = "WordGuess",
		name = "Word Guess",
		category = "brain",
		blurb = "Same word, six tries",
		howTo = {
			"You both get the same hidden five-letter word.",
			"Green: right spot. Yellow: wrong spot.",
			"Fewest guesses wins. Ties go to the faster player.",
		},
	},
	{
		id = "WordHunt",
		name = "Word Hunt",
		category = "brain",
		blurb = "Swipe words, 80 seconds",
		howTo = { "Swipe through touching letters to make words.", "Longer words score far more." },
	},
	{
		id = "MathBattle",
		name = "Math Battle",
		category = "brain",
		blurb = "Quick sums, 60 seconds",
		howTo = {
			"Answer as many as you can in 60 seconds.",
			"Questions get harder as you go.",
			"A wrong answer costs you a point.",
		},
	},
	{
		id = "Flags",
		name = "Flags",
		category = "brain",
		blurb = "Name the country",
		howTo = { "Pick the country for each flag.", "Faster right answers score more.", "Ten flags." },
	},
	{
		id = "CupPong",
		name = "Cup Pong",
		category = "arcade",
		blurb = "Flick into the cups",
		howTo = {
			"Flick up to throw. Two throws a turn.",
			"Land it in a cup to remove that cup.",
			"Clear all ten first to win.",
		},
	},
}

local byId: { [string]: Types.GameInfo } = {}
for _, game in games do
	byId[game.id] = game
end

return { list = games, byId = byId }
