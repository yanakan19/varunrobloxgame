-- The picture sheets of Cup Pong, 8 Ball, Mini Golf, Sea Battle and Penalty
-- Shootout: drawn when their ids are
-- set, frames when not, and aiming that still agrees with the rules.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(358, 520) }
local PC = { viewport = Vector2.new(1440, 810), area = Vector2.new(640, 620) }
local WIDE = { viewport = Vector2.new(1440, 810), area = Vector2.new(900, 540) }

return function(t)
	local function copy(value)
		if type(value) ~= "table" then
			return value
		end
		local out = {}
		for k, v in value do
			out[k] = copy(v)
		end
		return out
	end

	local function stage(screen, game_, pictures, theme, prepare)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(3)

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Images = client:require(scripts.Ui.Images)
		for _, sheet in
			{
				"play-cup",
				"play-golf",
				"play-pool",
				"play-sea",
				"play-goal",
				"play-map",
				"play-darts",
				"play-tanks",
				"play-soil",
				"play-bowling",
				-- sheet Shuffleboard
				-- sheet Archery
				-- sheet Knockout
				-- sheet AirHockey
				-- sheet BlockTower
			}
		do
			t.eq(Images.sheets[sheet], "", sheet .. " is for the owner to upload")
			if pictures then
				Images.sheets[sheet] = "rbxasset://harness/" .. sheet .. ".png"
			end
		end
		local Rules = client:require(shared.Games[game_].Rules)
		local View = client:require(scripts.Games[game_ .. "View"])
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, sent = {} }
		s.state = Rules.new(1, 1)
		s.hit = 1
		if prepare then
			prepare(s.state, client:require(shared.Games[game_].Rules))
		end
		client:run(function()
			Theme.set(theme)
			local gui = globals.Instance.new("ScreenGui")
			gui.DisplayOrder = 100
			local back = globals.Instance.new("Frame")
			back.Size = UDim2.fromScale(1, 1)
			Theme.bind(back, { BackgroundColor3 = "bg" })
			back.Parent = gui
			local area = globals.Instance.new("Frame")
			area.BackgroundTransparency = 1
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(screen.area.X, screen.area.Y)
			area.Parent = back
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = 1,
				state = copy(Rules.view(s.state, 1)),
				act = function(action)
					table.insert(s.sent, action)
				end,
				now = function()
					return 1
				end,
			})
			s.view.setTurn(true)
		end)
		world:advance(0.3)
		t.eq(Theme.name, theme)

		function s.find(name)
			return client:find(function(x)
				return x:IsDescendantOf(s.area) and x.Name == name
			end)
		end
		function s.all(pattern)
			return client:findAll(function(x)
				return x:IsDescendantOf(s.area) and string.match(x.Name, pattern) ~= nil
			end)
		end
		function s.pictureOf(instance)
			local label = if instance.ClassName == "ImageLabel"
				then instance
				else instance:FindFirstChildWhichIsA("ImageLabel")
			return label and label.Image or ""
		end
		return s
	end

	-- A Sea Battle under way: their patrol boat sunk, one more hit, a few misses each.
	local function fight(state, Rules)
		local Rng = { n = 0 }
		function Rng.integer(_, low, high)
			Rng.n += 7
			return low + Rng.n % (high - low + 1)
		end
		local fleet = {
			{ c = 1, v = false },
			{ c = 7, v = true },
			{ c = 25, v = true },
			{ c = 36, v = false },
			{ c = 47, v = true },
		}
		state.phase, state.turn = "fire", 1
		state.ships = { table.clone(fleet), table.clone(fleet) }
		state.ready = { true, true }
		for _, cell in Rules.cells(36, false, 2) do
			state.shots[1][cell] = 2
		end
		state.shots[1][1] = 2
		state.shots[1][64] = 1
		state.shots[2][1] = 1
		state.shots[2][7] = 2
		state.sunk[2] = { { i = 4, c = 36, v = false } }
		for _, cell in { 27, 28, 29, 30, 35, 38, 43, 44, 45, 46 } do
			state.shots[1][cell] = 3
		end
	end

	local function centre(instance)
		return instance.AbsolutePosition + instance.AbsoluteSize / 2
	end

	local CASES = {
		{ "phone", PHONE, "dark" },
		{ "phone", PHONE, "light" },
		{ "pc", PC, "dark" },
		{ "pc", PC, "light" },
	}

	for _, case in CASES do
		local label, screen, theme = case[1], case[2], case[3]
		for _, pictures in { true, false } do
			local tag = `{label}_{theme}_{if pictures then "pictures" else "frames"}`

			t.test("cup pong " .. tag, function()
				local s = stage(screen, "CupPong", pictures, theme)
				t.eq(#s.all("^Cup%d_%d+$"), 20)
				t.eq(s.find("Cup1_1"):FindFirstChildWhichIsA("ImageLabel") ~= nil, pictures)
				t.eq(s.find("Ball").ClassName, if pictures then "ImageLabel" else "Frame")
				s.client:shot("real_cup_" .. tag)
			end)

			t.test("pool " .. tag, function()
				local s = stage(screen, "Pool", pictures, theme)
				t.eq(s.find("Table") ~= nil, pictures)
				for i = 0, 15 do
					local ball = s.find("Ball" .. i)
					t.ok(ball, "ball " .. i)
					t.eq(s.pictureOf(ball) ~= "", pictures)
				end
				s.client:shot("real_pool_" .. tag)
			end)

			t.test("sea battle " .. tag, function()
				local s = stage(screen, "SeaBattle", pictures, theme, fight)
				local mine, theirs = s.find("MySea"), s.find("TheirSea")
				local hull = mine:FindFirstChild("Ship1")
				t.eq(hull.Art.ClassName, if pictures then "ImageLabel" else "Frame")
				t.eq(s.pictureOf(hull.Art) ~= "", pictures)
				-- a turned boat still covers exactly its squares
				local pitch = mine.AbsoluteSize.X / 8
				for i, length in s.Rules.FLEET do
					local ship, at = s.state.ships[1][i], mine:FindFirstChild("Ship" .. i)
					local low = at.AbsolutePosition - mine.AbsolutePosition
					t.near(low.X, (ship.c - 1) % 8 * pitch, 1.5)
					t.near(low.Y, (ship.c - 1) // 8 * pitch, 1.5)
					t.near(at.AbsoluteSize.X, (if ship.v then 1 else length) * pitch, 1.5)
					t.near(at.AbsoluteSize.Y, (if ship.v then length else 1) * pitch, 1.5)
					t.eq(at.Art.Rotation, if ship.v then 90 else 0)
					t.near(at.Art.Size.X.Scale, if ship.v then length else 1)
				end
				-- only the sunk enemy boat exists; the others are not on this client at all
				t.eq(s.state.sunk ~= nil, true)
				local seen = {}
				for _, x in theirs:GetDescendants() do
					if x.Name:match("^Ship%d") then
						table.insert(seen, x.Name)
					elseif x.ClassName == "ImageLabel" and x.Image:find("play%-sea") then
						local y, wide = x.ImageRectOffset.Y, x.ImageRectSize.X
						t.ok(
							y >= 768 or wide >= 240 and x.Parent.Name == "Ship4",
							"a hidden boat: " .. x.Name
						)
					end
				end
				t.eq(seen, { "Ship4" })
				t.ok(theirs:FindFirstChild("Hit" .. s.hit), "no burst on the hit square")
				t.ok(mine:FindFirstChild("Miss1") or mine:FindFirstChild("Smoke1"))
				s.client:shot("real_sea_" .. tag)
				-- the same instances stay through a redraw
				local kept, burst = theirs.Ship4, theirs:FindFirstChild("Hit" .. s.hit)
				s.client:run(function()
					s.view.update(copy(s.Rules.view(s.state, 1)), { { kind = "resync" } })
				end)
				s.world:advance(0.5)
				t.eq(theirs.Ship4, kept)
				t.eq(theirs:FindFirstChild("Hit" .. s.hit), burst)
			end)

			t.test("sea battle placing " .. tag, function()
				local s = stage(screen, "SeaBattle", pictures, theme)
				t.eq(#s.all("^Ship%d$"), 5)
				t.ok(#s.all("^Blocked%d+$") > 0)
				s.client:shot("real_sea_place_" .. tag)
			end)

			t.test("penalty " .. tag, function()
				local s = stage(screen, "PenaltyShootout", pictures, theme)
				for _, name in { "Ball", "Keeper", "Goal" } do
					local piece = s.find(name)
					t.eq(piece:FindFirstChildWhichIsA("ImageLabel") ~= nil, pictures, name)
				end
				s.client:shot("real_penalty_" .. tag)
			end)

			t.test("map " .. tag, function()
				local s = stage(screen, "MapPin", pictures, theme)
				t.eq(s.find("Land") ~= nil, pictures)
				t.eq(s.find("LandBars") ~= nil, not pictures)
				s.client:shot("real_map_" .. tag)
			end)

			t.test("darts " .. tag, function()
				local s = stage(screen, "Darts", pictures, theme)
				t.eq(s.pictureOf(s.find("Held")) ~= "", pictures)
				t.eq(s.find("Dartboard"):FindFirstChild("Art") ~= nil, pictures)
				s.client:shot("real_darts_" .. tag)
			end)

			t.test("tanks " .. tag, function()
				local s = stage(screen, "TankDuel", pictures, theme)
				t.eq(s.find("Sky") ~= nil, pictures)
				t.eq(s.find("Tank1"):FindFirstChild("Art") ~= nil, pictures)
				s.client:shot("real_tanks_" .. tag)
			end)

			t.test("bowling " .. tag, function()
				local s = stage(screen, "Bowling", pictures, theme)
				t.eq(s.find("Lane"):FindFirstChild("Art") ~= nil, pictures)
				t.eq(s.find("Pin1"):FindFirstChild("Up"):IsA("ImageLabel"), pictures)
				s.client:shot("real_bowling_" .. tag)
			end)

			t.test("golf " .. tag, function()
				local s = stage(screen, "MiniGolf", pictures, theme)
				t.eq(s.find("Turf") ~= nil, pictures)
				t.eq(s.find("Border") ~= nil, pictures)
				t.eq(s.pictureOf(s.find("Body")) ~= "", pictures)
				s.client:shot("real_golf_" .. tag)
			end)
		end
	end

	t.test("cups keep their frames through a rerack, and no hidden cup returns", function()
		local s = stage(PHONE, "CupPong", true, "dark")
		local before = s.find("Cup2_1")
		local state = copy(s.Rules.view(s.state, 1))
		local cups = state.racks[2]
		for i = 7, 10 do
			cups[i].up = false
		end
		s.client:run(function()
			s.view.update(state, {})
		end)
		s.world:advance(0.1)
		t.eq(#s.all("^Cup2_"), 6)
		t.ok(s.find("Cup2_1") == before, "a standing cup was drawn again")
		local moved = copy(cups)
		moved[1].x += 1
		local after = copy(state)
		after.racks[2] = copy(moved)
		s.client:run(function()
			s.client.ctx.globals.task.spawn(function()
				s.view.update(after, { { kind = "rerack", rack = 2, cups = moved } })
			end)
		end)
		s.world:advance(0.2)
		t.ok(s.find("Reracking"), "no message")
		t.eq(s.find("Reracking").Text, "Reracking...")
		t.eq(#s.all("^Cup2_"), 6)
		s.client:shot("real_cup_reracking")
		s.world:advance(1.2)
		t.ok(not s.find("Reracking"), "message left behind")
		t.eq(#s.all("^Cup2_"), 6)
		t.ok(s.find("Cup2_1") == before)
	end)

	t.test("a ball drops in behind the front of the cup", function()
		local s = stage(PHONE, "CupPong", true, "dark")
		local Physics = s.client:require(
			s.client.ctx.globals.game:GetService("ReplicatedStorage").Shared.Games.CupPong.Physics
		)
		-- the middle of the near row of their rack, by trying flicks
		local action
		for power = 0, 100 do
			local flight = Physics.simulate(0, power / 100, s.state.racks[2])
			if flight.hit > 0 then
				action = { x = 0, y = power / 100 }
				break
			end
		end
		t.ok(action, "no straight flick scores")
		local state = copy(s.Rules.view(s.state, 1))
		s.client:run(function()
			s.client.ctx.globals.task.spawn(function()
				s.view.update(state, { { kind = "throw", seat = 2, ball = 1, x = action.x, y = action.y } })
			end)
		end)
		local seen = false
		for _ = 1, 240 do
			s.world:advance(1 / 60)
			local lip = s.find("Lip")
			if lip and not seen then
				seen = true
				local ball = s.find("Ball")
				t.ok(ball.ZIndex < lip.ZIndex, "ball over the front of the cup")
				s.client:shot("real_cup_sinking")
			end
		end
		t.ok(seen, "never saw the ball go in")
		t.ok(not s.find("Lip"), "front left behind")
	end)

	-- Taps a ball and checks the guide runs to it, then pulls and lets go.
	local function aimsTrue(s, turned)
		local cue, target = s.find("Ball0"), s.find("Ball1")
		s.client:tap(s.find("Felt"), centre(target))
		s.client:drag({ centre(target), centre(target) }, 0.1)
		s.world:advance(0.1)
		local ghost = s.find("Ghost")
		local to, along = centre(target) - centre(cue), centre(ghost) - centre(cue)
		t.near(to.Unit.X, along.Unit.X, 0.03)
		t.near(to.Unit.Y, along.Unit.Y, 0.03)
		t.eq(math.abs(to.X) > math.abs(to.Y), turned)
		s.client:shot("real_pool_aim_" .. (if turned then "turned" else "upright"))
		local knob = s.find("Knob")
		s.client:drag({ centre(knob), centre(knob) + Vector2.new(0, 120) }, 0.4)
		s.world:advance(0.1)
		local shot = s.sent[#s.sent]
		t.ok(shot, "no shot sent")
		-- the numbers sent point from the cue ball to that ball on the table
		local balls = s.state.balls
		local dx, dy = balls[2].x - balls[1].x, balls[2].y - balls[1].y
		local length = math.sqrt(dx * dx + dy * dy)
		t.near(shot.x, dx / length, 0.03)
		t.near(shot.y, dy / length, 0.03)
	end

	local function offCentre(state)
		state.balls[2].x, state.balls[2].y = 30, 70
		for i = 3, 16 do
			state.balls[i].x = 8 + ((i - 3) % 7) * 14
			state.balls[i].y = if i < 10 then 16 else 30
		end
	end

	t.test("pool upright aims where the screen says", function()
		aimsTrue(stage(PHONE, "Pool", true, "dark", offCentre), false)
	end)

	t.test("pool turned sideways on a wide screen aims where the screen says", function()
		local s = stage(WIDE, "Pool", true, "dark", offCentre)
		local board = s.find("Board")
		t.ok(board.AbsoluteSize.X > board.AbsoluteSize.Y, "not turned")
		aimsTrue(s, true)
	end)

	t.test("golf courses of every shape", function()
		local Holes
		do
			local s = stage(PHONE, "MiniGolf", true, "dark")
			Holes = s.client:require(
				s.client.ctx.globals.game:GetService("ReplicatedStorage").Shared.Games.MiniGolf.Holes
			)
		end
		for id = 1, 16 do
			local hole = Holes.get(id, false)
			local s = stage(PHONE, "MiniGolf", true, "dark", function(state, Rules)
				state.course = { { id = id, mirror = false } }
				local tee = Rules.hole(state, 1).tee
				state.ball = { { x = tee.x, y = tee.y }, { x = tee.x, y = tee.y } }
			end)
			t.eq(#s.all("^Turf$"), 1)
			s.client:shot("real_hole_" .. string.gsub(hole.name, " ", ""))
		end
	end)
end
