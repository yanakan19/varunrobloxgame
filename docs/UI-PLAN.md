# Pocket Duels: redesign plan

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
| Next | Party Lobby, 2048, Ultimate Tic-Tac-Toe, Colour Connect, Penalty Shootout: each its own update, numbered as they are finished |
| After that | Shop, ready for under-16s, then the rest of the games in section 10 |

## 13. Party Lobby

Set up one lobby with friends and play many games from it, instead of inviting them to each game.

1. **Create Lobby** on Home. The host sets the number of players, 2 to 8. Private: friends join by invite or code.
2. **Waiting:** everyone sees who is in, with flairs, and presses Ready. The host can start once everyone in the lobby is ready and there are at least 2.
3. **Choosing games:** the host picks **One Game**, or **Game Mix** with 2 to 10 games. A mix plays every game picked once, in a shuffled order. Rounds are the usual number.
4. **Playing:** every game is 1v1, so with more than 2 players they are paired up and play the same game at the same time. Pairs change each game. With an odd number one player sits out, and it is never the same player twice until everyone has. A win is 3 points, a draw or sitting out is 1.
5. **Between games:** a scoreboard, what is next, and a short countdown. It waits for the slowest pair, up to the match limit.
6. **At the end:** final scoreboard, then Play Again, Choose Games or Leave Lobby.

**Leaving:** Leave Game forfeits that match and goes back to the lobby, still in for the next game. Leave Lobby forfeits any match being played and leaves for good. If the host leaves, the next player becomes host. Someone who loses connection has a short time to come back.

Results count for records and XP like other matches against people. The present way to invite a friend to one game stays.
