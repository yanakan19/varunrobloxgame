--!nocheck
-- Engine services, remotes, tweens.
local D = require("./datatypes")
local I = require("./instance")
local N = require("./net")
local J = require("./json")
local Text = require("./text")
local L = require("./layout")

local data, methods, getters, setters = I.data, I.methods, I.getters, I.setters
local Enum = D.Enum
local V2 = D.Vector2.new

local function ctxOf(inst)
	return data(inst).ctx
end
local function state(inst)
	local d = data(inst)
	d.state = d.state or {}
	return d.state
end
local function yieldFor(ctx, seconds)
	return ctx.world.sched:wait(ctx, seconds)
end

---- DataModel
local DM = methods("ServiceProvider")
function DM.GetService(self, name)
	local ctx = ctxOf(self)
	local s = ctx.services[name]
	if not s then
		error(`'{tostring(name)}' is not a valid Service name`, 2)
	end
	return s
end
DM.FindService = DM.GetService
local G = methods("DataModel")
function G.BindToClose(self, fn)
	local ctx = ctxOf(self)
	assert(ctx.isServer, "BindToClose can only be called on the server")
	assert(type(fn) == "function", "BindToClose expects a function")
	table.insert(ctx.closeCallbacks, fn)
end
function G.IsLoaded()
	return true
end

---- Workspace
local WS = methods("Workspace")
function WS.GetServerTimeNow(self)
	return ctxOf(self).world:epoch()
end
function WS.Raycast()
	return nil
end
getters("Workspace").DistributedGameTime = function(_, d)
	return d.ctx.world:now() - d.ctx.started
end

---- RunService
local RS = methods("RunService")
function RS.IsServer(self)
	return ctxOf(self).isServer
end
function RS.IsClient(self)
	return not ctxOf(self).isServer
end
function RS.IsStudio(self)
	return ctxOf(self).world.opts.studio == true
end
function RS.IsRunning()
	return true
end
function RS.IsRunMode()
	return false
end
function RS.IsEdit()
	return false
end
function RS.BindToRenderStep(self, name, priority, fn)
	local ctx = ctxOf(self)
	assert(not ctx.isServer, "BindToRenderStep can only be used on the client")
	ctx.renderSteps = ctx.renderSteps or {}
	table.insert(ctx.renderSteps, { name = name, priority = priority, fn = fn })
	table.sort(ctx.renderSteps, function(a, b)
		return a.priority < b.priority
	end)
end
function RS.UnbindFromRenderStep(self, name)
	local list = ctxOf(self).renderSteps or {}
	for i = #list, 1, -1 do
		if list[i].name == name then
			table.remove(list, i)
		end
	end
end

---- Players
local PS = methods("Players")
function PS.GetPlayers(self)
	local r = {}
	for _, c in data(self).children do
		if data(c).class == "Player" then
			table.insert(r, c)
		end
	end
	return r
end
function PS.GetPlayerByUserId(self, id)
	for _, p in PS.GetPlayers(self) do
		if p.UserId == id then
			return p
		end
	end
	return nil
end
function PS.GetPlayerFromCharacter()
	return nil
end
function PS.GetUserThumbnailAsync(self, userId, thumbType, size)
	yieldFor(ctxOf(self), 0.1)
	local t = thumbType and thumbType.Name or "HeadShot"
	local px = size and size.Name:match("%d+") or "150"
	return `rbxthumb://type={t == "HeadShot" and "AvatarHeadShot" or t}&id={userId}&w={px}&h={px}`, true
end
function PS.GetNameFromUserIdAsync(self, userId)
	local ctx = ctxOf(self)
	yieldFor(ctx, 0.1)
	local u = ctx.world.users[userId]
	if not u then
		error(`Players:GetNameFromUserIdAsync() failed: unknown user {userId} (use world:registerUser)`, 0)
	end
	return u.name
