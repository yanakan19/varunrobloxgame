-- Mounts the Stack Up view on its own and drops blocks with real presses
-- against the real Rules.

local PHONE = { name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) }
local PC = { name = "pc", viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

return function(t)
	local function stage(screen, options, theme)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(4) -- the app applies the saved theme once it has loaded

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.StackUp.Rules)
		local View = client:require(scripts.Games.StackUpView)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, sent = 0 }
		s.state = Rules.new(41, 1, options)
		local started, queue, busy = 0, {}, false
		local function now()
			return world:now() - started
		end
		s.now = now
		local function push(events)
			table.insert(queue, { state = Rules.view(s.state, 1), events = events })
			globals.task.delay(0.05, function()
				if busy then
					return
				end
				busy = true
				while queue[1] do
					local item = table.remove(queue, 1)
					s.view.update(item.state, item.events)
				end
				busy = false
			end)
		end

		client:run(function()
			local gui = globals.Instance.new("ScreenGui")
			gui.Name = "Stage"
			gui.DisplayOrder = 100
			local back = globals.Instance.new("TextButton")
			back.Text = ""
			back.AutoButtonColor = false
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
			started = world:now()
			s.view = View.mount({
				parent = area,
				seat = 1,
				state = Rules.view(s.state, 1),
				act = function(action)
					t.ok(Rules.validate(s.state, 1, action, now()), "the view sent an illegal drop")
					s.sent += 1
					push(Rules.apply(s.state, 1, action, now()))
				end,
				now = now,
			})
			s.view.setTurn(true)
		end)
		client:run(function()
			Theme.set(theme)
		end)
		world:advance(0.4)
		t.eq(Theme.name, theme)

		function s.find(name)
			return client:find(function(x)
				return x.Name == name and x:IsDescendantOf(s.area)
			end)
		end
		function s.named(name)
			local found = {}
			for _, x in s.find("Scene"):GetChildren() do
				if x.Name == name then
					table.insert(found, x)
				end
			end
			return found
		end
		-- wait for the block to be `off` rules units from square
		local function aim(seat, off)
			local tower = s.state.towers[seat]
			local speed = Rules.speed(tower.count)
			local at = tower.from + (Rules.REACH + off) / speed
			while at < now() + 0.25 do
				at += 2 * Rules.REACH / speed
			end
			return at
		end
		function s.drop(off)
			local at = aim(1, off)
			world:advance(at - now())
			local zone = s.find("DropZone")
			client:tap(zone)
			world:advance(0.2)
		end
		function s.them(off)
			local at = aim(2, off)
			world:advance(at - now())
			t.ok(Rules.validate(s.state, 2, { at = at }, now()))
			push(Rules.apply(s.state, 2, { at = at }, now()))
			world:advance(0.1)
		end
		function s.shot(name)
			client:shot(`stackup_{screen.name}_{theme}_{name}`)
		end
		return s
	end

	for _, screen in { PHONE, PC } do
		for _, theme in { "light", "dark" } do
			t.test(`a tower from start to fall ({screen.name}, {theme})`, function()
				local s = stage(screen, nil, theme)
				s.shot("start")
				for i = 1, 30 do
					s.drop(if i <= 9 then ({ 9, -8, 0, 7, 12, -6, 0, 8, -9 })[i] else 0)
					if i % 3 == 0 and i <= 21 then
						s.them(if i % 2 == 0 then 8 else -10)
					end
					if i == 10 then
						s.world:advance(0.8)
						s.shot("ten")
						s.world:advance((s.state.towers[1].from + 0.35) - s.now())
						s.shot("sliding")
					end
				end
				t.eq(s.state.towers[1].count, 30)
				t.eq(s.find("Height").Text, "30")
				t.ok(#s.named("Block") <= 25, "old blocks are recycled")
				s.world:advance(0.8)
				s.shot("thirty")
				s.drop(0)
				s.shot("perfect")
				s.drop(34)
				s.shot("slice")
				t.eq(#s.named("Offcut"), 1)
				s.drop(-112)
				t.ok(s.state.towers[1].out)
				s.world:advance(2)
				t.eq(#s.named("Offcut"), 0)
				t.eq(#s.named("Block"), 33, "the whole tower is shown")
				t.ok(s.client:findText("You are out"))
				s.shot("out")
				for _ = 1, 30 do
					if s.Rules.result(s.state) then
						break
					end
					s.them(0)
				end
				t.eq(s.Rules.result(s.state).winner, 2)
				s.world:advance(2)
				s.shot("lost")
			end)
		end
	end

	t.test("practice hides the rival, and Space drops", function()
		local s = stage(PC, { solo = true }, "dark")
		t.ok(not s.find("Rival"))
		s.world:advance(s.Rules.REACH / s.Rules.speed(0) + 2 * s.Rules.REACH / s.Rules.speed(0) - s.now())
		s.client:key(s.client.ctx.globals.Enum.KeyCode.Space)
		s.world:advance(0.3)
		t.eq(s.sent, 1)
		t.eq(s.state.towers[1].count, 1)
		s.drop(115)
		s.world:advance(2)
		t.ok(s.client:findText("Tower finished"))
		s.shot("solo")
	end)

	t.test("a refused drop is put right", function()
		local s = stage(PHONE, nil, "dark")
		s.drop(10)
		s.client:run(function()
			s.view.update(s.Rules.view(s.Rules.new(41, 1), 1), { { kind = "resync" } })
		end)
		t.eq(s.find("Height").Text, "0")
	end)
end
