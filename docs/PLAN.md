# Minigames: design plan

A Roblox game of quick 1v1 minigames played entirely on flat screens. There are no characters, no map and no tables to walk to. You open it, tap a game, and play a friend, a stranger or the CPU.

Assumption: this is a Roblox game, going by the repo name and the "walk into a lobby and sit at a table" comparison. The design would carry over to a website or app, but the invite, matchmaking and saving sections are Roblox-specific.

## 1. Decisions to confirm

| # | Question | Recommendation |
|---|---|---|
| 1 | Build all 17 games before launch? | No. Launch with 8, then add the rest in two waves (section 9). |
| 2 | Blackjack? | Not as blackjack. Roblox bans simulated gambling, so do a chip-free "21 Race" and ship it last (section 4). |
| 3 | Phone orientation? | Portrait, like GamePigeon. PC shows the same board with a side panel. |
| 4 | More than two players? | 1v1 at launch. Quiz and word games can grow to 4 or more later. |

## 2. Screens

Three tabs, and never more than two taps from opening the game to playing.

| Screen | What is on it |
|---|---|
| **Play** (home) | "Join with code" and "Quick match" at the top, then game cards under Board, Brain and Arcade |
| **Friends** | Friends online, with those already in the game first. Each has Invite and "You lead 7–4" |
| **Profile** | Level, XP bar, records, history, settings |

Tapping a game card slides up one sheet:

```
        Four in a Row
   You: 12 W · 8 L · 1 D

   [ Play a friend        ]
   [ Find an opponent     ]   14 playing now
   [ Play CPU  Easy·Med·Hard ]

   How to play
```

During a match the layout never changes: opponent at the top, board in the middle, you at the bottom, and a thin timer bar on whoever's turn it is. After a match: result, XP gained, updated head-to-head, then **Rematch**, **Change game** or **Leave**.

## 3. Playing with other people

### Rooms

The main simplification is that **players never create a lobby as a separate step**. Tapping "Play a friend" creates a room straight away and shows its code. The room is the lobby.

- A room holds two people and outlives a single match, so you can rematch or switch games without inviting again.
- Codes are 5 characters, with no lookalikes such as O/0 or I/1.
- The match starts by itself 3 seconds after both people are in. There is no Ready button.
- While waiting you can warm up against the CPU. When your friend arrives, the warm-up ends and the real match starts.
- A room closes when both people leave, or after 10 minutes of waiting.

What the host sees next to a friend's name: **Invited → Joining → Here**, or **Declined** / **No answer**, with a button to invite someone else.

### Same game or same lobby?

They need to end up in both. Joining the same Roblox game only puts someone in *a* server, not necessarily yours, and a match needs both players on one server. The invite therefore carries the room code, and the game does the rest:

| Where the friend is | How the invite reaches them | What happens when they accept |
|---|---|---|
| Same server | Pop-up in the game | In the room instantly |
| In the game, different server | Pop-up in the game, sent across servers | Moved to your server (short loading screen), then into the room |
| Not in the game | Roblox's own invite notification | Game opens, reads the code, moves servers if needed, then into the room |

They never type the code. Typing it is for people who aren't Roblox friends, or for sharing it out loud.

### Find an opponent

- **Same server first**, for about 5 seconds, because it needs no loading. After that, search all servers.
- **Quick match** queues you for several games at once, which matters while the player count is small.
- After 20 seconds, offer the CPU while the search continues. CPU opponents are always labelled as CPU.
- Prefer opponents of a similar level, and widen the range as the wait grows.

**About the queue count.** In a 1v1 queue, the second person to arrive is matched immediately, so an honest "people queuing" number would almost always read 0 or 1 and make the game look dead. Show **"14 playing now"** on each game instead, and switch to **"1 waiting: play instantly"** when someone is in the queue.

### Leaving and dropping

- Turn timer of 30 seconds. Chess uses a 5-minute clock per player.
- If someone disconnects, hold their seat for 30 seconds. After that the other player wins.
- Quitting counts as a loss and earns no XP.
- No custom chat. Use a few emoji reactions plus Roblox's built-in Quick Words, since Roblox restricts chat for younger players and has strict rules for custom preset phrases.

