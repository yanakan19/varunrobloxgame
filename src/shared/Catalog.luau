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
		solo = true,
		best = "low",
		unit = "guesses",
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
		solo = true,
		best = "high",
		unit = "points",
		howTo = { "Swipe through touching letters to make words.", "Longer words score far more." },
	},
	{
		id = "MathBattle",
		name = "Math Battle",
		category = "brain",
		blurb = "Quick sums, 60 seconds",
		solo = true,
		best = "high",
		unit = "points",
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
		solo = true,
		best = "high",
		unit = "points",
		howTo = { "Pick the country for each flag.", "Faster right answers score more.", "Ten flags." },
	},
	{
		id = "CupPong",
		name = "Cup Pong",
		category = "arcade",
		blurb = "Flick into the cups",
		variant = "Flick",
		howTo = {
			"Flick up to throw. Two throws a turn.",
			"Land it in a cup to remove that cup.",
			"Clear all ten first to win.",
		},
	},
	{
		id = "CupPongAim",
		name = "Cup Pong: Aim",
		category = "arcade",
		blurb = "Aim, then stop the power bar",
		variantOf = "CupPong",
		variant = "Aim",
		howTo = {
			"Drag to aim, then tap to stop the power bar.",
			"Land it in a cup to remove that cup. Two throws a turn.",
			"Clear all ten first to win.",
		},
	},
	{
		id = "Pool",
		name = "8 Ball Pool",
		category = "arcade",
		blurb = "Pot yours, then the 8",
		howTo = {
			"Drag to aim, then pull the cue back and let go.",
			"Pot all of your group, then the 8 ball.",
			"Potting the 8 early loses the game.",
		},
	},
	{
		id = "MiniGolf",
		name = "Mini Golf",
		category = "arcade",
		blurb = "Three holes, fewest strokes",
		solo = true,
		daily = true,
		best = "low",
		unit = "strokes",
		howTo = {
			"Pull back from the ball and let go to putt.",
			"You both play the same three holes at once.",
			"Fewest strokes wins.",
		},
	},
	{
		id = "Filler",
		name = "Filler",
		category = "board",
		blurb = "Spread your colour",
		howTo = {
			"Pick a colour. Your area turns that colour.",
			"Touching tiles of the same colour join you.",
			"Hold the most tiles to win.",
		},
	},
	{
		id = "SeaBattle",
		name = "Sea Battle",
		category = "board",
		blurb = "Find their hidden ships",
		howTo = {
			"Place your ships, then take turns firing.",
			"Hit a ship and you fire again.",
			"Sink the whole fleet to win.",
		},
	},
	{
		id = "Chess",
		name = "Chess",
		category = "board",
		blurb = "The classic",
		howTo = { "Tap a piece, then tap where it goes.", "Trap the king to win." },
	},
	{
		id = "Anagrams",
		name = "Anagrams",
		category = "brain",
		blurb = "Six letters, 60 seconds",
		solo = true,
		best = "high",
		unit = "points",
		howTo = { "Make words from the six letters.", "Longer words score far more." },
	},
	{
		id = "TwentyOne",
		name = "21 Race",
		category = "board",
		blurb = "Closest to 21, first to 5",
		howTo = {
			"Draw number cards to get close to 21.",
			"Go over 21 and you lose the round.",
			"First to win five rounds takes it.",
		},
	},
}

local byId: { [string]: Types.GameInfo } = {}
for _, game in games do
	byId[game.id] = game
end

return { list = games, byId = byId }
