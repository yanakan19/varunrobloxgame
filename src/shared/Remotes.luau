--!strict
-- The whole network surface. The server creates these in ReplicatedStorage.Remotes.
--
-- Call  RemoteFunction  client -> server  (op: Op, payload: table?) -> Types.Reply
-- Act   RemoteEvent     client -> server  (matchId: string, action: any)
-- Push  RemoteEvent     server -> client  (kind: PushKind, payload: table)

export type Op =
	"Bootstrap" -- {} -> Bootstrap
	| "Profile" -- {userId} -> Profile
	| "Settings" -- any of Settings, or {seen: gameId}, or {clearSeen: true} -> nil
	| "Favourite" -- {gameId, on: boolean} -> {favourites: {string}}
	| "SetFlairs" -- {flairs: {id}} (0 to 3, in order) -> {flairs: {id}}
	| "Summaries" -- {userIds: {number}} (at most 50) -> {players: {PlayerInfo}}, those seen lately
	| "Leaderboard" -- {board: "all"|gameId, period, scope, friends: {userId}?} -> Leaderboard
	| "RoomCreate" -- {gameId, rounds?, untimed?} -> Room
	| "RoomJoin" -- {code} -> {room: Room?, moving: boolean}
	| "RoomLeave" -- {} -> nil. During a match this forfeits
	| "RoomGame" -- {gameId, rounds?, untimed? (host only)} -> nil. Phases waiting/after. In "after" it also counts as asking for a rematch
	| "RoomInvite" -- {userId} -> nil. For someone already in the game, on any server
	| "InviteReply" -- {id, accept} -> {room: Room?, moving: boolean}
	| "Rematch" -- {} -> nil
	| "LobbyCreate" -- {} -> Room with a lobby. RoomLeave leaves it, forfeiting a game in play
	| "LobbySet" -- host: {play?, gameId?, rounds?, untimed?, picks? (0..10), order?, length?} -> nil
	| "LobbySurprise" -- host: {} -> nil, six games at random
	| "LobbyReady" -- {on: boolean, rev: number?} -> nil. In "final" it asks to play again
	| "LobbyPause" -- {} -> nil, between games
	| "LobbyEnd" -- host: {} -> nil, ends the mix between games
	| "LobbyChoose" -- {} -> nil, from the final score back to choosing
	| "LobbyKick" -- host: {} -> nil, between games. The code changes
	| "LobbyForfeit" -- {} -> nil. Loses this game, stays in the lobby
	| "LobbySkip" -- {on: boolean} -> nil. Both ask: the game is dropped, nothing recorded
	| "QueueJoin" -- {gameIds: {string}} -> nil
	| "QueueLeave" -- {} -> nil
	| "React" -- {emoji: number 1..12} -> nil. 7 up need the message pack
	| "ShopUse" -- {item, on} -> ShopState plus theme. Themes and styles that are owned
	| "ShopRefresh" -- {} -> ShopState
	| "UndoReset" -- {} -> ShopState
	| "CpuResult" -- {gameId, level, outcome, seconds, score?, value: number?, rounds?, untimed?} -> {xp: XpGain, best: Best?}
	| "PracticeResult" -- {gameId, seconds, value: number?, rounds?, untimed?} -> {xp: XpGain, best: Best?}

export type PushKind =
	"room" -- {room: Room?}  nil = you are no longer in a room
	| "start" -- MatchStart
	| "update" -- MatchUpdate
	| "end" -- MatchEnd
	| "invite" -- Invite
	| "inviteClosed" -- {id}
	| "queue" -- {state: "searching" | "found" | "moving" | "idle", since: number?}
	| "counts" -- Counts
	| "react" -- {userId, emoji}
	| "opponentAway" -- {away: boolean, until: number?}  dropped; seat held until then
	| "shop" -- ShopState, with progress = true after a reset or its undo
	| "toast" -- {text: string}
	| "typing" -- {matchId}  the other player is typing (Word Guess)

return { Folder = "Remotes", Call = "Call", Act = "Act", Push = "Push" }
