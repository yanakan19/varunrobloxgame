# Sim harness (fake Roblox)

Runs `src/` client and server Luau on the `luau` CLI, with a virtual clock, and screenshots the UI.

```sh
tools/sim.sh [filter]          # tests/sim/*.spec.luau (filter: substring of file path or test name)
tools/shot.sh [filter]         # same, and render client:shot() to tests/.out/shots/<name>.png
tools/sim.sh --self            # harness self-tests (tests/harness/selftest, fixture source root)
tools/sim.sh --root DIR ...    # load DIR/{shared,server,client} instead of src/
```

Exit code is non-zero on a failed test **or any uncaught error in any server/client thread** (printed as
`[error][client Alice] ...` with file:line).

## Writing a test

```lua
return function(t)
	t.test("name", function()
		local world = t.World.new()                       -- loads src/ and nothing runs yet
		local server = world:startServer()                -- runs server Scripts
		local a = server:join({ UserId = 1, Name = "Alice", viewport = Vector2.new(390, 844) })
		world:advance(1)                                  -- virtual seconds
		a:tap(a:find({ Name = "PlayButton" }))
		world:advance(0.5)
		t.ok(a:findText("Waiting"))
		a:shot("lobby_phone")
	end)
end
```

The test body runs outside Roblox: datatypes (`Vector2`, `Enum`, `UDim2`...) exist, `game`, `task` and
`Instance` do not. Inside `server:run(fn)` / `client:run(fn)` (and in callbacks connected from the test) they
resolve to that context, and yielding is allowed. **Anything that yields must be inside `:run`.**

`t.test(name, fn)`, `t.ok(v, msg)`, `t.eq(got, want, msg)` (deep), `t.near(a, b, eps)`,
`t.throws(fn, substring)`, `t.World`.

## API

**World** `t.World.new(opts)`; opts: `latency` (0.05 s each way), `dsLatency`, `inset` (58), `files`
(`{["server/init.server.luau"] = source}` replaces the source tree), `verbose` (show `print`), `backdrop`, `studio`.
- `startServer(jobId?, {placeId?, privateServerId?})`, `serverByJobId(id)`, `servers`
- `step(dt?)`, `advance(seconds, {dt = 1/60}?)` (use `dt = 1` for long waits), `now()`
- `setFriends(a, b)`, `registerUser(id, name)`, `errors`, `logs` (`{context, level, message}`), `expectErrors()`
- Hooks (assign a function): `dataStoreFailure(op, store, key)`, `memoryStoreFailure(op, name)` return a message
  to fail; `messagingFailure(topic, msg)`; `teleportHook(info)` returns a string (TeleportAsync throws) or
  `{result = Enum.TeleportResult.X, message}` (TeleportInitFailed); `textFilter(text, userId)`.

**Server** `join({UserId, Name?, DisplayName?, viewport?, touch?, launchData?, teleportData?, reducedMotion?})`,
`run(fn, ...)`, `require(inst | "ReplicatedStorage.Shared.X")`, `find(path)`, `shutdown()` (PlayerRemoving + BindToClose),
`game`, `jobId`, `server.Players` (any service by name).

**Client** (the handle survives teleports) `player`, `gui` (PlayerGui), `game`, `server`, `viewport`, `run`,
`require`, `leave()`, `resize(vector2)`, `invitePrompts`, `soundsPlayed`, `kickMessage`, any service by name.
- `reveal(inst)` scrolls the list that `inst` is in until it is in view, as a person would before tapping
- `tap(inst)` errors if hidden, disabled, zero size, off screen, clipped or covered by a button/Active element
- `drag({Vector2,...}, seconds)` in AbsolutePosition coordinates; `type(textBox, text, enter?)`; `key(Enum.KeyCode.X)`
- `find(fn | {Name, Text, ClassName})`, `findAll`, `findText(substring)`: visible objects under PlayerGui only
- `tree()` text dump with rects; `shot(name)` returns the resolved tree and writes a PNG under `tools/shot.sh`

Touch is on by default when the viewport's short side is under 700 px (keyboard off).

## Deviations from Roblox

- Signals fire **immediately**, not deferred. No parallel Luau, no characters or physics.
- 3D is only what a ViewportFrame needs: anchored `Part` boxes (`Size`, `CFrame`, `Color`, `Transparency`),
  `Camera.CFrame`/`FieldOfView` and `Ambient`/`LightColor`/`LightDirection`. Screenshots draw them as flat-shaded
  polygons, sorted box by box: no shadows, textures, other shapes or meshes; intersecting boxes may overlap
  wrongly, and nothing is cut at the near plane. `CFrame.Lerp` does not turn. Parts are not GUI, so `tree()`,
  `find` and `tap` do not see them.
- Replication: only instances under ReplicatedStorage (folders, remotes, values) and Players (players,
  attributes, child folders/values). Script source is loaded per context from disk.
- Unknown class members error; real members that are not implemented error `harness: X:Y is not implemented`.
  Only the classes listed in `gen_api.py` exist. `EnumItem.Value` numbers are not Roblox's.
- Keys: I, O, Left and Right always arrive as already processed, because Roblox's camera script takes them.
  Bind keys with `Ui/Keys`, not `UserInputService`.
- Layout: no UIPageLayout/UITableLayout, `ZIndexBehavior.Global`, or safe-area notches. Rotation is paint and
  hit-test only. Scrollbars take no space; touch drags do not scroll a ScrollingFrame.
- Fredoka One and Nunito (`fonts/`, OFL) are measured and drawn as themselves; other fonts as Inter. All at
  `TextSize * 0.92`, so wrap points differ slightly from Roblox.
  `t.World.new({ pictures = true })` switches the icon sheets on; `t.sources` holds the bundled source files.
  Wrapped text taller than its box is drawn anyway (so overflow is visible).
- Screenshots: images are placeholders (circle for avatar thumbnails); UIGradient/UIStroke are CSS
  approximations; `MaxVisibleGraphemes` cuts plain text only. The two top-left circles mark Roblox's buttons.
- DataStore/MemoryStore have no request budgets or throttling.
- `tap` checks the current frame: wait for open animations to finish before tapping.

Regenerate class tables: `python3 tests/harness/gen_api.py [globalTypes.d.luau]`.
