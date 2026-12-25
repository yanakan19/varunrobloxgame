--!strict
-- The whole network surface. The server creates these in ReplicatedStorage.Remotes.
--
-- Call  RemoteFunction  client -> server  (op: Op, payload: table?) -> Types.Reply
-- Act   RemoteEvent     client -> server  (matchId: string, action: any)
-- Push  RemoteEvent     server -> client  (kind: PushKind, payload: table)

export type Op =
	"Bootstrap" -- {} -> Bootstrap
	| "Profile" -- {userId} -> Profile
	| "Settings" -- Settings -> nil
	| "RoomCreate" -- {gameId} -> Room
	| "RoomJoin" -- {code} -> {room: Room?, moving: boolean}
	| "RoomLeave" -- {} -> nil. During a match this forfeits
	| "RoomGame" -- {gameId} -> nil. Phases waiting/after. In "after" it also counts as asking for a rematch
	| "RoomInvite" -- {userId} -> nil. For someone already in the game, on any server
	| "InviteReply" -- {id, accept} -> {room: Room?, moving: boolean}
	| "Rematch" -- {} -> nil
	| "QueueJoin" -- {gameIds: {string}} -> nil
	| "QueueLeave" -- {} -> nil
	| "React" -- {emoji: number 1..6} -> nil
	| "CpuResult" -- {gameId, level, outcome, seconds, score?, value: number?} -> {xp: XpGain, best: Best?}
	| "PracticeResult" -- {gameId, seconds, value: number?} -> {xp: XpGain, best: Best?}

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
	| "toast" -- {text: string}

return { Folder = "Remotes", Call = "Call", Act = "Act", Push = "Push" }
