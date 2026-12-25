# Quick Play Games

Quick 1v1 minigames on Roblox, played on flat screens on phone and PC. No characters and no map.

Eight games so far: Four in a Row, Tic-Tac-Toe, Dots & Boxes, Word Guess, Word Hunt, Math Battle, Flags and Cup Pong. Each can be played against a CPU (easy, medium, hard), a friend, or someone random.

## Try it in Roblox Studio

1. Run `tools/setup.sh` once. It downloads the build tools into `.tools/` (Linux only; on Windows or Mac install [Rojo](https://rojo.space) 7.5 instead).
2. Run `rojo build -o Minigames.rbxl` and open that file in Studio.
3. Press Play. For two players, use the Test tab: Clients and Servers, 2 players.

Saving, room codes across servers and invites only work in a published game. Publish it as private, then turn on Studio's access to API services in the game's security settings.

## Working on it

- `docs/PLAN.md`: what the game is and what comes next.
- `docs/ARCHITECTURE.md`: how the code fits together, and how to add a game.
- `tests/harness/README.md`: the simulated Roblox the tests run in.
- `tools/check.sh` runs every check. `tools/shot.sh [name]` saves screenshots to `tests/.out/shots/`.