end
function PS.GetUserIdFromNameAsync(self, name)
	local ctx = ctxOf(self)
	yieldFor(ctx, 0.1)
	for id, u in ctx.world.users do
		if u.name:lower() == name:lower() then
			return id
		end
	end
	error("Players:GetUserIdFromNameAsync() failed: unknown user", 0)
end
I.Defaults.Players = { MaxPlayers = 50, CharacterAutoLoads = true, RespawnTime = 5 }

local P = methods("Player")
function P.GetJoinData(self)
	return table.clone(data(self).joinData or { Members = {} })
end
function P.Kick(self, message)
	local ctx = ctxOf(self)
	local world = ctx.world
	local userId = self.UserId
	for _, c in world.clients do
		if c.ctx.userId == userId then
			c.ctx.kickMessage = message or ""
			world.sched:at(nil, 0, function()
				c:leave()
			end)
		end
	end
end
function P.IsFriendsWithAsync(self, userId)
	local ctx = ctxOf(self)
	yieldFor(ctx, 0.1)
	local f = ctx.world.friends[self.UserId]
	return f ~= nil and f[userId] == true
end
P.IsFriendsWith = P.IsFriendsWithAsync
function P.GetFriendsOnlineAsync(self, max)
	local ctx = ctxOf(self)
	if ctx.isServer or self ~= ctx.player then
		error("GetFriendsOnlineAsync can only be called on the LocalPlayer from a client", 2)
	end
	yieldFor(ctx, 0.1)
	local r = {}
	for _, c in ctx.world.clients do
		local o = c.ctx
		if (ctx.world.friends[self.UserId] or {})[o.userId] and not o.dead then
			table.insert(r, {
				VisitorId = o.userId,
				UserName = c.player.Name,
				DisplayName = c.player.DisplayName,
				IsOnline = true,
				LocationType = 4,
				LastLocation = "In experience",
				PlaceId = o.server.placeId,
				GameId = o.jobId,
			})
		end
	end
	table.sort(r, function(a, b)
		return a.VisitorId < b.VisitorId
	end)
	while max and #r > max do
		table.remove(r)
	end
	return r
end
P.GetFriendsOnline = P.GetFriendsOnlineAsync
function P.GetNetworkPing(self)
	return ctxOf(self).world.latency
end
function P.LoadCharacter() end

---- remotes
local function findClient(world, server, userId)
	for _, c in world.clients do
		if c.ctx.userId == userId and c.ctx.server == server and not c.ctx.dead then
			return c.ctx
		end
	end
	return nil
end

local function deliver(inst, event, args)
	local d = data(inst)
	local ctx = d.ctx
	local sig = I.getSignal(inst, d, event)
	d.queue = d.queue or {}
	table.insert(d.queue, { event = event, args = args })
	if #sig._list > 0 then
		ctx.flushRemote(inst)
	else
		if #d.queue == 256 then
			ctx.world:log(
				ctx,
				"warn",
				`Remote event invocation queue exhausted for {I.fullName(inst)}; did you forget to implement {event}?`
			)
		end
		while #d.queue > 256 do
			table.remove(d.queue, 1)
		end
	end
end

local Ctx = require("./world").Ctx
function Ctx.flushRemote(inst)
	local d = data(inst)
	local ctx = d.ctx
	local q = d.queue
	while q and #q > 0 do
		local e = q[1]
		local sig = d.signals[e.event]
		if not sig or #sig._list == 0 then
			return
		end
		table.remove(q, 1)
		if e.args.from then
			local player = ctx.net["P" .. e.args.from]
			if player then
				ctx.world.sched:fire(sig, player, N.unpackArgs(e.args, ctx))
			end
		else
			ctx.world.sched:fire(sig, N.unpackArgs(e.args, ctx))
		end
	end
end

local function requireServer(ctx, what)
	if not ctx.isServer then
		error(`{what} can only be called from the server`, 3)
	end
end
local function requireClient(ctx, what)
	if ctx.isServer then
		error(`{what} can only be called from the client`, 3)
	end
end

