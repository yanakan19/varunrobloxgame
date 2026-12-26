--!nocheck
-- The design rules: screens use only the listed text sizes, gaps and colours, and
-- every text colour can be read on its surface. Text inside game boards is exempt.
-- (Here rather than tests/unit: a plain luau run cannot read the source files.)
local SIZES = { [12] = true, [14] = true, [16] = true, [20] = true, [28] = true, [40] = true }
local GAPS = { [0] = true, [4] = true, [8] = true, [12] = true, [16] = true, [24] = true, [32] = true }

-- "file: line as written" = why it may break a rule.
local ALLOWED: { [string]: string } = {}

-- The arguments of every call of `name(` in `source`, with the line it starts on.
local function calls(source, name)
	local found = {}
	local from = 1
	while true do
		local a, b = string.find(source, name .. "(", from, true)
		if not a then
			return found
		end
		local depth, args, start = 0, {}, b + 1
		for i = b + 1, #source do
			local ch = string.sub(source, i, i)
			if ch == "(" or ch == "{" then
				depth += 1
			elseif (ch == ")" or ch == "}") and depth > 0 then
				depth -= 1
			elseif (ch == "," or ch == ")") and depth == 0 then
				table.insert(args, (string.match(string.sub(source, start, i - 1), "^%s*(.-)%s*$")))
				start = i + 1
				if ch == ")" then
					break
				end
			end
		end
		local _, lines = string.gsub(string.sub(source, 1, a), "\n", "")
		table.insert(found, { args = args, line = lines + 1 })
		from = b + 1
	end
end

local function problems(path, source)
	local out = {}
	local lines = string.split(source, "\n")
	local function fail(line, what)
		local text = string.match(lines[line], "^%s*(.-)%s*$")
		if not ALLOWED[`{path}: {text}`] then
			table.insert(out, `{path}:{line}: {what}: {text}`)
		end
	end
	local function check(line, value, list, what)
		local n = tonumber(value)
		if n and not list[n] then
			fail(line, what)
		end
	end
	for i, line in lines do
		if string.find(line, "Color3%.") then
			fail(i, "colour (bind a Theme token)")
		end
		if string.find(line, "Font%.new") or string.find(line, "Enum%.Font%.") then
			fail(i, "font (use Theme)")
		end
		if string.find(line, "TextSize") then
			for n in string.gmatch(string.match(line, "TextSize(.*)"), "%f[%w]%d+%f[%W]") do
				check(i, n, SIZES, "text size")
			end
		end
		for n in string.gmatch(line, "Padding%a* = UDim%.new%(0, (%d+)%)") do
			check(i, n, GAPS, "gap")
		end
		local x, y = string.match(line, "CellPadding = UDim2%.fromOffset%((%d+), (%d+)%)")
		if x then
			check(i, x, GAPS, "gap")
			check(i, y, GAPS, "gap")
		end
	end
	-- which argument of which call holds a size or a gap
	for name, at in { ["Kit.text"] = 2, ["Common.lines"] = 2, ["Common.centered"] = 2 } do
		for _, call in calls(source, name) do
			check(call.line, call.args[at], SIZES, "text size")
		end
	end
	for name, places in
		{
			["Kit.stack"] = { 2 },
			["Kit.pad"] = { 1, 2 },
			["Common.page"] = { 3, 4 },
			["Common.panel"] = { 2 },
		}
	do
		for _, call in calls(source, name) do
			for _, at in places do
				check(call.line, call.args[at], GAPS, "gap")
			end
		end
	end
	return out
end

-- WCAG relative luminance and contrast.
local function luminance(c)
	local function linear(v)
		return if v <= 0.03928 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * linear(c.R) + 0.7152 * linear(c.G) + 0.0722 * linear(c.B)
end

local PAIRS = {
	text = { "bg", "card", "well", "youSoft", "oppSoft" },
	quiet = { "bg", "card", "well" },
	you = { "bg", "card" },
	opp = { "bg", "card" },
	good = { "bg", "card" },
	near = { "bg", "card" },
	onColor = { "you", "opp", "good", "near", "bad" },
	onBrand = { "brand" },
	onAccent = { "accent" },
	onInk = { "ink" },
}

return function(t)
	t.test("screens keep to the listed sizes, gaps and colours", function()
		local seen, found = 0, {}
		for path, file in t.sources do
			if string.find(path, "^client/Screens/") then
				seen += 1
				for _, problem in problems(path, file.source) do
					table.insert(found, problem)
				end
			end
		end
		t.ok(seen > 10, "no screens found")
		table.sort(found)
		t.ok(#found == 0, "\n" .. table.concat(found, "\n"))
	end)

	t.test("the checker catches a broken rule", function()
		local bad = 'Kit.text("a", 13)\nKit.stack("y", 6)\nx.TextSize = 17\ny = Color3.new()\n'
		t.eq(#problems("x", bad), 4)
	end)

	t.test("text can be read on its surface in every theme", function()
		local world = t.World.new()
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin" })
		world:advance(3)
		local weak = {}
		c:run(function()
			local found = game:GetService("Players").LocalPlayer.PlayerScripts:FindFirstChild("Theme", true)
			local Theme = require(found)
			for _, name in { "dark", "light", "midnight", "ocean", "candy", "forest" } do
				Theme.name = name
				for ink, surfaces in PAIRS do
					for _, surface in surfaces do
						local a, b = luminance(Theme.color(ink)), luminance(Theme.color(surface))
						local ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
						if ratio < 4.5 then
							table.insert(weak, `{name}: {ink} on {surface} {string.format("%.2f", ratio)}`)
						end
					end
				end
			end
		end)
		t.ok(#weak == 0, "\n" .. table.concat(weak, "\n"))
	end)
end
