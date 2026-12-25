--!nocheck
-- 21 Race inside the real app against the CPU, played with real taps and keys.
-- How to Play opens on a first game; MatchFrame.spec covers it.
local function seenHowTo(c)
	c:run(function()
		local Store = c:require(c.ctx.playerScripts.Client.Core.Store)
		local settings = table.clone(Store.get("settings"))
		settings.howToSeen = setmetatable({}, {
			__index = function()
				return true
			end,
		})
		Store.set("settings", settings)
	end)
end

return function(t)
	local SCREENS = {
		{ "phone", Vector2.new(390, 844) },
		{ "pc", Vector2.new(1280, 800) },
		{ "small", Vector2.new(360, 640) },
	}
	local BANNED = { "blackjack", "bust", "%f[%a]hit%f[%A]", "%f[%a]deal", "%f[%a]stake" }

	local function open(viewport, theme)
		local world = t.World.new()
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = viewport })
		world:advance(3)
		seenHowTo(c)
		local Theme = c:require(c.ctx.playerScripts.Client.Ui.Theme)
		c:run(Theme.set, theme)
		for _, s in c:findAll({ ClassName = "ScrollingFrame" }) do
			s.CanvasPosition = Vector2.new()
		end
		world:advance(0.2)
		local card = c:find({ Name = "TwentyOne", ClassName = "TextButton" })
		-- The home screen scrolls down, and its rows sideways.
		local scroll = card.Parent
		while scroll do
			if scroll:IsA("ScrollingFrame") then
				local at = card.AbsolutePosition - scroll.AbsolutePosition
				local past = at + card.AbsoluteSize - scroll.AbsoluteSize
				local by = Vector2.new(math.max(0, past.X + 8), math.max(0, past.Y + 80))
				scroll.CanvasPosition += by
				world:advance(0.2)
			end
			scroll = scroll.Parent
		end
		c:tap(card)
		world:advance(0.8)
		c:tap(c:find({ Name = "Medium", ClassName = "TextButton" }) or c:find({ Text = "Medium" }))
		world:advance(4.5)
		return world, c
	end

	local function clean(c)
		for _, label in c:findAll({ ClassName = "TextLabel" }) do
			local text = string.lower(label.Text)
			for _, word in BANNED do
				t.ok(not string.find(text, word), "banned word in " .. label.Text)
			end
		end
	end

	for _, screen in SCREENS do
		for _, theme in { "light", "dark" } do
			t.test(`21 race {screen[1]} {theme}`, function()
				local world, c = open(screen[2], theme)
				local name = `twentyone_{screen[1]}_{theme}`
				local view = c:find({ Name = "TwentyOne" })
				local function button(label)
					return view:FindFirstChild(label, true)
				end
				local function mine()
					return view:FindFirstChild("MyHead", true):FindFirstChild("Total").Text
				end
				t.ok(button("Draw").AbsoluteSize.Y >= 56 and button("Stop").AbsoluteSize.Y >= 56)
				t.eq(view:FindFirstChild("TheirCards", true):FindFirstChild("Card1") ~= nil, true)
				c:shot(name .. "_start")
				clean(c)

				local shots, rounds = {}, 0
				local function shot(tag)
					if not shots[tag] then
						shots[tag] = true
						c:shot(name .. "_" .. tag)
						clean(c)
					end
				end
				for step = 1, 1500 do
					if c:find({ Name = "Result" }) or c:findText("See result") or c:findText("Rematch") then
						break
					end
					local draw = button("Draw")
					local status = view:FindFirstChild("Status", true).Text
					if status == "Turning over" then
						shot("flip")
					end
					if draw and draw.Active then
						local total = tonumber(mine()) or 99
						if total < 16 then
							if step % 2 == 0 then
								c:tap(draw)
							else
								c:key(Enum.KeyCode.D)
							end
							world:advance(0.15)
							shot("slide")
							world:advance(0.5)
							shot("mid")
						else
							c:key(Enum.KeyCode.S)
							rounds += 1
						end
					end
					world:advance(0.25)
					if string.find(view:FindFirstChild("Status", true).Text, "round") then
						world:advance(0.6)
						shot("reveal")
					end
					if rounds == 5 then
						shot("late")
					end
				end
				t.ok(rounds >= 5, "only " .. rounds .. " rounds")
				world:advance(3)
				c:shot(name .. "_result")
				c:key(Enum.KeyCode.Escape)
				world:advance(1)
				c:shot(name .. "_end")
			end)
		end
	end
end
