# Quick Play Games: redesign plan

Direction approved 25 December. Renders come next, and nothing is built until those are approved. The look is in `docs/art/theme-board.png`.

## 1. Theme

The store pictures brought into the game: purple base, dark outlines, a thick bottom edge on cards and buttons, yellow for the main button, cartoon game icons. Boards stay calm so the eyes rest while playing.

| Rule | Value |
| --- | --- |
| Title font | Fredoka One, for titles, buttons and scores |
| Reading font | Nunito, for everything else |
| Text sizes | 40, 28, 20, 16, 14, 12. No others (today there are eleven) |
| Gaps | 4, 8, 12, 16, 24, 32. No others |
| Title to subtitle | Always 4 |
| Icon to title | Always 12 |
| Card padding, gap between cards | Always 16 |
| Between sections | Always 24 |
| Corners | 16 buttons, 20 cards, full round for badges |
| Outline and bottom edge | 3 and 5 |
| Player colours | Blue is always you, coral is always them |

- Dark and light use the same sizes and gaps. Only the colours change.
- Text meets the normal readability standard (4.5 to 1) in both themes.
- An automatic test fails if any screen uses a size, gap or colour outside this list.
- Icons become drawn pictures on one shared sheet: better looking, and lighter than today's icons built from many small pieces. They need uploading to Roblox once (free).

## 2. Shared screens to render

Each one on phone and PC, in dark and light.

**Menus**
1. Loading
2. Home
3. All Games
4. Game page (play friend, find opponent, CPU or practice, rounds)
5. Quick Match picker and searching
6. Join with Code
7. Lobby
8. Social: Friends
9. Social: Leaderboard
10. Profile
11. Levels popup
12. Personalise
13. Settings, with the reset steps
14. Shop

**In every match**

15. Match frame: player bars, turn or timer, board area
16. How to Play popup
17. Round start and round end banner
18. Leave match popup
19. Result
20. Change opponent

**Small parts used everywhere:** button, game card, player bar, name tag (name and up to three flairs), popup, tabs, switch, short message, empty list.

**Games that need their own render:** Cup Pong, 8 Ball Pool, Mini Golf, 21 Race, Four in a Row, Five in a Row, Filler.

## 3. Home

- PC uses up to 1,600 px of width instead of 880, so 6 or 7 games fit across instead of 4. Phone shows 2 and a bit, so it is clear the row moves.
- Three buttons at the top: **Quick Match**, **Join with Code**, **Invite Friends**.
- Rows: Favourites, Popular, Board, Brain, Arcade. Swipe sideways on phone; side arrows on PC.
- **See All** on every row opens All Games, filtered to that group.
- All Games is a full grid with sorting: Popular, A to Z, Newest, Favourites first. It also has search.
- Popular means most matches started by everyone in the last 7 days. Until there are enough plays it uses a hand-picked order.
- A star on each card adds a favourite.

## 4. In a match

- The board is always in the exact middle of the space between the two player bars, on phone and PC.
- The rules box leaves the screen. A **?** button opens How to Play as a popup with a close button. It opens by itself only the first time you play a game.
- On PC the board grows to use the space the rules box took.

### Rounds

Chosen on the game page and in the lobby. Quick Match always uses the usual number, so people are matched faster and records stay fair.

| Game | Usual | Choices |
| --- | --- | --- |
| Math Battle | Best of 3, 30 seconds each | 1, 3, 5 |
| Flags, Capitals, Country Shapes, Emoji Riddles, Mystery Animal | 10 questions | 5, 10, 15 |
| Map Pin | 5 places | 3, 5, 10 |
| Mini Golf | 3 holes | 3, 6, 9 |
| Tic-Tac-Toe | First to 3 | 1, 3, 5 |
| Four in a Row, Five in a Row, Filler, Dots & Boxes | 1 game | 1, 3, 5 |
| Word Guess, Word Hunt, Anagrams, Word Bits, Word Cross | 1 round | 1, 3 |
| 21 Race | First to 5 points | 3, 5, 7 |
| Cup Pong, 8 Ball Pool, Sea Battle, Stack Up | 1 game | 1, 3 |
| Bowling | 5 frames | 3, 5, 10 |
| Archery, Darts, Penalty Shootout | 5 turns | 3, 5, 10 |
| Chess | 1 game | 1 |

