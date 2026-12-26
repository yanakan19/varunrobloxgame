--!nocheck
-- The Shop: nothing shows without ids, ownership comes only from Roblox, the paid
-- reset happens once and only when saved, and the screens.
local PHONE = Vector2.new(390, 844)
local WIDE = Vector2.new(1440, 810)

return function(t)
	local function boot(opts)
		local world = t.World.new(opts)
		-- Roblox creates a reserved server on the first teleport to a new
		-- ReservedServerId; the harness wants it reserved first, so fake that.
		world.cloud.reserved = setmetatable({}, {
			__index = function(all, id)
				local made = { privateServerId = id, placeId = 1000 }
				rawset(all, id, made)
				return made
			end,
		})
		if not (opts and (opts.pictures or opts.client)) then
			-- No app: these tests speak to the server themselves.
			local files = {}
			for rel, file in world.files do
				if rel:sub(1, 7) ~= "client/" then
					files[rel] = file
				end
			end
			world.files = files
		end
		return world
	end

	local Client = {}
	Client.__index = Client

	-- Listens on whatever server the client is on now (teleports replace it).
	function Client:attach()
		if self.attached ~= self.h.ctx and not self.h.ctx.dead then
			self.attached = self.h.ctx
			local remotes = self.h.ReplicatedStorage:FindFirstChild("Remotes")
			assert(remotes, "no remotes")
			remotes.Push.OnClientEvent:Connect(function(kind, payload)
				table.insert(self.log, { kind = kind, payload = payload })
			end)
		end
		return self.h.ReplicatedStorage:FindFirstChild("Remotes")
	end

	function Client:call(op, payload)
		local remotes = self:attach()
		return self.h:run(function()
			return remotes.Call:InvokeServer(op, payload)
		end)
	end

	function Client:ok(op, payload)
		local reply = self:call(op, payload)
		if not reply.ok then
			error(`{op} failed: {reply.err}`, 2)
		end
		return reply.data
	end

	function Client:act(matchId, action)
		local remotes = self:attach()
		self.h:run(function()
			remotes.Act:FireServer(matchId, action)
		end)
	end

	function Client:all(kind)
		self:attach()
		local found = {}
		for _, item in self.log do
			if item.kind == kind then
				table.insert(found, item.payload)
			end
		end
		return found
	end

	function Client:last(kind)
		local found = self:all(kind)
		return found[#found]
	end

	function Client:room()
		local push = self:last("room")
		return push and push.room
	end

	function Client:clear()
		self:attach()
		table.clear(self.log)
	end

	function Client:toasted(text)
		for _, toast in self:all("toast") do
			if toast.text:find(text, 1, true) then
				return true
			end
		end
		return false
	end

	local function join(server, id, name, info)
		info = info or {}
		info.UserId, info.Name = id, name
		local client = setmetatable({ h = server:join(info), log = {}, id = id }, Client)
		server.world:advance(1.2)
		client:attach()
		client.boot = client:ok("Bootstrap")
		server.world:advance(0.3)
		return client
	end

	-- What a client currently knows about its match.
	local function match(client)
		local start, latest
		for _, item in (client:attach() and client.log) do
			if item.kind == "start" then
				start, latest = item.payload, item.payload
			elseif item.kind == "update" and start and item.payload.matchId == start.matchId then
				latest = item.payload
			end
		end
		return start, latest
	end

	local function pair(world, serverA, serverB)
		local a = join(serverA, 101, "Ann")
		local b = join(serverB or serverA, 202, "Bob")
		return a, b
	end

	local function tap(world, c, name, settle)
		local found = c:find({ Name = name, ClassName = "TextButton" })
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:reveal(found)
		c:tap(found)
		world:advance(settle or 0.8)
	end

	local BASE = 1000 -- ids are BASE + place in the list
	local ID = {
		supporter = 1001,
		midnight = 1002,
		ocean = 1003,
		candy = 1004,
		forest = 1005,
		chess = 1006,
		cups = 1007,
		cloth = 1008,
		cards = 1009,
		discs = 1010,
		stars = 1011,
		messages = 1012,
		reset = 1013,
	}

	local function shared(handle, name)
		return handle:require("ReplicatedStorage.Shared." .. name)
	end

	local function stocked(opts)
		local world = boot(opts)
		world.passes = {}
		local server = world:startServer()
		server:run(shared(server, "Shop").stock, BASE)
		return world, server
	end

	local function system(server, name)
		return server:require("ServerScriptService.Server.Systems." .. name)
	end

	local function data(server, id)
		local out
		server:run(function()
			out = system(server, "Profiles").data(id)
		end)
		return out
	end

	local function receipt(server, userId, purchaseId, productId)
		return server:run(function()
			local service = game:GetService("MarketplaceService")
			return service.ProcessReceipt({
				PlayerId = userId,
				PurchaseId = purchaseId,
				ProductId = productId or ID.reset,
			}).Name
		end)
	end

	t.test("with no ids there is no Shop, and nothing can be used", function()
		local world = boot({ client = true })
		local server = world:startServer()
		local a = join(server, 101, "Ann", { viewport = PHONE })
		t.eq(a.boot.shop.owned, {})
		for _, key in { "ocean", "chess", "messages", "reset" } do
			t.ok(not a:call("ShopUse", { item = key, on = true }).ok, key)
		end
		t.ok(not a:call("Settings", { theme = "ocean" }).ok, "not theirs")
		t.ok(a:call("Settings", { theme = "dark" }).ok)
		t.ok(not a:call("UndoReset", {}).ok)
		t.eq(receipt(server, 101, "p0", 0), "NotProcessedYet")

		local c = server:join({ UserId = 7, Name = "Cy", viewport = PHONE })
		world:advance(3)
		tap(world, c, "Settings")
		t.ok(not c:find({ Name = "ResetAll" }), "no reset row")
		t.ok(not c:find({ Name = "UndoReset" }))
		tap(world, c, "Profile")
		tap(world, c, "Personalise")
		t.ok(c:findText("Your flairs"))
		t.ok(not c:find({ Name = "Shop" }), "no Shop button")
		t.ok(not c:find({ Name = "Flair_supporter" }), "no Supporter flair to wonder about")
		t.ok(not c:findText("Supporter"))
		t.ok(not c:findText("Robux"))
	end)

	t.test("ownership comes from Roblox, and Supporter includes its extras", function()
		local world, server = stocked()
		world.passes[101] = { [ID.supporter] = true }
		world.passes[202] = { [ID.chess] = true }
		local a, b = pair(world, server)
		world:advance(3)
		local shop = a:ok("ShopRefresh", {})
		for _, key in { "supporter", "midnight", "ocean", "candy", "forest", "messages" } do
			t.ok(shop.owned[key], key)
		end
		t.ok(not shop.owned.chess)
		t.ok(a:ok("Profile", { userId = 101 }).flairStatus.supporter.unlocked)
		a:ok("SetFlairs", { flairs = { "supporter" } })
		t.ok(not b:call("SetFlairs", { flairs = { "supporter" } }).ok)
		t.eq(a:ok("ShopUse", { item = "ocean", on = true }).theme, "ocean")
		t.ok(not b:call("ShopUse", { item = "ocean", on = true }).ok)
		t.ok(not b:call("Settings", { theme = "ocean" }).ok)
		t.ok(not a:call("ShopUse", { item = "chess", on = true }).ok)
		t.ok(b:ok("ShopUse", { item = "chess", on = true }).styles.chess)
		-- The whole of the settings, echoed back with the theme in use, is fine.
		local settings = data(server, 101).settings
		a:ok("Settings", settings)

		local room = a:ok("RoomCreate", { gameId = "Chess" })
		a:clear()
		b:clear()
		b:ok("RoomJoin", { code = room.code })
		world:advance(3.5)
		local start = a:last("start")
		for _, player in start.players do
			t.eq(player.styles, if player.userId == 202 then { "chess" } else {})
		end
		t.ok(a:call("React", { emoji = 7 }).ok, "their pack")
		world:advance(2)
		t.ok(not b:call("React", { emoji = 7 }).ok, "not theirs")
		t.ok(b:call("React", { emoji = 6 }).ok)
	end)

	t.test("Roblox being down blocks nothing and takes nothing away", function()
		local world, server = stocked()
		world.passes[101] = { [ID.ocean] = true }
		world.marketplaceFailure = function()
			return "503: down"
		end
		local a = join(server, 101, "Ann")
		world:advance(10)
		t.eq(a.boot.shop.owned, {})
		t.ok(a:call("RoomCreate", { gameId = "Chess" }).ok, "playing goes on")
		world.marketplaceFailure = nil
		a:ok("ShopRefresh", {})
		world:advance(3)
		t.ok(a:ok("ShopRefresh", {}).owned.ocean)
		a:ok("ShopUse", { item = "ocean", on = true })
		a.h:leave()
		world:advance(10)

		world.marketplaceFailure = function()
			return "503: down"
		end
		local again = join(server, 101, "Ann")
		world:advance(5)
		t.ok(again.boot.shop.owned.ocean, "remembered")
		t.eq(again.boot.settings.theme, "ocean")
		t.ok(again:ok("ShopRefresh", {}).owned.ocean)
	end)

	t.test("a purchase box closing is checked with Roblox", function()
		local world, server = stocked()
		local a = join(server, 101, "Ann")
		world:advance(3)
		-- Anyone can fake this event: it proves nothing.
		world:passPromptFinished(server, 101, ID.cups, true)
		world:advance(80)
		t.ok(not a:ok("ShopRefresh", {}).owned.cups)
		t.ok(a:toasted("hasn't confirmed"))
		-- A real one, which Roblox only admits to a few seconds later.
		world:passPromptFinished(server, 101, ID.cups, true)
		world:advance(2)
		world.passes[101] = { [ID.cups] = true }
		world:advance(20)
		t.ok(a:last("shop").owned.cups)
		t.ok(a:toasted("Cups is yours"))
		t.eq(data(server, 101).owned.cups, true)
	end)

	t.test("a paid reset happens once, once saved, and can be undone once", function()
		local world, server = stocked()
		world.passes[101] = { [ID.ocean] = true }
		local a = join(server, 101, "Ann")
		world:advance(3)
		a:ok("Favourite", { gameId = "Chess", on = true })
		local mine = data(server, 101)
		server:run(function()
			mine.xp, mine.total.w = 500, 3
		end)
		t.eq(receipt(server, 101, "p1", 4242), "NotProcessedYet", "some other product")
		t.eq(receipt(server, 999, "p1"), "NotProcessedYet", "nobody here")
		t.eq(data(server, 101).xp, 500)

		t.eq(receipt(server, 101, "p1"), "PurchaseGranted")
		t.eq(data(server, 101).xp, 0)
		t.eq(data(server, 101).favourites, { "Chess" })
		t.ok(data(server, 101).owned.ocean)
		world:advance(1)
		t.ok(a:last("shop").undoUntil)
		server:run(function()
			mine.xp = 40
		end)
		t.eq(receipt(server, 101, "p1"), "PurchaseGranted", "asked again")
		t.eq(data(server, 101).xp, 40, "not reset twice")

		world:advance(10)
		t.ok(a:ok("UndoReset", {}).undoUntil == nil)
		t.eq(data(server, 101).xp, 500)
		t.ok(not a:call("UndoReset", {}).ok, "once")
		t.eq(receipt(server, 101, "p1"), "PurchaseGranted")
		t.eq(data(server, 101).xp, 500, "an undone reset is not done again")
	end)

	t.test("a reset that cannot be saved changes nothing", function()
		local world, server = stocked()
		local a = join(server, 101, "Ann")
		world:advance(3)
		local mine = data(server, 101)
		server:run(function()
			mine.xp = 500
		end)
		world:expectErrors()
		world.dataStoreFailure = function()
			return "502: down"
		end
		t.eq(receipt(server, 101, "p1"), "NotProcessedYet")
		t.eq(data(server, 101).xp, 500)
		t.eq(data(server, 101).purchases, {})
		t.eq(data(server, 101).backup, nil)
		world:advance(1)
		t.ok(a:toasted("couldn't be saved"))
		world.dataStoreFailure = nil
		t.eq(receipt(server, 101, "p1"), "PurchaseGranted")
		t.eq(data(server, 101).xp, 0)
	end)

	t.test("no reset during a match, or before the profile loads", function()
		local world, server = stocked()
		local a, b = pair(world, server)
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		b:ok("RoomJoin", { code = room.code })
		world:advance(4)
		t.eq(receipt(server, 101, "p1"), "NotProcessedYet")
		t.ok(not data(server, 101).backup)

		world.dataStoreFailure = function(_, _, key)
			return if key == "303" then "502: down" else nil
		end
		world:expectErrors()
		join(server, 303, "Cat")
		t.eq(receipt(server, 303, "p2"), "NotProcessedYet")
	end)

	t.test("a cancelled, unknown or repeated purchase box grants nothing extra", function()
		local world, server = stocked()
		local a = join(server, 101, "Ann")
		world:advance(3)
		world.passes[101] = { [ID.cups] = true }
		world:passPromptFinished(server, 101, ID.cups, false)
		world:passPromptFinished(server, 101, 4242, true)
		world:passPromptFinished(server, 101, ID.reset, true)
		world:advance(5)
		t.eq(data(server, 101).owned, {})
		a:clear()
		for _ = 1, 3 do
			world:passPromptFinished(server, 101, ID.cups, true)
		end
		world:advance(5)
		world:passPromptFinished(server, 101, ID.cups, true)
		world:advance(5)
		local thanks = 0
		for _, toast in a:all("toast") do
			thanks += if toast.text:find("Cups is yours", 1, true) then 1 else 0
		end
		t.eq(thanks, 1)
		t.eq(data(server, 101).owned, { cups = true })
	end)

	t.test("leaving while a pass is being confirmed loses nothing", function()
		local world, server = stocked()
		local a = join(server, 101, "Ann")
		world:advance(3)
		world:passPromptFinished(server, 101, ID.discs, true)
		world:advance(2)
		a.h:leave()
		world.passes[101] = { [ID.discs] = true }
		world:advance(90)
		local again = join(server, 101, "Ann")
		world:advance(5)
		t.ok(again:ok("ShopRefresh", {}).owned.discs)
		t.eq(data(server, 101).owned.discs, true)
	end)

	t.test("a pass bought before the profile loads is saved once it does", function()
		local world, server = stocked()
		world:expectErrors()
		world.dataStoreFailure = function()
			return "502: down"
		end
		local a = join(server, 101, "Ann")
		world.passes[101] = { [ID.stars] = true }
		world:passPromptFinished(server, 101, ID.stars, true)
		world:advance(3)
		t.ok(a:ok("ShopRefresh", {}).owned.stars)
		world.dataStoreFailure = nil
		world:advance(200)
		t.ok(server:run(function()
			return system(server, "Profiles").loaded(101)
		end))
		t.eq(data(server, 101).owned.stars, true)
		t.ok(a:ok("ShopUse", { item = "stars", on = true }).styles.stars)
	end)

	t.test("a receipt asked twice at once resets once", function()
		local world, server = stocked()
		join(server, 101, "Ann")
		world:advance(3)
		local first, second
		server:run(function()
			local service = game:GetService("MarketplaceService")
			local function ask()
				return service.ProcessReceipt({ PlayerId = 101, PurchaseId = "p1", ProductId = ID.reset }).Name
			end
			task.spawn(function()
				first = ask()
			end)
			second = ask()
		end)
		world:advance(40)
		t.eq(second, "NotProcessedYet")
		t.eq(first, "PurchaseGranted")
		t.eq(data(server, 101).resets, 1)
		t.eq(receipt(server, 101, "p1"), "PurchaseGranted")
		t.eq(data(server, 101).resets, 1)
	end)

	t.test("leaving while the reset is being saved never resets twice", function()
		local world, server = stocked()
		local a = join(server, 101, "Ann")
		world:advance(3)
		local mine = data(server, 101)
		server:run(function()
			mine.xp = 500
		end)
		world:expectErrors()
		world.dataStoreFailure = function()
			return "502: down"
		end
		local decision
		server:run(function()
			task.spawn(function()
				local service = game:GetService("MarketplaceService")
				decision = service.ProcessReceipt({
					PlayerId = 101,
					PurchaseId = "p1",
					ProductId = ID.reset,
				}).Name
			end)
		end)
		world:advance(2)
		a.h:leave()
		world:advance(2)
		world.dataStoreFailure = nil
		world:advance(200)
		t.eq(decision, "NotProcessedYet", "not granted without a save")

		-- Roblox asks again when they are back. Whichever way the leaving save went,
		-- they end up reset exactly once, with the copy kept.
		join(server, 101, "Ann")
		world:advance(10)
		t.eq(receipt(server, 101, "p1"), "PurchaseGranted")
		t.eq(data(server, 101).xp, 0)
		t.eq(data(server, 101).resets, 1)
		t.eq(data(server, 101).backup.saved.xp, 500)
	end)

	t.test("the copy lasts 7 days", function()
		local world, server = stocked()
		local a = join(server, 101, "Ann")
		world:advance(3)
		t.eq(receipt(server, 101, "p1"), "PurchaseGranted")
		local left = a:ok("ShopRefresh", {}).undoUntil - server:run(function()
			return os.time()
		end)
		t.ok(left > 6.9 * 86400 and left <= 7 * 86400, tostring(left))
		server:run(function()
			system(server, "Profiles").data(101).backup.expires = os.time() - 1
		end)
		t.ok(not a:call("UndoReset", {}).ok)
		t.eq(a:ok("ShopRefresh", {}).undoUntil, nil)
	end)

	---------------------------------------------------------------- screens
	local function screens(world, server, size, name)
		local c = server:join({ UserId = 1, Name = "Robin", viewport = size })
		c:run(shared(c, "Shop").stock, BASE)
		world:advance(3)
		return c
	end

	local function invoke(c, op, payload)
		local reply
		c:run(function()
			local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
			reply = remotes.Call:InvokeServer(op, payload)
		end)
		t.ok(reply.ok, `{op}: {reply.err}`)
		return reply.data
	end

	local function theme(c)
		local out
		c:run(function()
			out =
				require(game:GetService("Players").LocalPlayer.PlayerScripts:FindFirstChild("Theme", true)).name
		end)
		return out
	end

	local function openShop(world, c)
		tap(world, c, "Profile")
		tap(world, c, "Personalise")
		tap(world, c, "Shop", 1.5)
	end

	local function item(c, key, button)
		local card = c:find({ Name = "Item_" .. key })
		t.ok(card, "no card " .. key .. "\n" .. c:tree())
		for _, found in card:GetDescendants() do
			if found.Name == button and found:IsA("TextButton") then
				return found
			end
		end
		return nil
	end

	local function press(world, c, key, button)
		local found = item(c, key, button)
		t.ok(found, "no " .. button .. " on " .. key)
		c:reveal(found)
		c:tap(found)
		world:advance(1)
	end

	t.test("the reset and the passes are each shown only with their own ids", function()
		for _, only in { { "reset" }, { "ocean" } } do
			local world = boot({ client = true })
			local server = world:startServer()
			server:run(shared(server, "Shop").stock, BASE, only)
			local c = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
			c:run(shared(c, "Shop").stock, BASE, only)
			world:advance(3)
			tap(world, c, "Settings")
			t.eq(c:find({ Name = "ResetAll" }) ~= nil, only[1] == "reset")
			tap(world, c, "Profile")
			tap(world, c, "Personalise")
			t.eq(c:find({ Name = "Shop" }) ~= nil, only[1] == "ocean")
		end
	end)

	t.test("prices are the ones Roblox gives, never our own", function()
		local world, server = stocked({ client = true })
		world.prices = { [ID.ocean] = 61 }
		local c = screens(world, server, PHONE)
		openShop(world, c)
		t.eq(item(c, "ocean", "Main").Text, "61 Robux")
		t.eq(item(c, "candy", "Main").Text, "Buy")
	end)

	t.test("the Shop and the reset fit a small phone", function()
		local world, server = stocked({ pictures = true })
		local prices = {}
		for _, id in ID do
			prices[id] = 149
		end
		world.prices = prices
		local c = screens(world, server, Vector2.new(320, 568))
		openShop(world, c)
		c:shot("shop-small")
		for _, key in { "ocean", "discs", "stars" } do
			press(world, c, key, "Try")
			c:shot("shop-small-" .. key)
		end
		tap(world, c, "Back", 1)
		tap(world, c, "Back", 1)
		tap(world, c, "Settings")
		c:shot("settings-small")
		tap(world, c, "ResetAll", 1)
		c:shot("reset-small")
	end)

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		for _, mode in { "light", "dark" } do
			t.test(`the Shop on {case[1]} {mode}`, function()
				local world, server = stocked({ pictures = true })
				world.passes[1] = { [ID.messages] = true }
				local c = screens(world, server, case[2])
				tap(world, c, "Settings")
				if mode == "dark" then
					tap(world, c, "Dark")
				end
				local name = `{case[1]}-{mode}`
				openShop(world, c)
				t.ok(c:findText("Supporter pass"), c:tree())
				c:shot("shop-" .. name)

				press(world, c, "ocean", "Try")
				t.eq(theme(c), "ocean")
				c:shot("shop-try-" .. name)
				press(world, c, "chess", "Try")
				t.eq(theme(c), mode, "only one thing is tried at a time")
				c:shot("shop-try-chess-" .. name)
				press(world, c, "discs", "Try")
				c:shot("shop-try-discs-" .. name)
				press(world, c, "stars", "Try")
				c:shot("shop-try-stars-" .. name)
				press(world, c, "midnight", "Try")
				tap(world, c, "Back", 1)
				t.eq(theme(c), mode, "gone on leaving")

				tap(world, c, "Shop", 1.5)
				press(world, c, "cups", "Main")
				t.eq(world.purchasePrompts[1], { kind = "pass", userId = 1, id = ID.cups })
				world.passes[1][ID.cups] = true
				world:passPromptFinished(server, 1, ID.cups, true)
				world:advance(2)
				press(world, c, "cups", "Main")
				t.eq(data(server, 1).styles.cups, true)
				t.eq(item(c, "cups", "Main").Text, "In use")
				c:shot("shop-owned-" .. name)
				press(world, c, "cups", "Main")
				t.eq(data(server, 1).styles.cups, nil)
				tap(world, c, "Back", 1)
				c:shot("personalise-shop-" .. name)
			end)
		end

		t.test(`reset on {case[1]}`, function()
			local world, server = stocked({ pictures = true })
			local c = screens(world, server, case[2])
			tap(world, c, "Settings")
			c:shot("settings-reset-row-" .. case[1])
			tap(world, c, "ResetAll", 1)
			t.ok(c:findText("This goes"), c:tree())
			local pay = c:find({ Name = "Pay" })
			t.ok(not pay.Interactable, "not before the word")
			c:reveal(c:find({ Name = "Word" }))
			c:type(c:find({ Name = "Word" }), "reset", false)
			world:advance(0.5)
			c:shot("reset-" .. case[1])
			c:reveal(pay)
			c:tap(pay)
			world:advance(1)
			t.eq(world.purchasePrompts[1], { kind = "product", userId = 1, id = ID.reset })
			t.eq(receipt(server, 1, "p9"), "PurchaseGranted")
			world:advance(2)
			local undo = c:find({ Name = "UndoReset" })
			t.ok(undo, c:tree())
			c:shot("settings-undo-" .. case[1])
		end)
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		for index, name in { "midnight", "ocean", "candy", "forest" } do
			t.test(`theme {name} on {case[1]}`, function()
				local world, server = stocked({ pictures = true })
				world.passes[1] = {
					[ID.supporter] = true,
					[ID.chess] = true,
					[ID.cloth] = true,
					[ID.cards] = true,
					[ID.cups] = true,
				}
				local c = screens(world, server, case[2])
				openShop(world, c)
				press(world, c, name, "Main")
				t.eq(theme(c), name)
				c:shot(`shop-{name}-{case[1]}`)
				tap(world, c, "Back", 1)
				t.eq(theme(c), name, "stays after leaving")
				tap(world, c, "Back", 1)
				tap(world, c, "Play", 1)
				c:shot(`home-{name}-{case[1]}`)

				-- A match, with the styles that were bought switched on.
				for _, key in { "chess", "cups", "cloth", "cards" } do
					invoke(c, "ShopUse", { item = key, on = true })
				end
				local games = { "Chess", "Pool", "CupPong", "TwentyOne" }
				local game_ = games[if case[1] == "phone" then index else index % 4 + 1]
				local room = invoke(c, "RoomCreate", { gameId = game_ })
				local other = server:join({ UserId = 2, Name = "Sam", viewport = case[2] })
				world:advance(3)
				invoke(other, "RoomJoin", { code = room.code })
				world:advance(9)
				local close = c:find({ Name = "Close", ClassName = "TextButton" })
				if close then
					c:tap(close) -- How to Play
					world:advance(2)
				end
				c:shot(`match-{name}-{case[1]}`)
				other:shot(`match-other-{name}-{case[1]}`)
			end)
		end
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		for _, game_ in { "FourInARow", "Pool", "CupPong" } do
			t.test(`{game_} with the Shop's set on {case[1]}`, function()
				local world, server = stocked({ pictures = false, client = true })
				world.passes[1] =
					{ [ID.discs] = true, [ID.stars] = true, [ID.cloth] = true, [ID.cups] = true }
				local c = screens(world, server, case[2])
				for _, key in { "discs", "stars", "cloth", "cups" } do
					invoke(c, "ShopUse", { item = key, on = true })
				end
				local room = invoke(c, "RoomCreate", { gameId = game_ })
				local other = server:join({ UserId = 2, Name = "Sam", viewport = case[2] })
				world:advance(3)
				invoke(other, "RoomJoin", { code = room.code })
				world:advance(9)
				local close = c:find({ Name = "Close", ClassName = "TextButton" })
				if close then
					c:tap(close) -- How to Play
					world:advance(2)
				end
				if game_ == "FourInARow" then
					-- a disc each, to see the two sets side by side
					for _, who in { { c, "Column3" }, { other, "Column4" } } do
						local column = who[1]:find({ Name = who[2], ClassName = "TextButton" })
						if column then
							who[1]:tap(column)
							world:advance(2)
						end
					end
				end
				c:shot(`set-{game_}-{case[1]}`)
			end)
		end
	end
end