## 4. The games

All 17 games run on just four kinds of match. Build each kind once and every later game in that group is mostly rules and artwork.

| Match type | How it plays | Games |
|---|---|---|
| **Turns** | One moves, then the other | Four in a Row, Tic-Tac-Toe, Chess, Dots & Boxes, Filler, 21 Race |
| **Race** | Both play the same puzzle at once | Word Guess, Word Hunt, Name Them All, Flags, Country Shapes, Math Battle |
| **Shots** | Aim, release, watch the result | Cup Pong, 8 Ball Pool, Shuffleboard |
| **Live** | Both move in real time | Air Hockey, Table Tennis |

### Board

| Game | Notes | CPU: easy → medium → hard | Signature animation |
|---|---|---|---|
| **Four in a Row** | Connect 4 is a brand name | Mostly random → looks 3 moves ahead → looks 7+ ahead | Disc drops and bounces; winning four pulse |
| **Tic-Tac-Toe** | Best of 5. Later: a variant where your oldest mark disappears, which fixes constant draws | Random → blocks and wins → never loses | Marks draw themselves; line strikes through |
| **Chess** | Legal-move dots, premove, 5-minute clock | Looks 1 ahead with blunders → 2–3 ahead → as deep as it can in about 2 seconds | Piece glides; captured piece shrinks to the tray |
| **Dots & Boxes** | 5×5 boxes | Random → takes free boxes, avoids giving them → plans long chains | Line draws in; box fills outward from the line |
| **Filler** | Capture territory by picking colours | Random → biggest gain now → looks 4 ahead | Colour ripples across tiles |
| **21 Race** | See below | Stops at fixed totals → basic strategy → tracks cards already seen | Card slides in and flips |

**Blackjack.** Roblox's Community Standards prohibit "both simulated and actual gambling activities", and its rating guide lists casino-style mechanics as playable gambling. The safer version is two players racing to win 5 rounds of "closest to 21", with plain number cards. It has no dealer, chips, betting or casino look, and XP is never at stake. Some moderation risk remains, so it ships last and is easy to switch off.

### Brain

| Game | Notes | CPU: easy → medium → hard | Signature animation |
|---|---|---|---|
| **Word Guess** | Wordle is a trademark. Same hidden word for both; you see the opponent's colours but not letters | 6 guesses, weak → average → near-optimal | Tiles flip one by one; wrong word shakes |
| **Word Hunt** | 4×4 letters, 80 seconds, swipe to connect | Finds short words slowly → average → long words quickly | Trail follows your finger; found word flies to the score |
| **Name Them All** | "Name as many ___ as you can" in 60 seconds | Knows 20% → 45% → 75% of the list | Answer pops into a growing list |
| **Flags** | 10 rounds, 4 choices, faster answers score more | Slow and 50% right → 75% → fast and 95% | Flag unfurls; right answer fills green |
| **Country Shapes** | Same format, using silhouettes | As above | Outline traces itself, then fills |
| **Math Battle** | 60 seconds; questions get harder as you go | Slow with mistakes → steady → fast | Tug-of-war bar moves with each answer |

**Do these need an API key? No.** Questions, word lists and answers ship inside the game, which makes them free, instant and impossible to break by an outside service going down.

- *Name Them All* checks answers against a built-in list per category (countries, animals, fruit, sports, elements and so on), accepting alternate names and small typos.
- Opponents only ever see answers that matched the list, so nobody can type something rude onto another player's screen.
- Word lists need a suitable licence and a pass to remove offensive words.
- Flags and shapes are images uploaded once to Roblox, packed into a few sheets so they load quickly.
- An API key would only be needed for AI-judged "any category you can think of" rounds. That adds cost, delay and moderation risk, so leave it out.

### Arcade

