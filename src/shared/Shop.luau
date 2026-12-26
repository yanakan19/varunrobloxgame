-- What the Shop sells: looks only, never winning. Pure data and logic, used by both
-- sides.

export type Item = {
	key: string,
	name: string,
	kind: "pass" | "product",
	section: "supporter" | "theme" | "style" | "effect" | "extra" | "reset",
	price: number, -- what the money plan says to set it to; never shown, Roblox says that
	id: number, -- pass or product id
	supporter: boolean?, -- comes with the Supporter pass
}

---------------------------------------------------------------------------------------
-- THE ONLY PLACE FOR IDS. Put each pass or product id from the Creator Dashboard
-- here. While one is 0 that item is not shown; with every pass 0 there is no Shop
-- button, and with `reset` 0 there is no paid reset.
local IDS: { [string]: number } = {
	-- Passes
	supporter = 0,
	midnight = 0,
	ocean = 0,
	candy = 0,
	forest = 0,
	chess = 0,
	cups = 0,
	cloth = 0,
	cards = 0,
	discs = 0,
	stars = 0,
	messages = 0,
	-- Developer product
	reset = 0,
}
---------------------------------------------------------------------------------------

local Shop = {}

local items: { Item } = {
	{
		key = "supporter",
		name = "Supporter pass",
		kind = "pass",
		section = "supporter",
		price = 149,
		id = IDS.supporter,
	},
	{
		key = "midnight",
		name = "Midnight",
		kind = "pass",
		section = "theme",
		price = 49,
		supporter = true,
		id = IDS.midnight,
	},
	{
		key = "ocean",
		name = "Ocean",
		kind = "pass",
		section = "theme",
		price = 49,
		supporter = true,
		id = IDS.ocean,
	},
	{
		key = "candy",
		name = "Candy",
		kind = "pass",
		section = "theme",
		price = 49,
		supporter = true,
		id = IDS.candy,
	},
	{
		key = "forest",
		name = "Forest",
		kind = "pass",
		section = "theme",
		price = 49,
		supporter = true,
		id = IDS.forest,
	},
	{ key = "chess", name = "Chess set", kind = "pass", section = "style", price = 79, id = IDS.chess },
	{ key = "cups", name = "Cups", kind = "pass", section = "style", price = 79, id = IDS.cups },
	{ key = "cloth", name = "Pool table", kind = "pass", section = "style", price = 79, id = IDS.cloth },
	{ key = "cards", name = "Card backs", kind = "pass", section = "style", price = 79, id = IDS.cards },
	{ key = "discs", name = "Disc set", kind = "pass", section = "style", price = 79, id = IDS.discs },
	{ key = "stars", name = "Star shower", kind = "pass", section = "effect", price = 49, id = IDS.stars },
	{
		key = "messages",
		name = "Message pack",
		kind = "pass",
		section = "extra",
		price = 39,
		supporter = true,
		id = IDS.messages,
	},
	{
		key = "reset",
		name = "Reset all progress",
		kind = "product",
		section = "reset",
		price = 49,
		id = IDS.reset,
	},
}
Shop.items = items

-- The quick messages everyone has, then the pack's. Sent as a number.
Shop.MESSAGES = { "👍", "😂", "😮", "😅", "🔥", "👏" }
Shop.PACK = { "Good luck!", "Nice one!", "Good game", "So close!", "🎉", "😊" }

function Shop.message(index: number): string
	return Shop.MESSAGES[index] or Shop.PACK[index - #Shop.MESSAGES] or ""
end

function Shop.item(key: unknown): Item?
	for _, item in items do
		if item.key == key then
			return item
		end
	end
	return nil
end

function Shop.byId(kind: "pass" | "product", id: number): Item?
	for _, item in items do
		if item.kind == kind and item.id == id and id > 0 then
			return item
		end
	end
	return nil
end

-- Whether there is anything to buy and keep, so whether there is a Shop at all.
function Shop.open(): boolean
	for _, item in items do
		if item.kind == "pass" and item.id > 0 then
			return true
		end
	end
	return false
end

-- `owned` is what was bought, by key.
function Shop.covers(owned: { [string]: boolean }, key: string): boolean
	local item = Shop.item(key)
	if not item then
		return false
	end
	return owned[key] == true or (item.supporter == true and owned.supporter == true)
end

function Shop.isTheme(key: unknown): boolean
	local item = Shop.item(key)
	return item ~= nil and item.section == "theme"
end

-- For the simulator's tests: puts items on sale under made-up ids. Nothing in the
-- game calls it and no remote reaches it; on a player's device it could only change
-- what that device draws.
function Shop.stock(base: number, keys: { string }?)
	for index, item in items do
		item.id = if not keys or table.find(keys, item.key) then base + index else 0
	end
end

return Shop