## 5. Changes to games

**21 Race.** Real card values: 2 to 10, J Q K worth 10, A worth 1 or 11. J, Q and K have not appeared because the first version used only plain numbers from 1 to 11.
- The CPU draws to 16 and stops on 17, and the rule is printed on the table. There is one CPU, no easy or hard.
- An Ace with a 10, J, Q or K is a **Perfect 21** and is worth 2 points.
- If both go over it is a tie. That makes the odds even: in 200,000 simulated rounds where you also stop on 17, you won 41.0%, lost 41.2% and tied the rest.
- Against a person, both still play at the same time.
- Roblox bans "simulated gambling" as well as real gambling. So: no bets, chips, green table, or the words "dealer", "casino" and "blackjack". The cards use the game's own shapes and colours. The content questionnaire should be checked again when this ships.

**Four in a Row and Five in a Row.** Same discs, board style, last-move ring, winning line and icon style. Five also gets an opening rule, because whoever starts has a clear edge between strong players.

**Filler.** Plain tiles with no symbols, in brighter colours: red, orange, yellow, green, sky blue, purple. A "Colour-blind symbols" switch in Settings brings the symbols back for people who need them.

**Sea Battle.** Ships can't touch each other, not even at a corner. When a ship sinks, smoke marks every square around it as empty, so nobody wastes a shot there.

**Cup Pong, 8 Ball Pool, Mini Golf.** One agent, working alone, redraws all three to look realistic.
- The cups look square because Roblox cannot stretch a rounded box into a true oval. Drawn pictures fix that.
- Cups: round rims, plastic shine, soft shadow, wood table. "Reracking..." while cups move.
- Pool: shaded balls with clear numbers, cloth texture, wooden rails, proper pockets and cue. The cue must stop crossing the ball rack at the side.
- Golf: grass texture, a cup with depth, a dimpled ball, sand and wood.
- Pictures are light on slow phones, more so than live 3D.

## 6. Social (replaces Friends)

- **Friends:** who is online, invite, record against each.
- **Leaderboard:** Friends or Everyone; Today, This Week or All Time; all games together or one game.
- All games together ranks by XP earned. One game ranks by best score, or by wins if it has no score.
- Only matches against people count. CPU games run on the player's own device, so they could be faked.

## 7. Profile

- Total matches, record against people, win rate against people, record against CPU, win rate against CPU. The same split for each game.
- A **Levels** button at the bottom right of the level card opens a popup with every level, the XP it needs and what it unlocks.
- **Flairs** are small pictures next to your name. You own as many as you unlock and show up to three.
- **Personalise** has three boxes: 1st, 2nd, 3rd. Tap a box to choose a flair, drag to swap the order. The last one or two can stay empty, and an emptied box closes the gap.

| Kind of flair | How you get it |
| --- | --- |
| Level medals | Bronze at level 5, Silver 10, Gold 20, Platinum 35, Diamond 50, Ruby 75, Legend 100. A picture only, never a number |
| Game | The game's icon, after 25 finished matches of it |
| Achievement | Win 10 in a row; 100 wins against people; play every game; beat the hard CPU in 5 different games; 10 Perfect 21s |
| Founder | Played during the first month. Never available again |
| Supporter | Comes with the Supporter pass (`MONEY-PLAN.md`) |

- Locked flairs show greyed out with what to do and how far along you are.
- Flairs show in matches, the lobby, results, the leaderboard and Friends.

## 8. Settings (its own tab, last)

