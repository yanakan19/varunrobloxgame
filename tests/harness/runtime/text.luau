--!nocheck
-- Approximate text metrics. Advance widths measured from Inter at 100px (ASCII 32..126); screenshots use the same font.
local T = {}
local function parse(s)
	local r = {}
	for n in string.gmatch(s, "%d+") do
		table.insert(r, tonumber(n))
	end
	return r
end
local regular = parse(
	"28,29,47,63,64,98,64,30,36,36,50,66,29,46,29,36,63,41,61,62,65,61,62,57,62,62,29,30,66,66,66,51,97,69,65,73,72,60,59,75,74,27,57,67,57,90,75,76,64,76,64,64,65,74,69,99,68,68,63,36,36,36,47,46,32,56,61,57,61,58,37,61,59,24,24,55,24,88,59,60,61,61,38,53,33,59,56,82,55,56,55,43,33,43,66"
)
local bold = parse(
	"24,34,55,65,65,102,67,34,38,38,56,68,33,47,33,39,67,43,63,65,68,64,65,58,65,65,33,34,68,68,68,56,102,75,66,74,72,61,59,75,75,28,58,72,57,93,76,77,65,78,66,65,67,73,75,104,74,73,66,38,39,38,49,48,37,58,63,59,63,60,40,63,62,27,27,58,27,91,62,61,63,63,41,56,37,62,60,85,58,60,57,47,37,47,68"
)

-- CSS font px per Roblox TextSize
T.K = 0.92

local function charWidth(cp, tbl)
	if cp >= 32 and cp <= 126 then
		return tbl[cp - 31]
	elseif
		cp == 0xFE0F
		or cp == 0x200D
		or (cp >= 0x1F3FB and cp <= 0x1F3FF)
		or (cp >= 0xE0020 and cp <= 0xE007F)
	then
		return 0
	elseif cp >= 0x1F1E6 and cp <= 0x1F1FF then
		return 65 -- regional indicator, two make a flag
	elseif cp >= 0x2600 then
		return 130
	end
	return 62
end

function T.width(s, size, isBold)
	local tbl = isBold and bold or regular
	local w = 0
	local ok = pcall(function()
		for _, cp in utf8.codes(s) do
			w += charWidth(cp, tbl)
		end
	end)
	if not ok then
		w = #s * 60
	end
	return w * size * T.K / 100
end

-- Approximation of Roblox's utf8.graphemes: combining marks, variation selectors, skin tones,
-- ZWJ sequences, tags and regional indicator pairs stay with their base.
function T.graphemes(s)
	local bounds = {}
	local prevZwj, regional = false, false
	for p, cp in utf8.codes(s) do
		local joins = #bounds > 0
			and (
				prevZwj
				or cp == 0x200D
				or (cp >= 0x300 and cp <= 0x36F)
				or (cp >= 0xFE00 and cp <= 0xFE0F)
				or (cp >= 0x1F3FB and cp <= 0x1F3FF)
				or (cp >= 0xE0020 and cp <= 0xE007F)
				or cp == 0x20E3
				or (regional and cp >= 0x1F1E6 and cp <= 0x1F1FF)
			)
		regional = not joins and cp >= 0x1F1E6 and cp <= 0x1F1FF
		prevZwj = cp == 0x200D
		local last = p + #utf8.char(cp) - 1
		if joins then
			bounds[#bounds][2] = last
		else
			table.insert(bounds, { p, last })
		end
	end
	local i = 0
	return function()
		i += 1
		local b = bounds[i]
		if b then
			return b[1], b[2]
		end
		return nil
	end
end

local function chars(s)
	local r = {}
	for first, last in T.graphemes(s) do
		table.insert(r, s:sub(first, last))
	end
	return r
end

-- Returns list of lines and the widest line width. maxWidth nil = no wrapping.
function T.wrap(text, size, isBold, maxWidth)
	local lines, widest = {}, 0
	local function emit(l)
		table.insert(lines, l)
		widest = math.max(widest, T.width(l, size, isBold))
	end
	for para in (text .. "\n"):gmatch("([^\n]*)\n") do
		if not maxWidth or T.width(para, size, isBold) <= maxWidth + 0.5 then
			emit(para)
		else
			local line = nil
			for word in (para .. " "):gmatch("([^ ]*) ") do
				local cand = line == nil and word or line .. " " .. word
				if T.width(cand, size, isBold) <= maxWidth + 0.5 then
					line = cand
				else
					if line ~= nil then
						emit(line)
					end
					line = word
					if T.width(word, size, isBold) > maxWidth then
						local cur = ""
						for _, ch in chars(word) do
							if cur ~= "" and T.width(cur .. ch, size, isBold) > maxWidth then
								emit(cur)
								cur = ch
							else
								cur ..= ch
							end
						end
						line = cur
					end
				end
			end
			emit(line or "")
		end
	end
	return lines, widest
end

function T.truncate(line, size, isBold, maxWidth)
	if T.width(line, size, isBold) <= maxWidth then
		return line
	end
	local cs = chars(line)
	while #cs > 0 do
		table.remove(cs)
		local s = table.concat(cs) .. "…"
		if T.width(s, size, isBold) <= maxWidth then
			return s
		end
	end
	return "…"
end

local entities = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }
function T.stripRich(s)
	s = s:gsub("<br%s*/?>", "\n"):gsub("<!%-%-.-%-%->", ""):gsub("<[^<>]->", "")
	return (s:gsub("&(%a+);", entities))
end

-- Split rich text into runs {text, b, i, u, s, color, size}
function T.richRuns(s)
	s = s:gsub("<br%s*/?>", "\n")
	local runs, stack = {}, { {} }
	local pos = 1
	local function push(txt)
		if txt ~= "" then
			local run = table.clone(stack[#stack])
			run.t = txt:gsub("&(%a+);", entities)
			table.insert(runs, run)
		end
	end
	while pos <= #s do
		local a, b, close, tag, attrs = s:find("<(/?)(%a+)([^<>]-)>", pos)
		if not a then
			push(s:sub(pos))
			break
		end
		push(s:sub(pos, a - 1))
		if close == "/" then
			if #stack > 1 then
				table.remove(stack)
			end
		else
			local style = table.clone(stack[#stack])
			tag = tag:lower()
			if tag == "font" then
				local c = attrs:match('color%s*=%s*"([^"]+)"')
				if c then
					local r, g, bl = c:match("rgb%((%d+),%s*(%d+),%s*(%d+)%)")
					style.color = r and string.format("#%02X%02X%02X", r, g, bl) or c
				end
				style.size = tonumber(attrs:match('size%s*=%s*"(%d+)"')) or style.size
			else
				style[tag] = true
			end
			table.insert(stack, style)
		end
		pos = b + 1
	end
	return runs
end

return T
