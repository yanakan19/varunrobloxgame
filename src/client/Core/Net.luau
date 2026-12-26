--!strict
-- The client's side of the network surface in shared/Remotes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local TIMEOUT = 10

local Net = {}

local listeners: { [string]: { [(any) -> ()]: boolean? } } = {}
local folder: Instance? = nil

local function remote(name: string): any
	local found = folder or ReplicatedStorage:WaitForChild(Remotes.Folder, TIMEOUT)
	folder = found
	return if found then found:WaitForChild(name, TIMEOUT) else nil
end

-- Connects Push once. Subscribe with Net.on first: what arrived earlier is delivered now.
function Net.start()
	task.spawn(function()
		-- No timeout: a slow server must not leave the app deaf after a retry.
		local push: any = ReplicatedStorage:WaitForChild(Remotes.Folder):WaitForChild(Remotes.Push)
		push.OnClientEvent:Connect(function(kind: string, payload: any)
			for listener in table.clone(listeners[kind] or {}) do
				task.spawn(listener, payload)
			end
		end)
	end)
end

-- Returns a function that unsubscribes.
function Net.on(kind: Remotes.PushKind, listener: (any) -> ()): () -> ()
	local set = listeners[kind] or {}
	listeners[kind] = set
	set[listener] = true
	return function()
		set[listener] = nil
	end
end

-- Never errors and never hangs: failures come back as a Reply with friendly text.
function Net.call(op: Remotes.Op, payload: any?): Types.Reply
	local thread = coroutine.running()
	local done = false
	local function finish(reply: Types.Reply)
		if not done then
			done = true
			-- Deferred, so this is safe even when the call failed before we yielded.
			task.defer(thread, reply)
		end
	end
	local late: Types.Reply = { ok = false, err = "The server is taking too long. Try again." }
	task.delay(TIMEOUT, finish, late)
	task.spawn(function()
		local ok, reply = pcall(function(): any
			return remote(Remotes.Call):InvokeServer(op, payload or {})
		end)
		if ok and type(reply) == "table" then
			if not reply.ok and type(reply.err) ~= "string" then
				(reply :: any).err = "That did not work. Try again."
			end
			finish(reply)
		else
			finish({ ok = false, err = "Could not reach the server. Try again." })
		end
	end)
	return coroutine.yield()
end

function Net.act(matchId: string, action: any)
	task.spawn(function()
		local act = remote(Remotes.Act)
		if act then
			act:FireServer(matchId, action)
		end
	end)
end

return Net
