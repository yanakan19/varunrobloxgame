--!nocheck
-- Serialise the visible GUI of a client to JSON; tests/harness/render.js draws it.
local D = require("./datatypes")
local I = require("./instance")
local L = require("./layout")
local Text = require("./text")
local J = require("./json")
local P = require("./input")
local W = require("./world")

local data = I.data
local Enum = D.Enum

local function child(inst, class)
	for _, c in data(inst).children do
		if data(c).class == class then
			return c
		end
	end
	return nil
end

local function round(n)
	return math.floor(n * 100 + 0.5) / 100
end

local function rgba(c, transparency)
	return {
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5),
		round(1 - math.clamp(transparency or 0, 0, 1)),
	}
end

local function sample(seq, t, lerp)
	local k = seq.Keypoints
	for i = 2, #k do
		if t <= k[i].Time then
			local span = k[i].Time - k[i - 1].Time
			return lerp(
				k[i - 1].Value,
				k[i].Value,
				span == 0 and 1 or math.clamp((t - k[i - 1].Time) / span, 0, 1)
			)
		end
	end
	return k[#k].Value
end

local function gradient(g)
	if not g or not g.Enabled then
		return nil
	end
	local times, seen = {}, {}
	for _, seq in { g.Color, g.Transparency } do
		for _, k in seq.Keypoints do
			if not seen[k.Time] then
				seen[k.Time] = true
				table.insert(times, k.Time)
			end
		end
	end
	table.sort(times)
	local stops = {}
	for _, t in times do
		local c = sample(g.Color, t, function(a, b, x)
			return a:Lerp(b, x)
		end)
		local tr = sample(g.Transparency, t, function(a, b, x)
			return a + (b - a) * x
		end)
		table.insert(stops, { round(t + g.Offset.X), c.R, c.G, c.B, round(1 - tr) })
	end
	return { rot = g.Rotation, stops = stops }
end

local function richLines(d, lines, raw)
	-- split the already wrapped plain lines back into styled spans
	local runs = Text.richRuns(raw)
	local flat, owner = {}, {}
	local pos = 0
	for i, run in runs do
		table.insert(flat, run.t)
		for k = pos + 1, pos + #run.t do
			owner[k] = i
		end
		pos += #run.t
	end
	local plain = table.concat(flat)
	local out, from = {}, 1
	for _, line in lines do
		local a = plain:find(line, from, true)
		local spans = {}
		if a and line ~= "" then
			local i = a
			while i < a + #line do
				local run = owner[i]
				local j = i
				while j + 1 < a + #line and owner[j + 1] == run do
					j += 1
				end
				local s = runs[run]
				table.insert(spans, {
					t = plain:sub(i, j),
					b = s.b,
					i = s.i,
					u = s.u,
					s = s.s,
					color = s.color,
					size = s.size,
				})
				i = j + 1
			end
			from = a + #line
		else
			spans = { { t = line } }
		end
		table.insert(out, spans)
	end
	return out
end

local function imageInfo(inst)
	local url = inst.Image
	if url == "" then
		return nil
	end
	local kind = (url:find("rbxthumb://type=Avatar") or url:lower():find("avatar")) and "avatar" or "image"
	return {
		kind = kind,
		label = url:gsub("rbxassetid://", ""):sub(1, 40),
		a = round(1 - inst.ImageTransparency),
		color = rgba(inst.ImageColor3, 0),
	}
end

local function build(ctx, nodes, inst)
	local n = nodes[inst]
	local d = data(inst)
	if not n then
		return nil
	end
	local s = n.scale
	local out = {
		c = d.class,
		n = d.name,
		x = round(n.x),
		y = round(n.y + ctx.inset),
		w = round(n.w),
		h = round(n.h),
		k = {},
	}
	if d.info.isa.GuiObject then
		local bgt = inst.BackgroundTransparency
		if bgt < 1 then
			out.bg = rgba(inst.BackgroundColor3, bgt)
		end
		local corner = child(inst, "UICorner")
		if corner then
			local r = corner.CornerRadius
			out.r = round(math.min(r.Scale * math.min(n.w, n.h) + r.Offset * s, math.min(n.w, n.h) / 2))
		elseif inst.BorderSizePixel > 0 and bgt < 1 then
			out.border = { w = inst.BorderSizePixel, c = rgba(inst.BorderColor3, bgt) }
		end
		if inst.Rotation ~= 0 then
			out.rot = inst.Rotation
		end
		if d.class == "CanvasGroup" then
			out.group = round(1 - math.clamp(inst.GroupTransparency, 0, 1))
			if inst.GroupColor3 ~= D.Color3.new(1, 1, 1) then
				out.tint = rgba(inst.GroupColor3, 0)
			end
			out.clip = true
			out.roundClip = true
		end
		if inst.ClipsDescendants or d.class == "ScrollingFrame" then
			out.clip = true
		end
		local grad = gradient(child(inst, "UIGradient"))
		out.grad = grad
		local isText = d.class == "TextLabel" or d.class == "TextButton" or d.class == "TextBox"
		for _, st in d.children do
			if data(st).class == "UIStroke" and st.Enabled then
				local v = { w = round(st.Thickness * s), c = rgba(st.Color, st.Transparency) }
				if isText and st.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
					out.textStroke = v
				else
					out.stroke = v
				end
			end
		end
		if isText then
			local t = n.text
			local raw, placeholder = L.displayText(d)
			local pl, pt, pr, pb = L.padding(d, n.w / s, n.h / s)
			local lines = t.lines
			local mv = inst.MaxVisibleGraphemes
			if mv >= 0 then
				local left = mv
				lines = table.clone(lines)
				for i, line in lines do
					local count, cut = 0, #line
					for _, last in Text.graphemes(line) do
						count += 1
						if count == left then
							cut = last
						end
					end
					if count > left then
						lines[i] = line:sub(1, left == 0 and 0 or cut)
					end
					left = math.max(0, left - count)
				end
			end
			local color = inst.TextColor3
			if placeholder then
				color = inst.PlaceholderColor3
			end
			if raw ~= "" and inst.TextTransparency < 1 then
				local spans
				if inst.RichText and not placeholder then
					spans = richLines(d, lines, inst.Text)
				else
					spans = {}
					for _, line in lines do
						table.insert(spans, { { t = line } })
					end
				end
				out.text = {
					x = round(pl * s),
					y = round(pt * s),
					w = round(n.w - (pl + pr) * s),
					h = round(n.h - (pt + pb) * s),
					lines = spans,
					size = round(t.size * s),
					font = round(t.size * s * Text.K),
					lh = round(t.size * s * inst.LineHeight),
					color = rgba(color, inst.TextTransparency),
					bold = t.bold,
					xa = inst.TextXAlignment.Name,
					ya = inst.TextYAlignment.Name,
				}
				if inst.TextStrokeTransparency < 1 then
					out.textStroke = { w = 1, c = rgba(inst.TextStrokeColor3, inst.TextStrokeTransparency) }
				end
			end
		end
		if d.class == "ImageLabel" or d.class == "ImageButton" then
			out.img = imageInfo(inst)
		end
	end
	for _, c in P.childrenInOrder(inst) do
		if c.Visible then
			local b = build(ctx, nodes, c)
			if b then
				table.insert(out.k, b)
			end
		end
	end
	if d.class == "ScrollingFrame" then
		L.expand(ctx, inst)
	end
	if d.class == "ScrollingFrame" and n.canvas then
		local cv = n.canvas
		local bar = inst.ScrollBarThickness * s
		if bar > 0 and cv.h > cv.winH + 0.5 then
			local len = math.max(20, cv.winH * cv.winH / cv.h)
			out.bar = {
				x = round(n.w - bar),
				y = round(cv.y * s / cv.h * cv.winH),
				w = round(bar),
				h = round(len),
				c = rgba(inst.ScrollBarImageColor3, 0.6),
			}
		end
	end
	if #out.k == 0 then
		out.k = nil
	end
	return out
end

function W.Client:shot(name)
	local ctx = self.ctx
	assert(name and name:match("^[%w%-_%.]+$"), "shot name must be a plain file name")
	local nodes = L.get(ctx).nodes
	local roots = {}
	for _, g in P.screenGuis(ctx) do
		local b = build(ctx, nodes, g)
		if b then
			table.insert(roots, b)
		end
	end
	local shot = {
		name = name,
		w = ctx.viewport.X,
		h = ctx.viewport.Y,
		inset = ctx.inset,
		backdrop = self.world.opts.backdrop or "#5b6b7f",
		roots = roots,
	}
	local json = J.encode(shot)
	if W.shots then
		print(`@@SHOT@@{name}@@{json}`)
	end
	return shot, json
end

return {}