- Theme: dark, light, same as device
- Sound, music (off until there is any), vibration
- Less movement
- Colour-blind symbols
- Who can invite me: Everyone, Friends, Nobody
- Show me on leaderboards
- Quick messages from opponents: on or off
- How to Play popups: show again
- **What's New:** the version number and the full version history. It also opens once by itself after an update
- **Reset all progress**, paid with Robux. The full steps are in `MONEY-PLAN.md`.

## 9. Left over from before

- Favourites (section 3)
- "Find a match" fixed to the bottom of the Quick Match screen on small phones
- Saved theme should apply straight away, not a few seconds after joining
- Check: hard Mini Golf CPU may be too strong; Cup Pong aim mode may be too easy
- Anagrams: hide rare words from "words you missed"
- Stack Up: rising note on perfect drops
- Invites between two real accounts still need a real test
- Later: Daily Challenge, the same puzzle for everyone each day

## 10. Games to make

**Next batch, one at a time.** Each game is finished, tested, saved and sent before the next starts, so work can stop after any of them.

| Order | Game | Group | Plays | Alone |
| --- | --- | --- | --- | --- |
| 1 | 2048 | Brain | Together | Practice |
| 2 | Ultimate Tic-Tac-Toe | Board | Turns | CPU |
| 3 | Colour Connect | Brain | Together | Practice |
| 4 | Penalty Shootout | Arcade | Turns | CPU |
| 5 | Map Pin | Brain | Together | Practice |
| 6 | Darts | Arcade | Turns | CPU |
| 7 | Country Shapes | Brain | Together | Practice |
| 8 | Higher or Lower | Brain | Together | Practice |
| 9 | Tank Duel | Arcade | Turns | CPU |

**Later:** Bowling, Colour Sort, Word Cross, Word Bits, Capitals, Archery, Emoji Riddles, Word Rescue, Block Tower, Shuffleboard, Knockout, Reaction Duel, Name Them All, Mystery Animal, Air Hockey, Table Tennis.

Air Hockey and Table Tennis need a small trial first: both players hit the same moving ball, and delay between two phones could spoil them.

## 11. Agents

All Sonnet, never more than three at once. You approve after step 1, and can test after every step.

| Step | Slot A | Slot B |
| --- | --- | --- |
| 1. Renders | Menu screens, flairs and shop | Match screens and the seven games |
| | **You approve or ask for changes** | |
| 2. Base | Theme, fonts, gaps, shared parts, icon sheet (alone) | |
| 3. Main screens | Home, All Games, favourites, sorting, Quick Match | Match frame, centring, How to Play, rounds, result |
| 4. People | Social and leaderboards | Profile, levels, flairs, Personalise, Settings |
| 5. Games | Realistic Cup Pong, Pool and Mini Golf (alone) | |
| 6. Games | 21 Race, Four and Five in a Row, Filler | |
| 7. Shop | Supporter pass, themes, styles, paid reset | |
| 8. Ready for under-16s | Word list check, wording, and video demo mode (`LAUNCH-PLAN.md`) | |
| 9. New games | One agent, one game at a time, stopping whenever you say | |

Past agents used roughly 140,000 to 200,000 tokens and 6 to 15 minutes per game. The nine games in the next batch are therefore the largest part.

I check each agent's pictures and run every test before anything reaches you.

## 12. Versions

One file, `src/shared/Versions.json`, feeds the What's New screen, `CHANGELOG.md` and the Roblox description, so they always match. The description shows only the newest version, because Roblox allows 1,000 characters.

| Version | What it brings |
| --- | --- |
| 1.0 | First release, 17 games (live now) |
| 1.1 | New look, Social, flairs, rounds, realistic games, new rules (built, being tested) |
| Next | Party Lobby, realistic Sea Battle boats, 2048, Ultimate Tic-Tac-Toe, Colour Connect, Penalty Shootout: each its own update, numbered as they are finished |
| After that | Shop, ready for under-16s, then the rest of the games in section 10 |