local function toClient(remote, player, args)
	local ctx = ctxOf(remote)
	local world = ctx.world
	local id = data(remote).netid
	if not I.isInstance(player) or data(player).class ~= "Player" then
		error("FireClient: player argument must be a Player object", 3)
	end
	local c = findClient(world, ctx, player.UserId)
	if not c or not id then
		return
	end
	world.sched:at(c, world.latency, function()
		local twin = c.net[id]
		if twin then
			deliver(twin, "OnClientEvent", args)
		end
	end)
end

local function toServer(remote, args)
	local ctx = ctxOf(remote)
	local world = ctx.world
	local id = data(remote).netid
	local server = ctx.server
	if not id then
		return
	end
	args.from = ctx.userId
	world.sched:at(server, world.latency, function()
		local twin = server.net[id]
		if twin and not ctx.dead then
			deliver(twin, "OnServerEvent", args)
		end
	end)
end

for _, class in { "RemoteEvent", "UnreliableRemoteEvent" } do
	local R = methods(class)
	function R.FireServer(self, ...)
		requireClient(ctxOf(self), "FireServer")
		toServer(self, N.packArgs("remote", ...))
	end
	function R.FireClient(self, player, ...)
		requireServer(ctxOf(self), "FireClient")
		toClient(self, player, N.packArgs("remote", ...))
	end
	function R.FireAllClients(self, ...)
		local ctx = ctxOf(self)
		requireServer(ctx, "FireAllClients")
		local args = N.packArgs("remote", ...)
		for _, p in PS.GetPlayers(ctx.services.Players) do
			toClient(self, p, args)
		end
	end
	getters(class).OnServerEvent = function(self, d)
		requireServer(d.ctx, "OnServerEvent")
		return I.getSignal(self, d, "OnServerEvent")
	end
	getters(class).OnClientEvent = function(self, d)
		requireClient(d.ctx, "OnClientEvent")
		return I.getSignal(self, d, "OnClientEvent")
	end
end

local RF = methods("RemoteFunction")
local function callbackSetter(name, side)
	return function(self, d, v)
		if side == "server" then
			requireServer(d.ctx, name)
		elseif side == "client" then
			requireClient(d.ctx, name)
		end
		assert(v == nil or type(v) == "function", `{name} must be a function`)
		d.callbacks = d.callbacks or {}
		d.callbacks[name] = v
		if v and d.pendingInvokes then
			local p = d.pendingInvokes
			d.pendingInvokes = nil
			for _, run in p do
				d.ctx.world.sched:at(d.ctx, 0, run)
			end
		end
	end
end
setters("RemoteFunction").OnServerInvoke = callbackSetter("OnServerInvoke", "server")
setters("RemoteFunction").OnClientInvoke = callbackSetter("OnClientInvoke", "client")

-- Invoke `callback` on the twin of `remote` in context `target`, yielding the caller.
local function invoke(remote, target, callback, fromId, args)
	local ctx = ctxOf(remote)
	local world = ctx.world
	local id = data(remote).netid
	local co = coroutine.running()
	assert(id, "harness: RemoteFunction is not replicated")
	local function reply(ok, result)
		world.sched:at(ctx, world.latency, function()
			world.sched:resume(ctx, co, ok, result)
		end)
	end
	world.sched:at(target, world.latency, function()
		local twin = target.net[id]
		if not twin then
			reply(false, "RemoteFunction no longer exists")
			return
		end
		local d = data(twin)
		local function run()
			local fn = d.callbacks and d.callbacks[callback]
			world.sched:spawn(target, function()
				local r = table.pack(xpcall(function()
					if fromId then
						return fn(target.net["P" .. fromId], N.unpackArgs(args, target))
					end
					return fn(N.unpackArgs(args, target))
				end, function(e)
					return { e = e, trace = debug.traceback() }
				end))
				if not r[1] then
					world:recordError(target, r[2].e, r[2].trace)
					reply(false, tostring(r[2].e))
					return
				end
				local ok, packed = pcall(N.packArgs, "remote", table.unpack(r, 2, r.n))
				if not ok then
					world:recordError(target, packed, debug.traceback())
				end
				reply(ok, packed)
			end)
		end
		if d.callbacks and d.callbacks[callback] then
			run()
		else
			d.pendingInvokes = d.pendingInvokes or {}
			table.insert(d.pendingInvokes, run)
		end
	end)
	local ok, result = coroutine.yield()
	if not ok then
		error(result, 0)
	end
	return N.unpackArgs(result, ctx)
