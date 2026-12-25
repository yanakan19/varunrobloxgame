--!nocheck
-- Fake Instance: class/property validation from api_gen, hierarchy, events.
local api = require("./api_gen")
local D = require("./datatypes")
local Sched = require("./sched")
local Enum = D.Enum

local I = {}
local KEY = setmetatable({}, {
	__tostring = function()
		return "harness"
	end,
})
I.KEY = KEY

local Methods = {} -- [class][name] = function
local Getters = {} -- [class][prop] = function(inst, d)
local Setters = {} -- [class][prop] = function(inst, d, value) (after write)
local Defaults = {} -- [class][prop] = value
I.Methods, I.Getters, I.Setters, I.Defaults = Methods, Getters, Setters, Defaults

function I.methods(class)
	Methods[class] = Methods[class] or {}
	return Methods[class]
end
function I.getters(class)
	Getters[class] = Getters[class] or {}
	return Getters[class]
end
function I.setters(class)
	Setters[class] = Setters[class] or {}
	return Setters[class]
end

local infoCache = {}
local function info(class)
	local c = infoCache[class]
	if c then
		return c
	end
	local raw = api.classes[class]
	if not raw then
		return nil
	end
	c = {
		name = class,
		props = {},
		events = {},
		apiMethods = {},
		isa = {},
		methods = {},
		getters = {},
		setters = {},
		defaults = {},
	}
	if raw[1] ~= "" then
		local p = info(raw[1])
		for _, k in { "props", "events", "apiMethods", "isa", "methods", "getters", "setters", "defaults" } do
			for n, v in p[k] do
				c[k][n] = v
			end
		end
	end
	c.isa[class] = true
	for n, t in string.gmatch(raw[2], "([%w_]+):([%w_]+)") do
		c.props[n] = t
	end
	for n in string.gmatch(raw[3], "[%w_]+") do
		c.events[n] = true
	end
	for n in string.gmatch(raw[4], "[%w_]+") do
		c.apiMethods[n] = true
	end
	for k, reg in { methods = Methods, getters = Getters, setters = Setters, defaults = Defaults } do
		for n, v in reg[class] or {} do
			c[k][n] = v
		end
	end
	infoCache[class] = c
	return c
end
I.info = info

local function isInstance(v)
	return type(v) == "table" and rawget(v, KEY) ~= nil
end
I.isInstance = isInstance

local function data(i)
	return rawget(i, KEY)
end
I.data = data

local function fullName(inst)
	local d = data(inst)
	local parts = { d.name }
	local p = d.parent
	while p and data(p).class ~= "DataModel" do
		table.insert(parts, 1, data(p).name)
		p = data(p).parent
	end
	return table.concat(parts, ".")
end
I.fullName = fullName

local readOnly = {}
for _, n in
	{
		"ClassName",
		"AbsoluteSize",
		"AbsolutePosition",
		"AbsoluteRotation",
		"AbsoluteContentSize",
		"AbsoluteCellCount",
		"AbsoluteCellSize",
		"AbsoluteCanvasSize",
		"AbsoluteWindowSize",
		"TextBounds",
		"TextFits",
		"ContentText",
		"PlaybackState",
		"TouchEnabled",
		"KeyboardEnabled",
		"MouseEnabled",
		"GamepadEnabled",
		"ReducedMotionEnabled",
		"TopbarInset",
		"ViewportSize",
		"IsLoaded",
		"JobId",
		"PlaceId",
		"PrivateServerId",
		"PrivateServerOwnerId",
		"GameId",
		"UserId",
		"LocalPlayer",
		"IsPlaying",
		"TimeLength",
	}
do
	readOnly[n] = true
end

function I.isa(inst, class)
	return data(inst).info.isa[class] == true
end

local function typeDefault(t)
	if t == "number" then
		return 0
	elseif t == "boolean" then
		return false
	elseif t == "string" then
		return ""
	elseif t == "Vector2" then
		return D.Vector2.zero
	elseif t == "Vector3" then
		return D.Vector3.zero
	elseif t == "UDim2" then
		return D.UDim2.new()
	elseif t == "UDim" then
		return D.UDim.new()
	elseif t == "Color3" then
		return D.Color3.new()
	elseif t == "CFrame" then
		return D.CFrame.identity
	elseif t == "Rect" then
		return D.Rect.new(0, 0, 0, 0)
	elseif t:sub(1, 4) == "Enum" then
		local e = D.enumType(t:sub(5))
		if e then
			return e:GetEnumItems()[1]
		end
	end
	return nil
