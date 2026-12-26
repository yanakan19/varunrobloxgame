--!strict
-- What a match says: how it ended, and why, in plain words.
local MatchText = {}

export type Outcome = "win" | "loss" | "draw"

-- The line over a finished board.
function MatchText.over(outcome: Outcome, them: string): string
	return if outcome == "win" then "You win!" elseif outcome == "loss" then them .. " wins!" else "Draw"
end

-- The headline of the result popup.
function MatchText.title(outcome: Outcome, them: string): string
	return if outcome == "win" then "You won!" elseif outcome == "loss" then them .. " won" else "Draw"
end

-- Reasons that read the same for both players.
local PLAIN = {
	rounds = "Decided on rounds",
	cups = "Every cup cleared",
	limit = "Turn limit reached",
	time = "Time is up",
	most = "Higher score wins",
	points = "Time is up",
	boxes = "All boxes claimed",
	full = "The board is full",
	five = "Five in a row",
	taller = "Tallest tower wins",
	equal = "Both towers are the same height",
	blocks = "Blocks stacked",
	["nobody solved it"] = "Nobody solved it",
	["dead heat"] = "Dead heat",
	fleet = "Fleet sunk",
	strokes = "Fewest strokes wins",
	penalties = "Decided on penalties",
	["sudden death"] = "Decided in sudden death",
	["all square"] = "All square after ten each",
	zero = "Checked out on zero",
	knockout = "A tank ran out of lives",
	pins = "Most points wins",
	-- reason Shuffleboard
	bolts = "Most bolts finished",
	-- reason MemoryMatch
	-- reason Checkers
	-- reason Reversi
	arrows = "Most points wins",
	tens = "More tens breaks the tie",
	level = "Level on points and tens",
	-- reason EmojiRiddles
	-- reason MysteryAnimal
	-- reason WordBits
	-- reason WordCross
	-- reason WordRescue
	-- reason Minesweeper
	["pushed off"] = "Knocked off the ice",
	["all off"] = "Everyone fell off",
	["most pucks"] = "Most pucks left",
	["level pucks"] = "Level on pucks",
	goals = "First to seven",
	-- reason ReactionDuel
	-- reason Mancala
	toppled = "The tower came down",
	tiles = "Most tiles wins",
	checkmate = "Checkmate",
	stalemate = "Stalemate: no legal moves",
	repetition = "The same position came up three times",
	["fifty moves"] = "Fifty moves without progress",
	["not enough pieces"] = "Not enough pieces left to win",
}

-- Empty when there is nothing worth saying.
function MatchText.reason(why: string, outcome: Outcome, them: string): string
	local won = outcome == "win"
	if why == "timeout" then
		return if won then them .. " ran out of time" else "You ran out of time"
	elseif why == "forfeit" or why == "left" or why == "quit" or why == "disconnect" then
		return if won then them .. " left the game" else "You left the game"
	elseif why == "ahead" then
		return if won then "You had already won" else them .. " had already won"
	elseif why == "four" then
		return if won then "You connected four" else them .. " connected four"
	elseif why == "line" and outcome ~= "draw" then
		return if won then "Three boards in a row" else them .. " got three boards in a row"
	elseif why == "boards" and outcome ~= "draw" then
		return if won then "You won more boards" else them .. " won more boards"
	elseif why == "eight" then
		return if won then "You potted the 8" else them .. " potted the 8"
	elseif why == "early8" then
		return if won then them .. " potted the 8 too soon" else "You potted the 8 too soon"
	elseif why == "solved it" then
		return if won then "Only you solved it" else "Only " .. them .. " solved it"
	elseif why == "fewer guesses" then
		return if won then "You used fewer guesses" else them .. " used fewer guesses"
	elseif why == "closest" and outcome ~= "draw" then
		return if won then "Your pins were closer" else them .. "'s pins were closer"
	elseif why == "solved" then
		return if won then "You solved it first" else them .. " solved it first"
	elseif why == "lives" then
		return if won then them .. " ran out of lives" else "You ran out of lives"
	elseif why == "squares" then
		return if outcome == "draw"
			then "The same number of right squares"
			elseif won then "You had more right squares"
			else them .. " had more right squares"
	elseif why == "filled" then
		return if won then "You filled every row first" else them .. " filled every row first"
	elseif why == "rows" then
		return if outcome == "draw"
			then "The same number of rows"
			elseif won then "You filled more rows"
			else them .. " filled more rows"
	elseif why == "faster" then
		return if won then "You were faster" else them .. " was faster"
	elseif PLAIN[why] then
		return PLAIN[why]
	elseif outcome == "draw" then
		return "Evenly matched"
	end
	return ""
end

export type Round = { title: string, winner: number?, sub: string }

-- The card to show when the rounds move on, or nil. `before` and `after` are the
-- `series` of two views in a row. Games that draw their own rounds get none.
function MatchText.round(before: any, after: any, seat: number, them: string): Round?
	if not before or not after or (after.mode ~= "bestOf" and after.mode ~= "firstTo") then
		return nil
	end
	local mine, theirs = after.wins[seat] > before.wins[seat], after.wins[3 - seat] > before.wins[3 - seat]
	local ended = mine or theirs or (after.over and not before.over)
	local last = after.mode == "firstTo" and math.max(after.wins[1], after.wins[2]) >= after.total
	if ended and not last and not (before.over and after.round == before.round) then
		-- Already on the next round, or waiting a moment before it.
		local coming = if after.over then after.round + 1 else after.round
		return {
			title = if mine
				then "You won the round"
				elseif theirs then them .. " won the round"
				else "Round drawn",
			winner = if mine then seat elseif theirs then 3 - seat else 0,
			sub = `Round {coming} is next`,
		}
	elseif after.round > before.round and not before.over then
		return { title = "Round drawn", winner = 0, sub = `Round {after.round} is next` }
	elseif after.round > before.round then
		local length = if after.mode == "bestOf" then `Best of {after.total}` else `First to {after.total}`
		return { title = `Round {after.round}`, sub = length }
	end
	return nil
end

return MatchText
