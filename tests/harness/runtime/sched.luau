--!nocheck
-- Virtual-time scheduler and RBXScriptSignal.
local D = require("./datatypes")

local Sched = {}
Sched.__index = Sched

function Sched.new(world)
	return setmetatable({
		world = world,
		now = 0,
		heap = {},
		seq = 0,
		deferred = {},
		threadCtx = setmetatable({}, { __mode = "k" }),
		cancelled = setmetatable({}, { __mode = "k" }),
	}, Sched)
end

local function less(a, b)
	if a.t == b.t then
		return a.seq < b.seq
	end
	return a.t < b.t
end

local function push(h, e)
	local i = #h + 1
	h[i] = e
	while i > 1 do
		local p = i // 2
		if not less(h[i], h[p]) then
			break
		end
		h[i], h[p] = h[p], h[i]
		i = p
	end
end

local function pop(h)
	local top = h[1]
	local last = table.remove(h)
	local n = #h
	if n > 0 then
		h[1] = last
		local i = 1
		while true do
			local c = i * 2
			if c > n then
				break
			end
			if c < n and less(h[c + 1], h[c]) then
				c += 1
			end
			if not less(h[c], h[i]) then
				break
			end
			h[i], h[c] = h[c], h[i]
			i = c
		end
	end
	return top
end

-- Resume `co` in context `ctx`, collecting uncaught errors.
function Sched:resume(ctx, co, ...)
	if (ctx and ctx.dead) or self.cancelled[co] then
		return
	end
	if coroutine.status(co) ~= "suspended" then
		return
	end
	self.threadCtx[co] = ctx
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		self.world:recordError(ctx, err, debug.traceback(co))
	end
end

function Sched:toThread(f)
	if type(f) == "thread" then
		return f
	end
	assert(type(f) == "function", "invalid argument #1 to task (function or thread expected)")
	return coroutine.create(f)
end

function Sched:spawn(ctx, f, ...)
	local co = self:toThread(f)
	self:resume(ctx, co, ...)
	return co
end

-- Run host function `fn` at time now+delay (fn is not a coroutine).
function Sched:at(ctx, delay, fn)
	self.seq += 1
	push(self.heap, { t = self.now + delay, seq = self.seq, ctx = ctx, fn = fn })
end

function Sched:delay(ctx, seconds, f, ...)
	local co = self:toThread(f)
	local args = table.pack(...)
	self:at(ctx, math.max(seconds or 0, 0), function()
		self:resume(ctx, co, table.unpack(args, 1, args.n))
	end)
	return co
end

function Sched:defer(ctx, f, ...)
	local co = self:toThread(f)
	table.insert(self.deferred, { ctx, co, table.pack(...) })
	return co
end

function Sched:wait(ctx, seconds)
	local co = coroutine.running()
	assert(coroutine.isyieldable(), "attempt to yield outside a coroutine (use ctx:run(fn) in tests)")
	local start = self.now
	self:at(ctx, math.max(seconds or 0, 0), function()
		self:resume(ctx, co, self.now - start)
	end)
	return coroutine.yield()
end

function Sched:cancel(co)
	self.cancelled[co] = true
	if coroutine.status(co) == "suspended" then
		coroutine.close(co)
	end
end

function Sched:runDeferred()
	local n = 0
	while #self.deferred > 0 do
		local list = self.deferred
		self.deferred = {}
		for _, d in list do
			self:resume(d[1], d[2], table.unpack(d[3], 1, d[3].n))
		end
		n += 1
		assert(n < 100, "task.defer re-entrancy limit exceeded")
	end
end

-- Run all timers due at or before self.now that were scheduled before this call.
function Sched:runDue()
	local limit = self.seq
	local held = {}
	local heap = self.heap
	while heap[1] and heap[1].t <= self.now + 1e-9 do
		local e = pop(heap)
		if e.seq > limit then
			table.insert(held, e)
		else
			if not (e.ctx and e.ctx.dead) then
				e.fn()
				self:runDeferred()
			end
		end
	end
	for _, e in held do
		push(heap, e)
	end
end

---- Signals
local Signal = { __rbxtype = "RBXScriptSignal" }
local Connection = { __rbxtype = "RBXScriptConnection" }
Signal.__index = Signal
Connection.__index = Connection

function Sched:signal(ctx, onConnect)
	return setmetatable({ _sched = self, _ctx = ctx, _list = {}, _onConnect = onConnect }, Signal)
end

function Signal:Connect(fn)
	assert(type(fn) == "function", "Attempt to connect failed: Passed value is not a function")
	local c = setmetatable({ Connected = true, _fn = fn, _signal = self }, Connection)
	table.insert(self._list, c)
	if self._onConnect then
		self._onConnect(self)
	end
	return c
end
Signal.ConnectParallel = Signal.Connect

function Signal:Once(fn)
	assert(type(fn) == "function", "Attempt to connect failed: Passed value is not a function")
	local c
	c = self:Connect(function(...)
		if c.Connected then
			c:Disconnect()
			fn(...)
		end
	end)
	return c
end

function Signal:Wait()
	local co = coroutine.running()
	assert(coroutine.isyieldable(), "attempt to yield outside a coroutine")
	self:Once(function(...)
		self._sched:resume(self._ctx, co, ...)
	end)
	return coroutine.yield()
end

function Connection:Disconnect()
	if not self.Connected then
		return
	end
	self.Connected = false
	local list = self._signal._list
	local i = table.find(list, self)
	if i then
		table.remove(list, i)
	end
end

function Sched:has(sig)
	return sig ~= nil and #sig._list > 0
end

function Sched:fire(sig, ...)
	if sig == nil or #sig._list == 0 then
		return
	end
	local ctx = sig._ctx
	if ctx and ctx.dead then
		return
	end
	for _, c in table.clone(sig._list) do
		if c.Connected then
			self:resume(ctx, coroutine.create(c._fn), ...)
		end
	end
end

function Sched.disconnectAll(sig)
	for _, c in sig._list do
		c.Connected = false
	end
	table.clear(sig._list)
end

return Sched