end

local datatypes = {
	Vector2 = true,
	Vector3 = true,
	UDim = true,
	UDim2 = true,
	Color3 = true,
	CFrame = true,
	Rect = true,
	Font = true,
	ColorSequence = true,
	NumberSequence = true,
	NumberRange = true,
	TweenInfo = true,
	DateTime = true,
}

local function checkType(d, prop, t, v)
	local ok = true
	if t == "number" then
		ok = type(v) == "number"
	elseif t == "boolean" then
		ok = type(v) == "boolean"
	elseif t == "string" then
		if type(v) == "number" then
			return tostring(v)
		end
		ok = type(v) == "string"
	elseif datatypes[t] then
		ok = D.rbxtype(v) == t
	elseif t:sub(1, 4) == "Enum" and t ~= "Enum" then
		local e = D.enumType(t:sub(5))
		if e then
			if D.rbxtype(v) == "EnumItem" then
				ok = v.EnumType == e
			elseif type(v) == "string" then
				local item = e:FromName(v)
				if item then
					return item
				end
				ok = false
			elseif type(v) == "number" then
				local item = e:FromValue(v)
				if item then
					return item
				end
				ok = false
			else
				ok = false
			end
		end
	elseif api.classes[t] then
		ok = v == nil or (isInstance(v) and data(v).info.isa[t] == true)
	end
	if v == nil and (api.classes[t] or t == "any" or t == "Font" or t == "PhysicalProperties") then
		ok = true
	end
	if not ok then
		error(`invalid argument #3 to '{prop}' ({t} expected, got {D.typeof(v)}) on {d.class} "{d.name}"`, 3)
	end
	return v
end

-- properties that never change geometry: writing them must not force a relayout
local paintOnly = {}
for _, n in
	{
		"BackgroundColor3",
		"BackgroundTransparency",
		"BorderColor3",
		"TextColor3",
		"TextTransparency",
		"TextStrokeColor3",
		"TextStrokeTransparency",
		"ImageColor3",
		"ImageTransparency",
		"Image",
		"GroupColor3",
		"GroupTransparency",
		"Color",
		"Transparency",
		"CFrame",
		"PlaceholderColor3",
		"AutoButtonColor",
		"ScrollBarImageColor3",
		"ScrollBarImageTransparency",
		"Value",
	}
do
	paintOnly[n] = true
end
local function touch(d, prop)
	if not paintOnly[prop] then
		d.ctx.layoutVersion += 1
	end
end

local function getSignal(inst, d, name)
	local s = d.signals[name]
	if not s then
		s = d.ctx.sched:signal(d.ctx, d.ctx.onSignalConnect and function()
			d.ctx.onSignalConnect(inst, name)
		end)
		d.signals[name] = s
	end
	return s
end
I.getSignal = getSignal

local function fire(inst, name, ...)
	local d = data(inst)
	local s = d.signals[name]
	if s then
		d.ctx.sched:fire(s, ...)
	end
end
I.fire = fire

local function changed(inst, d, prop)
	if d.signals.Changed then
		if d.info.isa.ValueBase then
			if prop == "Value" then
				fire(inst, "Changed", d.props.Value)
			end
		else
			fire(inst, "Changed", prop)
		end
	end
	local ps = d.propSignals[prop]
	if ps then
		d.ctx.sched:fire(ps)
	end
end
I.changed = changed

-- engine write: no validation, fires change events
function I.set(inst, prop, value)
	local d = data(inst)
	if d.props[prop] == value then
		return
	end
	d.props[prop] = value
	touch(d, prop)
	changed(inst, d, prop)
	if d.ctx.onProp then
		d.ctx.onProp(inst, prop, value)
	end
end

local function findChild(d, name)
	for _, c in d.children do
		if rawget(c, KEY).name == name then
			return c
		end
	end
	return nil
end

local function descendants(inst, out)
	for _, c in data(inst).children do
		table.insert(out, c)
		descendants(c, out)
	end
	return out
end
I.descendants = descendants

