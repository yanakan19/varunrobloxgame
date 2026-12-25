--!nocheck
-- Simulated input, queries and text dump for client handles.
local D = require("./datatypes")
local I = require("./instance")
local L = require("./layout")
local Text = require("./text")
local W = require("./world")

local Client = W.Client
local data = I.data
local Enum = D.Enum
local V2, V3 = D.Vector2.new, D.Vector3.new

local P = {}

local function sorted(list, key)
	local idx = {}
	for i, x in list do
		idx[x] = i
	end
	table.sort(list, function(a, b)
		local x, y = key(a), key(b)
		if x ~= y then
			return x < y
		end
		return idx[a] < idx[b]
	end)
	return list
end

function P.screenGuis(ctx)
	local r = {}
	for _, c in data(ctx.playerGui).children do
		if data(c).class == "ScreenGui" and c.Enabled then
			table.insert(r, c)
		end
	end
	return sorted(r, function(g)
		return g.DisplayOrder
	end)
end

function P.childrenInOrder(inst)
	local r = {}
	for _, c in data(inst).children do
		if data(c).info.isa.GuiObject then
			table.insert(r, c)
		end
	end
	return sorted(r, function(g)
		return g.ZIndex
	end)
end

-- visible GuiObjects in paint order
function P.renderList(ctx)
	local r = {}
	local function walk(inst)
		for _, c in P.childrenInOrder(inst) do
			if c.Visible then
				table.insert(r, c)
				walk(c)
			end
		end
	end
	for _, g in P.screenGuis(ctx) do
		walk(g)
	end
	return r
end

local function whyHidden(ctx, inst)
	local x = inst
	while x do
		local d = data(x)
		if d.info.isa.GuiObject then
			if not x.Visible then
				return `{I.fullName(x)} has Visible = false`
			end
		elseif d.class == "ScreenGui" then
			if not x.Enabled then
				return `{I.fullName(x)} is disabled`
			end
			if x.Parent ~= ctx.playerGui then
				return `{I.fullName(x)} is not in PlayerGui`
			end
			return nil
		end
		x = d.parent
	end
	return "not under a ScreenGui"
end

local function visible(ctx, inst)
	return whyHidden(ctx, inst) == nil
end

local function contains(n, p)
	local x, y = p.X, p.Y
	if n.rotation and n.rotation % 360 ~= 0 then
		local cx, cy, a = n.x + n.w / 2, n.y + n.h / 2, -math.rad(n.rotation)
		local dx, dy = x - cx, y - cy
		x, y = cx + dx * math.cos(a) - dy * math.sin(a), cy + dx * math.sin(a) + dy * math.cos(a)
	end
	if x < n.x or y < n.y or x > n.x + n.w or y > n.y + n.h then
		return false
	end
	local c = n.clip
	return not c or (p.X >= c.x and p.Y >= c.y and p.X <= c.x + c.w and p.Y <= c.y + c.h)
end

local function sinks(inst)
	local isa = data(inst).info.isa
	return isa.GuiButton or isa.TextBox or inst.Active == true
end

-- GuiObjects receiving input at p, topmost first, stopping at the first sinking one
local function targetsAt(ctx, p)
	local list = P.renderList(ctx)
	local nodes = L.get(ctx).nodes
	local r = {}
	for i = #list, 1, -1 do
		local n = nodes[list[i]]
		if n and contains(n, p) then
			table.insert(r, list[i])
			if sinks(list[i]) then
				return r, list[i]
			end
		end
	end
	return r, nil
end

local function inputObject(kind, p, keyCode)
	return setmetatable({
		UserInputType = kind,
		UserInputState = Enum.UserInputState.Begin,
		Position = V3(p and p.X or 0, p and p.Y or 0, 0),
		Delta = V3(0, 0, 0),
		KeyCode = keyCode or Enum.KeyCode.Unknown,
	}, {
		__rbxtype = "Instance",
		__index = {
			IsA = function(_, c)
				return c == "InputObject"
			end,
			IsModifierKeyDown = function()
				return false
			end,
		},
	})
end

