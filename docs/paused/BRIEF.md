# Brief for one new game, many agents at once (Quick Play Games; Roblox, Luau --!strict, Rojo)
Work ONLY in your own copy (named in your prompt; cd there, use its tools/). Never edit any other copy. No git commands, no version notes, no store description, nothing in src/server.
Read, no more than you need: scratchpad/screens-brief.md and brief2.md (how a game is made; the present Theme and screens-brief win on looks), docs/ARCHITECTURE.md, src/shared/Rounds.luau, your game's section below, and the model games named there (Rules, Cpu, View, specs). scratchpad = /tmp/claude-0/s/119177501473/scratchpad.

THE COMPUTER IS SHARED by about 20 agents with 4 processors. luau and luau-lsp wait in a queue by themselves.
- Start anything that runs luau in the background with a long timeout (30 minutes), then go on writing; never kill it for being slow, never start the same thing twice.
- Run ONLY: tools/check.sh --quick, your own unit and sim specs, tests/unit/Rounds.spec.luau and your own Online group. NOT the full check.sh, Home, MatchFrame or Realistic: they are run when your work is merged. Test your view at 320x568, 390x844 and PC, light and dark, yourself.
- Tune the CPU with small samples first (40 matches), then one run of 200. Keep each spec under 60 seconds.
- A timing check that fails once may only be the busy computer: run it again before changing code. Tests need not measure real time.

SHARED FILES: each has a line marked with your game's id. Replace that line with yours, change nothing else in the file:
 docs/art/store-art.js `// tile <name>: <Id>` (the icon, same style as its neighbours, under the tile name given there); src/client/Screens/Icons.luau `-- icon <Id>` (frame-drawn fallback, function drawings.<Id>); src/client/Screens/MatchText.luau `-- reason <Id>`; src/shared/Settings.luau `-- rounds <Id>` (delete the line if your id is already in a rounds list above); tests/unit/Rounds.spec.luau `-- choices <Id>` and `-- counted <Id>`; tests/sim/Online.spec.luau `-- group <Id>` (becomes `{ "<Id>" },`); for games with realistic art also src/client/Games/Pictures.luau `-- pieces <Id>` and tests/sim/Realistic.spec.luau `-- sheet <Id>`.
 Your entry in src/shared/Catalog.luau: edit only that entry. Images.luau already has your icon cell and sheet: leave it.
 Icon: run docs/art/icons/make.js to LOOK at it, then put back games-1.png to games-4.png with `git checkout -- docs/art/icons/games-*.png` (the only git command allowed); they are redrawn when merged.

ALWAYS
- The server decides and scores. Never send a client an answer, future content or the other player's hidden choice early. Check every move for type, range, NaN and turn.
- CPU easy, medium, hard near 25, 50, 75 percent against a sensible simulated player, never by cheating; it thinks in small slices (Breathe) and waits for your animation to finish.
- Clear at first sight: where the design leaves a choice, take the one a new player on a phone understands without reading.
- Simple and light: Theme fonts, sizes and colours, blue for you, coral for them plus a shape, one short effect at a time, none with less movement, instances reused, nothing moving while a player thinks. No text cut off or overlapping. Dragging must not scroll. Mouse works too.
- Placing or choosing is one tap or a drag and lift; never a double tap.
- Realistic art, only where your section says so: your own drawing file docs/art/icons/play-<name>.js and sheet play-<name>.png (1024x1024 at most), good frame-drawn shapes when it is missing.
- No people, brands, blood, betting, alcohol. No copying another game's art.
- Files: src/shared/Games/<Id>/, src/client/Games/<Id>View.luau, tests/unit/<Id>.spec.luau, tests/sim/<Id>.spec.luau.
LOOK at your screenshots before you finish. At most three rounds of polishing.
REPORT under 120 words: choices made, CPU numbers, files changed outside your own, anything failing or unverified.