local function setParent(inst, d, parent, internal)
	local old = d.parent
	if old == parent then
		return
	end
	if d.destroyed then
		error(
			`The Parent property of {d.name} is locked, current parent: NULL, new parent {parent and data(
				parent
			).name or "NULL"}`,
			3
		)
	end
	if parent ~= nil then
		if not isInstance(parent) then
			error(`invalid argument #3 (Instance expected, got {D.typeof(parent)})`, 3)
		end
		local p = parent
		while p do
			if p == inst then
				error(
					`Attempt to set parent of {fullName(inst)} to itself or a descendant would result in circular reference`,
					3
				)
			end
			p = data(p).parent
		end
		if data(parent).ctx ~= d.ctx and not internal then
			error("harness: cannot parent an Instance from one server/client context into another", 3)
		end
	end
	local all = nil
	local function list()
		if not all then
			all = descendants(inst, { inst })
		end
		return all
	end
	if old then
		local a = old
		while a do
			local ad = data(a)
			if ad.signals.DescendantRemoving then
				for _, x in list() do
					fire(a, "DescendantRemoving", x)
				end
			end
			a = ad.parent
		end
		local od = data(old)
		table.remove(od.children, table.find(od.children, inst))
	end
	d.parent = parent
	if parent then
		table.insert(data(parent).children, inst)
	end
	d.ctx.layoutVersion += 1
	if d.ctx.onParent then
		d.ctx.onParent(inst, old, parent)
	end
	if old then
		fire(old, "ChildRemoved", inst)
	end
	if parent then
		fire(parent, "ChildAdded", inst)
		local a = parent
		while a do
			local ad = data(a)
			if ad.signals.DescendantAdded then
				for _, x in list() do
					fire(a, "DescendantAdded", x)
				end
			end
			a = ad.parent
		end
	end
	for _, x in list() do
		if data(x).signals.AncestryChanged then
			fire(x, "AncestryChanged", inst, parent)
		end
	end
	changed(inst, d, "Parent")
end
I.setParent = setParent

local InstanceMT = { __rbxtype = "Instance" }
InstanceMT.__tostring = function(self)
	return data(self).name
end

InstanceMT.__index = function(self, k)
	local d = rawget(self, KEY)
	if k == "Name" then
		return d.name
	elseif k == "Parent" then
		return d.parent
	elseif k == "ClassName" then
		return d.class
	end
	local inf = d.info
	local m = inf.methods[k]
	if m then
		return m
	end
	local g = inf.getters[k]
	if g then
		return g(self, d)
	end
	local t = inf.props[k]
	if t then
		local v = d.props[k]
		if v == nil then
			v = inf.defaults[k]
			if v == nil and t ~= "Instance" then
				v = typeDefault(t)
			end
		end
		return v
	end
	if inf.events[k] then
		return getSignal(self, d, k)
	end
	if type(k) == "string" then
		local c = findChild(d, k)
		if c then
			return c
		end
		if inf.apiMethods[k] then
			error(`harness: {d.class}:{k} is not implemented`, 2)
		end
	end
	error(`{tostring(k)} is not a valid member of {d.class} "{fullName(self)}"`, 2)
end

InstanceMT.__newindex = function(self, k, v)
	local d = rawget(self, KEY)
	if k == "Parent" then
		setParent(self, d, v)
		return
	elseif k == "Name" then
		if type(v) ~= "string" and type(v) ~= "number" then
			error(`invalid argument #3 (string expected, got {D.typeof(v)})`, 2)
		end
		v = tostring(v)
		if v ~= d.name then
			d.name = v
			touch(d, "Name")
			changed(self, d, "Name")
			if d.ctx.onProp then
				d.ctx.onProp(self, "Name", v)
			end
		end
		return
	end
	local inf = d.info
	local t = inf.props[k]
	if not t or (t == "any" and inf.setters[k]) then
		if inf.setters[k] then -- write-only callbacks
			inf.setters[k](self, d, v)
			return
		end
		error(`{tostring(k)} is not a valid member of {d.class} "{fullName(self)}"`, 2)
	end
	if readOnly[k] then
		error(`Unable to assign property {k}. Property is read only`, 2)
	end
	v = checkType(d, k, t, v)
	local old = d.props[k]
	if old == nil then
		old = self[k]
	end
	if old == v and (type(v) ~= "table" or rawequal(old, v)) then
		return
	end
	d.props[k] = v
	touch(d, k)
	local setter = inf.setters[k]
	if setter then
		setter(self, d, v)
	end
	changed(self, d, k)
	if d.ctx.onProp then
		d.ctx.onProp(self, k, v)
	end
end

InstanceMT.__eq = nil

