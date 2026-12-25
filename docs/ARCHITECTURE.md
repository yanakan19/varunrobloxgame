# Architecture

What each part is responsible for and how they connect. `docs/PLAN.md` says what we are building and why; this file says how. Types are in `src/shared/Types.luau`, the network surface in `src/shared/Remotes.luau`.

```
src/shared/            both sides; no Roblox services, so it runs in plain Luau
  Types, Remotes, Catalog, Rng, Check, Xp, Breathe
  Games/<Id>/Rules     the game itself
  Games/<Id>/Cpu       the computer player
src/server/            the only authority in matches between people
src/client/
  Ui/                  Theme, Kit, Motion, Sound, Maid
  Core/                Net, Store, Router, sessions
  Screens/             everything outside a match, plus the frame around one
  Games/<Id>View       draws one game and reads input
tests/unit/            rules and CPU, plain `luau`
tests/sim/             client and server running together in a simulated Roblox
```

`TicTacToe` (Rules, Cpu, View, spec) is the reference for a new game.

## Rules

One engine runs every game through the `Rules` interface.

- Rules mutate and return plain tables, take time from the `now` argument and randomness from `seed`. No clocks, no `math.random`, no services.
- `validate` receives whatever a cheater sends. It must return `false`, never error.
- **Turn games** set `turnSeconds` and `timeout`. **Race games** set `duration` and `finish`, and `turn` returns 0. Games where both players answer in step also use `tick`.
- `view(state, seat)` is all a client ever gets. Leave out anything that would help a cheater (hidden words, answers, the opponent's typing).
- Events describe what to animate. Give an event `pause` when its animation eats into the next player's time.
- A CPU that needs more than a few milliseconds calls `Breathe()` as it goes, so phones keep drawing.
- Shared modules use relative string requires. Client and server modules use instance requires.

## Who runs a match

| | Rules run on | CPU runs on | Saved |
|---|---|---|---|
| Against a person | Server | none | Records, history, head-to-head, XP |
| Against the CPU | Player's device | Player's device | Small capped XP, separate record |

Engine loop, the same in both places: check `turn` and `validate`, `apply`, send each seat its `view` plus events (dropping events whose `only` is the other seat), then check `result`. When a turn runs out the engine plays `timeout(state, seat)` for that player; the second time in a row they forfeit. A dropped player's seat is held for 30 seconds, then they forfeit. If a move is refused, the sender gets an update with a single `resync` event.

## Views

- `View.mount(ctx)` fills `ctx.parent` and returns `update`, `setTurn`, `destroy`.
- Updates arrive one at a time. `update` may yield to animate; the next one waits.
- Draw your own move the moment it is made, call `ctx.act`, then skip that animation when the server confirms it. On `resync`, redraw from state.
- The local player is always the `you` colour, the opponent always `opp`. Never use a raw `Color3`.
- `parent` is about 358x430 px on a small phone and up to about 640x640 on PC. Use scale sizes, constrain square boards, and keep touch targets at 44 px or more.
- Names, timers, scores, turn state and the result are drawn by the match screen, not by views.

## Rooms

`waiting` (one person) → `starting` (two people, 3 seconds) → `playing` → `after` (rematch, change game or leave) → `starting`...

- A room lives on one server. Its code maps to that server's `JobId` in a memory store.
- Joining a room on another server teleports the joiner there with the code. The room holds a place for them for 40 seconds.
- Invites to someone in the game but on another server go over `MessagingService`. Roblox's own invite carries the code as launch data `{"code":"ABCDE"}`.
- Anything in launch data or teleport data is untrusted: it is only ever a code to look up.

## Checks

```bash
tools/setup.sh
```

```bash
tools/check.sh
```

`check.sh` covers formatting, strict types against the real Roblox API, the Rojo build, unit tests and simulated client/server tests. It can't cover what only Roblox can show: real devices, real teleports and invites, DataStore behaviour under load, and sound.
