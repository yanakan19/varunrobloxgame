--!nocheck
-- GUI layout. Coordinates are Roblox AbsolutePosition space (origin below the top bar inset).
local D = require("./datatypes")
local I = require("./instance")
local Text = require("./text")
local Enum = D.Enum

local L = {}
local data = I.data

local function isGui(d)
	return d.info.isa.GuiObject == true
end

local function prop(d, k)
	local v = d.props[k]
	if v == nil then
		v = d.info.defaults[k]
		if v == nil then
			return nil
		end
	end
	return v
end

local ZERO = D.UDim2.new()
local V0 = D.Vector2.zero

local function udim(u, base)
	return u.Scale * base + u.Offset
end

-- UI modifier children (UIPadding, UIScale, ...) by class, cached per layout pass
local modifiers = {}
local NONE = {}
local function childOf(d, class)
	local m = modifiers[d]
	if not m then
		m = NONE
		for _, c in d.children do
			local cd = data(c)
			if cd.class:sub(1, 2) == "UI" then
				if m == NONE then
					m = {}
				end
				m[cd.class] = m[cd.class] or c
			end
		end
		modifiers[d] = m
	end
	local c = m[class]
	if c then
		return data(c), c
	end
	return nil
end

local function isTextClass(d)
	return d.class == "TextLabel" or d.class == "TextButton" or d.class == "TextBox"
end

local function isBold(d)
	local ff = d.props.FontFace
	if ff then
		if string.find(ff.Family, "FredokaOne") then
			return "title"
		elseif string.find(ff.Family, "Nunito") then
			return if ff.Weight.Value >= Enum.FontWeight.SemiBold.Value then "nunitoBold" else "nunito"
		end
		return ff.Weight.Value >= Enum.FontWeight.SemiBold.Value
	end
	local f = d.props.Font
	if f then
		local n = f.Name
		return n:find("Bold") ~= nil or n:find("Black") ~= nil or n == "LuckiestGuy" or n == "FredokaOne"
	end
	return false
end
L.isBold = isBold

-- text shown by a text object (placeholder for empty TextBox)
local function displayText(d)
	local t = prop(d, "Text") or ""
	if d.class == "TextBox" and t == "" then
		return d.props.PlaceholderText or "", true
	end
	if d.props.RichText then
		t = Text.stripRich(t)
	end
	return t, false
end
L.displayText = displayText

local function padding(d, w, h)
	local p = childOf(d, "UIPadding")
	if not p then
		return 0, 0, 0, 0
	end
	local z = D.UDim.new()
	return udim(p.props.PaddingLeft or z, w),
		udim(p.props.PaddingTop or z, h),
		udim(p.props.PaddingRight or z, w),
		udim(p.props.PaddingBottom or z, h)
end
L.padding = padding

-- Fit text into a box; returns {size, lines, width, height, fits}. Results are cached and must not be mutated.
local textCache, textCached = {}, 0
local computeText

function computeText(text, bold, lh, size, scaled, wrapped, truncate, tc, minS, maxS, boxW, boxH, forceWidth)
	if scaled then
		local lo, hi = math.floor(minS), math.floor(maxS)
		while lo < hi do
			local mid = math.ceil((lo + hi) / 2)
			local lines, w = Text.wrap(text, mid, bold, nil)
			local hfit = #lines * mid * lh <= boxH + 0.5 and w <= boxW + 0.5
			if not hfit then
				-- try wrapping on word boundaries
				local longest = 0
				for word in text:gmatch("%S+") do
					longest = math.max(longest, Text.width(word, mid, bold))
				end
				if longest <= boxW + 0.5 then
					local wl = Text.wrap(text, mid, bold, boxW)
					hfit = #wl * mid * lh <= boxH + 0.5
				end
			end
			if hfit then
				lo = mid
			else
				hi = mid - 1
			end
		end
		size = lo
		wrapped = true
	elseif tc then
		size = math.clamp(size, minS, maxS)
	end
	local lines, width = Text.wrap(text, size, bold, (wrapped or forceWidth) and boxW or nil)
	local height = #lines * size * lh
	local fits = width <= boxW + 0.5 and height <= boxH + 0.5
	if truncate ~= nil and truncate ~= Enum.TextTruncate.None then
		local maxLines = math.max(1, math.floor((boxH + 0.5) / (size * lh)))
		if #lines > maxLines then
			while #lines > maxLines do
				table.remove(lines)
			end
			lines[maxLines] = Text.truncate(lines[maxLines] .. "…", size, bold, boxW)
		end
		width = 0
		for i, l in lines do
			lines[i] = Text.truncate(l, size, bold, boxW)
			width = math.max(width, Text.width(lines[i], size, bold))
		end
		height = #lines * size * lh
	end
	if text == "" then
		width, height = 0, 0
	end
	return {
		size = size,
		lines = lines,
		width = width,
		height = height,
		fits = fits,
		wrapped = wrapped,
		bold = bold,
	}