function I.create(ctx, class, name)
	local inf = info(class)
	assert(inf, "unknown class " .. class)
	local d = {
		ctx = ctx,
		class = class,
		info = inf,
		name = name or class,
		parent = nil,
		children = {},
		props = {},
		signals = {},
		propSignals = {},
		attrs = {},
		attrSignals = {},
		tags = {},
	}
	return setmetatable({ [KEY] = d }, InstanceMT)
end

local notCreatable = {
	Instance = true,
	Object = true,
	ServiceProvider = true,
	DataModel = true,
	Workspace = true,
	Players = true,
	Player = true,
	GuiObject = true,
	GuiBase2d = true,
	GuiButton = true,
	GuiLabel = true,
	GuiBase = true,
	UIBase = true,
	UIComponent = true,
	UILayout = true,
	UIConstraint = true,
}

function I.new(ctx, class, parent)
	local inf = info(class)
	if not inf or notCreatable[class] or (class:sub(-7) == "Service") then
		error(`Unable to create an Instance of type "{class}"`, 3)
	end
	local i = I.create(ctx, class)
	if parent then
		setParent(i, data(i), parent)
	end
	return i
end

---- generic methods
local M = I.methods("Instance")
function M.IsA(self, c)
	return data(self).info.isa[c] == true
end
function M.GetChildren(self)
	return table.clone(data(self).children)
end
function M.GetDescendants(self)
	return descendants(self, {})
end
function M.FindFirstChild(self, name, recursive)
	local d = data(self)
	local c = findChild(d, name)
	if c or not recursive then
		return c
	end
	for _, x in descendants(self, {}) do
		if data(x).name == name then
			return x
		end
	end
	return nil
end
function M.FindFirstChildOfClass(self, class)
	for _, c in data(self).children do
		if data(c).class == class then
			return c
		end
	end
	return nil
end
function M.FindFirstChildWhichIsA(self, class, recursive)
	for _, c in recursive and descendants(self, {}) or data(self).children do
		if data(c).info.isa[class] then
			return c
		end
	end
	return nil
end
function M.FindFirstDescendant(self, name)
	return M.FindFirstChild(self, name, true)
end
local function ancestor(self, pred)
	local p = data(self).parent
	while p do
		if pred(data(p)) then
			return p
		end
		p = data(p).parent
	end
	return nil
end
function M.FindFirstAncestor(self, name)
	return ancestor(self, function(d)
		return d.name == name
	end)
end
function M.FindFirstAncestorOfClass(self, class)
	return ancestor(self, function(d)
		return d.class == class
	end)
end
function M.FindFirstAncestorWhichIsA(self, class)
	return ancestor(self, function(d)
		return d.info.isa[class]
	end)
end
function M.WaitForChild(self, name, timeout)
	local d = data(self)
	assert(type(name) == "string", "WaitForChild expects a string")
	local c = findChild(d, name)
	if c then
		return c
	end
	local sched = d.ctx.sched
	local co = coroutine.running()
	assert(coroutine.isyieldable(), "WaitForChild would yield outside a coroutine (use ctx:run(fn) in tests)")
	local done = false
	local conn
	local function finish(result)
		if done then
			return
		end
		done = true
		conn:Disconnect()
		sched:resume(d.ctx, co, result)
	end
	conn = getSignal(self, d, "ChildAdded"):Connect(function(x)
		if data(x).name == name then
			finish(x)
		end
	end)
	if timeout then
		sched:at(d.ctx, timeout, function()
			finish(nil)
		end)
	else
		local trace = debug.traceback()
		sched:at(d.ctx, 5, function()
			if not done then
				d.ctx.world:log(
					d.ctx,
					"warn",
					`Infinite yield possible on '{fullName(self)}:WaitForChild("{name}")'\n{trace}`
				)
			end
		end)
	end
	return coroutine.yield()
end
function M.GetFullName(self)
	return fullName(self)
end
function M.IsDescendantOf(self, other)
	if other == nil then
		return false
	end
	return ancestor(self, function()
		return false
	end) == nil and (function()
		local p = data(self).parent
		while p do
			if p == other then
				return true
			end
			p = data(p).parent
		end
		return false
	end)()
end
function M.IsAncestorOf(self, other)
	return M.IsDescendantOf(other, self)
end

