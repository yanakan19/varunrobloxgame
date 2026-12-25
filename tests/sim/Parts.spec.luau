--!nocheck
-- The shared parts on one page, both themes, with and without the icon pictures.
local PHONE = Vector2.new(390, 844)
local PC = Vector2.new(1280, 800)

return function(t)
	local function build(world, size)
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = size })
		world:advance(3)
		local out = {}
		c:run(function()
			local from = game:GetService("Players").LocalPlayer:WaitForChild("PlayerScripts")
			local function module(folder, name)
				local found = from:FindFirstChild(name, true)
				assert(found and found.Parent.Name == folder, folder .. "." .. name)
				return require(found)
			end
			local Kit, Theme = module("Ui", "Kit"), module("Ui", "Theme")
			local Common, Icons = module("Screens", "Common"), module("Screens", "Icons")
			out.Theme = Theme
			out.hide = function()
				game:GetService("Players").LocalPlayer.PlayerGui.Parts.Enabled = false
			end

			local gui = Kit.new("ScreenGui", {
				Name = "Parts",
				DisplayOrder = 50,
				Parent = game:GetService("Players").LocalPlayer.PlayerGui,
			})
			local back = Kit.new(
				"Frame",
				{ Size = UDim2.fromScale(1, 1), Theme = { BackgroundColor3 = "bg" }, Parent = gui }
			)
			local column = Common.page(back, 420, 12)
			local n = 0
			local function order()
				n += 1
				return n
			end
			for _, kind in { "main", "plain", "brand" } do
				Common.button(kind .. " button", kind, function()
					out.pressed = kind
				end, { Name = kind, LayoutOrder = order(), Parent = column })
			end
			Common.tabs(column, { "Friends", "Leaderboard" }, 1, function() end, order())
			Common.segmented(column, { "1 round", "3 rounds", "5 rounds" }, 2, function() end, order())
			local card = Common.panel(column, 8, order())
			local row = Kit.group(
				{ Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 1, Parent = card },
				{ Kit.stack("x", 12) }
			)
			for i, id in { "Chess", "Pool", "WordHunt", "StackUp", "Anagrams" } do
				out.icon = Icons.draw(id, 48, { LayoutOrder = i, Parent = row })
			end
			Common.nameTag(card, "Sam", { "MiniGolf", "CupPong", "Flags" }, { LayoutOrder = 2 })
			Common.switch(card, "Sound", true, function() end, 3)
			local bar = Common.xpBar(card, 130, 4)
			out.bar = bar
			Common.chip("New", { LayoutOrder = 5, Parent = card })
			Common.empty(column, "No records yet", "Play someone and it shows up here.", order())
			Common.button("Open popup", "plain", function()
				Common.popup("Demo", "Change game", function(content)
					Common.centered("Rows go here.", 16, "quiet", { LayoutOrder = 1, Parent = content })
				end)
			end, { Name = "Open", LayoutOrder = order(), Parent = column })
		end)
		world:advance(0.5)
		return c, out
	end

	for _, case in { { "phone", PHONE, false }, { "pc", PC, true } } do
		t.test("shared parts on " .. case[1], function()
			local world = t.World.new({ pictures = case[3] })
			local c, out = build(world, case[2])
			t.eq(out.icon.ClassName, if case[3] then "ImageLabel" else "Frame")
			for _, theme in { "dark", "light" } do
				c:run(function()
					out.Theme.set(theme)
				end)
				world:advance(0.5)
				c:shot(`parts_{case[1]}_{theme}`)
			end
			local main = c:find({ Name = "main", ClassName = "TextButton" })
			t.ok(main:FindFirstChildOfClass("UIGradient"), "bottom edge")
			t.ok(main:FindFirstChildOfClass("UIStroke"), "outline")
			c:tap(main)
			t.eq(out.pressed, "main")
		end)
	end

	t.test("a popup has a title and a close button", function()
		local world = t.World.new()
		local c, out = build(world, PHONE)
		local open = c:find({ Name = "Open" })
		c:reveal(open)
		world:advance(0.3)
		c:tap(open)
		c:run(out.hide)
		world:advance(0.8)
		t.ok(c:findText("Change game"))
		c:shot("parts_popup")
		c:tap(c:find({ Name = "Close" }))
		world:advance(0.8)
		t.ok(not c:findText("Rows go here."))
	end)
end