end

local function textLayout(d, boxW, boxH, forceWidth)
	local text = displayText(d)
	local bold = isBold(d)
	local lh = prop(d, "LineHeight") or 1
	local size = prop(d, "TextSize")
	local scaled = prop(d, "TextScaled")
	local wrapped = prop(d, "TextWrapped")
	local truncate = prop(d, "TextTruncate")
	local tc = childOf(d, "UITextSizeConstraint")
	local minS = tc and prop(tc, "MinTextSize") or 1
	local maxS = tc and prop(tc, "MaxTextSize") or 100
	local key =
		`{boxW}:{boxH}:{size}:{lh}:{bold}:{scaled}:{wrapped}:{truncate and truncate.Name}:{tc ~= nil}:{minS}:{maxS}:{forceWidth}:{text}`
	local hit = textCache[key]
	if not hit then
		if textCached > 4000 then
			table.clear(textCache)
			textCached = 0
		end
		hit = computeText(
			text,
			bold,
			lh,
			size,
			scaled,
			wrapped,
			truncate,
			tc ~= nil,
			minS,
			maxS,
			boxW,
			boxH,
			forceWidth
		)
		textCache[key] = hit
		textCached += 1
	end
	return hit
end

local measure, arrange

local function constrain(d, w, h, pw, ph)
	local sc = childOf(d, "UISizeConstraint")
	if sc then
		local mn, mx = prop(sc, "MinSize"), prop(sc, "MaxSize")
		w = math.clamp(w, mn.X, math.max(mn.X, mx.X))
		h = math.clamp(h, mn.Y, math.max(mn.Y, mx.Y))
	end
	local ar = childOf(d, "UIAspectRatioConstraint")
	if ar then
		local r = prop(ar, "AspectRatio")
		if prop(ar, "AspectType") == Enum.AspectType.ScaleWithParentSize then
			if prop(ar, "DominantAxis") == Enum.DominantAxis.Width then
				h = w / r
			else
				w = h * r
			end
		elseif h <= 0 or w / h > r then
			w = h * r
		else
			h = w / r
		end
	end
	return w, h
end

