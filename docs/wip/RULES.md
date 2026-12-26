# Fix round after publishing 1.4 (Quick Play Games; Roblox, Luau --!strict, Rojo)
Work ONLY in your own copy (named in your prompt). No git commands, no version notes, no store description. scratchpad = /tmp/claude-0/s/119177501473/scratchpad.
The owner has now uploaded all pictures: src/client/Ui/Images.luau has ids, so the live game draws the PICTURE versions of views. Always check with pictures on (see tests/sim/Realistic.spec.luau) as well as off.
The computer is shared with another agent: luau and luau-lsp queue by themselves. Run slow things in the background with long timeouts. Run tools/check.sh --quick and the specs for what you touched; the full check is run when merged.
Never skip or weaken a test; update a test only when the behaviour it checks was changed on purpose, and say so. The server decides and scores; never trust the client. Light on slow phones: instances reused, no needless per-frame work, nothing moving with "less movement" on.
LOOK at screenshots (tools/shot.sh) at 320x568, 390x844 and PC, light and dark, before finishing.
REPORT under 120 words per task: cause, what changed, what is unverified.