local function uis(ctx, event, ...)
	I.fire(ctx.services.UserInputService, event, ...)
end

local function setType(ctx, kind)
	if ctx.input.lastType ~= kind then
		ctx.input.lastType = kind
		uis(ctx, "LastInputTypeChanged", kind)
	end
end

local function alive(ctx, inst)
	return not data(inst).destroyed and visible(ctx, inst)
end

local function moveEvent(ctx, over, newSet, input)
	-- MouseEnter / MouseLeave bookkeeping for mouse input
	if ctx.touch then
		return
	end
	for x in over do
		if not newSet[x] then
			over[x] = nil
			I.fire(x, "MouseLeave", input.Position.X, input.Position.Y)
		end
	end
	for x in newSet do
		if not over[x] then
			over[x] = true
			I.fire(x, "MouseEnter", input.Position.X, input.Position.Y)
		end
	end
end

local function press(ctx, p)
	local kind = ctx.touch and Enum.UserInputType.Touch or Enum.UserInputType.MouseButton1
	local input = inputObject(kind, p)
	ctx.input.mouse = p
	ctx.input.down = true
	setType(ctx, kind)
	local targets, sink = targetsAt(ctx, p)
	local st = { input = input, targets = targets, sink = sink, over = ctx.input.over or {} }
	ctx.input.over = st.over
	local set = {}
	for _, x in targets do
		set[x] = true
	end
	moveEvent(ctx, st.over, set, input)
	local processed = sink ~= nil
	if ctx.input.focused and ctx.input.focused ~= sink then
		ctx.input.focused:ReleaseFocus(false)
	end
	uis(ctx, "InputBegan", input, processed)
	if ctx.touch then
		uis(ctx, "TouchStarted", input, processed)
	end
	for _, x in targets do
		if not data(x).destroyed then
			I.fire(x, "InputBegan", input)
		end
	end
	if sink and data(sink).info.isa.GuiButton and sink.Active and sink.Interactable then
		st.button = sink
		I.fire(sink, "MouseButton1Down", p.X, p.Y)
	end
	return st
end

local function release(ctx, st, p, isTap)
	local input = st.input
	ctx.input.mouse = p
	ctx.input.down = false
	input.Position = V3(p.X, p.Y, 0)
	input.UserInputState = Enum.UserInputState.End
	local targets, sink = targetsAt(ctx, p)
	local processed = st.sink ~= nil
	uis(ctx, "InputEnded", input, processed)
	if ctx.touch then
		uis(ctx, "TouchEnded", input, processed)
		if isTap then
			uis(ctx, "TouchTap", { V2(p.X, p.Y) }, processed)
		end
	end
	local seen = {}
	for _, list in { st.targets, targets } do
		for _, x in list do
			if not seen[x] and not data(x).destroyed then
				seen[x] = true
				I.fire(x, "InputEnded", input)
			end
		end
	end
	local b = st.button
	if b and sink == b and alive(ctx, b) then
		I.fire(b, "MouseButton1Up", p.X, p.Y)
		I.fire(b, "MouseButton1Click")
		I.fire(b, "Activated", input, 1)
	end
	if isTap and st.sink and data(st.sink).class == "TextBox" and alive(ctx, st.sink) then
		st.sink:CaptureFocus()
	end
end