| Game | Notes | CPU: easy → medium → hard | Signature animation |
|---|---|---|---|
| **Cup Pong** | Flick to throw. Plain cups, no alcohol references | Aim error large → medium → small | Ball arcs with a shadow; cup splashes and slides away |
| **8 Ball Pool** | Drag to aim, pull back for power, short guide line | Any legal shot → picks easy pots → plans the next shot | Cue recoil; ball sinks and rolls to the rack |
| **Shuffleboard** | Slide pucks, knock theirs off, 4 each per round | Aim error large → medium → small, chooses to block | Puck glides with a fading trail |
| **Air Hockey** | First to 7 | Slow reactions → medium → fast and predicts bounces | Impact ring on hits; goal flash |
| **Table Tennis** | Timed swipes: direction and speed set the shot | Misses often → rallies → places shots in corners | Ball grows toward you; paddle snap |

### CPU rules

- The CPU runs on the player's own device, so it costs the server nothing, and it pauses 0.4–1.2 seconds before moving so it feels natural.
- CPU results are kept separate from records against people.
- Because a cheater could fake a CPU win, CPU games earn small, capped XP and never count for leaderboards.

## 5. More game ideas

My first picks are in bold. Each reuses a match type that will already exist.

| Board | Brain | Arcade |
|---|---|---|
| **Sea Battle** (hidden ships) | **Anagrams** (6 letters, 60 seconds) | **Mini Golf** (one new hole a day) |
| **Reversi** | **Higher or Lower** (which country has more people?) | **Knockout** (flick pucks off a shrinking platform) |
| Checkers | Word Chain (last letter starts the next word) | Darts |
| Mancala | Memory Match | Archery |
| Five in a Row | Guess the Capital | Penalty Shootout |
| | Repeat the Pattern | Reaction Duel (tap when it turns green) |
| | Odd One Out | Bowling |

One cheap extra is a **Daily Challenge**: the same Word Guess or Mini Golf hole for everyone, with friends' scores. It gives solo players a reason to come back.

## 6. Profile, XP and records

**XP mostly rewards playing.**

| Event | XP |
|---|---|
| Finish a match against a person | 20 |
| Win it | +10 |
| First match of the day | +25 |
| Finish a CPU match | 5, up to 100 a day |
| Quit early | 0 |

Going from level *n* to *n+1* costs 50 + 25 × (*n* − 1) XP. At about 25 XP a match, level 10 takes roughly 54 matches. To stop friends trading instant losses, matches under 20 seconds earn nothing, and XP halves after 10 matches a day against the same person.

**What a profile shows**

- Avatar headshot, name, level, total matches, favourite game
- Overall record and win rate, then a record per game with best streak or best score
- CPU record per difficulty, listed separately
- Last 50 matches: game, opponent, result, date
- **Head-to-head** with any opponent: overall and per game, such as "You lead 7–4 · Chess 1–3 · Word Hunt 6–1"

Tapping a player anywhere opens their profile with your head-to-head at the top.

## 7. Look and motion

The rule is a neutral screen where the **only strong colours are the two players**: you are always blue and your opponent is always coral, in every game. Pieces also differ by shape or pattern, so colour is never the only clue.

| | Light | Dark |
|---|---|---|
| Background | `#F6F7F9` | `#0F1115` |
| Card | `#FFFFFF` | `#191C22` |
| Lines | `#E1E5EA` | `#2A2F38` |
| Text | `#14171C` | `#F2F4F7` |
| Quiet text | `#5D6675` | `#98A1B0` |
| You | `#2F6FE4` | `#5B93F5` |
| Opponent | `#D94F37` | `#F57A63` |

The theme is a setting that is saved, and switching fades over 200 ms. Use one font family, large numbers for scores, and touch targets of at least 44 px.

| Moment | Motion |
|---|---|
| Press a button | Shrinks to 97%, 100 ms |
| Open a game | Card expands into the sheet, 220 ms |
| Match found | Two player cards slide in and meet, 600 ms, then 3-2-1 |
| Make a move | Shows instantly on your screen, 150–300 ms animation |
| Your turn | Timer bar slides to your side, soft sound, light vibration on phones |
| Win / lose | Winning pieces pulse, short confetti / board gently dims |
| XP | Bar fills and the number counts up, 800 ms |

Animations never block input, and they shorten to simple fades when the player has Roblox's reduced motion setting on.

## 8. How it is built

