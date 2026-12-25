--!nocheck
-- Roblox serialisation rules for values crossing contexts or going to cloud services.
local D = require("./datatypes")
local I = require("./instance")

local N = {}
local Ref = {}

-- mode: "remote" | "bindable" | "store"
function N.pack(v, mode, path, seen)
	path = path or "value"
	local t = type(v)
	if v == nil or t == "boolean" or t == "string" or t == "buffer" then
		if mode == "store" and t == "buffer" then
			return v
		end
		if mode == "store" and t == "string" and not utf8.len(v) then
			error(`104: Cannot store invalid UTF-8 in data store ({path})`, 0)
		end
		return v
	elseif t == "number" then
		if mode == "store" and (v ~= v or math.abs(v) == math.huge) then
			error(`104: Cannot store NaN or infinity in data store ({path})`, 0)
		end
		return v
	elseif t == "function" then
		if mode == "bindable" then
			return v
		end
		error(`Cannot send a function across the client/server boundary or to a store ({path})`, 0)
	elseif t == "table" then
		if I.isInstance(v) then
			if mode == "store" then
				error(`104: Cannot store Instance in data store ({path})`, 0)
			elseif mode == "bindable" then
				return v
			end
			return setmetatable({ id = I.data(v).netid }, Ref)
		end
		local rt = D.rbxtype(v)
		if rt then
			if mode == "store" then
				error(`104: Cannot store {rt} in data store ({path})`, 0)
			end
			return v
		end
		seen = seen or {}
		if seen[v] then
			error(`Cannot send cyclic table ({path})`, 0)
		end
		seen[v] = true
		local ints, strs, max, min = 0, 0, 0, math.huge
		for k in pairs(v) do
			if type(k) == "string" then
				strs += 1
			elseif type(k) == "number" and k == math.floor(k) then
				ints += 1
				max, min = math.max(max, k), math.min(min, k)
			else
				error(`Invalid table key of type {D.typeof(k)} (only strings or array indices) at {path}`, 0)
			end
		end
		if ints > 0 and strs > 0 then
			error(`Cannot send mixed-key table (string and number keys) at {path}`, 0)
		end
		if ints > 0 and (min ~= 1 or max ~= ints) then
			error(`Cannot send array with holes or non-sequential number keys at {path}`, 0)
		end
		local r = {}
		for k, x in pairs(v) do
			r[k] = N.pack(x, mode, `{path}.{k}`, seen)
		end
		seen[v] = nil
		return r
	end
	error(`Cannot send value of type {t} ({path})`, 0)
end

function N.packArgs(mode, ...)
	local r = table.pack(...)
	for i = 1, r.n do
		r[i] = N.pack(r[i], mode, `argument {i}`)
	end
	return r
end

function N.unpack(v, ctx)
	if type(v) ~= "table" then
		return v
	end
	if getmetatable(v) == Ref then
		return v.id and ctx.net[v.id] or nil
	end
	if D.rbxtype(v) or I.isInstance(v) then
		return v
	end
	local r = {}
	for k, x in v do
		r[k] = N.unpack(x, ctx)
	end
	return r
end

function N.unpackArgs(packed, ctx)
	local r = { n = packed.n }
	for i = 1, packed.n do
		r[i] = N.unpack(packed[i], ctx)
	end
	return table.unpack(r, 1, r.n)
end

return N
