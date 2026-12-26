local t = require("./t")
local Watch = require("../../src/shared/Watch")

t.test("a good recording comes through as a copy", function()
	local data = { 1, -2000, 3, 2000 }
	local out = Watch.check("Darts", data)
	t.eq(out, data)
	assert(out ~= data)
	assert(Watch.check("Pool", table.create(5 * Watch.MAX, 7)))
end)

t.test("anything else is refused without an error", function()
	local nan = 0 / 0
	local bad: { any } = {
		"junk",
		12,
		true,
		{},
		{ 1 }, -- not a whole sample
		{ 1, 2, 3 },
		{ 1, 2.5 },
		{ 1, nan },
		{ 1, math.huge },
		{ 1, 2001 },
		{ 1, -2001 },
		{ 1, "2" },
		{ 1, {} },
		{ a = 1, b = 2 },
		{ [1] = 1, [3] = 2 },
		{ 1, 2, extra = 3, more = 4 },
		table.create(2 * Watch.MAX + 2, 0), -- too long
		table.create(100000, 0),
	}
	for i, data in bad do
		assert(Watch.check("Darts", data) == nil, "accepted " .. i)
	end
	assert(Watch.check("Darts", nil) == nil)
	assert(Watch.check("Chess", { 1, 2 }) == nil, "a game without watching")
end)

t.test("the recorder keeps ten a second, the last three seconds", function()
	local rec = Watch.recorder("Darts")
	for frame = 0, 600 do -- ten seconds at sixty a second
		rec.add(frame / 60, { frame, 0 })
	end
	local data = rec.take({ 999, 1 })
	t.eq(#data, 2 * Watch.MAX)
	t.eq(data[#data - 1], 999)
	assert(data[1] > 390, "older than three seconds was kept: " .. data[1])
	assert(math.abs(Watch.seconds("Darts", data) - 2.9) < 0.001)
	t.eq(#rec.take({ 1, 2 }), 2, "starts over")
end)

t.test("a rest between two goes at aiming closes up", function()
	local rec = Watch.recorder("Darts")
	rec.add(0, { 1, 1 })
	rec.add(0.1, { 2, 2 })
	rec.add(50, { 3, 3 })
	local data = rec.take({ 4, 4 })
	t.eq(data, { 1, 1, 2, 2, 3, 3, 4, 4 })
end)

t.test("the recorder never makes a recording the check refuses", function()
	local rec = Watch.recorder("Darts")
	rec.add(0, { 0 / 0, math.huge })
	rec.add(1, { -math.huge, 1.6 })
	assert(Watch.check("Darts", rec.take({ 1e9, -1e9 })))
end)

t.test("reading blends between samples and stops at the ends", function()
	local data = { 0, 0, 10, 20 }
	t.eq(Watch.read("Darts", data, -1), { 0, 0 })
	t.eq(Watch.read("Darts", data, 0.05), { 5, 10 })
	t.eq(Watch.read("Darts", data, 9), { 10, 20 })
end)

t.done()