- **One place, about 50 players per server.** With no characters or map, servers are light. Bigger servers mean most opponents are already on your server, so there is less loading.
- **The server decides everything in matches between people.** Phones and PCs send moves; the server checks them, keeps the score and saves the result. Hidden information, such as the secret word, is not sent until the round ends.
- **Tools:** Rojo so code lives in this repo, strict Luau, and automated tests on game rules.

```
src/
  shared/games/<GameName>/   rules, CPU, word or question data
  server/                    rooms, matchmaking, match types, profiles
  client/                    app screens, theme, one view per game
```

Every game's rules file answers the same questions: starting state, is this move legal, what does it change, is it over. It has no Roblox-specific code, so it can be tested automatically and used by both the server and the CPU.

| Piece | Approach |
|---|---|
| No characters | Turn off `Players.CharacterAutoLoads`. `StarterGui` then no longer copies itself to players, so the client script must build the UI |
| Find friends | `GetFriendsOnlineAsync` says who is online and which server they are in |
| Outside invites | `SocialService:PromptGameInvite` with the room code as launch data (200-character limit) |
| Pop-ups across servers | `MessagingService` |
| Room codes and queue | `MemoryStoreService`, with short expiry times |
| Moving servers | `TeleportService:TeleportAsync` to the host's server. If it is full, or can't be joined directly, send both players to a reserved server |
| Shots | Server simulates simple 2D physics; both screens replay it, then correct to the server's result |
| Air Hockey | Your paddle moves instantly for you; the server owns puck and score, and screens smooth between updates |
| Table Tennis | Each hit sends one ball path, so the flight time hides the delay |
| Saving | One saved profile per player, plus one shared head-to-head record per pair of players |

**Biggest risks**

1. *Air Hockey on slow phone connections.* Prototype it early in wave 3 and drop it if it isn't fun at 150 ms delay.
2. *Hard chess on old phones.* Cap thinking by time, not depth, and spread it across frames.
3. *Empty queues at launch.* Quick match, CPU warm-ups and friend invites have to carry the first weeks.
4. *17 games' worth of polish.* The waves below exist so that each game ships finished.

## 9. Build order

| Phase | Contents | Finished when |
|---|---|---|
| **0. Setup** | Project tooling, theme, buttons, sheets, three tabs | Looks right on a small phone, tablet and PC, light and dark |
| **1. One full game** | Four in a Row, CPU, rooms, codes, invites, rematch, saving | Two people on different servers can invite, play and see their record |
| **2. Launch set** | Tic-Tac-Toe, Dots & Boxes, Word Guess, Word Hunt, Math Battle, Flags, Cup Pong, matchmaking, full profiles | 8 finished games: 3 board, 4 brain, 1 arcade |
| **3. Wave 2** | Filler, Chess, 8 Ball Pool, Shuffleboard, Name Them All, Country Shapes | 14 games |
| **4. Wave 3** | Air Hockey, Table Tennis, 21 Race, then picks from section 5 | All 17, plus extras |

Phase 1 matters most. It proves the hard part, getting two people into one match, before there are many games depending on it.

## 10. Before publishing

Roblox now has extra steps for reaching younger players, and they affect launch timing:

- A new game is first available only to **age-checked players 16 and over, plus Trusted Friends**.
- To open it to under-16s, the game's owner needs a verified account, 2-step verification, a completed content questionnaire, and either a refundable fee or 2+ months of Roblox Plus or Premium.
- It must then pass an evaluation that includes 100 unique plays from "highly engaged" players within 60 days.
- Aim for a Minimal or Mild rating so that all ages can play. This is another reason to avoid anything that looks like gambling.

Use original names and artwork: no "Connect 4", "Wordle" or "GamePigeon" in the title, icons or game names.

## Sources

Roblox documentation, checked December 2026:

- [Invite prompts](https://create.roblox.com/docs/production/promotion/invite-prompts)
- [Teleporting](https://create.roblox.com/docs/projects/teleport)
- [Memory stores](https://create.roblox.com/docs/cloud-services/memory-stores)
- [Roblox Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select)
- [Content maturity](https://create.roblox.com/docs/production/promotion/content-maturity)
- [Quick Words](https://create.roblox.com/docs/chat/quick-words)
- [Community Standards](https://about.roblox.com/community-standards)
