--!nocheck
-- Worlds, contexts (one DataModel per server/client), source tree, require, replication, players.
local D = require("./datatypes")
local Sched = require("./sched")
local I = require("./instance")
local L = require("./layout")
local N = require("./net")
local J = require("./json")

local data = I.data
local W = {}
local World = {}
World.__index = World
local Ctx = {}
W.Ctx = Ctx
local Server = {}
local Client = {}
W.Server, W.Client, W.World = Server, Client, World

W.sources = {} -- rel -> {path, source}; set by the runner
W.current = {} -- worlds created by the running test

local EPOCH = 1767225600 -- 2026-01-01T00:00:00Z

function W.new(opts)
	opts = opts or {}
	D.resetRandomSeed()
	local self = setmetatable({
		opts = opts,
		latency = opts.latency or 0.05,
		inset = opts.inset or 58,
		errors = {},
		logs = {},
		servers = {},
		clients = {},
		friends = {},
		users = {},
		jobCount = 0,
		guidCount = 0,
		cloud = {},
		expected = false,
	}, World)
	self.sched = Sched.new(self)
	self.sched.threadCtx = W.threadCtx
	local files = W.sources
	if opts.files then
		files = {}
		for rel, src in opts.files do
			files[rel] = { path = rel, source = src }
		end
	end
	-- `pictures = true` gives the icon sheets in Ui/Images ids the screenshots can draw;
	-- otherwise they have none, which tests what shows when pictures cannot load.
	local images = "client/Ui/Images.luau"
	if files[images] then
		files = table.clone(files)
		local source = string.gsub(
			files[images].source,
			'%["(%a+%-%w+)"%] = "[^"]*"',
			if opts.pictures then '["%1"] = "rbxasset://harness/%1.png"' else '["%1"] = ""'
		)
		files[images] = { path = files[images].path, source = source }
	end
	self.files = files
	table.insert(W.current, self)
	return self
end

function World:now()
	return self.sched.now
end
function World:epoch()
	return EPOCH + self.sched.now
end

function World:log(ctx, level, msg)
	local name = ctx and ctx.name or "harness"
	table.insert(self.logs, { context = name, level = level, message = msg })
	if level == "warn" then
		print(`[warn][{name}] {msg}`)
	elseif self.opts.verbose then
		print(`[{name}] {msg}`)
	end
end

W.tracebacks = setmetatable({}, { __mode = "k" })

function World:recordError(ctx, err, trace)
	local name = ctx and ctx.name or "harness"
	local msg = tostring(err)
	trace = W.tracebacks[err] or trace
	table.insert(self.errors, { context = name, message = msg, traceback = trace })
	print(`[error][{name}] {msg}\n{trace or ""}`)
end

function World:expectErrors()
	self.expected = true
end

-- Roblox's purchase box closing, as the server hears it. It does not change what
-- the player owns: set `world.passes` for that.
function World:passPromptFinished(server, userId, passId, wasPurchased)
	server:run(function()
		local service = server.game:GetService("MarketplaceService")
		local player = server.game:GetService("Players"):GetPlayerByUserId(userId)
		I.fire(service, "PromptGamePassPurchaseFinished", player, passId, wasPurchased)
	end)
end

function World:setFriends(a, b, value)
	if value == nil then
		value = true
	end
	self.friends[a] = self.friends[a] or {}
	self.friends[b] = self.friends[b] or {}
	self.friends[a][b] = value or nil
	self.friends[b][a] = value or nil
end

function World:registerUser(userId, name, displayName)
	self.users[userId] = { name = name, displayName = displayName or name }
end

---- frames
local function eachCtx(self, fn)
	for _, s in table.clone(self.servers) do
		fn(s)
	end
	for _, c in table.clone(self.clients) do
		fn(c.ctx)
	end
end

