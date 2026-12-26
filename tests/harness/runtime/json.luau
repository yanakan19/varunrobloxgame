--!nocheck
local J = {}

local escapes = {
	['"'] = '\\"',
	["\\"] = "\\\\",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
	["\b"] = "\\b",
	["\f"] = "\\f",
}
local function str(s)
	return '"'
		.. s:gsub('[%c"\\]', function(c)
			return escapes[c] or string.format("\\u%04x", string.byte(c))
		end)
		.. '"'
end

local function enc(v, out, seen)
	local t = type(v)
	if v == nil then
		table.insert(out, "null")
	elseif t == "boolean" then
		table.insert(out, tostring(v))
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			table.insert(out, "null")
		elseif v == math.floor(v) and math.abs(v) < 2 ^ 53 then
			table.insert(out, string.format("%.0f", v))
		else
			table.insert(out, string.format("%.17g", v))
		end
	elseif t == "string" then
		table.insert(out, str(v))
	elseif t == "table" then
		assert(not seen[v], "tables cannot be cyclic")
		seen[v] = true
		if #v > 0 or next(v) == nil then
			table.insert(out, "[")
			for i, x in ipairs(v) do
				if i > 1 then
					table.insert(out, ",")
				end
				enc(x, out, seen)
			end
			table.insert(out, "]")
		else
			local keys = {}
			for k in v do
				table.insert(keys, tostring(k))
			end
			table.sort(keys)
			table.insert(out, "{")
			for i, k in keys do
				if i > 1 then
					table.insert(out, ",")
				end
				table.insert(out, str(k))
				table.insert(out, ":")
				local x = v[k]
				if x == nil then
					x = v[tonumber(k)]
				end
				enc(x, out, seen)
			end
			table.insert(out, "}")
		end
		seen[v] = nil
	else
		error("Can't convert to JSON: " .. t)
	end
end

function J.encode(v)
	local out = {}
	enc(v, out, {})
	return table.concat(out)
end

function J.decode(s)
	local i = 1
	local function fail()
		error("Can't parse JSON", 0)
	end
	local function ws()
		i = s:find("[^ \t\r\n]", i) or #s + 1
	end
	local value
	local function parseString()
		i += 1
		local out = {}
		while true do
			local a = s:find('["\\]', i)
			if not a then
				fail()
			end
			table.insert(out, s:sub(i, a - 1))
			if s:sub(a, a) == '"' then
				i = a + 1
				return table.concat(out)
			end
			local c = s:sub(a + 1, a + 1)
			i = a + 2
			if c == "u" then
				local cp = tonumber(s:sub(i, i + 3), 16) or fail()
				i += 4
				if cp >= 0xD800 and cp < 0xDC00 and s:sub(i, i + 1) == "\\u" then
					local lo = tonumber(s:sub(i + 2, i + 5), 16) or fail()
					i += 6
					cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
				end
				table.insert(out, utf8.char(cp))
			else
				table.insert(out, ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[c] or c)
			end
		end
	end
	function value()
		ws()
		local c = s:sub(i, i)
		if c == '"' then
			return parseString()
		elseif c == "{" or c == "[" then
			local obj = {}
			local close = c == "{" and "}" or "]"
			i += 1
			ws()
			if s:sub(i, i) == close then
				i += 1
				return obj
			end
			local n = 0
			while true do
				if close == "}" then
					ws()
					if s:sub(i, i) ~= '"' then
						fail()
					end
					local k = parseString()
					ws()
					if s:sub(i, i) ~= ":" then
						fail()
					end
					i += 1
					obj[k] = value()
				else
					n += 1
					obj[n] = value()
				end
				ws()
				local d = s:sub(i, i)
				i += 1
				if d == close then
					return obj
				elseif d ~= "," then
					fail()
				end
			end
		end
		for word, v in { ["true"] = true, ["false"] = false } do
			if s:sub(i, i + #word - 1) == word then
				i += #word
				return v
			end
		end
		if s:sub(i, i + 3) == "null" then
			i += 4
			return nil
		end
		local a, b = s:find("^-?%d+%.?%d*[eE]?[%+%-]?%d*", i)
		if not a then
			fail()
		end
		i = b + 1
		return tonumber(s:sub(a, b))
	end
	local v = value()
	ws()
	if i <= #s then
		fail()
	end
	return v
end

return J
