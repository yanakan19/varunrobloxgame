-- Mounts the Block Tower view on its own, drags blocks out and taps them down
-- with real presses against the real Rules.

local SMALL = { name = "small", viewport = Vector2.new(320, 568), area = Vector2.new(300, 340) }
local PHONE = { name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 500) }
local PC = { name = "pc", viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

return function(t)
	local function stage(screen, theme, pictures)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(4) -- the app applies the saved theme once it has loaded

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		if pictures then
			client:require(scripts.Ui.Images).sheets["play-blocktower"] =
				"rbxasset://harness/play-blocktower.png"
		end
		local Rules = client:require(shared.Games.BlockTower.Rules)
		local View = client:require(scripts.Games.BlockTowerView)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, sent = {} }
		s.state = Rules.new(2, 1)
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
					s.view.setTurn(Rules.turn(item.state) == 1)
				end
				busy = false
			end)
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
			started = world:now()
			s.view = View.mount({
				parent = area,
				seat = 1,
				state = Rules.view(s.state, 1),
				act = function(action)
					t.ok(Rules.validate(s.state, 1, action, now()), "the view sent an illegal move")
					table.insert(s.sent, action)
					push(Rules.apply(s.state, 1, action, now()))
				end,
				now = now,
			})
			s.view.setTurn(true)
		end)
		world:advance(0.4)

		function s.find(name)
			return client:find(function(x)
				return x.Name == name and x:IsDescendantOf(s.area)
			end)
		end
		function s.text(name)
			return s.find(name).Text
		end
		function s.middle(layer, slot)
			local frame = s.find("Block" .. (layer * 10 + slot))
			return frame.AbsolutePosition + frame.AbsoluteSize / 2
		end
		-- press a block and drag it sideways for `seconds`
		function s.pull(layer, slot, seconds, far)
			local from = s.middle(layer, slot)
			client:drag({ from, from + Vector2.new(far or 110, 0) }, seconds)
			world:advance(0.6)
		end
		function s.drop(off)
			local speed = Rules.speed(s.state.moves)
			local sign = if (s.state.moves + s.state.seed) % 2 == 0 then 1 else -1
			local at = s.state.from + (Rules.REACH + sign * off) / speed
			while at < now() + 0.3 do
				at += 4 * Rules.REACH / speed
			end
			world:advance(at - now())
			client:tap(s.find("Zone"))
			world:advance(0.8)
		end
		-- the other side plays its whole turn
		function s.them(layer, slot)
			local steps = { 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2 }
			world:advance(2)
			push(Rules.apply(s.state, 2, { kind = "pull", layer = layer, slot = slot, steps = steps }, now()))
			world:advance(2)
			push(Rules.apply(s.state, 2, { kind = "drop", at = now() }, now()))
			world:advance(1.2)
		end
		function s.shot(name)
			client:shot(`blocktower_{screen.name}_{theme}_{name}`)
		end
		return s
	end

	for _, case in
		{
			{ SMALL, "light" },
			{ SMALL, "dark" },
			{ PHONE, "light" },
			{ PHONE, "dark", true },
			{ PC, "light", true },
			{ PC, "dark" },
		}
	do
		local screen, theme, pictures = case[1], case[2], case[3]
		t.test(`turns until it falls ({screen.name}, {theme})`, function()
			local s = stage(screen, theme, pictures)
			s.shot("start")
			t.ok(s.client:findText("Drag a block out"))

			s.pull(3, 2, 1.8)
			t.eq(s.sent[1].kind, "pull")
			t.eq(s.Rules.rough and s.state.phase, "place")
			t.ok(s.state.lean < 8, "a gentle drag adds little: " .. s.state.lean)
			s.shot("swinging")
			s.drop(0.02)
			t.eq(s.state.turn, 2)
			t.ok(s.client:findText("Their turn"))
			s.them(5, 1)
			t.eq(s.state.turn, 1)

			-- a quick yank
			local before = s.state.lean
			s.pull(7, 3, 0.15)
			t.ok(s.state.lean - before > 15, "yanked")
			s.drop(0.8)
			t.ok(s.client:findText("Their turn"))
			s.them(2, 2)
			s.shot("later")

			-- half a pull, left where it is
			local from = s.middle(4, 2)
			s.client:drag({ from, from + Vector2.new(50, 0) }, 0.8)
			s.world:advance(0.2)
			t.eq(#s.sent, 4, "not sent until it is right out")
			s.shot("half")
			-- the other end of a layer already short of its middle brings it down
			s.pull(2, 1, 1.6)
			t.eq(s.state.fallen, 1)
			s.world:advance(2.2)
			t.ok(s.client:findText("You brought it down"))
			s.shot("fallen")
		end)
	end

	t.test("the top two layers stay, and a refused move is put right", function()
		local s = stage(PHONE, "dark")
		s.pull(12, 2, 1.5)
		t.eq(#s.sent, 0)
		t.ok(s.client:findText("Not from the top two"))
		s.client:run(function()
			s.view.update(s.Rules.view(s.state, 1), { { kind = "resync" } })
		end)
		s.world:advance(0.5)
		t.ok(s.client:findText("Drag a block out"))
	end)
end