function World:step(dt)
	dt = dt or 1 / 60
	local sched = self.sched
	sched.now += dt
	eachCtx(self, function(ctx)
		if ctx.dead then
			return
		end
		local run = data(ctx.services.RunService).signals
		if ctx.kind == "client" then
			sched:fire(run.PreRender, dt)
			sched:fire(run.RenderStepped, dt)
			if ctx.renderSteps then
				for _, b in table.clone(ctx.renderSteps) do
					sched:spawn(ctx, b.fn, dt)
				end
			end
		end
		sched:fire(run.PreAnimation, dt)
		sched:fire(run.Stepped, sched.now - ctx.started, dt)
		sched:fire(run.PreSimulation, dt)
		if ctx.stepTweens then
			ctx.stepTweens(ctx, dt)
		end
	end)
	sched:runDue()
	eachCtx(self, function(ctx)
		if ctx.dead then
			return
		end
		local run = data(ctx.services.RunService).signals
		sched:fire(run.PostSimulation, dt)
		sched:fire(run.Heartbeat, dt)
		L.flush(ctx)
	end)
	sched:runDeferred()
end

function World:advance(seconds, opts)
	local dt = opts and opts.dt or 1 / 60
	local target = self.sched.now + seconds
	while self.sched.now < target - 1e-6 do
		self:step(math.min(dt, target - self.sched.now))
	end
end

-- Run fn in a context thread and advance until it returns.
function World:run(ctx, fn, ...)
	local done, results = false, nil
	local args = table.pack(...)
	self.sched:spawn(ctx, function()
		results = table.pack(xpcall(fn, function(e)
			return `{e}\n{debug.traceback()}`
		end, table.unpack(args, 1, args.n)))
		done = true
	end)
	self.sched:runDeferred()
	local limit = self.sched.now + 120
	while not done and self.sched.now < limit and not ctx.dead do
		self:step()
	end
	if not done then
		error("ctx:run did not finish within 120 virtual seconds", 3)
	end
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

