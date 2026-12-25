return function(t)
	local function boot(opts)
		local world = t.World.new(opts)
		local server = world:startServer("s1")
		local client = server:join({ UserId = 1, Name = "Alice", DisplayName = "Al" })
		world:advance(0.5)
		return world, server, client
	end

	t.test("modules: rojo mapping, string and instance requires, export type, caching", function()
		local world, server, client = boot()
		local RS = server.game.ReplicatedStorage
		t.eq(RS.Shared.ClassName, "Folder")
		t.eq(RS.Shared.Lib.ClassName, "ModuleScript")
		t.eq(RS.Shared.Lib.Util.ClassName, "ModuleScript")
		t.eq(server.game.ServerScriptService.Server.ClassName, "Script")
		t.eq(client.player.PlayerScripts.Client.ClassName, "LocalScript")
		t.eq(client.game.StarterPlayer.StarterPlayerScripts.Client.Ui.Board.ClassName, "ModuleScript")
		t.eq(server:require("ReplicatedStorage.Shared.Relative"), 42)
		local lib = server:require("ReplicatedStorage.Shared.Lib")
		t.eq(lib, server:require(RS.Shared.Lib))
		t.ok(lib ~= client:require("ReplicatedStorage.Shared.Lib"), "each context has its own cache")
	end)

	t.test("require: cycles and module errors carry file and line", function()
		local world = t.World.new({
			files = {
				["shared/A.luau"] = 'return require("./B")',
				["shared/B.luau"] = 'return require("./A")',
				["shared/Bad.luau"] = "local x = 1\nerror('kaboom')",
				["shared/Slow.luau"] = "task.wait(1)\nreturn 5",
			},
		})
		local server = world:startServer()
		t.throws(function()
			server:require("ReplicatedStorage.Shared.A")
		end, "Cyclic require")
		t.throws(function()
			server:require("ReplicatedStorage.Shared.Bad")
		end, "shared/Bad.luau:2: kaboom")
		t.eq(server:require("ReplicatedStorage.Shared.Slow"), 5)
	end)

	t.test("errors in any thread are collected with context and traceback", function()
		local world = t.World.new({
			files = {
				["server/init.server.luau"] = "task.delay(1, function()\n\tlocal x = nil\n\tprint(x.y)\nend)",
			},
		})
		world:startServer("s9")
		world:advance(2)
		t.eq(#world.errors, 1)
		t.eq(world.errors[1].context, "server s9")
		t.ok(world.errors[1].traceback:find("init.server.luau:3", 1, true))
		world:expectErrors()
	end)

	t.test("virtual clock and task library", function()
		local world = t.World.new()
		local server = world:startServer()
		local log = {}
		server:run(function()
			local c0, t0 = os.clock(), os.time()
			local cancelled = task.delay(0.5, function()
				table.insert(log, "never")
			end)
			task.cancel(cancelled)
			task.defer(table.insert, log, "deferred")
			task.spawn(table.insert, log, "spawned")
			local dt = task.wait(2)
			t.near(dt, 2, 0.02)
			t.near(os.clock() - c0, 2, 0.02)
			t.ok(os.time() - t0 >= 1)
			t.near(workspace:GetServerTimeNow(), tick(), 1e-6)
			t.near(DateTime.now().UnixTimestampMillis / 1000, tick(), 0.01)
		end)
		t.eq(log, { "spawned", "deferred" })
		world:advance(600, { dt = 1 })
		t.near(world:now(), 602, 0.1)
	end)

	t.test("datatypes", function()
		local world = t.World.new()
		local server = world:startServer()
		server:run(function()
			t.eq(typeof(UDim2.fromScale(1, 0) + UDim2.fromOffset(2, 3)), "UDim2")
			t.eq((UDim2.fromScale(1, 0) + UDim2.fromOffset(2, 3)).X.Offset, 2)
			t.eq(UDim2.new():Lerp(UDim2.fromOffset(10, 10), 0.5), UDim2.fromOffset(5, 5))
			t.eq(Color3.fromHex("#ff8000"):ToHex(), "FF8000")
			t.eq(Color3.fromHSV(0, 1, 1), Color3.new(1, 0, 0))
			t.eq((Vector2.new(3, 4)).Magnitude, 5)
			t.eq(typeof(Enum.Font.Gotham), "EnumItem")
			t.eq(Enum.Font.Gotham.Name, "Gotham")
			t.eq(Enum.Font.Gotham.EnumType, Enum.Font)
			t.eq(type(Vector2.zero), "userdata")
			t.throws(function()
				return Enum.Font.Comic
			end, "not a valid member")
			t.throws(function()
				return Enum.Nope
			end, "not a valid member")
			local a, b = Random.new(5), Random.new(5)
			for _ = 1, 20 do
				local n = a:NextInteger(1, 6)
				t.eq(n, b:NextInteger(1, 6))
				t.ok(n >= 1 and n <= 6)
			end
			t.eq(#ColorSequence.new(Color3.new(), Color3.new(1, 1, 1)).Keypoints, 2)
			t.eq(Font.fromEnum(Enum.Font.GothamBold).Weight, Enum.FontWeight.Bold)
			t.eq(TweenInfo.new(2).EasingStyle, Enum.EasingStyle.Quad)
		end)
	end)

	t.test("instances: validation, hierarchy, events", function()
		local world = t.World.new()
		local server = world:startServer()
		server:run(function()
			t.throws(function()
				Instance.new("Nope")
			end, "Unable to create")
			local f = Instance.new("Frame")
			t.eq(typeof(f), "Instance")
			t.eq(f.BackgroundTransparency, 0)
			t.eq(f.BorderSizePixel, 1)
			t.eq(f.Visible, true)
			t.eq(f.AnchorPoint, Vector2.zero)
			t.eq(Instance.new("TextButton").AutoButtonColor, true)
			t.ok(f:IsA("GuiObject") and f:IsA("Instance") and not f:IsA("GuiButton"))
			t.throws(function()
				return f.Text
			end, "is not a valid member of Frame")
			t.throws(function()
				f.Colour = 1
			end, "is not a valid member")
			t.throws(function()
				f.Size = Vector2.new()
			end, "UDim2 expected")
			t.throws(function()
				f.AbsoluteSize = Vector2.new()
			end, "read only")
			local seen = {}
			local folder = Instance.new("Folder")
			folder.ChildAdded:Connect(function(c)
				table.insert(seen, "added " .. c.Name)
			end)
			folder.DescendantAdded:Connect(function(c)
				table.insert(seen, "desc " .. c.Name)
			end)
			f:GetPropertyChangedSignal("ZIndex"):Connect(function()
				table.insert(seen, "z " .. f.ZIndex)
			end)
			f.Name = "Box"
			f.Parent = folder
			f.ZIndex = 3
			t.eq(seen, { "added Box", "desc Box", "z 3" })
			t.eq(folder.Box, f)
			t.eq(folder:FindFirstChildOfClass("Frame"), f)
			local inner = Instance.new("TextLabel", f)
			t.eq(folder:FindFirstChild("TextLabel", true), inner)
			t.eq(inner:FindFirstAncestorOfClass("Folder"), folder)
			t.ok(inner:IsDescendantOf(folder))
			f:SetAttribute("n", 4)
			local copy = f:Clone()
			t.eq(copy:GetAttribute("n"), 4)
			t.eq(#copy:GetDescendants(), 1)
			local CS = game:GetService("CollectionService")
			folder.Parent = workspace
			CS:AddTag(f, "x")
			t.eq(CS:GetTagged("x"), { f })
			task.delay(0.2, function()
				local late = Instance.new("Folder")
				late.Name = "Late"
				late.Parent = folder
			end)
			t.eq(folder:WaitForChild("Late").Name, "Late")
			t.eq(folder:WaitForChild("Never", 0.5), nil)
			f:Destroy()
			t.eq(f.Parent, nil)
			t.throws(function()
				f.Parent = folder
			end, "locked")
		end)
	end)

	t.test("remotes: latency, yielding functions, replication, queueing", function()
		local world, server, client = boot({ latency = 0.2 })
		local remotes = client.game.ReplicatedStorage.Remotes
		t.eq(client.player:GetAttribute("Joined"), true)
		t.eq(client.player.DisplayName, "Al")
		local got
		remotes.Ping.OnClientEvent:Connect(function(v)
			got = v
		end)
		remotes.Ping:FireServer(4)
		world:advance(0.35)
		t.eq(got, nil, "needs two latencies")
		world:advance(0.15)
		t.eq(got, 8)
		client:run(function()
			local sum, name = remotes.Ask:InvokeServer(2, 3)
			t.eq(sum, 5)
			t.eq(name, "Alice")
		end)
		-- queued until a listener appears
		local r = server:run(function()
			local e = Instance.new("RemoteEvent")
			e.Name = "Late"
			e.Parent = game:GetService("ReplicatedStorage").Shared
			e:FireAllClients("hello", nil, 3)
			return e
		end)
		world:advance(1)
		local args
		client.game.ReplicatedStorage.Shared.Late.OnClientEvent:Connect(function(...)
			args = table.pack(...)
		end)
		world:advance(0.1)
		t.eq(args.n, 3)
		t.eq(args[3], 3)
		r.Name = "Renamed"
		world:advance(0.5)
		t.ok(client.game.ReplicatedStorage.Shared:FindFirstChild("Renamed"))
		r:Destroy()
		world:advance(0.5)
		t.eq(client.game.ReplicatedStorage.Shared:FindFirstChild("Renamed"), nil)
	end)

	t.test("remotes: serialisation rules", function()
		local world, server, client = boot()
		local ping = client.game.ReplicatedStorage.Remotes.Ping
		local bad = {
			function() end,
			{ 1, 2, x = 3 },
			{ [1] = 1, [3] = 3 },
			{ [true] = 1 },
			{ [1.5] = 1 },
		}
		for _, v in bad do
			t.throws(function()
				ping:FireServer(v)
			end)
		end
		local got
		local remote = server.game.ReplicatedStorage.Remotes.Ping
		local e = server:run(function()
			local x = Instance.new("RemoteEvent", game:GetService("ReplicatedStorage"))
			x.Name = "Echo"
			x.OnServerEvent:Connect(function(_, v)
				got = v
			end)
			return x
		end)
		world:advance(0.2)
		local sent = setmetatable(
			{ a = { Vector2.new(1, 2), Enum.Font.Code }, p = client.player },
			{ __index = { z = 1 } }
		)
		client.game.ReplicatedStorage.Echo:FireServer(sent)
		sent.a[1] = 0
		world:advance(0.2)
		t.eq(got.a[1], Vector2.new(1, 2))
		t.eq(getmetatable(got), nil)
		t.eq(got.p, server.Players.Alice)
		-- an uncaught one is a world error
		client:run(function()
			task.spawn(function()
				ping:FireServer({ f = print })
			end)
		end)
		t.eq(#world.errors, 1)
		world:expectErrors()
	end)

	t.test("players: join, leave, friends, invites, shutdown", function()
		local world, server, alice = boot()
		local events = {}
		server.Players.PlayerRemoving:Connect(function(p)
			table.insert(events, "bye " .. p.Name)
		end)
		server.game:BindToClose(function()
			task.wait(1)
			table.insert(events, "closed")
		end)
		local bob = server:join({
			UserId = 2,
			Name = "Bob",
			launchData = "lobby:42",
			viewport = Vector2.new(390, 844),
		})
		world:advance(0.5)
		t.eq(#alice.Players:GetPlayers(), 2)
		t.eq(bob.player:GetJoinData().LaunchData, "lobby:42")
		t.eq(bob.UserInputService.TouchEnabled, true)
		t.eq(alice.UserInputService.KeyboardEnabled, true)
		world:setFriends(1, 2)
		alice:run(function()
			local me = game:GetService("Players").LocalPlayer
			t.eq(me:IsFriendsWithAsync(2), true)
			t.eq(me:GetFriendsOnlineAsync()[1].VisitorId, 2)
			local social = game:GetService("SocialService")
			t.ok(social:CanSendGameInviteAsync(me))
			local o = Instance.new("ExperienceInviteOptions")
			o.InviteUser = 2
			o.LaunchData = "abc"
			social:PromptGameInvite(me, o)
		end)
		t.eq(alice.invitePrompts[1].inviteUser, 2)
		t.eq(alice.invitePrompts[1].launchData, "abc")
		bob:leave()
		world:advance(0.2)
		t.eq(#alice.Players:GetPlayers(), 1)
		server:shutdown()
		t.eq(events, { "bye Bob", "bye Alice", "closed" })
	end)

	t.test("tweens interpolate and complete", function()
		local world, _, client = boot()
		client:run(function()
			local TS = game:GetService("TweenService")
			local f = Instance.new("Frame")
			local tw = TS:Create(f, TweenInfo.new(1, Enum.EasingStyle.Linear), {
				Size = UDim2.fromOffset(100, 50),
				BackgroundTransparency = 1,
				BackgroundColor3 = Color3.new(),
			})
			local state
			tw.Completed:Connect(function(s)
				state = s
			end)
			tw:Play()
			task.wait(0.5)
			t.near(f.Size.X.Offset, 50, 3)
			t.near(f.BackgroundTransparency, 0.5, 0.03)
			task.wait(0.6)
			t.eq(f.Size, UDim2.fromOffset(100, 50))
			t.eq(state, Enum.PlaybackState.Completed)
			t.near(TS:GetValue(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), 0.25, 1e-9)
		end)
	end)

	t.test("performance: 60 virtual seconds, two clients", function()
		local world, server = boot()
		server:join({ UserId = 2 })
		local t0 = os.clock()
		world:advance(60)
		t.ok(os.clock() - t0 < 5, `took {os.clock() - t0}s`)
	end)

	t.test("fixture game end to end with screenshot", function()
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Alice", viewport = Vector2.new(390, 844) })
		world:advance(1)
		client:tap(client:find({ Name = "Cell5" }))
		world:advance(0.3)
		t.eq(client:find({ Name = "Cell5" }).Text, "X")
		t.eq(server.Players.Alice:GetAttribute("Last"), 5)
		t.eq(client.player:GetAttribute("Last"), 5)
		client:shot("smoke_phone")
	end)
end
