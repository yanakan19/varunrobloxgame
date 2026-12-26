# Work queue (26 December 2026)

Rules from the owner: **one Sonnet agent at a time** (usage is tight). Carry on after a usage limit. Unfinished work is in `ui.patch` and `fix.patch` here; both apply to commit 1d8076a (`git apply`). Common rules: RULES.md.

## 1. Games (DONE, merged in e9c57ce; full check run after)
In order: Air Hockey (puck visibly slides and hits), Tank Duel (shots seen firing and landing), Knockout (same check as Air Hockey), Cup Pong flick and Aim (slower shots, visible re-rack, clock not charged), Penalty Shootout (kick, dive, goal or save animations).

## 2. UI (running now, agent a3af340d429d6d73c, worktree w/ui; saved copy: ui.patch)
- Game popup: difficulty only selects (yellow, one preselected); a "Play" arrow button starts.
- Remove the fake shadow/lip on buttons and cards: plain rounded shapes like the "1 3 5" buttons.
- All small text (tile sublines, "No games against people yet", end screen lines, settings, What's New, in games) in the button font at about 75% weight.
- Profile: "Show all" for history and games opens a new window; remove the Practice section (keep data); Title Case headings ("All Matches", "Against People", "Player History").
- Every end screen: red circle white cross close button top right, then a small button to bring it back.
- "How to Play popups" setting: slider switch with green tick / red cross.
- Play screen filter: All, Practice, Against CPU, Against Others. Social dropdown: "All Games".
- More XP for live games against real people, written where relevant; never sold.
- CPU picture: a robot face (drawn, coral). Real players' Roblox headshots on their side, blue/coral ring.

## 3. New games, after 1 and 2
Shuffleboard and Word Bits (resume docs/paused patches), then Basketball and Tower Climb (new: need catalogue and icons).

## 4. Then
Merge, full check, and give the owner ONE paste-in publish prompt that tells it to test only: Air Hockey, Tank Duel, Knockout, Cup Pong, Penalty Shootout, Shuffleboard, Word Bits, Basketball, Tower Climb. Upload any new or changed picture sheets.