---- source tree
local function scriptClass(file)
	for suffix, class in { [".server.luau"] = "Script", [".client.luau"] = "LocalScript" } do
		if file:sub(-#suffix) == suffix then
			return file:sub(1, -#suffix - 1), class
		end
	end
	if file:sub(-5) == ".luau" then
		return file:sub(1, -6), "ModuleScript"
	elseif file:sub(-4) == ".lua" then
		return file:sub(1, -5), "ModuleScript"
	elseif file:sub(-4) == ".txt" then
		return file:sub(1, -5), "StringValue"
	elseif file:sub(-5) == ".json" then
		return file:sub(1, -6), "ModuleScript"
	end
	return nil
end

-- Build the instances for one top-level source dir under `parent`, named `name`.
function Ctx:buildTree(top, parent, name, netPrefix)
	local inits, rels = {}, {}
	for rel, f in self.world.files do
		if rel:sub(1, #top + 1) == top .. "/" then
			table.insert(rels, rel)
			local dir, file = rel:match("^(.*)/([^/]+)$")
			local base, class = scriptClass(file)
			if base == "init" then
				inits[dir] = { class = class, file = f, rel = rel }
			end
		end
	end
	table.sort(rels)
	local nodes = {}
	local function make(class, nm, par, key, file)
		local inst = I.create(self, class, nm)
		local d = data(inst)
		if file then
			if class == "StringValue" then
				d.props.Value = file.source
			else
				d.source, d.path, d.json = file.source, file.path, file.path:sub(-5) == ".json"
			end
		end
		if netPrefix then
			d.netid = netPrefix .. key
			d.static = true
			self.net[d.netid] = inst
		end
		I.setParent(inst, d, par)
		return inst
	end
	local function dirNode(dir)
		if nodes[dir] then
			return nodes[dir]
		end
		local par, nm = parent, name
		if dir ~= top then
			local up, leaf = dir:match("^(.*)/([^/]+)$")
			par, nm = dirNode(up), leaf
		end
		local init = inits[dir]
		nodes[dir] = make(init and init.class or "Folder", nm, par, dir, init and init.file)
		return nodes[dir]
	end
	dirNode(top)
	for _, rel in rels do
		local dir, file = rel:match("^(.*)/([^/]+)$")
		local base, class = scriptClass(file)
		if class and base ~= "init" then
			make(class, base, dirNode(dir), `{dir}/{base}`, self.world.files[rel])
		else
			dirNode(dir)
		end
	end
	return nodes[top]
end

---- require
local function resolvePath(ctx, from, path)
	if not from then
		error(`require("{path}") needs a script`, 0)
	end
	local cur
	local rest
	if path:sub(1, 2) == "./" then
		cur, rest = from.Parent, path:sub(3)
	elseif path:sub(1, 3) == "../" then
		cur, rest = from.Parent and from.Parent.Parent, path:sub(4)
	elseif path == "@self" or path:sub(1, 6) == "@self/" then
		cur, rest = from, path:sub(7)
	elseif path:sub(1, 6) == "@game/" then
		cur, rest = ctx.game, path:sub(7)
	else
		error(`require("{path}"): path must start with ./ ../ or @self/`, 0)
	end
	for seg in rest:gmatch("[^/]+") do
		if cur == nil then
			break
		end
		if seg == ".." then
			cur = cur.Parent
		elseif seg ~= "." then
			cur = cur:FindFirstChild(seg)
		end
	end
	if not cur then
		error(`require("{path}"): module not found from {I.fullName(from)}`, 0)
	end
	return cur
end

function Ctx:require(target, from)
	if type(target) == "string" then
		target = resolvePath(self, from, target)
	end
	if not I.isInstance(target) then
		error("Attempted to call require with invalid argument(s).", 3)
	end
	local d = data(target)
	if d.class ~= "ModuleScript" or not d.source then
		error(`require: {I.fullName(target)} is not a ModuleScript with source`, 3)
	end
	assert(d.ctx == self, "harness: require of a ModuleScript from another context")
	local co = coroutine.running()
	local entry = self.modules[target]
	if entry then
		if entry.state == "done" then
			return entry.value
		elseif entry.state == "failed" then
			error("Requested module experienced an error while loading", 3)
		elseif entry.loaders[co] then
			error(`Cyclic require of {d.path}`, 3)
		end
		table.insert(entry.waiters, co)
		coroutine.yield()
		return self:require(target)
	end
	entry = { state = "loading", waiters = {}, loaders = { [co] = true } }
	self.modules[target] = entry
	local ok, result = xpcall(function()
		if d.json then
			return J.decode(d.source)
		end
		local fn = self:compile(target)
		local r = table.pack(fn())
		if r.n ~= 1 then
			error(`Module code did not return exactly one value ({d.path})`, 0)
		end
		return r[1]
	end, function(e)
		if type(e) == "string" and not W.tracebacks[e] then
			W.tracebacks[e] = debug.traceback()
		end
		return e
	end)
	entry.state = ok and "done" or "failed"
	entry.value = result
	for _, w in entry.waiters do
		self.world.sched:defer(self, w)
	end
	if not ok then
		error(result, 0)
	end
	return result
end

function Ctx:compile(script)
	local d = data(script)
	local fn, err = loadstring(d.source, "@" .. d.path)
	if not fn then
		error(err, 0)
	end
	local env = setmetatable({
		script = script,
		require = function(t)
			return self:require(t, script)
		end,
	}, { __index = self.globals })
	setfenv(fn, env)
	return fn
end

function Ctx:runScripts(root, class)
	local list = {}
	for _, x in I.descendants(root, {}) do
		if data(x).class == class and data(x).source and x.Disabled ~= true and x.Enabled then
			table.insert(list, x)
		end
	end
	table.sort(list, function(a, b)
		return data(a).path < data(b).path
	end)
	for _, s in list do
		self.world.sched:spawn(self, function()
			self:compile(s)()
		end)
		self.world.sched:runDeferred()
	end
end

---- globals
local base = {}
for _, k in
	{
		"assert",
		"error",
		"getfenv",
		"getmetatable",
		"ipairs",
		"next",
		"newproxy",
		"pairs",
		"pcall",
		"rawequal",
		"rawget",
		"rawlen",
		"rawset",
		"select",
		"setfenv",
		"setmetatable",
		"tonumber",
		"tostring",
		"unpack",
		"xpcall",
		"math",
		"string",
		"table",
		"coroutine",
		"bit32",
		"utf8",
		"buffer",
		"debug",
		"vector",
	}
do
	base[k] = getfenv()[k]
end
base.math = table.clone(math)
base.utf8 = table.clone(utf8)
base.utf8.graphemes = require("./text").graphemes
base.typeof = D.typeof
local rawType = type
base.type = function(v)
	if rawType(v) == "table" then
		local t = D.rbxtype(v)
		if t then
			return t == "Vector3" and "vector" or "userdata"
		end
	end
	return rawType(v)
end
base.Enum = D.Enum
for _, k in
	{
		"Vector2",
		"Vector3",
		"CFrame",
		"UDim",
		"UDim2",
		"Color3",
		"ColorSequence",
		"ColorSequenceKeypoint",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"NumberRange",
		"Rect",
		"TweenInfo",
		"Font",
		"Random",
		"RaycastParams",
	}
do
	base[k] = D[k]
end
W.baseGlobals = base
-- context of each thread the harness has resumed (lets spec code see the globals of the context it runs in)
W.threadCtx = setmetatable({}, { __mode = "k" })

function Ctx:makeGlobals()
	local ctx, world, sched = self, self.world, self.world.sched
	local g = setmetatable({}, { __index = base })
	self.globals = g
	g.game = self.game
	g.workspace = self.services.Workspace
	g.Instance = {
		new = function(class, parent)
			return I.new(ctx, class, parent)
		end,
	}
	local task = {
		spawn = function(f, ...)
			return sched:spawn(ctx, f, ...)
		end,
		defer = function(f, ...)
			return sched:defer(ctx, f, ...)
		end,
		delay = function(s, f, ...)
			return sched:delay(ctx, s, f, ...)
		end,
		wait = function(s)
			return sched:wait(ctx, s)
		end,
		cancel = function(co)
			sched:cancel(co)
		end,
		synchronize = function() end,
		desynchronize = function() end,
	}
	g.task = task
	g.require = function(t)
		return ctx:require(t)
	end
	g.wait = task.wait
	g.spawn = function(f)
		task.defer(f)
	end
	g.delay = task.delay
	local function fmt(...)
		local t = table.pack(...)
		for i = 1, t.n do
			t[i] = tostring(t[i])
		end
		return table.concat(t, " ", 1, t.n)
	end
	g.print = function(...)
		world:log(ctx, "print", fmt(...))
	end
	g.warn = function(...)
		world:log(ctx, "warn", fmt(...))
	end
	local function clock()
		return sched.now - ctx.started
	end
	g.os = {
		clock = clock,
		time = function(t)
			if t then
				return os.time(t)
			end
			return math.floor(world:epoch())
		end,
		date = function(f, t)
			return os.date(f, t or math.floor(world:epoch()))
		end,
		difftime = function(a, b)
			return a - b
		end,
	}
	g.tick = function()
		return world:epoch()
	end
	g.time = clock
	g.elapsedTime = clock
	g.DateTime = D.DateTimeFor(function()
		return world:epoch()
	end)
	g._G = {}
	g.shared = {}
end

---- contexts
local services = {
	"Workspace",
	"Players",
	"ReplicatedStorage",
	"ReplicatedFirst",
	"ServerScriptService",
	"ServerStorage",
	"StarterGui",
	"StarterPlayer",
	"SoundService",
	"Lighting",
	"TweenService",
	"RunService",
	"UserInputService",
	"GuiService",
	"HapticService",
	"ContentProvider",
	"TextService",
	"HttpService",
	"DataStoreService",
	"MemoryStoreService",
	"MessagingService",
	"TeleportService",
	"SocialService",
	"LocalizationService",
	"CollectionService",
	"ContextActionService",
	"MarketplaceService",
}

local function newContext(world, kind, name, opts)
	local ctx = setmetatable({
		world = world,
		kind = kind,
		sched = world.sched,
		name = name,
		started = world.sched.now,
		layoutVersion = 0,
		watch = {},
		modules = {},
		net = {},
		services = {},
		tagged = {},
		tagSignals = {},
		inset = world.inset,
		opts = opts or {},
		viewport = opts and opts.viewport or D.Vector2.new(1280, 720),
	}, { __index = Ctx })
	ctx.isServer = kind == "server"
	local game = I.create(ctx, "DataModel", "Game")
	ctx.game = game
	for _, s in services do
		local inst = I.create(ctx, s)
		ctx.services[s] = inst
		I.setParent(inst, data(inst), game)
	end
	local function fixed(inst, netid)
		data(inst).netid = netid
		data(inst).static = true
		ctx.net[netid] = inst
	end
	fixed(ctx.services.ReplicatedStorage, "RS")
	fixed(ctx.services.Players, "Players")
	local camera = I.create(ctx, "Camera")
	data(camera).props.ViewportSize = ctx.viewport
	I.setParent(camera, data(camera), ctx.services.Workspace)
	data(ctx.services.Workspace).props.CurrentCamera = camera
	ctx.camera = camera
	local sps = I.create(ctx, "StarterPlayerScripts")
	I.setParent(sps, data(sps), ctx.services.StarterPlayer)
	ctx.starterPlayerScripts = sps

	ctx.onTag = function(inst, tag, added)
		local set = ctx.tagged[tag]
		if not set then
			set = {}
			ctx.tagged[tag] = set
		end
		if added then
			table.insert(set, inst)
		else
			local i = table.find(set, inst)
			if i then
				table.remove(set, i)
			end
		end
		local sigs = ctx.tagSignals[tag]
		local s = sigs and sigs[added and "added" or "removed"]
		if s then
			world.sched:fire(s, inst)
		end
	end
	ctx.onSignalConnect = function(inst, ev)
		if ev:sub(1, 8) == "Absolute" or ev == "TextBounds" then
			ctx.watch[inst] = ctx.watch[inst] or {}
			ctx.watch[inst][ev] = inst[ev]
		elseif (ev == "OnClientEvent" or ev == "OnServerEvent") and data(inst).queue then
			world.sched:at(ctx, 0, function()
				ctx.flushRemote(inst)
			end)
		end
	end
	return ctx
end

---- replication (server -> clients)
local replicable = {
	Folder = true,
	Configuration = true,
	RemoteEvent = true,
	UnreliableRemoteEvent = true,
	RemoteFunction = true,
	BindableEvent = true,
	BindableFunction = true,
	StringValue = true,
	IntValue = true,
	NumberValue = true,
	BoolValue = true,
	ObjectValue = true,
	Color3Value = true,
	Vector3Value = true,
	CFrameValue = true,
	Model = true,
	Player = true,
	Sound = true,
	ModuleScript = true,
}

local function clientsOf(world, server)
	local r = {}
	for _, c in world.clients do
		if c.ctx.server == server and not c.ctx.dead then
			table.insert(r, c.ctx)
		end
	end
	return r
end

local function send(server, apply, except)
	local world = server.world
	for _, c in clientsOf(world, server) do
		if c ~= except then
			world.sched:at(c, world.latency, function()
				apply(c)
			end)
		end
	end
end

local function packProps(d)
	local r = {}
	for k, v in d.props do
		if I.isInstance(v) then
			r[k] = { net = data(v).netid }
		else
			r[k] = { v = v }
		end
	end
	return r
end

local function applyProps(c, inst, props)
	for k, p in props do
		local v = p.v
		if p.net then
			v = c.net[p.net]
		end
		I.set(inst, k, v)
	end
end

local function createMessage(inst)
	local d = data(inst)
	local m = {
		id = d.netid,
		class = d.class,
		name = d.name,
		parent = data(d.parent).netid,
		props = packProps(d),
		attrs = table.clone(d.attrs),
		tags = table.clone(d.tags),
	}
	return function(c)
		local parent = c.net[m.parent]
		if not parent then
			return
		end
		local x = c.net[m.id]
		if not x then
			x = I.create(c, m.class, m.name)
			local xd = data(x)
			xd.netid = m.id
			c.net[m.id] = x
			applyProps(c, x, m.props)
			xd.attrs = table.clone(m.attrs)
			for tag in m.tags do
				x:AddTag(tag)
			end
			I.setParent(x, xd, parent)
			if m.class == "Player" then
				I.fire(c.services.Players, "PlayerAdded", x)
			end
		end
	end
end

local function removeMessage(id)
	return function(c)
		local x = c.net[id]
		if x then
			if data(x).class == "Player" then
				I.fire(c.services.Players, "PlayerRemoving", x)
			end
			c.net[id] = nil
			x:Destroy()
		end
	end
end

local netCounter = 0
local function replicate(server, inst, out)
	local d = data(inst)
	if d.static or not replicable[d.class] then
		return
	end
	if not d.netid then
		netCounter += 1
		d.netid = "N" .. netCounter
	end
	server.net[d.netid] = inst
	table.insert(out, createMessage(inst))
	for _, ch in d.children do
		replicate(server, ch, out)
	end
end

local function unreplicate(server, inst)
	local d = data(inst)
	if d.netid and not d.static then
		server.net[d.netid] = nil
		d.netid = nil
	end
	for _, ch in d.children do
		unreplicate(server, ch)
	end
end

local function installReplication(server)
	server.onParent = function(inst, old, new)
		local d = data(inst)
		if new and data(new).netid and replicable[d.class] and not d.static then
			if d.netid and old and data(old).netid then
				local id, pid = d.netid, data(new).netid
				send(server, function(c)
					local x, p = c.net[id], c.net[pid]
					if x and p then
						x.Parent = p
					end
				end)
			else
				local out = {}
				replicate(server, inst, out)
				for _, m in out do
					send(server, m)
				end
			end
		elseif d.netid and not d.static then
			local id = d.netid
			unreplicate(server, inst)
			send(server, removeMessage(id))
		end
	end
	server.onProp = function(inst, prop, value)
		local d = data(inst)
		if not d.netid or d.static then
			return
		end
		local id = d.netid
		local packed
		if I.isInstance(value) then
			packed = { net = data(value).netid }
		else
			packed = { v = value }
		end
		send(server, function(c)
			local x = c.net[id]
			if x then
				if prop == "Name" then
					x.Name = value
				else
					applyProps(c, x, { [prop] = packed })
				end
			end
		end)
	end
	server.onAttr = function(inst, name, value)
		local id = data(inst).netid
		if id then
			send(server, function(c)
				local x = c.net[id]
				if x then
					x:SetAttribute(name, value)
				end
			end)
		end
	end
end

-- apply the current server state to a freshly joined client, without latency
local function snapshot(server, c)
	local function walk(inst)
		for _, ch in data(inst).children do
			local d = data(ch)
			if d.netid then
				if d.static then
					local x = c.net[d.netid]
					if x then
						data(x).attrs = table.clone(d.attrs)
					end
				else
					createMessage(ch)(c)
				end
			end
			walk(ch)
		end
	end
	for _, root in { server.services.ReplicatedStorage, server.services.Players } do
		walk(root)
	end
end

---- servers
local serverMT = {
	__index = function(self, k)
		local m = Server[k]
		if m then
			return m
		end
		local ctx = self.ctx
		if k == "workspace" then
			return ctx.services.Workspace
		elseif k == "jobId" then
			return ctx.jobId
		end
		return ctx.services[k] or ctx[k]
	end,
}

function World:startServer(jobId, opts)
	opts = opts or {}
	self.jobCount += 1
	jobId = jobId or `job-{self.jobCount}`
	local ctx = newContext(self, "server", `server {jobId}`, opts)
	ctx.jobId = jobId
	ctx.closeCallbacks = {}
	ctx.privateServerId = opts.privateServerId or ""
	ctx.placeId = opts.placeId or self.opts.placeId or 1000
	local gd = data(ctx.game)
	gd.props.JobId, gd.props.PlaceId, gd.props.PrivateServerId, gd.props.GameId =
		jobId, ctx.placeId, ctx.privateServerId, self.opts.gameId or 500
	gd.props.PrivateServerOwnerId = 0
	installReplication(ctx)
	ctx:makeGlobals()
	ctx:buildTree("shared", ctx.services.ReplicatedStorage, "Shared", "S:")
	ctx:buildTree("server", ctx.services.ServerScriptService, "Server", nil)
	ctx:buildTree("client", ctx.starterPlayerScripts, "Client", nil)
	local handle = setmetatable({ ctx = ctx, world = self }, serverMT)
	ctx.handle = handle
	table.insert(self.servers, ctx)
	ctx:runScripts(ctx.services.ServerScriptService, "Script")
	return handle
end

function World:findServer(pred)
	for _, s in self.servers do
		if pred(s) then
			return s.handle
		end
	end
	return nil
end

function World:serverByJobId(jobId)
	return self:findServer(function(s)
		return s.jobId == jobId
	end)
end

function Server:run(fn, ...)
	return self.world:run(self.ctx, fn, ...)
end

local function byPath(game, path)
	local cur = game
	for seg in path:gmatch("[^%.]+") do
		cur = cur:FindFirstChild(seg) or error(`no instance "{seg}" in path {path}`, 3)
	end
	return cur
end

function Server:find(path)
	return byPath(self.ctx.game, path)
end

local function requireFrom(handle, target)
	local ctx = handle.ctx
	if type(target) == "string" then
		target = byPath(ctx.game, target)
	end
	return handle.world:run(ctx, function()
		return ctx:require(target)
	end)
end
Server.require = requireFrom
Client.require = requireFrom

function Server:shutdown()
	local ctx, world = self.ctx, self.world
	if ctx.dead then
		return
	end
	ctx.closing = true
	for _, c in table.clone(world.clients) do
		if c.ctx.server == ctx then
			c:leave()
		end
	end
	local pending = 0
	for _, fn in ctx.closeCallbacks do
		pending += 1
		world.sched:spawn(ctx, function()
			fn(D.Enum.CloseReason.DeveloperShutdown)
			pending -= 1
		end)
	end
	local limit = world.sched.now + 30
	while pending > 0 and world.sched.now < limit do
		world:step()
	end
	if pending > 0 then
		world:log(ctx, "warn", "BindToClose callbacks did not finish within 30s")
	end
	ctx.dead = true
	table.remove(world.servers, table.find(world.servers, ctx))
	if world.onServerDead then
		world.onServerDead(ctx)
	end
end

---- clients
local clientMT = {
	__index = function(self, k)
		local m = Client[k]
		if m then
			return m
		end
		local ctx = self.ctx
		if k == "workspace" then
			return ctx.services.Workspace
		elseif k == "gui" then
			return ctx.playerGui
		elseif k == "server" then
			return ctx.server.handle
		end
		return ctx.services[k] or ctx[k]
	end,
}

function World:_connect(handle, serverCtx, info)
	local userId = info.UserId
	local name = info.Name or (self.users[userId] and self.users[userId].name) or `Player{userId}`
	local displayName = info.DisplayName or (self.users[userId] and self.users[userId].displayName) or name
	self.users[userId] = { name = name, displayName = displayName }
	assert(not serverCtx.dead, "server is shut down")

	local ctx = newContext(self, "client", `client {name}`, info)
	ctx.server = serverCtx
	ctx.handle = handle
	ctx.userId = userId
	ctx.invitePrompts = {}
	ctx.touch = info.touch
	if ctx.touch == nil then
		ctx.touch = math.min(ctx.viewport.X, ctx.viewport.Y) < 700
	end
	ctx.input = { keys = {}, mouse = D.Vector2.new(0, 0) }
	local gd = data(ctx.game)
	local sd = data(serverCtx.game)
	for _, k in { "JobId", "PlaceId", "PrivateServerId", "GameId", "PrivateServerOwnerId" } do
		gd.props[k] = sd.props[k]
	end
	ctx.jobId = serverCtx.jobId
	ctx:makeGlobals()
	ctx:buildTree("shared", ctx.services.ReplicatedStorage, "Shared", "S:")
	ctx:buildTree("client", ctx.starterPlayerScripts, "Client", nil)
	handle.ctx = ctx

	local function makePlayer(c)
		local p = I.create(c, "Player", name)
		local d = data(p)
		d.netid = "P" .. userId
		d.props.UserId, d.props.DisplayName = userId, displayName
		c.net[d.netid] = p
		return p
	end
	local sp = makePlayer(serverCtx)
	local spd = data(sp)
	spd.joinData = {
		SourceGameId = info.sourcePlaceId and sd.props.GameId or nil,
		SourcePlaceId = info.sourcePlaceId,
		TeleportData = info.teleportData,
		LaunchData = info.launchData,
		Members = info.members or {},
		ReferredByPlayerId = info.referredBy,
	}
	local sgui = I.create(serverCtx, "PlayerGui")
	I.setParent(sgui, data(sgui), sp)
	table.insert(self.clients, handle)
	I.setParent(sp, spd, serverCtx.services.Players)
	I.fire(serverCtx.services.Players, "PlayerAdded", sp)
	self.sched:runDeferred()

	snapshot(serverCtx, ctx)
	local me = ctx.net["P" .. userId]
	if not me then
		-- kicked during PlayerAdded
		me = makePlayer(ctx)
		I.setParent(me, data(me), ctx.services.Players)
	end
	data(me).joinData = spd.joinData
	ctx.player = me
	data(ctx.services.Players).props.LocalPlayer = me
	local pg = I.create(ctx, "PlayerGui")
	I.setParent(pg, data(pg), me)
	ctx.playerGui = pg
	local ps = I.create(ctx, "PlayerScripts")
	I.setParent(ps, data(ps), me)
	for _, child in data(ctx.starterPlayerScripts).children do
		child:Clone().Parent = ps
	end
	ctx.playerScripts = ps
	ctx:runScripts(ps, "LocalScript")
end

function Server:join(info)
	assert(info and info.UserId, "join needs a UserId")
	local world = self.world
	for _, c in world.clients do
		assert(c.ctx.userId ~= info.UserId or c.ctx.dead, `user {info.UserId} is already in a server`)
	end
	local handle = setmetatable({ world = world, info = info }, clientMT)
	world:_connect(handle, self.ctx, info)
	return handle
end

function World:_disconnect(handle)
	local ctx = handle.ctx
	if ctx.dead then
		return
	end
	local server = ctx.server
	local sp = server.net["P" .. ctx.userId]
	if sp then
		I.fire(server.services.Players, "PlayerRemoving", sp, D.Enum.PlayerExitReason.Unknown)
		self.sched:runDeferred()
		ctx.dead = true
		I.setParent(sp, data(sp), nil)
		server.net["P" .. ctx.userId] = nil
		send(server, removeMessage("P" .. ctx.userId))
	end
	ctx.dead = true
	table.remove(self.clients, table.find(self.clients, handle))
end

function Client:leave()
	self.world:_disconnect(self)
end

function Client:run(fn, ...)
	return self.world:run(self.ctx, fn, ...)
end

function Client:resize(viewport)
	local ctx = self.ctx
	ctx.viewport = viewport
	I.set(ctx.camera, "ViewportSize", viewport)
	ctx.layoutVersion += 1
end

return W