function measure(pass, inst, pw, ph)
	local d = data(inst)
	local size = prop(d, "Size") or ZERO
	local sc = prop(d, "SizeConstraint")
	local bx, by = pw, ph
	if sc == Enum.SizeConstraint.RelativeXX then
		by = pw
	elseif sc == Enum.SizeConstraint.RelativeYY then
		bx = ph
	end
	local w, h = udim(size.X, bx), udim(size.Y, by)
	w, h = constrain(d, w, h, pw, ph)
	local auto = prop(d, "AutomaticSize")
	if auto and auto ~= Enum.AutomaticSize.None then
		local ax = auto ~= Enum.AutomaticSize.Y
		local ay = auto ~= Enum.AutomaticSize.X
		local pl, pt, pr, pb = padding(d, w, h)
		local cw, ch = math.max(0, w - pl - pr), math.max(0, h - pt - pb)
		local ew, eh = 0, 0
		if isTextClass(d) then
			local wrapW = prop(d, "TextWrapped") and not ax and cw or nil
			local tl
			if wrapW then
				tl = textLayout(d, wrapW, math.huge)
			elseif prop(d, "TextWrapped") and ax then
				-- grow up to the available parent width, then wrap
				tl = textLayout(d, math.max(cw, pw - pl - pr), math.huge, true)
			else
				local t = displayText(d)
				local size_ = prop(d, "TextSize")
				local lines, width = Text.wrap(t, size_, isBold(d), nil)
				tl = { width = width, height = #lines * size_ * (prop(d, "LineHeight") or 1) }
			end
			ew, eh = math.ceil(tl.width), math.ceil(tl.height)
		end
		local res = arrange(pass, inst, cw, ch, cw, ch, true)
		ew, eh = math.max(ew, res.ew), math.max(eh, res.eh)
		if ax then
			w = math.max(w, ew + pl + pr)
		end
		if ay then
			h = math.max(h, eh + pt + pb)
		end
		local sz = childOf(d, "UISizeConstraint")
		if sz then
			local mn, mx = prop(sz, "MinSize"), prop(sz, "MaxSize")
			w = math.clamp(w, mn.X, math.max(mn.X, mx.X))
			h = math.clamp(h, mn.Y, math.max(mn.Y, mx.Y))
		end
	end
	return w, h
end

local function guiChildren(d)
	local r = {}
	for _, c in d.children do
		if isGui(data(c)) then
			table.insert(r, c)
		end
	end
	return r
end

local function sortFor(layout, items)
	local order = prop(layout, "SortOrder")
	local idx = {}
	for i, c in items do
		idx[c] = i
	end
	table.sort(items, function(a, b)
		local da, db = data(a), data(b)
		if order == Enum.SortOrder.LayoutOrder then
			local x, y = prop(da, "LayoutOrder") or 0, prop(db, "LayoutOrder") or 0
			if x ~= y then
				return x < y
			end
		elseif da.name ~= db.name then
			return da.name < db.name
		end
		return idx[a] < idx[b]
	end)
end

local function align(a, free)
	if a == nil then
		return 0
	end
	local n = a.Name
	if n == "Center" then
		return free / 2
	elseif n == "Right" or n == "Bottom" then
		return free
	end
	return 0
end

local function listArrange(pass, layout, items, cw, ch, sw, sh, measuring)
	local vertical = prop(layout, "FillDirection") == Enum.FillDirection.Vertical
	local main = vertical and ch or cw
	local cross = vertical and cw or ch
	local gap = udim(prop(layout, "Padding"), vertical and sh or sw)
	local mainFlex = prop(layout, vertical and "VerticalFlex" or "HorizontalFlex")
	local crossFlex = prop(layout, vertical and "HorizontalFlex" or "VerticalFlex")
	local wraps = prop(layout, "Wraps")
	local lineAlign = prop(layout, "ItemLineAlignment")
	local mainAlign = prop(layout, vertical and "VerticalAlignment" or "HorizontalAlignment")
	local crossAlign = prop(layout, vertical and "HorizontalAlignment" or "VerticalAlignment")
	local lines = { { items = {}, total = 0, cross = 0 } }
	for _, c in items do
		local w, h = measure(pass, c, sw, sh)
		local m, x = w, h
		if vertical then
			m, x = h, w
		end
		local line = lines[#lines]
		local add = m + (#line.items > 0 and gap or 0)
		if wraps and #line.items > 0 and line.total + add > main + 0.5 then
			line = { items = {}, total = 0, cross = 0 }
			table.insert(lines, line)
			add = m
		end
		table.insert(line.items, { inst = c, m = m, x = x })
		line.total += add
		line.cross = math.max(line.cross, x)
	end
	local out = {}
	local totalCross = 0
	for i, line in lines do
		totalCross += line.cross + (i > 1 and gap or 0)
	end
	local ew, et = 0, 0
	local crossPos = #lines == 1 and 0 or align(crossAlign, cross - totalCross)
	for _, line in lines do
		et = math.max(et, line.total)
		local free = main - line.total
		local n = #line.items
		local grow, shrink = 0, 0
		for _, it in line.items do
			local fi = childOf(data(it.inst), "UIFlexItem")
			local g, s = 0, 0
			if fi then
				local mode = prop(fi, "FlexMode").Name
				if mode == "Grow" then
					g = 1
				elseif mode == "Shrink" then
					s = 1
				elseif mode == "Fill" then
					g, s = 1, 1
				elseif mode == "Custom" then
					g, s = prop(fi, "GrowRatio"), prop(fi, "ShrinkRatio")
				end
			elseif mainFlex == Enum.UIFlexAlignment.Fill then
				g, s = 1, 1
			end
			it.g, it.s = g, s
			grow += g
			shrink += s * it.m
		end
		if not measuring then
			if free > 0 and grow > 0 then
				for _, it in line.items do
					it.m += free * it.g / grow
				end
				free = 0
			elseif free < 0 and shrink > 0 then
				for _, it in line.items do
					it.m = math.max(0, it.m + free * it.s * it.m / shrink)
				end
				free = 0
			end
		end
		local start, extra = 0, 0
		local fname = mainFlex and mainFlex.Name or "None"
		if not measuring and free > 0 and fname == "SpaceBetween" and n > 1 then
			extra = free / (n - 1)
		elseif not measuring and free > 0 and fname == "SpaceAround" then
			extra = free / n
			start = extra / 2
		elseif not measuring and free > 0 and fname == "SpaceEvenly" then
			extra = free / (n + 1)
			start = extra
		elseif not measuring then
			start = align(mainAlign, free)
		end
		local lineCross = #lines == 1 and cross or line.cross
		if #lines > 1 and crossFlex == Enum.UIFlexAlignment.Fill then
			lineCross = line.cross + math.max(0, cross - totalCross) / #lines
		end
		local pos = start
		for _, it in line.items do
			local x = it.x
			local a = crossAlign
			local offset
			local stretch = crossFlex == Enum.UIFlexAlignment.Fill
				or (lineAlign and lineAlign.Name == "Stretch")
			if stretch and not measuring then
				x = lineCross
			end
			if #lines == 1 then
				offset = measuring and 0 or align(a, cross - x)
			else
				local ln = lineAlign and lineAlign.Name
				offset = ln == "Center" and (lineCross - x) / 2 or ln == "End" and lineCross - x or 0
			end
			if vertical then
				table.insert(out, { inst = it.inst, x = crossPos + offset, y = pos, w = x, h = it.m })
			else
				table.insert(out, { inst = it.inst, x = pos, y = crossPos + offset, w = it.m, h = x })
			end
			pos += it.m + gap + extra
		end
		crossPos += lineCross + gap
	end
	ew = #lines == 1 and lines[1].cross or totalCross
	if vertical then
		return out, ew, et
	end
	return out, et, ew
end

local function gridArrange(pass, layout, items, cw, ch, sw, sh, measuring)
	local cs, cp = prop(layout, "CellSize"), prop(layout, "CellPadding")
	local w, h = udim(cs.X, sw), udim(cs.Y, sh)
	w, h = constrain(layout, w, h, sw, sh)
	local px, py = udim(cp.X, sw), udim(cp.Y, sh)
	local horizontal = prop(layout, "FillDirection") == Enum.FillDirection.Horizontal
	local main, size, gap = cw, w, px
	if not horizontal then
		main, size, gap = ch, h, py
	end
	local per = math.max(1, math.floor((main + gap + 0.5) / math.max(1e-6, size + gap)))
	local max = prop(layout, "FillDirectionMaxCells")
	if max > 0 then
		per = math.min(per, max)
	end
	local n = #items
	local used = math.min(n, per)
	local lines = math.ceil(n / per)
	local cols, rows = used, lines
	if not horizontal then
		cols, rows = lines, used
	end
	local bw = cols > 0 and cols * w + (cols - 1) * px or 0
	local bh = rows > 0 and rows * h + (rows - 1) * py or 0
	local ox = measuring and 0 or align(prop(layout, "HorizontalAlignment"), cw - bw)
	local oy = measuring and 0 or align(prop(layout, "VerticalAlignment"), ch - bh)
	local corner = prop(layout, "StartCorner").Name
	local out = {}
	for i, c in items do
		local a, b = (i - 1) % per, (i - 1) // per
		local col, row = a, b
		if not horizontal then
			col, row = b, a
		end
		if corner:find("Right") then
			col = cols - 1 - col
		end
		if corner:find("Bottom") then
			row = rows - 1 - row
		end
		table.insert(out, { inst = c, x = ox + col * (w + px), y = oy + row * (h + py), w = w, h = h })
	end
	return out, bw, bh, { cellW = w, cellH = h, cols = cols, rows = rows }
end

-- Place the children of `inst` in a content box cw x ch. sw/sh = base for scale sizes.
function arrange(pass, inst, cw, ch, sw, sh, measuring)
	local key = `{cw}:{ch}:{sw}:{sh}:{measuring}`
	local memo = pass.memo[inst]
	if memo and memo[key] then
		return memo[key]
	end
	local d = data(inst)
	local guis = guiChildren(d)
	local layout = childOf(d, "UIListLayout")
	local grid = not layout and childOf(d, "UIGridLayout")
	local res = { rects = {}, ew = 0, eh = 0 }
	local managed = {}
	if layout or grid then
		local items = {}
		for _, c in guis do
			if prop(data(c), "Visible") then
				table.insert(items, c)
				managed[c] = true
			end
		end
		sortFor(layout or grid, items)
		local out, ew, eh, info
		if layout then
			out, ew, eh = listArrange(pass, layout, items, cw, ch, sw, sh, measuring)
		else
			out, ew, eh, info = gridArrange(pass, grid, items, cw, ch, sw, sh, measuring)
		end
		res.rects, res.ew, res.eh, res.grid = out, ew, eh, info
		res.layoutInst = select(2, childOf(d, layout and "UIListLayout" or "UIGridLayout"))
	end
	for _, c in guis do
		if not managed[c] then
			local cd = data(c)
			local w, h = measure(pass, c, sw, sh)
			local pos = prop(cd, "Position") or ZERO
			local a = prop(cd, "AnchorPoint") or V0
			local x, y = udim(pos.X, sw) - a.X * w, udim(pos.Y, sh) - a.Y * h
			table.insert(res.rects, { inst = c, x = x, y = y, w = w, h = h })
			if not layout and not grid and prop(cd, "Visible") then
				res.ew = math.max(res.ew, x + w)
				res.eh = math.max(res.eh, y + h)
			end
		end
	end
	if not memo then
		memo = {}
		pass.memo[inst] = memo
	end
	memo[key] = res
	return res
end

local function intersect(a, b)
	if not a then
		return b
	end
	local x, y = math.max(a.x, b.x), math.max(a.y, b.y)
	return {
		x = x,
		y = y,
		w = math.max(0, math.min(a.x + a.w, b.x + b.w) - x),
		h = math.max(0, math.min(a.y + a.h, b.y + b.h) - y),
	}
end

-- Placement is lazy: a node is placed when its parent is expanded, and its own children only when asked.
local function place(pass, inst, lx, ly, lw, lh, T, clip, absRot)
	local d = data(inst)
	local s, ox, oy = T.s, T.ox, T.oy
	local us = childOf(d, "UIScale")
	if us then
		local k = prop(us, "Scale")
		local a = prop(d, "AnchorPoint") or V0
		local px, py = lx + a.X * lw, ly + a.Y * lh
		ox, oy = ox + s * px * (1 - k), oy + s * py * (1 - k)
		s *= k
	end
	local node = { x = lx * s + ox, y = ly * s + oy, w = lw * s, h = lh * s, scale = s, clip = clip }
	node.rotation = absRot + (prop(d, "Rotation") or 0)
	pass.nodes[inst] = node
	if isTextClass(d) then
		local pl, pt, pr, pb = padding(d, lw, lh)
		node.text = textLayout(d, math.max(0, lw - pl - pr), math.max(0, lh - pt - pb))
	end
	local childClip = clip
	if prop(d, "ClipsDescendants") or d.class == "ScrollingFrame" or d.class == "CanvasGroup" then
		childClip = intersect(clip, node)
	end
	pass.pending[inst] = { lx, ly, lw, lh, { s = s, ox = ox, oy = oy }, childClip, node }
end

local function placeChildren(pass, inst, lx, ly, lw, lh, T, clip, node)
	local d = data(inst)
	local bw, bh = lw, lh
	local pl, pt, pr, pb = padding(d, lw, lh)
	local cw, ch = lw - pl - pr, lh - pt - pb
	local sw, sh = cw, ch
	local ox, oy = 0, 0
	-- scale sizes resolve against the pre-expansion size on AutomaticSize axes
	local auto = d.props.AutomaticSize
	if auto and auto ~= Enum.AutomaticSize.None then
		local size = prop(d, "Size") or ZERO
		if auto ~= Enum.AutomaticSize.Y and size.X.Scale == 0 then
			sw = math.max(0, size.X.Offset - pl - pr)
		end
		if auto ~= Enum.AutomaticSize.X and size.Y.Scale == 0 then
			sh = math.max(0, size.Y.Offset - pt - pb)
		end
	end
	if d.class == "ScrollingFrame" then
		local canvas = prop(d, "CanvasSize")
		bw, bh = math.max(udim(canvas.X, lw), lw), math.max(udim(canvas.Y, lh), lh)
		local ac = prop(d, "AutomaticCanvasSize")
		if ac and ac ~= Enum.AutomaticSize.None then
			local res = arrange(pass, inst, bw - pl - pr, bh - pt - pb, lw - pl - pr, lh - pt - pb, true)
			if ac ~= Enum.AutomaticSize.Y then
				bw = math.max(bw, res.ew + pl + pr)
			end
			if ac ~= Enum.AutomaticSize.X then
				bh = math.max(bh, res.eh + pt + pb)
			end
		end
		cw, ch = bw - pl - pr, bh - pt - pb
		sw, sh = cw, ch
		local cp = d.props.CanvasPosition or V0
		ox = math.clamp(cp.X, 0, math.max(0, bw - lw))
		oy = math.clamp(cp.Y, 0, math.max(0, bh - lh))
		node.canvas = { w = bw * T.s, h = bh * T.s, x = ox, y = oy, winW = lw * T.s, winH = lh * T.s }
	end
	local res = arrange(pass, inst, cw, ch, sw, sh, false)
	if res.layoutInst then
		pass.layouts[res.layoutInst] = { w = res.ew * T.s, h = res.eh * T.s, grid = res.grid, scale = T.s }
	end
	for _, r in res.rects do
		place(pass, r.inst, lx + pl + r.x - ox, ly + pt + r.y - oy, r.w, r.h, T, clip, node.rotation or 0)
	end
end

local function guiInset(ctx, d)
	if not prop(d, "IgnoreGuiInset") and prop(d, "ScreenInsets") == Enum.ScreenInsets.CoreUISafeInsets then
		return 0
	end
	return ctx.inset
end

local function expand(pass, inst)
	local p = pass.pending[inst]
	if p then
		pass.pending[inst] = nil
		placeChildren(pass, inst, table.unpack(p))
	end
end

local function placeRoot(pass, ctx, sg)
	local d = data(sg)
	if d.class ~= "ScreenGui" or d.parent ~= ctx.playerGui then
		return
	end
	local vp = ctx.viewport
	local up = guiInset(ctx, d)
	local x, y, w, h = 0, -up, vp.X, vp.Y - ctx.inset + up
	local s, ox, oy = 1, 0, 0
	local us = childOf(d, "UIScale")
	if us then
		s = prop(us, "Scale")
		ox, oy = x * (1 - s), y * (1 - s)
	end
	local node = { x = x * s + ox, y = y * s + oy, w = w * s, h = h * s, scale = s, rotation = 0 }
	pass.nodes[sg] = node
	pass.pending[sg] =
		{ x, y, w, h, { s = s, ox = ox, oy = oy }, { x = 0, y = -ctx.inset, w = vp.X, h = vp.Y }, node }
end

local function newPass(ctx)
	table.clear(modifiers)
	local pass = { memo = {}, pending = {}, layouts = {}, version = ctx.layoutVersion }
	-- pass.nodes[inst] computes on first access by expanding the ancestor chain
	pass.nodes = setmetatable({}, {
		__index = function(nodes, inst)
			local parent = data(inst).parent
			if not parent then
				return nil
			end
			if parent == ctx.playerGui then
				placeRoot(pass, ctx, inst)
			elseif nodes[parent] then
				expand(pass, parent)
			end
			return rawget(nodes, inst)
		end,
	})
	return pass
end

function L.get(ctx)
	local p = ctx.layoutPass
	if not p or p.version ~= ctx.layoutVersion then
		p = newPass(ctx)
		ctx.layoutPass = p
	end
	return p
end

-- place the children of `inst` (needed for canvas sizes and layout content sizes)
function L.expand(ctx, inst)
	local pass = L.get(ctx)
	if pass.nodes[inst] then
		expand(pass, inst)
	end
	return pass
end

local V2 = D.Vector2.new
local function node(inst, d)
	return L.get(d.ctx).nodes[inst]
end
local G = I.getters("GuiBase2d")
function G.AbsolutePosition(inst, d)
	local n = node(inst, d)
	return n and V2(n.x, n.y) or V0
end
function G.AbsoluteSize(inst, d)
	local n = node(inst, d)
	return n and V2(n.w, n.h) or V0
end
function G.AbsoluteRotation(inst, d)
	local n = node(inst, d)
	return n and n.rotation or 0
end
for _, class in { "TextLabel", "TextButton", "TextBox" } do
	local g = I.getters(class)
	local function measured(inst, d)
		local n = node(inst, d)
		if n then
			return n.text, n.scale
		end
		return textLayout(d, math.huge, math.huge), 1
	end
	function g.TextBounds(inst, d)
		local t = measured(inst, d)
		return V2(math.ceil(t.width), math.ceil(t.height))
	end
	function g.TextFits(inst, d)
		return measured(inst, d).fits
	end
	function g.ContentText(inst, d)
		return (displayText(d))
	end
end
local S = I.getters("ScrollingFrame")
function S.AbsoluteCanvasSize(inst, d)
	L.expand(d.ctx, inst)
	local n = node(inst, d)
	return n and V2(n.canvas.w, n.canvas.h) or V0
end
function S.AbsoluteWindowSize(inst, d)
	L.expand(d.ctx, inst)
	local n = node(inst, d)
	return n and V2(n.canvas.winW, n.canvas.winH) or V0
end
local function layoutResult(inst, d)
	return d.parent and L.expand(d.ctx, d.parent).layouts[inst]
end
for _, class in { "UIListLayout", "UIGridLayout" } do
	local g = I.getters(class)
	function g.AbsoluteContentSize(inst, d)
		local r = layoutResult(inst, d)
		return r and V2(r.w, r.h) or V0
	end
end
local GG = I.getters("UIGridLayout")
function GG.AbsoluteCellSize(inst, d)
	local r = layoutResult(inst, d)
	return r and V2(r.grid.cellW * r.scale, r.grid.cellH * r.scale) or V0
end
function GG.AbsoluteCellCount(inst, d)
	local r = layoutResult(inst, d)
	return r and V2(r.grid.cols, r.grid.rows) or V0
end

-- fire Absolute* / TextBounds change signals for watched properties
function L.flush(ctx)
	if ctx.watchVersion == ctx.layoutVersion or not next(ctx.watch) then
		return
	end
	ctx.watchVersion = ctx.layoutVersion
	local fired = {}
	for inst, props in ctx.watch do
		for name, last in props do
			local now = inst[name]
			if now ~= last then
				props[name] = now
				table.insert(fired, { inst, name })
			end
		end
	end
	for _, f in fired do
		I.changed(f[1], data(f[1]), f[2])
	end
end

return L
