--!strict
-- What Roblox says each item costs this player. No price of our own is ever shown:
-- until Roblox answers, the buttons go without one, and its own box shows it anyway.
local MarketplaceService = game:GetService("MarketplaceService")

local Shop = require(game:GetService("ReplicatedStorage").Shared.Shop)

local Prices = {}

local known: { [string]: number } = {}
local asking: { [string]: boolean } = {}
local listeners: { [() -> ()]: boolean? } = {}

function Prices.text(item: Shop.Item): string?
	local price = known[item.key]
	return if price then `{price} Robux` else nil
end

local function ask(item: Shop.Item)
	if known[item.key] or asking[item.key] or item.id <= 0 then
		return
	end
	asking[item.key] = true
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfoAsync(
				item.id,
				if item.kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
			)
		end)
		asking[item.key] = nil
		local price = if ok and type(info) == "table" then (info :: any).PriceInRobux else nil
		if type(price) == "number" then
			known[item.key] = price
			for listener in table.clone(listeners) do
				task.spawn(listener)
			end
		end
	end)
end

-- Calls `changed` when a price arrives. Returns a disconnect.
function Prices.watch(items: { Shop.Item }, changed: () -> ()): () -> ()
	listeners[changed] = true
	for _, item in items do
		ask(item)
	end
	return function()
		listeners[changed] = nil
	end
end

return Prices