local function check(client, inst)
	local ctx = client.ctx
	assert(I.isInstance(inst), `expected a GuiObject, got {D.typeof(inst)}`)
	local d = data(inst)
	assert(d.ctx == ctx, `{d.name} belongs to {d.ctx.name}, not {ctx.name}`)
	assert(d.info.isa.GuiObject, `{I.fullName(inst)} is a {d.class}, not a GuiObject`)
	local name = I.fullName(inst)
	local hidden = whyHidden(ctx, inst)
	if hidden then
		error(`cannot tap {name}: {hidden}`, 0)
	end
	local x = inst
	while x and data(x).info.isa.GuiObject do
		if not x.Interactable then
			error(`cannot tap {name}: {I.fullName(x)} has Interactable = false`, 0)
		end
		x = x.Parent
	end
	if d.info.isa.GuiButton and not inst.Active then
		error(`cannot tap {name}: Active = false`, 0)
	end
	local n = L.get(ctx).nodes[inst]
	if n.w < 1 or n.h < 1 then
		error(`cannot tap {name}: size is {n.w}x{n.h}`, 0)
	end
	local p = V2(n.x + n.w / 2, n.y + n.h / 2)
	local vp = ctx.viewport
	if p.X < 0 or p.X > vp.X or p.Y + ctx.inset < 0 or p.Y + ctx.inset > vp.Y then
		error(`cannot tap {name}: centre ({p.X}, {p.Y}) is off screen ({vp.X}x{vp.Y})`, 0)
	end
	if not contains(n, p) then
		error(`cannot tap {name}: centre is clipped away by an ancestor`, 0)
	end
	local list = P.renderList(ctx)
	local nodes = L.get(ctx).nodes
	for i = #list, 1, -1 do
		local e = list[i]
		if e == inst then
			break
		end
		if sinks(e) and nodes[e] and contains(nodes[e], p) then
			error(`cannot tap {name}: covered by {I.fullName(e)}`, 0)
		end
	end
	return p
end

-- Scroll the way a person would until `inst` is in view, if it is in a scrolling list.
function Client:reveal(inst)
	local scroll = inst.Parent
	while scroll and scroll.ClassName ~= "ScrollingFrame" do
		scroll = scroll.Parent
	end
	if scroll then
		local top = inst.AbsolutePosition.Y - scroll.AbsolutePosition.Y
		local over = top + inst.AbsoluteSize.Y - scroll.AbsoluteSize.Y
		if top < 0 or over > 0 then
			local by = if top < 0 then top - 16 else over + 16
			scroll.CanvasPosition = V2(0, math.max(0, scroll.CanvasPosition.Y + by))
			self.world:advance(0.1)
		end
	end
end

function Client:tap(inst)
	local p = check(self, inst)
	local ctx, world = self.ctx, self.world
	local st = press(ctx, p)
	world:advance(0.05)
	if not ctx.dead then
		release(ctx, st, p, true)
		world:step()
	end
end