end

function RF.InvokeServer(self, ...)
	local ctx = ctxOf(self)
	requireClient(ctx, "InvokeServer")
	return invoke(self, ctx.server, "OnServerInvoke", ctx.userId, N.packArgs("remote", ...))
end
function RF.InvokeClient(self, player, ...)
	local ctx = ctxOf(self)
	requireServer(ctx, "InvokeClient")
	local c = findClient(ctx.world, ctx, player.UserId)
	assert(c, "InvokeClient: player is not connected")
	return invoke(self, c, "OnClientInvoke", nil, N.packArgs("remote", ...))
end

local BE = methods("BindableEvent")
function BE.Fire(self, ...)
	local d = data(self)
	local args = N.packArgs("bindable", ...)
	I.fire(self, "Event", N.unpackArgs(args, d.ctx))
end
setters("BindableFunction").OnInvoke = callbackSetter("OnInvoke")
methods("BindableFunction").Invoke = function(self, ...)
	local d = data(self)
	while not (d.callbacks and d.callbacks.OnInvoke) do
		yieldFor(d.ctx, 0)
	end
	return d.callbacks.OnInvoke(...)
end

---- TweenService
local function bounceOut(t)
	local n, d = 7.5625, 2.75
	if t < 1 / d then
		return n * t * t
	elseif t < 2 / d then
		t -= 1.5 / d
		return n * t * t + 0.75
	elseif t < 2.5 / d then
		t -= 2.25 / d
		return n * t * t + 0.9375
	end
	t -= 2.625 / d
	return n * t * t + 0.984375
end
local easeIn = {
	Linear = function(t)
		return t
	end,
	Sine = function(t)
		return 1 - math.cos(t * math.pi / 2)
	end,
	Quad = function(t)
		return t ^ 2
	end,
	Cubic = function(t)
		return t ^ 3
	end,
	Quart = function(t)
		return t ^ 4
	end,
	Quint = function(t)
		return t ^ 5
	end,
	Exponential = function(t)
		return t == 0 and 0 or 2 ^ (10 * t - 10)
	end,
	Circular = function(t)
		return 1 - math.sqrt(1 - t * t)
	end,
	Back = function(t)
		return 2.70158 * t ^ 3 - 1.70158 * t ^ 2
	end,
	Elastic = function(t)
		if t == 0 or t == 1 then
			return t
		end
		return -(2 ^ (10 * t - 10)) * math.sin((t * 10 - 10.75) * (2 * math.pi) / 3)
	end,
	Bounce = function(t)
		return 1 - bounceOut(1 - t)
	end,
}
local function ease(t, style, dir)
	local f = easeIn[style.Name] or easeIn.Linear
	t = math.clamp(t, 0, 1)
	if style.Name == "Linear" then
		return t
	end
	if dir.Name == "In" then
		return f(t)
	elseif dir.Name == "Out" then
		return 1 - f(1 - t)
	end
	if t < 0.5 then
		return f(t * 2) / 2
	end
	return 1 - f((1 - t) * 2) / 2
end

local function lerpValue(a, b, t)
	local ty = D.typeof(a)
	if ty == "number" then
		return a + (b - a) * t
	elseif ty == "boolean" or ty == "EnumItem" then
		return t >= 1 and b or a
	end
	return a:Lerp(b, t)
end

local tweenable = {
	number = true,
	boolean = true,
	UDim2 = true,
	UDim = true,
	Color3 = true,
	Vector2 = true,
	Vector3 = true,
	CFrame = true,
	Rect = false,
	EnumItem = true,
}

