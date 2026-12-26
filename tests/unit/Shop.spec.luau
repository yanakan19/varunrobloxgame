--!strict
local t = require("./t")
local Settings = require("../../src/shared/Settings")
local Shop = require("../../src/shared/Shop")

t.test("nothing is on sale until the owner adds ids", function()
	for _, item in Shop.items do
		t.eq(item.id, 0)
	end
	t.ok(not Shop.open())
	t.eq(Shop.byId("pass", 0), nil)
	t.eq(Shop.byId("product", 0), nil)
end)

t.test("the Supporter pass covers themes and messages, not styles or the reset", function()
	local owned = { supporter = true }
	for _, key in { "supporter", "midnight", "ocean", "candy", "forest", "messages" } do
		t.ok(Shop.covers(owned, key), key)
	end
	for _, key in { "chess", "cups", "cloth", "cards", "discs", "stars", "reset", "nothing" } do
		t.ok(not Shop.covers(owned, key), key)
	end
	t.ok(Shop.covers({ ocean = true }, "ocean"))
	t.ok(not Shop.covers({ ocean = true }, "midnight"))
end)

t.test("prices are the money plan's", function()
	local prices: { [string]: number } =
		{ supporter = 149, theme = 49, style = 79, effect = 49, extra = 39, reset = 49 }
	for _, item in Shop.items do
		t.eq(item.price, prices[item.section], item.key)
	end
end)

t.test("messages by number", function()
	t.eq(Shop.message(1), "👍")
	t.eq(Shop.message(7), Shop.PACK[1])
	t.eq(Shop.message(13), "")
end)

t.test("a theme is a valid setting", function()
	t.ok(Settings.check({ theme = "ocean" }, function()
		return false
	end) ~= nil)
end)
