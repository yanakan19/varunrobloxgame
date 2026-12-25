return function(t)
	local function two()
		local world = t.World.new({ files = {} })
		return world, world:startServer("a"), world:startServer("b")
	end

	t.test("datastores are shared, serialisable-checked and failable", function()
		local world, a, b = two()
		a:run(function()
			local ds = game:GetService("DataStoreService"):GetDataStore("d")
			ds:SetAsync("k", { n = 1, list = { 1, 2 } })
			t.throws(function()
				ds:SetAsync("k", { [2] = 1 })
			end)
			t.throws(function()
				ds:SetAsync("k", { v = Vector2.zero })
			end, "Vector2")
		end)
		b:run(function()
			local DSS = game:GetService("DataStoreService")
			local ds = DSS:GetDataStore("d")
			local v, info = ds:UpdateAsync("k", function(old)
				old.n += 1
				return old
			end)
			t.eq(v.n, 2)
			t.ok(info.Version)
			t.eq(ds:GetAsync("k").list, { 1, 2 })
			t.ok(ds:UpdateAsync("k", function()
				return nil
			end) == nil)
			local o = DSS:GetOrderedDataStore("o")
			o:SetAsync("x", 5)
			o:SetAsync("y", 9)
			t.eq(o:GetSortedAsync(false, 10):GetCurrentPage()[1], { key = "y", value = 9 })
			t.eq(ds:RemoveAsync("k").n, 2)
			t.eq(ds:GetAsync("k"), nil)
		end)
		world.dataStoreFailure = function(op)
			return op == "GetAsync" and "503: down"
		end
		a:run(function()
			t.throws(function()
				game:GetService("DataStoreService"):GetDataStore("d"):GetAsync("k")
			end, "503")
		end)
	end)

	t.test("memory stores: sorted map, hash map, queue, expiry", function()
		local world, a, b = two()
		a:run(function()
			local MS = game:GetService("MemoryStoreService")
			local sm = MS:GetSortedMap("s")
			sm:SetAsync("late", { id = 1 }, 100, 20)
			sm:SetAsync("early", { id = 2 }, 100, 10)
			sm:SetAsync("gone", 1, 5, 1)
			MS:GetHashMap("h"):SetAsync("k", "v", 5)
			local q = MS:GetQueue("q")
			q:AddAsync("first", 100)
			q:AddAsync("urgent", 100, 5)
		end)
		world:advance(10)
		b:run(function()
			local MS = game:GetService("MemoryStoreService")
			local sm = MS:GetSortedMap("s")
			local r = sm:GetRangeAsync(Enum.SortDirection.Ascending, 10)
			t.eq({ r[1].key, r[2].key, r[3] }, { "early", "late" })
			t.eq(sm:GetRangeAsync(Enum.SortDirection.Descending, 1)[1].key, "late")
			t.eq(
				sm:GetRangeAsync(Enum.SortDirection.Ascending, 10, { key = "early", sortKey = 10 })[1].key,
				"late"
			)
			t.eq(
				sm:UpdateAsync("late", function(v, s)
					v.id = 7
					return v, s
				end, 100).id,
				7
			)
			sm:RemoveAsync("late")
			t.eq(sm:GetAsync("late"), nil)
			t.eq(MS:GetHashMap("h"):GetAsync("k"), nil)
			local h = MS:GetHashMap("h")
			h:SetAsync("x", 1, 60)
			t.eq(h:ListItemsAsync(10):GetCurrentPage(), { { key = "x", value = 1 } })
			local q = MS:GetQueue("q")
			local items, id = q:ReadAsync(10, false, 0)
			t.eq(items, { "urgent", "first" })
			q:RemoveAsync(id)
			t.eq(q:ReadAsync(1, false, 1), {})
		end)
	end)

	t.test("messaging crosses servers with a 1kB limit", function()
		local world, a, b = two()
		local got
		b:run(function()
			game:GetService("MessagingService"):SubscribeAsync("t", function(m)
				got = m.Data
			end)
		end)
		a:run(function()
			local MS = game:GetService("MessagingService")
			MS:PublishAsync("t", { hi = 1 })
			t.throws(function()
				MS:PublishAsync("t", string.rep("x", 2000))
			end, "1kB")
		end)
		world:advance(0.3)
		t.eq(got, { hi = 1 })
	end)

	t.test("teleports: reserved, by instance id, failures", function()
		local world, a, b = two()
		local client = a:join({ UserId = 1, Name = "Alice" })
		local code = a:run(function()
			local TS = game:GetService("TeleportService")
			local c = TS:ReserveServerAsync(game.PlaceId)
			local o = Instance.new("TeleportOptions")
			o.ReservedServerAccessCode = c
			o:SetTeleportData({ match = 3 })
			TS:TeleportAsync(game.PlaceId, game:GetService("Players"):GetPlayers(), o)
			return c
		end)
		world:advance(2.5)
		t.ok(client.server.jobId ~= "a")
		t.ok(client.server.game.PrivateServerId ~= "")
		t.eq(client.player:GetJoinData().TeleportData, { match = 3 })
		t.eq(
			client:run(function()
				return game:GetService("TeleportService"):GetLocalPlayerTeleportData()
			end),
			{ match = 3 }
		)
		t.eq(#a.Players:GetPlayers(), 0)

		local function to(server, instanceId)
			server:run(function()
				local o = Instance.new("TeleportOptions")
				o.ServerInstanceId = instanceId
				game:GetService("TeleportService")
					:TeleportAsync(game.PlaceId, game:GetService("Players"):GetPlayers(), o)
			end)
		end
		to(client.server, "b")
		world:advance(2.5)
		t.eq(client.server.jobId, "b")
		local failed
		b.TeleportService.TeleportInitFailed:Connect(function(_, result)
			failed = result.Name
		end)
		to(b, "missing")
		world:advance(2.5)
		t.eq(failed, "GameEnded")
		t.eq(client.server.jobId, "b")
		world.teleportHook = function()
			return "injected failure"
		end
		t.throws(function()
			to(b, "a")
		end, "injected failure")
	end)

	t.test("http, text", function()
		local _, a = two()
		a:run(function()
			local H = game:GetService("HttpService")
			local s = H:JSONEncode({ a = { 1, 2 }, b = 'x\n"', c = true })
			t.eq(H:JSONDecode(s), { a = { 1, 2 }, b = 'x\n"', c = true })
			t.ok(H:GenerateGUID(false) ~= H:GenerateGUID(false))
			t.eq(#H:GenerateGUID(false), 36)
			local f = game:GetService("TextService"):FilterStringAsync("hello", 1)
			t.eq(f:GetNonChatStringForBroadcastAsync(), "hello")
			t.ok(
				game:GetService("TextService")
					:GetTextSize("hello", 20, Enum.Font.Gotham, Vector2.new(1000, 20)).X > 30
			)
		end)
	end)

	t.test("ProfileStore: session, save, reload on a second server", function()
		if not t.extra.ProfileStore then
			print("  (skipped: ProfileStore.luau not available)")
			return
		end
		local world = t.World.new({ files = { ["server/ProfileStore.luau"] = t.extra.ProfileStore } })
		local a = world:startServer("a")
		local b = world:startServer("b")
		local function load(server)
			return server:run(function()
				local PS = require(game:GetService("ServerScriptService").Server.ProfileStore)
				local store = PS.New("Players", { wins = 0, history = {} })
				local profile = store:StartSessionAsync("u1")
				assert(profile, "no session")
				return profile
			end)
		end
		local p1 = load(a)
		t.eq(p1.Data.wins, 0)
		p1.Data.wins = 3
		table.insert(p1.Data.history, "w")
		p1:EndSession()
		world:advance(2)
		t.ok(not p1:IsActive())
		local p2 = load(b)
		t.eq(p2.Data.wins, 3)
		t.eq(p2.Data.history, { "w" })
		-- session hand-over while still active, then shutdown saves
		p2.Data.wins = 4
		local p3 = load(a)
		t.eq(p3.Data.wins, 4)
		t.ok(not p2:IsActive())
		p3.Data.wins = 5
		a:shutdown()
		t.eq(load(world:startServer("c")).Data.wins, 5)
	end)
end