local TS = methods("TweenService")
function TS.GetValue(_, alpha, style, dir)
	return ease(alpha, style, dir)
end
local function setPlayback(tween, name)
	data(tween).props.PlaybackState = Enum.PlaybackState[name]
end
local function stepTweens(ctx, dt)
	for _, tween in table.clone(ctx.tweens) do
		local st = state(tween)
		if not st.active then
			continue
		end
		st.elapsed += dt
		local info = st.info
		local t = st.elapsed - info.DelayTime
		if t < 0 then
			continue
		end
		if not st.from then
			st.from = {}
			for k in st.goals do
				st.from[k] = st.target[k]
			end
			setPlayback(tween, "Playing")
		end
		local dur = math.max(info.Time, 1e-6)
		local cycle = dur * (info.Reverses and 2 or 1)
		local total = info.RepeatCount < 0 and math.huge
			or cycle * (info.RepeatCount + 1) + info.DelayTime * info.RepeatCount
		local done = t >= total - 1e-9
		local inCycle = done and cycle or t % (cycle + info.DelayTime)
		local alpha
		if inCycle <= dur then
			alpha = inCycle / dur
		elseif info.Reverses then
			alpha = math.max(0, 1 - (inCycle - dur) / dur)
		else
			alpha = 1
		end
		local a = ease(alpha, info.EasingStyle, info.EasingDirection)
		for k, goal in st.goals do
			local v
			if alpha == 1 then
				v = goal
			elseif alpha == 0 then
				v = st.from[k]
			else
				v = lerpValue(st.from[k], goal, a)
			end
			if not data(st.target).destroyed then
				st.target[k] = v
			end
		end
		if done then
			st.active = false
			table.remove(ctx.tweens, table.find(ctx.tweens, tween))
			setPlayback(tween, "Completed")
			I.fire(tween, "Completed", Enum.PlaybackState.Completed)
		end
	end
end

local function stopTween(tween, stateName)
	local ctx = ctxOf(tween)
	local st = state(tween)
	if not st.active and not st.paused then
		return
	end
	st.active, st.paused, st.from, st.elapsed = false, false, nil, 0
	local i = table.find(ctx.tweens, tween)
	if i then
		table.remove(ctx.tweens, i)
	end
	setPlayback(tween, stateName)
	I.fire(tween, "Completed", Enum.PlaybackState[stateName])
end

function TS.Create(self, target, info, goals)
	local ctx = ctxOf(self)
	assert(I.isInstance(target), "TweenService:Create expects an Instance")
	assert(D.rbxtype(info) == "TweenInfo", "TweenService:Create expects a TweenInfo")
	assert(type(goals) == "table", "TweenService:Create expects a property table")
	for k, v in goals do
		local cur = target[k]
		local tc, tv = D.typeof(cur), D.typeof(v)
		if not tweenable[tv] then
			error(`TweenService:Create property named '{k}' cannot be tweened due to type mismatch ({tv})`, 2)
		end
		if tc ~= tv and cur ~= nil then
			error(
				`TweenService:Create property named '{k}' cannot be tweened due to type mismatch (property is a '{tc}', but given type is '{tv}')`,
				2
			)
		end
	end
	local tween = I.create(ctx, "Tween")
	local st = state(tween)
	st.target, st.info, st.goals, st.elapsed = target, info, table.clone(goals), 0
	setPlayback(tween, "Begin")
	return tween
end
local TW = methods("Tween")
function TW.Play(self)
	local ctx = ctxOf(self)
	local st = state(self)
	if st.active then
		return
	end
	if not ctx.tweens then
		ctx.tweens = {}
		ctx.stepTweens = stepTweens
	end
	for _, other in table.clone(ctx.tweens) do
		local o = state(other)
		if o.target == st.target then
			for k in st.goals do
				if o.goals[k] ~= nil then
					stopTween(other, "Cancelled")
					break
				end
			end
		end
	end
	st.active = true
	if not st.paused then
		st.elapsed, st.from = 0, nil
	end
	st.paused = false
	table.insert(ctx.tweens, self)
	setPlayback(self, st.info.DelayTime > 0 and "Delayed" or "Playing")