local function destroy(inst)
	local d = data(inst)
	if d.destroyed then
		return
	end
	fire(inst, "Destroying")
	setParent(inst, d, nil)
	d.destroyed = true
	for _, c in table.clone(d.children) do
		destroy(c)
	end
	if d.ctx.onDestroy then
		d.ctx.onDestroy(inst)
	end
	for _, s in d.signals do
		Sched.disconnectAll(s)
	end
	for _, s in d.propSignals do
		Sched.disconnectAll(s)
	end
	for _, s in d.attrSignals do
		Sched.disconnectAll(s)
	end
end
function M.Destroy(self)
	destroy(self)
end
function M.Remove(self)
	setParent(self, data(self), nil)
end
function M.ClearAllChildren(self)
	for _, c in table.clone(data(self).children) do
		destroy(c)
	end
end
function M.Clone(self)
	local map = {}
	local function copy(i)
		local d = data(i)
		if d.props.Archivable == false then
			return nil
		end
		local n = I.create(d.ctx, d.class, d.name)
		local nd = data(n)
		nd.props = table.clone(d.props)
		nd.attrs = table.clone(d.attrs)
		nd.tags = table.clone(d.tags)
		nd.state = d.state and table.clone(d.state)
		nd.source, nd.path = d.source, d.path
		map[i] = n
		for _, c in d.children do
			local cc = copy(c)
			if cc then
				setParent(cc, data(cc), n)
			end
		end
		return n
	end
	local r = copy(self)
	for _, n in map do
		for k, v in data(n).props do
			if isInstance(v) and map[v] then
				data(n).props[k] = map[v]
			end
		end
	end
	return r
end
function M.GetPropertyChangedSignal(self, prop)
	local d = data(self)
	if not d.info.props[prop] and prop ~= "Name" and prop ~= "Parent" then
		error(`{prop} is not a valid property name.`, 2)
	end
	local s = d.propSignals[prop]
	if not s then
		s = d.ctx.sched:signal(d.ctx, d.ctx.onSignalConnect and function()
			d.ctx.onSignalConnect(self, prop)
		end)
		d.propSignals[prop] = s
	end
	return s
end
function M.GetAttribute(self, name)
	return data(self).attrs[name]
end
function M.GetAttributes(self)
	return table.clone(data(self).attrs)
end
local attrTypes = {
	string = true,
	boolean = true,
	number = true,
	UDim = true,
	UDim2 = true,
	Color3 = true,
	Vector2 = true,
	Vector3 = true,
	NumberSequence = true,
	ColorSequence = true,
	NumberRange = true,
	Rect = true,
	Font = true,
	CFrame = true,
	EnumItem = true,
}
function M.SetAttribute(self, name, v)
	local d = data(self)
	assert(
		type(name) == "string"
			and #name > 0
			and #name <= 100
			and name:match("^[%w_%.%-/]+$")
			and name:sub(1, 3) ~= "RBX",
		`invalid attribute name "{tostring(name)}"`
	)
	if v ~= nil and not attrTypes[D.typeof(v)] then
		error(`{D.typeof(v)} is not a supported attribute type`, 2)
	end
	if d.attrs[name] == v then
		return
	end
	d.attrs[name] = v
	local s = d.attrSignals[name]
	if s then
		d.ctx.sched:fire(s)
	end
	fire(self, "AttributeChanged", name)
	if d.ctx.onAttr then
		d.ctx.onAttr(self, name, v)
	end
end
function M.GetAttributeChangedSignal(self, name)
	local d = data(self)
	local s = d.attrSignals[name]
	if not s then
		s = d.ctx.sched:signal(d.ctx)
		d.attrSignals[name] = s
	end
	return s
end
function M.AddTag(self, tag)
	local d = data(self)
	if not d.tags[tag] then
		d.tags[tag] = true
		d.ctx.onTag(self, tag, true)
	end
end
function M.RemoveTag(self, tag)
	local d = data(self)
	if d.tags[tag] then
		d.tags[tag] = nil
		d.ctx.onTag(self, tag, false)
	end
end
function M.HasTag(self, tag)
	return data(self).tags[tag] == true
end
function M.GetTags(self)
	local r = {}
	for t in data(self).tags do
		table.insert(r, t)
	end
	table.sort(r)
	return r
end

---- class defaults
local V2, U2, C3, UDim = D.Vector2.new, D.UDim2.new, D.Color3.fromRGB, D.UDim.new
local white, black = C3(255, 255, 255), C3(0, 0, 0)
local function def(class, t)
	Defaults[class] = t
