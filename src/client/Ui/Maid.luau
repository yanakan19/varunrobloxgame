--!strict
-- Collects things to clean up together: connections, instances, functions, threads.
local Maid = {}
Maid.__index = Maid

export type Maid = typeof(setmetatable({} :: { items: { any } }, Maid))

function Maid.new(): Maid
	return setmetatable({ items = {} }, Maid)
end

function Maid.add<T>(self: Maid, item: T): T
	table.insert(self.items, item)
	return item
end

function Maid.clean(self: Maid)
	local items = self.items
	self.items = {}
	for i = #items, 1, -1 do
		local item = items[i]
		local kind = typeof(item)
		if kind == "RBXScriptConnection" then
			item:Disconnect()
		elseif kind == "Instance" then
			item:Destroy()
		elseif type(item) == "function" then
			task.spawn(item :: any)
		elseif kind == "thread" then
			pcall(task.cancel, item)
		elseif kind == "table" and item.clean then
			(items[i] :: any):clean()
		end
	end
end

return Maid
