# Paused games

Eleven unfinished games, paused by the owner on 26 December 2026. They are not part of the game yet: each patch holds everything written so far.

| Game | Written so far | Still to do |
| --- | --- | --- |
| Emoji Riddles, Memory Match, Reaction Duel, Word Rescue, Checkers, Mancala, Minesweeper, Mystery Animal, Shuffleboard | Rules, CPU, screen, tests | Everything: run the tests, look at the screenshots, polish |
| Word Bits | Rules, CPU, screen, rule tests | The same, and the screen test is still to write |
| Reversi | Rules, CPU, rule tests | Screen, screen test and icon are still to write |

To carry on with one:

1. Make a copy of the project at commit `ff9f681` and run `git apply docs/paused/<Id>.patch` in it (take the patch from this folder).
2. Follow `BRIEF.md`: the common rules and that game's section.
3. Merge into the latest code, run its checks, and delete its patch from here.