# The games
## Shuffleboard
Spec: "Next game: Shuffleboard" in docs/FIX-PLAN.md. Style reference (look; never copy the file or trace it): scratchpad/refs/bb13f4a4-image.png. Realistic art: play-shuffle. Models: Pool (aim, physics replay), Bowling, Darts. Physics shared and identical on client and server. Correct the catalogue's How to Play.
## ColourSort
Race: both get the same series of puzzles (bolts with coloured nuts, 4 high, 4 to 7 colours, two empty bolts), solvable by construction and checked by a solver. Tap a bolt to lift the top nuts of one colour, tap another to move. Undo and Restart free. 2 minutes; most puzzles solved, then most finished bolts. Colours also carry a small shape so nobody depends on colour. Practice with best. Rounds 1, 3. Models: ColourConnect, Game2048.
## MemoryMatch
Taking turns on one board of face-down cards (4x4, 4x5, 6x6 as the choice 8, 10, 18 pairs, usual 10). Turn two; a pair scores and gives another turn; most pairs wins. The server never sends a card that is face down. Simple drawn symbols that look clearly different, no letters or emojis. CPU: remembers a share of cards by level. 20 seconds a turn. Models: DotsAndBoxes, FourInARow.
## Checkers
8x8, men move diagonally, captures are compulsory, multiple jumps in one turn, crowned at the far end, kings move both ways one square. No moves left loses; 40 moves without capture or crowning is a draw, so is the same position three times. Tap a piece, legal squares light up, tap one; or drag. Each player sees their own side at the bottom. Undo none. CPU: small search in slices. Show pieces that must capture. Rounds 1 only or as Chess. Models: Chess.
## Reversi
8x8 standard rules, legal squares marked, passes happen by themselves with a clear note, discs flip with a short ripple. Most discs wins. CPU: search with corner weights in slices. Rounds 1, 3. Models: Filler, FourInARow.
## Archery
Nine arrows each, taking turns, three at a time, at a target with rings of 1 to 10; wind changes for each arrow, the same series for both. Drag back to aim with a slowly swaying sight, let go to shoot; the sight must be fair at any frame rate and with less movement (steady sight, more wind). The server works out the hit from the aim sent, and refuses impossible ones. Rounds setting: 3, 5, 10 is already in Settings; make it mean ends of three arrows or change it to what makes sense and say so. Realistic art: play-archery, a field and target; the bow only from behind, no hands. Models: Darts, PenaltyShootout.
## EmojiRiddles
Same questions for both: 2 to 5 emojis stand for an everyday word, phrase, food, place or saying; choose from four; faster right answers score more. 10 questions (5, 10, 15 already set), 12 seconds each, then the answer. At least 200 riddles, easy first, each with one clear answer and wrong choices that are plausible but defensibly wrong. No films, songs, brands or people. Emojis must be old common ones Roblox shows everywhere. Correct the How to Play (pick, not type). Models: OddOneOut, Flags.
## MysteryAnimal
Same animal for both: up to 5 clues, one every 4 seconds, from hard to easy; pick from eight names at any time; earlier right answers score more, a wrong one locks you out until the next clue. The other's pick is not shown before the end. 10 animals (5, 10, 15 set). At least 100 animals, clues true (check each fact), short and clear, wrong names plausible. Models: OddOneOut, Capitals.
## WordBits
Same pieces for both: 2 or 3 letter tiles, across or down, that do not turn, on a grid; drag them so they spell words. 90 seconds. Every line of two or more letters must be a word for its letters to score; longer words score far more. Sets made from real words so good scores are always possible. The server checks the final layout and every change. One clear Score so far. Practice with best. Rounds 1, 3 set. Models: Anagrams, WordHunt (word lists; keep the rude word block).
## WordCross
Same grids for both: a wheel of 5 to 7 letters and a small crossword made from its words; swipe letters to spell, a word in the grid fills in, other real words give a small bonus. Next grid when finished. 2 minutes, most points. Grids built by code from common words, each crossing right, checked in tests over many seeds; built in small slices. The client gets shapes and wheel letters only, never the words. Rounds 1, 3 set. Models: WordHunt, Anagrams.
## WordRescue
Same words for both: guess a hidden word one letter at a time; each wrong letter pops one of 6 balloons (no figure or person). Next word when solved or out of balloons. 2 minutes; most words solved, then fewest wrong. A category hint above each word. Client never gets the word's hidden letters before the end. Keyboard and real keyboard. Practice with best. Rounds 1, 3. Models: WordGuess, Backwords.
## Minesweeper
Race on the same field: 9x9 with 10 mines, 9x12 with 18, 9x15 with 28 as the size choice. Tap to open, hold or a Flag switch to mark (switch easy to see on a phone, squares at least 32 pixels where they fit). The same safe opening area for both, solvable without guessing (checked by a solver). A mine costs 10 seconds frozen, not the game. First to clear, or most cleared after 4 minutes. Server never sends where mines are. See only the other's share cleared. "Mines" as plain round markers. Models: Sudoku.
## Knockout
Each has 4 pucks on an icy square platform. Both set direction and power for all their pucks within 20 seconds, in secret; then all go at once and the server's simulation is played back the same for both. Off the edge is out; the platform shrinks each round. Last with pucks wins, both out on one round is a draw for that round. Same physics on both sides, no randomness. Realistic art: play-knockout, ice platform over water and smooth pucks. Models: Pool physics, PenaltyShootout (secret picks at once).
## AirHockey
Real time, first to 7 or most after 2 minutes. Server owns puck and score at a fixed step; your mallet moves at once on your screen and is limited to a possible speed and your half; the puck is predicted locally and corrected smoothly. Own half always at the bottom. MUST be tried at 50, 100, 150 and 250 ms delay in the simulated network, with some jitter: report honestly how it plays, and keep network use low (at most 20 small updates a second). If it needs a new way to send messages, follow how existing live updates work; if src/server MUST change, do the smallest change and say so. Realistic art: play-airhockey. Models: read src/server/Systems/Matches.luau, Session, CupPong.
## ReactionDuel
Best of 5: a big panel says Wait, then turns green after a random 1.5 to 5 seconds; tap as fast as you can. Early tap loses the round. Client measures its own time from when green was shown, server checks it is possible against its own clock and delay (a time under 100 ms counts as early, one that arrives impossibly is refused), so a slow connection is no handicap. The client must not be told when green comes before it does more than necessary: say how a cheat is limited. Also colour-blind safe (shape and word change too). Practice with best (low, ms). Rounds 3, 5, 7. No flashing. Models: MathBattle, HigherLower.
## Mancala
Kalah, 6 pits a side, 4 stones each, your row at the bottom, counter-clockwise, extra turn for ending in your store, capture on an empty own pit, the rest go to the side's owner at the end. Tap a pit; stones travel one by one quickly with counts shown. Hint on touch: where the last stone will land. CPU small search. Rounds 1, 3. Models: DotsAndBoxes, FourInARow.
## BlockTower
Side-on 2D tower of 12 layers seen from the front, three blocks a layer drawn with depth. In turn: pick any block not in the top two layers, then pull it out by a steady drag; pulling too fast or a badly placed block adds lean, shown on a clear meter. Then drop it on top with a timed swing like StackUp; off-centre adds lean. The tower falls when a layer has no support or lean passes the limit; whoever makes it fall loses. All worked out by the server from simple numbers, same for both, no physics engine. Fall is a short tidy animation. Realistic art: play-blocktower, wooden blocks. Models: StackUp, Pool.
