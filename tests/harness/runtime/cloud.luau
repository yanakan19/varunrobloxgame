--!nocheck
-- Cloud backends shared by all servers in a world: DataStore, MemoryStore, MessagingService, Teleport.
local D = require("./datatypes")
local I = require("./instance")
local N = require("./net")
local J = require("./json")
local W = require("./world")

local data, methods = I.data, I.methods
local Enum = D.Enum

local function ctxOf(inst)
	return data(inst).ctx
end

local function proxy(name, fields)
	return setmetatable(fields, {
		__rbxtype = "Instance",
		__index = function(_, k)
			error(`{tostring(k)} is not a valid member of {name}`, 2)
		end,
	})
end

local function server(ctx, what)
	if not ctx.isServer then
		error(`{what} can only be used on the server`, 3)
	end
end

local function cloud(world, kind)
	world.cloud[kind] = world.cloud[kind] or {}
	return world.cloud[kind]
end

---------------------------------------------------------------- DataStore
local function dsCall(ctx, op, store, key)
	local world = ctx.world
	world.sched:wait(ctx, world.opts.dsLatency or 0.05)
	if world.dataStoreFailure then
		local msg = world.dataStoreFailure(op, store, key, ctx.jobId)
		if msg then
			error(type(msg) == "string" and msg or "502: API Services rejected request (injected)", 0)
		end
	end
end

