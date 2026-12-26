# Plan: fixes from the first two-player test

Version 1.4. At most two Sonnet agents at a time, one per column. A round starts when
the one before it is merged and its checks pass. New art waits for the owner's
reference pictures; they guide layout and feel, and the art itself is our own.

| Round | Agent A | Agent B |
| --- | --- | --- |
| 1 | Menus: invites, end screen, XP, profiles | Controls: Five in a Row, Sudoku, Map Pin, Ultimate Tic-Tac-Toe help, sharper Country Shapes |
| 2 | 8 Ball Pool and Cup Pong | Tank Duel and Penalty Shootout |
| 3 | No time limit option | Watching the other player's turn |
| 4 | Full check, version notes, one publish prompt | |
| 5 | Rest of the queue, two at a time | |

## Round 1A: menus

**Invites in a match and on the end screen (1).** `App.showInvite` holds every invite
while a match is open and drops it after 30 seconds, so it is never seen.
- End screen: show the normal banner. Accept leaves the result and joins.
- During a match: a small strip at the top, clear of the board, with Accept and Later.
  Accept warns that leaving counts as a loss. Later keeps it for the end screen.
- An invite lives until it is answered, its room closes or two minutes pass.
- Test: invited mid-game, on the end screen, in a lobby, and by two people at once.

**XP (8).** The "+XP" pops, the bar slides from the old amount to the new, through a
level-up if there is one, and total XP counts up. Under 1.5 seconds, and instant with
Less movement on.

**Opponent left (9).** A red outlined box on the end screen with "<name> has left".
Play again is hidden; Change opponent becomes the main button.

**Profiles (11, 12).** Order: level card, stats, head to head, player history, games, practice.
- By game and Practice show the 3 most played, then "Show all (n)", which folds back.
- Head to head is its own card. For someone you have never played: "No history yet".

## Round 1B: controls

- **Five in a Row (5).** Remove the second tap that confirms. Touch: press shows the stone
  above the finger, drag to adjust, lift to place, drag off the board to cancel. A quick
  tap places at once.
- **Sudoku (6).** When a row, column or box is full and right, it glows green briefly. The server
  says so, because the client must not hold the answer. The rival's screen shows nothing.
- **Map Pin (14).** The pin starts in the centre; tap to place it. Two sliders, one up and
  down and one left and right, move the pin faster the further they are pulled and
  spring back. The map follows the pin when zoomed in.
- **Ultimate Tic-Tac-Toe (13).** A small picture in How to Play: a move in the top right square
  sends them to the top right board. In play, the board they will be sent to lights up
  while a square is pressed.
- **Country Shapes (15).** Each outline is only 128 pixels and gets stretched. Roblox takes no SVG
  files, so redraw from the vector outlines at 256 pixels: 8 sheets of 16 in place of 2 of
  64. Load only the sheets a match needs.

## Round 2A: 8 Ball Pool and Cup Pong (needs reference pictures)

- **Pool (7).** The middle pockets are drawn 58 wide against 74 for the corners, and all six
  touch the edge of the wood. Same size for all, with the wooden frame wider and closed
  around every one. Drawn pockets must match the physics. The power slider goes from
  green to red as it is pulled.
- **Cup Pong (11).** Redraw the table, cups and ball. The throw starts behind your own cups and is
  drawn low over them, so it looks like it lands in them: start the ball in front of the
  rack, or lift the path clear of it, without changing where throws land. Compare
  frames of short, right and long throws. Cup Pong: Aim shares the view and gets it too.

## Round 2B: Tank Duel and Penalty Shootout (needs reference pictures)

- **Tank Duel (4).** Soil with a blocky texture and one even outlined grass strip on top that
  follows the ground, craters included. 3 lives each, shown as icons at the bottom, in
  place of health. A hit or a close blast costs one life, your own shell included.
  Keep the turn cap: most lives wins. Tune the CPU again to about 25/50/75.
- **Penalty Shootout (16).** Shooter picks one of five spots: top left, top right, bottom left,
  bottom right, centre. Keeper picks where to dive. Both choose at once, hidden until both
  are in. Same spot is a save, anything else is a goal. No power or timing. Only the idea of
  picking a corner is borrowed: nothing may look like or mention betting.

## Round 3A: no time limit (2)

- A "Time limit" choice, on by default, beside Rounds.
- For 2048, Stack Up, Colour Connect, Sudoku, Backwords and Word Guess.
- Word Hunt, Anagrams, Math Battle and Name Them All need the clock to work, so they keep it.
- Friends, CPU and practice only. Quick matches with strangers stay timed.
- 2048 plays until both boards are stuck. Whoever finishes first sees the other's live score.
- One minute with no move ends that player's run, so nobody can hold the other there.

## Round 3B: watching their turn (3)

- **Pool, Darts, Cup Pong, Bowling, Mini Golf, Tank Duel:** record the aim, about ten points a second,
  and send it with the shot. The other player sees the last 3 seconds of aiming, then the shot.
- Display only: the server caps its size and never uses it to work out the shot. The turn
  clock starts after the replay.
- **Word Guess:** both players have the same word, so letters would give it away. Show "typing"
  and the colours of each guess, with the letters revealed at the end.

## No change needed

**Word Hunt (10).** The word is on the game's blocked list, and stays there. Roblox does not allow
sexual words, and it matters more once under 16s can play.

## Round 5: rest of the queue

1. Shop (started, paused)
2. Under 16 readiness
3. Colour Sort, Memory Match
4. Checkers, Reversi
5. Archery, Shuffleboard
6. Emoji Riddles, Mystery Animal
7. Word Bits, Word Cross
8. Word Rescue, Minesweeper Race
9. Knockout, Air Hockey
10. Reaction Duel, Mancala
11. Block Tower
