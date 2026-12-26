--!nocheck
-- Filler inside the real app against the CPU, played with real taps.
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

-- The home screen scrolls down, and its rows sideways.
local function reveal(world, card)
	local scroll = card.Parent
	while scroll do
		if scroll:IsA("ScrollingFrame") then
			local at = card.AbsolutePosition - scroll.AbsolutePosition
			local past = at + card.AbsoluteSize - scroll.AbsoluteSize
			scroll.CanvasPosition += Vector2.new(math.max(0, past.X + 8), math.max(0, past.Y + 80))
			world:advance(0.2)
		end
		scroll = scroll.Parent
	end
end

return function(t)
	local SCREENS = {
		{ "phone", Vector2.new(390, 844) },
		{ "pc", Vector2.new(1280, 800) },
		{ "small", Vector2.new(360, 640) },
	}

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
		local card = c:find({ Name = "Filler", ClassName = "TextButton" })
		reveal(world, card)
		c:tap(card)
		world:advance(0.8)
		c:tap(c:find({ Name = "Medium", ClassName = "TextButton" }) or c:find({ Text = "Medium" }))
		world:advance(4.5)
		return world, c
	end

	local function playable(c)
		local out = {}
		for i = 1, 6 do
			local b = c:find({ Name = "Colour" .. i, ClassName = "TextButton" })
			if b and b.Active then
				table.insert(out, b)
			end
		end
		return out
	end

	local function wait(world, c)
		for _ = 1, 80 do
			if c:findText("Your turn") or c:find({ Name = "Result" }) then
				break
			end
			world:advance(0.25)
		end
		world:advance(0.2)
	end

	for _, screen in SCREENS do
		for _, theme in { "light", "dark" } do
			t.test(`filler {screen[1]} {theme}`, function()
				local world, c = open(screen[2], theme)
				local name = `filler_{screen[1]}_{theme}`
				wait(world, c)
				c:shot(name .. "_start")
				local tile = c:find({ Name = "Tile49" })
				local me = c:find({ Name = "Filler" })
				-- My corner is drawn bottom left.
				t.ok(tile.AbsolutePosition.X < me.AbsolutePosition.X + me.AbsoluteSize.X / 4)
				t.ok(tile.AbsolutePosition.Y > me.AbsolutePosition.Y + me.AbsoluteSize.Y / 2)

				local turns = 0
				while turns < 60 do
					local choices = playable(c)
					if not c:findText("Your turn") or #choices == 0 then
						break
					end
					for _, b in choices do
						t.ok(b.AbsoluteSize.X >= 44 and b.AbsoluteSize.Y >= 44, "small target")
					end
					t.eq(#choices, 4)
					turns += 1
					c:tap(choices[1 + (turns * 3) % 4])
					if turns == 6 then
						world:advance(0.25)
						c:shot(name .. "_ripple")
					end
					world:advance(0.5)
					wait(world, c)
					if turns == 7 then
						c:shot(name .. "_mid")
					end
				end
				t.ok(turns > 5, "only " .. turns .. " turns")
				world:advance(4)
				c:shot(name .. "_result")
				c:key(Enum.KeyCode.Escape)
				world:advance(1)
				c:shot(name .. "_end")
			end)
		end
	end
end