## 13. Party Lobby

Set up one lobby with a friend and play many games from it, instead of inviting them to each game. Two players, private. The present way to invite a friend to one game stays. Build it so that more players could be added later.

### Creating and waiting

- **Create Lobby** on Home opens the lobby at once, with no form to fill in. The code and Invite Friends are on top.
- The friend joins by invite or code, from any server. A wrong, full or closed code says which it is. "Who can invite me" is respected.
- While alone: Warm up against the CPU. The lobby closes after 10 minutes alone, with a warning a minute before.
- Both players are shown with flairs, and quick messages work here too. Both press **Ready**, and can take it back. Changing the games takes both Readys back.
- The host can remove the other player between games. The code then changes, so they can't walk back in.
- Going back asks: Stay or Leave Lobby. Accepting another invite or using Quick Match asks first too.

### Choosing games

The host picks and the friend sees every change live.

| Option | Choices | Usual |
| --- | --- | --- |
| Play | One Game, Game Mix | Game Mix |
| Games in a mix | 2 to 10, picked by tapping, or Surprise Me for 6 at random | the last mix |
| Order | Shuffled, As picked | Shuffled |
| Length | Usual, Short (fewest rounds) | Usual |

One Game also has the normal rounds choice for that game.

### During a game

- The bar at the top shows "Game 2 of 6" and the lobby score.
- The back button opens three choices: **Keep Playing**, **Leave Game** (you lose this game and stay in the lobby), **Leave Lobby** (you lose this game and leave for good). The clock keeps running, because the friend is waiting.
- **Skip Game:** if both ask for it, the game ends with no winner and nothing is recorded.
- Lost connection: 30 seconds to come back, then the game is lost. The place in the lobby is kept a little longer.
- Missing two turns in a row loses the game, as it does now.

### Between games

- A short result, the score in games won, what is next and a 10 second countdown. **Ready** by both starts it sooner. **Pause** stops the countdown until both are Ready.
- After someone leaves a game, runs out of time or loses connection, there is no countdown: the next game waits until they press Ready. That way nobody loses a whole mix by putting the phone down.
- The host can end the mix early here. The score so far becomes the final score.
- A draw or a skipped game counts for nobody.

### At the end

Final score with each game's result, then **Play Again** (same games, new order), **Choose Games** or **Leave Lobby**. A level score is a draw.

### When someone leaves

- The other player's game ends at once with a win and a clear message: "Sam forfeited. You win!" After Leave Game both go back to the lobby. After Leave Lobby it says "Sam left the lobby", and the other player stays in it. After a lost connection it says "Sam lost connection" with the 30 seconds counting down first.
- The other player stays, becomes host, and can invite someone else. The mix ends and the score starts again.
- Leaving between games costs nothing. Leaving during a game loses that game only, never the ones still to come.
- If Roblox closes the server, nobody loses a game for it. Finished games keep their results and XP.

Each game counts for records, XP, head-to-head and leaderboards like any match against a person.

### Tests

Every line above gets an automatic test, with the friend on the same server and on another one, plus: both leave at once, both press Ready at the last second, the host leaves during a game, a player rejoins during the countdown, and a full mix of 10 games.

## 14. Sea Battle with realistic boats

- Boats seen from above, drawn as pictures like the Cup Pong cups: an aircraft carrier (4 squares), a destroyer and a submarine (3), and two patrol boats (2). Each has a deck, a shaded hull and a soft shadow, and turns with the ship.
- Calm sea in place of the flat board, with thin grid lines so squares stay easy to tap.
- A hit leaves a scorch mark and a little smoke, a miss a ring of ripples. A sunk boat turns dark and broken, with the smoke around it as now.
- Yours and theirs are told apart by a blue or coral edge, never by colour alone.
- Rules, sizes and controls stay the same. One extra picture sheet, nothing moving while you think, and simple drawings until it is uploaded.
- A picture is approved first, then it is built.