local function checkKey(key)
	assert(type(key) == "string" and #key > 0, "Key name can't be empty")
	assert(#key <= 50, "Key name is too long")
end

local function toStore(v)
	local packed = N.pack(v, "store")
	local s = J.encode(packed)
	assert(#s <= 4194304, "105: Serialized value is too large")
	return packed
end
local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local r = {}
	for k, x in v do
		r[k] = copy(x)
	end
	return r
end

local function keyInfo(e)
	return proxy("DataStoreKeyInfo", {
		CreatedTime = e.created,
		UpdatedTime = e.updated,
		Version = e.version,
		GetMetadata = function()
			return copy(e.meta)
		end,
		GetUserIds = function()
			return copy(e.userIds)
		end,
	})
end

local function write(world, bucket, key, value, userIds, meta)
	local old = bucket.keys[key]
	bucket.n += 1
	local t = math.floor(world:epoch() * 1000)
	local e = {
		value = value,
		userIds = copy(userIds or {}),
		meta = copy(meta or {}),
		created = old and old.created or t,
		updated = t,
		version = string.format("%016d.%010d.%016d.01", t, bucket.n, t),
	}
	bucket.keys[key] = e
	bucket.history[key] = bucket.history[key] or {}
	table.insert(bucket.history[key], e)
	return e
end

local function makeStore(ctx, name, scope, ordered)
	local world = ctx.world
	local id = `{ordered and "o" or "n"}\0{name}\0{scope or "global"}`
	local all = cloud(world, "data")
	all[id] = all[id] or { keys = {}, history = {}, n = 0 }
	local bucket = all[id]
	local store = {}
	function store.GetAsync(_, key)
		checkKey(key)
		dsCall(ctx, "GetAsync", name, key)
		local e = bucket.keys[key]
		if not e then
			return nil, nil
		end
		return copy(e.value), keyInfo(e)
	end
	function store.SetAsync(_, key, value, userIds, options)
		checkKey(key)
		if value == nil then
			error("Cannot store nil in data store", 0)
		end
		local v = toStore(value)
		assert(
			not ordered or (type(v) == "number" and v % 1 == 0),
			"OrderedDataStore values must be integers"
		)
		dsCall(ctx, "SetAsync", name, key)
		return write(world, bucket, key, v, userIds, options and options:GetMetadata()).version
	end
	function store.UpdateAsync(_, key, fn)
		checkKey(key)
		dsCall(ctx, "UpdateAsync", name, key)
		local e = bucket.keys[key]
		local co = coroutine.create(fn)
		world.sched.threadCtx[co] = ctx
		local r = table.pack(coroutine.resume(co, e and copy(e.value), e and keyInfo(e)))
		if not r[1] then
			world:recordError(ctx, r[2], debug.traceback(co))
			error(r[2], 0)
		end
		if coroutine.status(co) ~= "dead" then
			error("UpdateAsync transform function must not yield", 0)
		end
		if r[2] == nil then
			return nil
		end
		local v = toStore(r[2])
		local n = write(world, bucket, key, v, r[3], r[4])
		return copy(v), keyInfo(n)
	end
	function store.IncrementAsync(_, key, delta, userIds)
		checkKey(key)
		dsCall(ctx, "IncrementAsync", name, key)
		local e = bucket.keys[key]
		local v = (e and e.value or 0) + (delta or 1)
		write(world, bucket, key, v, userIds or (e and e.userIds), e and e.meta)
		return v
	end
	function store.RemoveAsync(_, key)
		checkKey(key)
		dsCall(ctx, "RemoveAsync", name, key)
		local e = bucket.keys[key]
		bucket.keys[key] = nil
		if not e then
			return nil, nil
		end
		return copy(e.value), keyInfo(e)
	end
	function store.GetVersionAsync(_, key, version)
		dsCall(ctx, "GetVersionAsync", name, key)
		for _, e in bucket.history[key] or {} do
			if e.version == version then
				return copy(e.value), keyInfo(e)
			end
		end
		return nil
	end
	function store.ListVersionsAsync(_, key)
		dsCall(ctx, "ListVersionsAsync", name, key)
		local page = {}
		for _, e in bucket.history[key] or {} do
			table.insert(page, { Version = e.version, CreatedTime = e.updated, IsDeleted = false })
		end
		return proxy("DataStoreVersionPages", {
			IsFinished = true,
			GetCurrentPage = function()
				return page
			end,
			AdvanceToNextPageAsync = function()
				error("No pages to advance to", 0)
			end,
		})
	end
	if ordered then
		function store.GetSortedAsync(_, ascending, pageSize, min, max)
			assert(pageSize > 0 and pageSize <= 100, "pageSize must be 1-100")
			dsCall(ctx, "GetSortedAsync", name, "")
			local list = {}
			for key, e in bucket.keys do
				if (not min or e.value >= min) and (not max or e.value <= max) then
					table.insert(list, { key = key, value = e.value })
				end
			end
			table.sort(list, function(a, b)
				if a.value ~= b.value then
					return (a.value < b.value) == ascending
				end
				return a.key < b.key
			end)
			local page = 1
			local pages
			pages = setmetatable({
				GetCurrentPage = function()
					return { table.unpack(list, (page - 1) * pageSize + 1, math.min(#list, page * pageSize)) }
				end,
				AdvanceToNextPageAsync = function()
					dsCall(ctx, "AdvanceToNextPageAsync", name, "")
					assert(page * pageSize < #list, "No pages to advance to")
					page += 1
				end,
			}, {
				__rbxtype = "Instance",
				__index = function(_, k)
					if k == "IsFinished" then
						return page * pageSize >= #list
					end
					return nil
				end,
			})
			return pages
		end
	end
	return proxy(ordered and "OrderedDataStore" or "DataStore", store)
end

local DSS = methods("DataStoreService")
function DSS.GetDataStore(self, name, scope)
	local ctx = ctxOf(self)
	server(ctx, "DataStoreService")
	assert(type(name) == "string" and #name > 0 and #name <= 50, "invalid DataStore name")
	return makeStore(ctx, name, scope, false)
end
function DSS.GetGlobalDataStore(self)
	return DSS.GetDataStore(self, "__global")
end
function DSS.GetOrderedDataStore(self, name, scope)
	local ctx = ctxOf(self)
	server(ctx, "DataStoreService")
	return makeStore(ctx, name, scope, true)
end
function DSS.GetRequestBudgetForRequestType()
	return 1000
end
methods("DataStoreOptions").SetExperimentalFeatures = function() end

---------------------------------------------------------------- MemoryStore
local MAX_EXPIRY = 3888000

local function msCall(ctx, op, name)
	local world = ctx.world
	world.sched:wait(ctx, world.opts.memoryLatency or 0.03)
	if world.memoryStoreFailure then
		local msg = world.memoryStoreFailure(op, name, ctx.jobId)
		if msg then
			error(type(msg) == "string" and msg or "InternalError: injected MemoryStore failure", 0)
		end
	end
end
local function expiry(world, exp)
	assert(
		type(exp) == "number" and exp >= 0 and exp <= MAX_EXPIRY,
		"expiration must be a number of seconds up to 45 days"
	)
	return world:now() + exp
end
local function msValue(v)
	assert(v ~= nil, "value cannot be nil")
	local p = N.pack(v, "store")
	assert(#J.encode(p) <= 32768, "ItemValueSizeTooLarge")
	return p
end
local function live(world, map, key)
	local e = map[key]
	if e and e.expires <= world:now() then
		map[key] = nil
		return nil
	end
	return e
end

local function sortRank(s)
	return type(s) == "number" and 1 or type(s) == "string" and 2 or 3
end
local function compare(s1, k1, s2, k2)
	local r1, r2 = sortRank(s1), sortRank(s2)
	if r1 ~= r2 then
		return r1 < r2 and -1 or 1
	end
	if s1 ~= s2 then
		return s1 < s2 and -1 or 1
	end
	if k1 ~= k2 and k1 and k2 then
		return k1 < k2 and -1 or 1
	end
	return 0
end

local function getBucket(world, kind, name)
	local all = cloud(world, kind)
	all[name] = all[name] or {}
	return all[name]
end

local MSS = methods("MemoryStoreService")
function MSS.GetSortedMap(self, name)
	local ctx = ctxOf(self)
	server(ctx, "MemoryStoreService")
	local world = ctx.world
	local map = getBucket(world, "sorted", name)
	local S = {}
	function S.GetAsync(_, key)
		msCall(ctx, "GetAsync", name)
		local e = live(world, map, key)
		if not e then
			return nil, nil
		end
		return copy(e.value), e.sortKey
	end
	function S.SetAsync(_, key, value, exp, sortKey)
		local v, x = msValue(value), expiry(world, exp)
		msCall(ctx, "SetAsync", name)
		local existed = live(world, map, key) ~= nil
		map[key] = { value = v, expires = x, sortKey = sortKey }
		return existed
	end
	function S.UpdateAsync(_, key, fn, exp)
		msCall(ctx, "UpdateAsync", name)
		local e = live(world, map, key)
		local value, sortKey = fn(e and copy(e.value), e and e.sortKey)
		if value == nil then
			return nil
		end
		map[key] = { value = msValue(value), expires = expiry(world, exp), sortKey = sortKey }
		return copy(map[key].value), sortKey
	end
	function S.RemoveAsync(_, key)
		msCall(ctx, "RemoveAsync", name)
		map[key] = nil
	end
	function S.GetRangeAsync(_, direction, count, lower, upper)
		assert(D.rbxtype(direction) == "EnumItem", "GetRangeAsync: direction must be Enum.SortDirection")
		assert(count >= 1 and count <= 200, "GetRangeAsync: count must be 1-200")
		msCall(ctx, "GetRangeAsync", name)
		local list = {}
		for key in map do
			local e = live(world, map, key)
			if e then
				local function past(bound, sign)
					if not bound then
						return true
					end
					if bound.sortKey ~= nil then
						local c = compare(e.sortKey, bound.key and key, bound.sortKey, bound.key)
						return c * sign > 0
					end
					return compare(nil, key, nil, bound.key) * sign > 0
				end
				if past(lower, 1) and past(upper, -1) then
					table.insert(list, { key = key, value = copy(e.value), sortKey = e.sortKey })
				end
			end
		end
		local asc = direction == Enum.SortDirection.Ascending
		table.sort(list, function(a, b)
			local c = compare(a.sortKey, a.key, b.sortKey, b.key)
			if asc then
				return c < 0
			end
			return c > 0
		end)
		while #list > count do
			table.remove(list)
		end
		return list
	end
	return proxy("MemoryStoreSortedMap", S)
end

function MSS.GetHashMap(self, name)
	local ctx = ctxOf(self)
	server(ctx, "MemoryStoreService")
	local world = ctx.world
	local map = getBucket(world, "hash", name)
	local H = {}
	function H.GetAsync(_, key)
		msCall(ctx, "GetAsync", name)
		local e = live(world, map, key)
		return e and copy(e.value)
	end
	function H.SetAsync(_, key, value, exp)
		local v, x = msValue(value), expiry(world, exp)
		msCall(ctx, "SetAsync", name)
		local existed = live(world, map, key) ~= nil
		map[key] = { value = v, expires = x }
		return existed
	end
	function H.UpdateAsync(_, key, fn, exp)
		msCall(ctx, "UpdateAsync", name)
		local e = live(world, map, key)
		local value = fn(e and copy(e.value))
		if value == nil then
			return nil
		end
		map[key] = { value = msValue(value), expires = expiry(world, exp) }
		return copy(map[key].value)
	end
	function H.RemoveAsync(_, key)
		msCall(ctx, "RemoveAsync", name)
		map[key] = nil
	end
	function H.ListItemsAsync(_, pageSize)
		msCall(ctx, "ListItemsAsync", name)
		local keys = {}
		for key in map do
			if live(world, map, key) then
				table.insert(keys, key)
			end
		end
		table.sort(keys)
		local page = 1
		return setmetatable({
			GetCurrentPage = function()
				local r = {}
				for i = (page - 1) * pageSize + 1, math.min(#keys, page * pageSize) do
					local e = map[keys[i]]
					if e then
						table.insert(r, { key = keys[i], value = copy(e.value) })
					end
				end
				return r
			end,
			AdvanceToNextPageAsync = function()
				msCall(ctx, "AdvanceToNextPageAsync", name)
				page += 1
			end,
		}, {
			__rbxtype = "Instance",
			__index = function(_, k)
				if k == "IsFinished" then
					return page * pageSize >= #keys
				end
				return nil
			end,
		})
	end
	return proxy("MemoryStoreHashMap", H)
end

function MSS.GetQueue(self, name, invisibility)
	local ctx = ctxOf(self)
	server(ctx, "MemoryStoreService")
	local world = ctx.world
	invisibility = invisibility or 30
	local q = getBucket(world, "queue", name)
	q.items = q.items or {}
	q.reads = q.reads or {}
	q.seq = q.seq or 0
	local Q = {}
	function Q.AddAsync(_, value, exp, priority)
		local v, x = msValue(value), expiry(world, exp)
		msCall(ctx, "AddAsync", name)
		q.seq += 1
		table.insert(q.items, { value = v, expires = x, priority = priority or 0, seq = q.seq, hidden = 0 })
		table.sort(q.items, function(a, b)
			if a.priority ~= b.priority then
				return a.priority > b.priority
			end
			return a.seq < b.seq
		end)
	end
	function Q.ReadAsync(_, count, allOrNothing, waitTimeout)
		assert(count >= 1 and count <= 100, "ReadAsync: count must be 1-100")
		msCall(ctx, "ReadAsync", name)
		waitTimeout = waitTimeout or -1
		local deadline = waitTimeout < 0 and math.huge or world:now() + waitTimeout
		while true do
			local found = {}
			for i = #q.items, 1, -1 do
				if q.items[i].expires <= world:now() then
					table.remove(q.items, i)
				end
			end
			for _, it in q.items do
				if it.hidden <= world:now() and #found < count then
					table.insert(found, it)
				end
			end
			if #found > 0 and (not allOrNothing or #found == count) then
				local values = {}
				for _, it in found do
					it.hidden = world:now() + invisibility
					table.insert(values, copy(it.value))
				end
				q.seq += 1
				local id = `read-{q.seq}`
				q.reads[id] = found
				return values, id
			end
			if world:now() >= deadline then
				return {}, nil
			end
			world.sched:wait(ctx, 0.5)
		end
	end
	function Q.RemoveAsync(_, id)
		msCall(ctx, "RemoveAsync", name)
		for _, it in q.reads[id] or {} do
			local i = table.find(q.items, it)
			if i then
				table.remove(q.items, i)
			end
		end
		q.reads[id] = nil
	end
	function Q.GetSizeAsync()
		msCall(ctx, "GetSizeAsync", name)
		return #q.items
	end
	return proxy("MemoryStoreQueue", Q)
end

---------------------------------------------------------------- MessagingService
local MS = methods("MessagingService")
function MS.PublishAsync(self, topic, message)
	local ctx = ctxOf(self)
	server(ctx, "PublishAsync")
	local world = ctx.world
	assert(type(topic) == "string" and #topic >= 1 and #topic <= 80, "Topic must be 1-80 characters")
	local packed = N.pack(message, "store")
	if #J.encode(packed) > 1024 then
		error("Message size cannot be more than 1kB", 2)
	end
	world.sched:wait(ctx, 0.02)
	if world.messagingFailure and world.messagingFailure(topic, message) then
		error("PublishAsync failed (injected)", 0)
	end
	for _, sub in table.clone(cloud(world, "subs")[topic] or {}) do
		world.sched:at(sub.ctx, world.opts.messagingLatency or 0.1, function()
			if sub.active then
				world.sched:spawn(sub.ctx, sub.fn, { Data = copy(packed), Sent = world:epoch() })
			end
		end)
	end
end
function MS.SubscribeAsync(self, topic, fn)
	local ctx = ctxOf(self)
	server(ctx, "SubscribeAsync")
	local subs = cloud(ctx.world, "subs")
	ctx.world.sched:wait(ctx, 0.02)
	subs[topic] = subs[topic] or {}
	local sub = { ctx = ctx, fn = fn, active = true }
	table.insert(subs[topic], sub)
	local conn = { __index = { Connected = true } }
	local r
	r = setmetatable({
		Connected = true,
		Disconnect = function()
			sub.active = false
			r.Connected = false
			local i = table.find(subs[topic], sub)
			if i then
				table.remove(subs[topic], i)
			end
		end,
	}, { __rbxtype = "RBXScriptConnection" })
	return r
end

---------------------------------------------------------------- Teleport
local TO = methods("TeleportOptions")
I.Defaults.TeleportOptions = {
	ServerInstanceId = "",
	ReservedServerAccessCode = "",
	ReservedServerId = "",
	ShouldReserveServer = false,
}
function TO.SetTeleportData(self, v)
	data(self).teleportData = N.pack(v, "remote")
end
function TO.GetTeleportData(self)
	return copy(data(self).teleportData)
end

local TP = methods("TeleportService")
local function reserve(world, placeId)
	local reserved = cloud(world, "reserved")
	world.cloud.reservedCount = (world.cloud.reservedCount or 0) + 1
	local n = world.cloud.reservedCount
	local code, psid = `access-{n}`, `private-{n}`
	reserved[code] = { privateServerId = psid, placeId = placeId, server = nil }
	return code, psid
end
function TP.ReserveServerAsync(self, placeId)
	local ctx = ctxOf(self)
	server(ctx, "ReserveServer")
	ctx.world.sched:wait(ctx, 0.1)
	return reserve(ctx.world, placeId)
end
TP.ReserveServer = TP.ReserveServerAsync

function TP.TeleportAsync(self, placeId, players, options)
	local ctx = ctxOf(self)
	server(ctx, "TeleportAsync")
	local world = ctx.world
	assert(type(placeId) == "number", "TeleportAsync: placeId must be a number")
	assert(
		type(players) == "table" and #players > 0 and #players <= 50,
		"TeleportAsync: players must be a non-empty array"
	)
	local od = options and data(options)
	local code = options and options.ReservedServerAccessCode or ""
	if options and options.ReservedServerId ~= "" then
		-- accepts either the access code or the private server id
		code = options.ReservedServerId
		for k, v in cloud(world, "reserved") do
			if v.privateServerId == code then
				code = k
			end
		end
	end
	local instanceId = options and options.ServerInstanceId or ""
	local should = options and options.ShouldReserveServer or false
	assert(
		(code ~= "" and 1 or 0) + (instanceId ~= "" and 1 or 0) + (should and 1 or 0) <= 1,
		"TeleportOptions: conflicting server options"
	)
	local teleportData = od and od.teleportData
	local psid = ""
	if should then
		code, psid = reserve(world, placeId)
	end
	local reservation = code ~= "" and cloud(world, "reserved")[code] or nil
	if code ~= "" then
		assert(reservation, "TeleportAsync: invalid reserved server access code")
		psid = reservation.privateServerId
	end
	local failure = world.teleportHook
		and world.teleportHook({
			placeId = placeId,
			players = players,
			serverInstanceId = instanceId,
			accessCode = code,
			teleportData = teleportData,
			from = ctx.jobId,
		})
	if type(failure) == "string" then
		error(failure, 0)
	end
	world.sched:wait(ctx, 0.1)
	local moving = {}
	for _, p in players do
		for _, c in world.clients do
			if c.ctx.server == ctx and c.ctx.userId == p.UserId then
				table.insert(moving, { client = c, player = p })
			end
		end
	end
	local function initFailed(m, result, msg)
		I.fire(self, "TeleportInitFailed", m.player, result, msg, placeId, options)
	end
	world.sched:at(nil, 2, function()
		local members = {}
		for _, m in moving do
			table.insert(members, m.client.ctx.userId)
		end
		for _, m in moving do
			local c = m.client
			if c.ctx.dead or c.ctx.server ~= ctx or ctx.dead then
				continue
			end
			if type(failure) == "table" then
				world.sched:spawn(
					ctx,
					initFailed,
					m,
					failure.result or Enum.TeleportResult.Failure,
					failure.message or "Teleport failed (injected)"
				)
				continue
			end
			local target
			if instanceId ~= "" then
				target = world:serverByJobId(instanceId)
				if not target then
					world.sched:spawn(
						ctx,
						initFailed,
						m,
						Enum.TeleportResult.GameEnded,
						"Server instance not found"
					)
					continue
				end
			elseif reservation then
				target = reservation.server
				if not target or target.ctx.dead then
					target = world:startServer(nil, { placeId = placeId, privateServerId = psid })
					reservation.server = target
				end
			else
				target = world:findServer(function(s)
					return s ~= ctx and s.placeId == placeId and s.privateServerId == "" and not s.closing
				end) or world:startServer(nil, { placeId = placeId })
			end
			local info = table.clone(c.info)
			info.teleportData = copy(teleportData)
			info.launchData = nil
			info.sourcePlaceId = ctx.placeId
			info.members = members
			info.Name, info.DisplayName = m.player.Name, m.player.DisplayName
			info.viewport = c.ctx.viewport
			info.touch = c.ctx.touch
			c.info = info
			world:_disconnect(c)
			world:_connect(c, target.ctx, info)
			c.ctx.teleportData = copy(teleportData)
		end
	end)
	return proxy("TeleportAsyncResult", { PrivateServerId = psid, ReservedServerAccessCode = code })
end
function TP.GetLocalPlayerTeleportData(self)
	return copy(ctxOf(self).teleportData)
end
function TP.GetPlayerPlaceInstanceAsync()
	error("harness: GetPlayerPlaceInstanceAsync not implemented", 2)
end
function TP.SetTeleportGui() end

return {}