end
function TW.Pause(self)
	local st = state(self)
	if st.active then
		st.active, st.paused = false, true
		setPlayback(self, "Paused")
	end
end
function TW.Cancel(self)
	stopTween(self, "Cancelled")
end
local GO = methods("GuiObject")
local function quickTween(self, goals, dir, style, time, override, callback)
	local ctx = ctxOf(self)
	local t = TS.Create(ctx.services.TweenService, self, D.TweenInfo.new(time or 1, style, dir), goals)
	if callback then
		t.Completed:Connect(function(s)
			callback(s)
		end)
	end
	t:Play()
	return true
end
function GO.TweenPosition(self, pos, ...)
	return quickTween(self, { Position = pos }, ...)
end
function GO.TweenSize(self, size, ...)
	return quickTween(self, { Size = size }, ...)
end

---- input services
local U = methods("UserInputService")
local ug = getters("UserInputService")
ug.TouchEnabled = function(_, d)
	return d.ctx.touch == true
end
ug.KeyboardEnabled = function(_, d)
	return d.ctx.touch ~= true
end
ug.MouseEnabled = ug.KeyboardEnabled
ug.GamepadEnabled = function()
	return false
end
function U.GetMouseLocation(self)
	local ctx = ctxOf(self)
	return V2(ctx.input.mouse.X, ctx.input.mouse.Y + ctx.inset)
end
function U.GetFocusedTextBox(self)
	return ctxOf(self).input.focused
end
function U.IsKeyDown(self, key)
	return ctxOf(self).input.keys[key] == true
end
function U.IsMouseButtonPressed(self)
	return ctxOf(self).input.down == true
end
function U.GetKeysPressed()
	return {}
end
function U.GetLastInputType(self)
	local ctx = ctxOf(self)
	return ctx.input.lastType or (ctx.touch and Enum.UserInputType.Touch or Enum.UserInputType.MouseMovement)
end
function U.GetConnectedGamepads()
	return {}
end

local CAS = methods("ContextActionService")
function CAS.BindAction(self, name, fn, _, ...)
	local st = state(self)
	st.actions = st.actions or {}
	table.insert(st.actions, 1, { name = name, fn = fn, inputs = { ... } })
end
-- Priorities are not modelled: the newest binding goes first.
function CAS.BindActionAtPriority(self, name, fn, button, _, ...)
	CAS.BindAction(self, name, fn, button, ...)
end
function CAS.UnbindAction(self, name)
	local a = state(self).actions or {}
	for i = #a, 1, -1 do
		if a[i].name == name then
			table.remove(a, i)
		end
	end
end

local function focus(box)
	local ctx = ctxOf(box)
	if ctx.input.focused == box then
		return
	end
	if ctx.input.focused then
		ctx.input.focused:ReleaseFocus(false)
	end
	ctx.input.focused = box
	if box.ClearTextOnFocus then
		box.Text = ""
	end
	I.fire(box, "Focused")
	I.fire(ctx.services.UserInputService, "TextBoxFocused", box)
end
local TB = methods("TextBox")
function TB.CaptureFocus(self)
	focus(self)
end
function TB.IsFocused(self)
	return ctxOf(self).input.focused == self
end
function TB.ReleaseFocus(self, enter)
	local ctx = ctxOf(self)
	if ctx.input.focused ~= self then
		return
	end
	ctx.input.focused = nil
	I.fire(self, "FocusLost", enter == true, nil)
	I.fire(ctx.services.UserInputService, "TextBoxFocusReleased", self)
end

---- GuiService, StarterGui, Haptics, Content, Sound, Social, Localization
local GS = methods("GuiService")
local gg = getters("GuiService")
gg.ReducedMotionEnabled = function(_, d)
	return d.ctx.opts.reducedMotion == true
end
gg.TopbarInset = function(_, d)
	return D.Rect.new(0, 0, d.ctx.viewport.X, d.ctx.inset)
