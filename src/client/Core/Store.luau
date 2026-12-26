--!strict
-- App state that more than one screen cares about. Keys: profile, settings, room, counts, queue.
local Store = {}

local values: { [string]: any } = {}
local watchers: { [string]: { [(any) -> ()]: boolean? } } = {}

function Store.get(key: string): any
	return values[key]
end

function Store.set(key: string, value: any)
	values[key] = value
	for watcher in table.clone(watchers[key] or {}) do
		task.spawn(watcher, value)
	end
end

-- Calls `watcher` now (if there is a value) and on every change. Returns a disconnect.
function Store.watch(key: string, watcher: (any) -> ()): () -> ()
	local set = watchers[key] or {}
	watchers[key] = set
	set[watcher] = true
	if values[key] ~= nil then
		task.spawn(watcher, values[key])
	end
	return function()
		set[watcher] = nil
	end
end

return Store