end
def("Instance", { Archivable = true })
def("BaseScript", { Enabled = true })
def("GuiObject", {
	AnchorPoint = V2(0, 0),
	BackgroundColor3 = C3(163, 162, 165),
	BorderColor3 = C3(27, 42, 53),
	BorderSizePixel = 1,
	Visible = true,
	ZIndex = 1,
	Interactable = true,
	AutomaticSize = Enum.AutomaticSize.None,
	SizeConstraint = Enum.SizeConstraint.RelativeXY,
})
def("CanvasGroup", { GroupColor3 = white })
def("GuiButton", { AutoButtonColor = true, Active = true, Selectable = true })
for _, class in { "TextLabel", "TextButton", "TextBox" } do
	def(class, {
		Text = class == "TextLabel" and "Label" or class == "TextButton" and "Button" or "TextBox",
		TextColor3 = C3(27, 42, 53),
		TextSize = 8,
		Font = Enum.Font.Legacy,
		LineHeight = 1,
		TextStrokeColor3 = black,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		MaxVisibleGraphemes = -1,
	})
end
Defaults.TextBox.ClearTextOnFocus = true
Defaults.TextBox.PlaceholderColor3 = C3(178, 178, 178)
Defaults.TextBox.TextEditable = true
Defaults.TextBox.Active = true
for _, class in { "ImageLabel", "ImageButton" } do
	def(class, { ImageColor3 = white, ScaleType = Enum.ScaleType.Stretch, SliceScale = 1 })
end
def("ScrollingFrame", {
	CanvasSize = U2(0, 0, 2, 0),
	ScrollBarThickness = 12,
	ClipsDescendants = true,
	Active = true,
	ScrollingEnabled = true,
	ScrollBarImageColor3 = black,
	AutomaticCanvasSize = Enum.AutomaticSize.None,
	ScrollingDirection = Enum.ScrollingDirection.XY,
})
def("ViewportFrame", { ImageColor3 = white, Ambient = C3(200, 200, 200), LightColor = C3(140, 140, 140) })
def("ScreenGui", {
	Enabled = true,
	DisplayOrder = 0,
	ResetOnSpawn = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	ClipToDeviceSafeArea = true,
})
def("BillboardGui", { Enabled = true })
def("SurfaceGui", { Enabled = true })
def("UICorner", { CornerRadius = UDim(0, 8) })
def("UIStroke", {
	Thickness = 1,
	Color = black,
	Enabled = true,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	LineJoinMode = Enum.LineJoinMode.Round,
})
def("UIGradient", {
	Color = D.ColorSequence.new(white),
	Transparency = D.NumberSequence.new(0),
	Enabled = true,
	Offset = V2(0, 0),
})
def("UIScale", { Scale = 1 })
def("UIPadding", {})
def("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	SortOrder = Enum.SortOrder.Name,
	HorizontalAlignment = Enum.HorizontalAlignment.Left,
	VerticalAlignment = Enum.VerticalAlignment.Top,
	HorizontalFlex = Enum.UIFlexAlignment.None,
	VerticalFlex = Enum.UIFlexAlignment.None,
	Padding = UDim(0, 0),
	Wraps = false,
	ItemLineAlignment = Enum.ItemLineAlignment.Automatic,
})
def("UIGridLayout", {
	CellSize = U2(0, 100, 0, 100),
	CellPadding = U2(0, 5, 0, 5),
	FillDirection = Enum.FillDirection.Horizontal,
	FillDirectionMaxCells = 0,
	SortOrder = Enum.SortOrder.Name,
	HorizontalAlignment = Enum.HorizontalAlignment.Left,
	VerticalAlignment = Enum.VerticalAlignment.Top,
	StartCorner = Enum.StartCorner.TopLeft,
})
def(
	"UIAspectRatioConstraint",
	{ AspectRatio = 1, AspectType = Enum.AspectType.FitWithinMaxSize, DominantAxis = Enum.DominantAxis.Width }
)
def("UISizeConstraint", { MinSize = V2(0, 0), MaxSize = V2(math.huge, math.huge) })
def("UITextSizeConstraint", { MinTextSize = 1, MaxTextSize = 100 })
def("UIFlexItem", {
	FlexMode = Enum.UIFlexMode.None,
	GrowRatio = 0,
	ShrinkRatio = 0,
	ItemLineAlignment = Enum.ItemLineAlignment.Automatic,
})
def("Sound", { Volume = 0.5, PlaybackSpeed = 1, SoundId = "" })

return I