end
I.Defaults.GuiService =
	{ PreferredTransparency = 1, AutoSelectGuiEnabled = true, GuiNavigationEnabled = true }
function GS.GetGuiInset(self)
	return V2(0, ctxOf(self).inset), V2(0, 0)
end
function GS.IsTenFootInterface()
	return false
end

local SG = methods("StarterGui")
I.Defaults.StarterGui = { ScreenOrientation = Enum.ScreenOrientation.Sensor }
function SG.SetCore(self, name, value)
	local st = state(self)
	st.core = st.core or {}
	st.core[name] = value
end
function SG.GetCore(self, name)
	return (state(self).core or {})[name]
end
function SG.SetCoreGuiEnabled(self, kind, on)
	local st = state(self)
	st.coreGui = st.coreGui or {}
	st.coreGui[kind] = on
end
function SG.GetCoreGuiEnabled(self, kind)
	local v = (state(self).coreGui or {})[kind]
	return v ~= false
end

local HS = methods("HapticService")
function HS.IsVibrationSupported()
	return false
end
function HS.IsMotorSupported()
	return false
end
function HS.SetMotor() end
function HS.GetMotor()
	return nil
end

local CP = methods("ContentProvider")
function CP.PreloadAsync(self, list, callback)
	yieldFor(ctxOf(self), 0.1)
	if callback then
		for _, x in list do
			callback(tostring(x), Enum.AssetFetchStatus.Success)
		end
	end
end

local function playSound(sound)
	local ctx = ctxOf(sound)
	ctx.soundsPlayed = ctx.soundsPlayed or {}
	table.insert(ctx.soundsPlayed, { name = sound.Name, id = sound.SoundId })
end
local S = methods("Sound")
function S.Play(self)
	playSound(self)
	data(self).props.IsPlaying = true
	I.fire(self, "Played", self.SoundId)
end
function S.Stop(self)
	data(self).props.IsPlaying = false
end
S.Pause = S.Stop
S.Resume = S.Play
methods("SoundService").PlayLocalSound = function(_, sound)
	playSound(sound)
end

local So = methods("SocialService")
function So.CanSendGameInviteAsync(self)
	local ctx = ctxOf(self)
	yieldFor(ctx, 0.05)
	return ctx.world.opts.canInvite ~= false
end
function So.PromptGameInvite(self, player, options)
	local ctx = ctxOf(self)
	requireClient(ctx, "PromptGameInvite")
	table.insert(ctx.invitePrompts, {
		player = player,
		inviteUser = options and options.InviteUser,
		launchData = options and options.LaunchData,
		promptMessage = options and options.PromptMessage,
	})
end

-- Passes and purchases. `world.passes[userId][passId]` is what Roblox says they own,
-- `world.prices[id]` a price, `world.purchasePrompts` what clients asked to buy, and
-- `world.marketplaceFailure(op, id, userId)` returns a message to fail a call.
local Market = methods("MarketplaceService")
local function market(self, op, id, userId)
	local ctx = ctxOf(self)
	yieldFor(ctx, 0.1)
	local fail = ctx.world.marketplaceFailure
	local message = fail and fail(op, id, userId)
	if message then
		error(message, 0)
	end
	return ctx.world
end
function Market.UserOwnsGamePassAsync(self, userId, passId)
	local world = market(self, "UserOwnsGamePassAsync", passId, userId)
	local mine = world.passes and world.passes[userId]
	return mine ~= nil and mine[passId] == true
end
function Market.GetProductInfoAsync(self, id)
	local world = market(self, "GetProductInfoAsync", id)
	return { PriceInRobux = world.prices and world.prices[id] }
end
local function prompted(self, kind, player, id)
	local ctx = ctxOf(self)
	ctx.world.purchasePrompts = ctx.world.purchasePrompts or {}
	table.insert(ctx.world.purchasePrompts, { kind = kind, userId = player.UserId, id = id })