function Client:drag(points, seconds)
	assert(#points >= 1, "drag needs at least one point")
	local ctx, world = self.ctx, self.world
	seconds = seconds or 0.3
	local lengths, total = {}, 0
	for i = 2, #points do
		lengths[i] = (points[i] - points[i - 1]).Magnitude
		total += lengths[i]
	end
	local function at(dist)
		for i = 2, #points do
			if dist <= lengths[i] then
				return points[i - 1]:Lerp(points[i], lengths[i] == 0 and 1 or dist / lengths[i])
			end
			dist -= lengths[i]
		end
		return points[#points]
	end
	local st = press(ctx, points[1])
	local frames = math.max(1, math.floor(seconds * 60 + 0.5))
	local moveInput = st.input
	if not ctx.touch then
		moveInput = inputObject(Enum.UserInputType.MouseMovement, points[1])
	end
	local last = points[1]
	for f = 1, frames do
		world:step(seconds / frames)
		if ctx.dead then
			return
		end
		local p = at(total * f / frames)
		ctx.input.mouse = p
		moveInput.Position = V3(p.X, p.Y, 0)
		moveInput.Delta = V3(p.X - last.X, p.Y - last.Y, 0)
		moveInput.UserInputState = Enum.UserInputState.Change
		last = p
		local targets = targetsAt(ctx, p)
		local set = {}
		for _, x in targets do
			set[x] = true
		end
		moveEvent(ctx, st.over, set, moveInput)
		uis(ctx, "InputChanged", moveInput, st.sink ~= nil)
		if ctx.touch then
			uis(ctx, "TouchMoved", moveInput, st.sink ~= nil)
		end
		for _, x in targets do
			I.fire(x, "InputChanged", moveInput)
			I.fire(x, "MouseMoved", p.X, p.Y)
		end
	end
	release(ctx, st, points[#points], false)
	world:step()
end

local function keyEvent(ctx, code)
	local input = inputObject(Enum.UserInputType.Keyboard, nil, code)
	setType(ctx, Enum.UserInputType.Keyboard)
	local cas = data(ctx.services.ContextActionService).state
	local typing = ctx.input.focused ~= nil
	-- Roblox's own camera script takes these four, and bound actions take theirs.
	local processed = typing
		or table.find({ "I", "O", "Left", "Right" }, code.Name) ~= nil
	for _, a in cas and cas.actions or {} do
		processed = processed or table.find(a.inputs, code) ~= nil
	end
	ctx.input.keys[code] = true
	uis(ctx, "InputBegan", input, processed)
	local function actions(state)
		for _, a in cas and cas.actions or {} do
			if not typing and table.find(a.inputs, code) then
				ctx.world.sched:spawn(ctx, a.fn, a.name, state, input)
				break
			end
		end
	end
	actions(Enum.UserInputState.Begin)
	if ctx.input.focused and (code == Enum.KeyCode.Return or code == Enum.KeyCode.KeypadEnter) then
		ctx.input.focused:ReleaseFocus(true)
	end
	ctx.world:step()
	if ctx.dead then
		return
	end
	ctx.input.keys[code] = nil
	input.UserInputState = Enum.UserInputState.End
	uis(ctx, "InputEnded", input, processed)
	actions(Enum.UserInputState.End)
end

function Client:key(code)
	assert(D.rbxtype(code) == "EnumItem", "client:key expects Enum.KeyCode.X")
	keyEvent(self.ctx, code)
end

function Client:type(box, text, enter)
	assert(I.isInstance(box) and data(box).class == "TextBox", "client:type expects a TextBox")
	if self.ctx.input.focused ~= box then
		self:tap(box)
	end
	assert(self.ctx.input.focused == box, "TextBox did not take focus")
	if box.TextEditable then
		for first, last in Text.graphemes(text) do
			box.Text ..= text:sub(first, last)
			if self.ctx.input.focused ~= box then
				break
			end
		end
	end
	if enter then
		box:ReleaseFocus(true)
	end
	self.world:step()
end

local textClasses = { TextLabel = true, TextButton = true, TextBox = true }

function P.text(inst)
	local d = data(inst)
	if textClasses[d.class] then
		return (L.displayText(d))
	end
	return nil
end

local function matches(inst, q)
	if type(q) == "function" then
		return q(inst)
	end
	if q.Name and inst.Name ~= q.Name then
		return false
	end
	if q.ClassName and inst.ClassName ~= q.ClassName then
		return false
	end
	if q.Text and P.text(inst) ~= q.Text then
		return false
	end
	return true
end

function Client:findAll(q)
	local ctx = self.ctx
	local r = {}
	for _, x in I.descendants(ctx.playerGui, {}) do
		if
			(data(x).info.isa.GuiObject or data(x).class == "ScreenGui")
			and matches(x, q)
			and visible(ctx, x)
		then
			table.insert(r, x)
		end
	end
	return r
end

function Client:find(q)
	return self:findAll(q)[1]
end

function Client:findText(sub)
	return self:find(function(x)
		local t = P.text(x)
		return t ~= nil and t:find(sub, 1, true) ~= nil
	end)
end

local function r(n)
	return math.floor(n + 0.5)
end

function Client:tree()
	local ctx = self.ctx
	local nodes = L.get(ctx).nodes
	local out = {}
	local function line(x, depth)
		local n = nodes[x]
		local s = `{string.rep("  ", depth)}{data(x).class} "{x.Name}"`
		if n then
			s ..= ` [{r(n.x)},{r(n.y)} {r(n.w)}x{r(n.h)}]`
		end
		local t = P.text(x)
		if t then
			s ..= ` text="{t:gsub("\n", "\\n")}"`
		end
		table.insert(out, s)
		for _, c in P.childrenInOrder(x) do
			if c.Visible then
				line(c, depth + 1)
			end
		end
	end
	for _, g in P.screenGuis(ctx) do
		line(g, 0)
	end
	return table.concat(out, "\n")
end

return P
