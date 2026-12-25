--!strict
-- Every type that crosses a module or network boundary. See docs/ARCHITECTURE.md.

export type Seat = number -- 1 or 2
export type Level = "easy" | "medium" | "hard"
export type Category = "board" | "brain" | "arcade"

-- Games ---------------------------------------------------------------------

-- Something that happened, for the view to animate.
--   seat   who caused it
--   only   send to this seat only (omit = both)
--   pause  seconds of animation the engine adds to the current deadline
export type Event = { kind: string, seat: number?, only: number?, pause: number?, [string]: any }

-- winner: 1, 2, or 0 for a draw. score: what to print, if the game has scores.
export type Result = { winner: number, reason: string, score: { number }? }

-- solo: one person practising, always seat 1. Seat 2 never acts, so the match must
-- be able to end without it, and `view` includes `solo = true`.
export type Options = { solo: boolean? }

-- `now` is always seconds since the match started. States are plain tables:
-- string keys or gapless arrays only, no functions, no Instances.
export type Rules = {
	turnSeconds: number?, -- turn games: time per turn
	duration: number?, -- race games: length of the whole match
	new: (seed: number, first: Seat, options: Options?) -> any,
	turn: (state: any) -> number, -- 1 or 2; 0 = both may act
	validate: (state: any, seat: Seat, action: unknown, now: number) -> boolean,
	apply: (state: any, seat: Seat, action: any, now: number) -> { Event },
	tick: ((state: any, now: number) -> { Event })?, -- called about 5x a second
	timeout: ((state: any, seat: Seat) -> any)?, -- turn games: the move made for a player who ran out of time
	finish: ((state: any, now: number) -> { Event })?, -- race games: duration ran out
	result: (state: any) -> Result?,
	best: ((state: any, seat: Seat) -> number?)?, -- finished games with GameInfo.best: the number to keep, nil if none was earned
	view: (state: any, seat: Seat) -> any, -- what this seat may see. Set `score = {a, b}` if there is one
}

-- Called when the CPU could act. Returns seconds to wait, then the action, or
-- nil to be asked again after the wait. `state` is the full state; do not mutate it.
export type Cpu = {
	next: (state: any, seat: Seat, level: Level, rng: any, now: number) -> (number, any?),
}

export type GameInfo = {
	id: string,
	name: string,
	category: Category,
	blurb: string, -- one short line for the card
	howTo: { string }, -- 2 to 4 short lines
	solo: boolean?, -- offers Practice instead of a CPU
	best: ("high" | "low")?, -- keeps Rules.best, and which way is better. Without it a win streak is kept
	unit: string?, -- what `best` counts, e.g. "guesses"
	variantOf: string?, -- the same game played another way: shown inside that game, not on its own
	variant: string?, -- what this way of playing is called there
	daily: boolean?, -- Practice uses the same seed for everyone all day
}

-- People --------------------------------------------------------------------

export type PlayerInfo = { userId: number, name: string, level: number, cpu: Level? }
export type Tally = { w: number, l: number, d: number }
export type GameRecord =
	{ w: number, l: number, d: number, streak: number, bestStreak: number, best: number? }
export type HistoryEntry = {
	game: string,
	opponentId: number, -- 0 for the CPU
	opponent: string,
	outcome: "win" | "loss" | "draw",
	score: { number }?, -- mine first
	at: number, -- os.time()
	level: Level?, -- CPU matches
}
export type HeadToHead = { total: Tally, games: { [string]: Tally } } -- from the asker's side
-- What a result sheet says about how good that was. `fresh` = just beaten.
export type Best = {
	kind: "score" | "streak",
	value: number?, -- this game's score, or the streak after it
	today: number?,
	all: number?,
	fresh: ("today" | "all")?,
}
export type Settings = { theme: "light" | "dark", sound: boolean, haptics: boolean }
export type Profile = {
	userId: number,
	name: string,
	xp: number,
	level: number,
	played: number, -- against people
	favourite: string?,
	total: Tally,
	games: { [string]: GameRecord },
	cpu: { [string]: { [string]: Tally } }, -- [gameId][level]
	history: { HistoryEntry }, -- newest first, at most 50
	-- Bests, by game id (against people), id/practice, or id/level (CPU win streaks).
	-- Someone else's profile only has the first kind. `day` is the UTC day of `today`.
	marks: { [string]: { all: number?, today: number?, day: number?, run: number? } },
	versus: HeadToHead?, -- present when looking at someone else
}

-- Rooms and matches ----------------------------------------------------------

export type InviteStatus = "invited" | "joining" | "declined" | "noanswer"
export type Room = {
	code: string,
	gameId: string,
	phase: "waiting" | "starting" | "playing" | "after",
	members: { PlayerInfo }, -- 1 or 2; order is not seat order
	invites: { { userId: number, name: string, status: InviteStatus } },
	startsAt: number?, -- workspace:GetServerTimeNow() clock, when phase == "starting"
	rematch: { number }, -- userIds who asked for another game
	random: boolean, -- made by matchmaking
}
export type MatchStart = {
	matchId: string,
	gameId: string,
	seat: Seat, -- which seat you are
	players: { PlayerInfo }, -- index = seat
	state: any, -- your view
	startedAt: number, -- server time at which `now` == 0
	deadline: number?, -- server time
	turn: number,
}
export type MatchUpdate = {
	matchId: string,
	seq: number,
	state: any,
	events: { Event },
	deadline: number?,
	turn: number,
}
export type XpGain = { gained: number, xp: number, level: number, leveledUp: boolean }
export type MatchEnd = {
	matchId: string,
	result: Result,
	outcome: "win" | "loss" | "draw",
	xp: XpGain,
	versus: HeadToHead?,
	best: Best?,
}
export type Invite = { id: string, from: PlayerInfo, gameId: string, code: string }
export type Bootstrap = {
	profile: Profile,
	settings: Settings,
	room: Room?,
	counts: Counts,
	notice: string?, -- e.g. "That room has closed"
}
export type Counts = { [string]: { playing: number, waiting: number } }
export type Reply = { ok: boolean, data: any?, err: string? } -- err is player-facing text

-- Views ----------------------------------------------------------------------

export type ViewContext = {
	parent: Frame, -- empty; fill it. Its size can change at any time
	seat: Seat,
	state: any, -- first view of the state
	act: (action: any) -> (), -- send a move
	now: () -> number, -- match seconds
}
export type GameView = {
	-- May yield to animate. Keep it under 2.5 s, or under 8 s for a shot whose event
	-- carries that time as `pause`. Never called again until it returns.
	-- An event of kind "resync" means: drop any prediction and redraw from `state`.
	update: (state: any, events: { Event }) -> (),
	setTurn: (mine: boolean) -> (), -- enable or disable input. Race games: true while the match runs
	destroy: () -> (),
}

return nil