end
function Market.PromptGamePassPurchase(self, player, passId)
	prompted(self, "pass", player, passId)
end
function Market.PromptProductPurchase(self, player, productId)
	prompted(self, "product", player, productId)
end

local Loc = methods("LocalizationService")
I.Defaults.LocalizationService = { RobloxLocaleId = "en-us", SystemLocaleId = "en-us" }
function Loc.GetCountryRegionForPlayerAsync(self)
	yieldFor(ctxOf(self), 0.05)
	return "US"
end

---- Text, Http
local TX = methods("TextService")
local function textSize(text, size, bold, maxW)
	local lines, w = Text.wrap(text, size, bold, maxW)
	return V2(math.ceil(w), #lines * size)
end
function TX.GetTextSize(_, text, size, font, frame)
	local bold = font and font.Name:find("Bold") ~= nil
	return textSize(text, size, bold, frame and frame.X > 0 and frame.X or nil)
end
function TX.GetTextBoundsAsync(self, p)
	yieldFor(ctxOf(self), 0)
	local bold = p.Font and p.Font.Weight.Value >= Enum.FontWeight.SemiBold.Value
	local text = p.RichText and Text.stripRich(p.Text) or p.Text
	return textSize(text, p.Size, bold, p.Width > 0 and p.Width or nil)
end
I.Defaults.GetTextBoundsParams = { Text = "", Size = 14, Width = 0, RichText = false }
function TX.FilterStringAsync(self, text, fromUserId)
	local ctx = ctxOf(self)
	requireServer(ctx, "FilterStringAsync")
	yieldFor(ctx, 0.05)
	local out = ctx.world.textFilter and ctx.world.textFilter(text, fromUserId) or text
	local function get()
		return out
	end
	return {
		GetNonChatStringForBroadcastAsync = get,
		GetNonChatStringForUserAsync = get,
		GetChatForUserAsync = get,
	}
end

local H = methods("HttpService")
function H.JSONEncode(_, v)
	return J.encode(v)
end
function H.JSONDecode(_, s)
	return J.decode(s)
end
function H.GenerateGUID(self, wrap)
	local w = ctxOf(self).world
	w.guidCount += 1
	local r = D.Random.new(w.guidCount * 2654435761 % 4294967296)
	local s = string.format(
		"%04X%04X-%04X-4%03X-A%03X-%012X",
		r:NextInteger(0, 65535),
		r:NextInteger(0, 65535),
		r:NextInteger(0, 65535),
		r:NextInteger(0, 4095),
		r:NextInteger(0, 4095),
		w.guidCount
	)
	return wrap == false and s or `\{{s}}`
end
function H.UrlEncode(_, s)
	return (s:gsub("[^%w%-_%.~]", function(c)
		return string.format("%%%02X", c:byte())
	end))
end

---- CollectionService
local CS = methods("CollectionService")
function CS.AddTag(_, inst, tag)
	inst:AddTag(tag)
end
function CS.RemoveTag(_, inst, tag)
	inst:RemoveTag(tag)
end
function CS.HasTag(_, inst, tag)
	return inst:HasTag(tag)
end
function CS.GetTags(_, inst)
	return inst:GetTags()
end
function CS.GetTagged(self, tag)
	local ctx = ctxOf(self)
	local r = {}
	for _, i in ctx.tagged[tag] or {} do
		if i:IsDescendantOf(ctx.game) then
			table.insert(r, i)
		end
	end
	return r
end
local function tagSignal(self, tag, kind)
	local ctx = ctxOf(self)
	ctx.tagSignals[tag] = ctx.tagSignals[tag] or {}
	local s = ctx.tagSignals[tag][kind]
	if not s then
		s = ctx.world.sched:signal(ctx)
		ctx.tagSignals[tag][kind] = s
	end
	return s
end
function CS.GetInstanceAddedSignal(self, tag)
	return tagSignal(self, tag, "added")
end
function CS.GetInstanceRemovedSignal(self, tag)
	return tagSignal(self, tag, "removed")
end

return {}
