--!nocheck
-- Roblox value types. Every value has a metatable with __rbxtype (used by the fake `typeof`).
local api = require("./api_gen")
local D = {}

local function class(name, methods, getters)
	local mt = { __rbxtype = name }
	mt.__index = function(self, k)
		local m = methods and methods[k]
		if m ~= nil then
			return m
		end
		local g = getters and getters[k]
		if g then
			return g(self)
		end
		error(`{tostring(k)} is not a valid member of {name}`, 2)
	end
	mt.__newindex = function(_, k)
		error(`{tostring(k)} cannot be assigned to (on {name})`, 2)
	end
	return mt
end

local function make(mt, data)
	return setmetatable(data, mt)
end

local function rbxtype(v)
	if type(v) == "table" then
		local mt = getmetatable(v)
		if type(mt) == "table" then
			return rawget(mt, "__rbxtype")
		end
	end
	return nil
end
D.rbxtype = rbxtype

function D.typeof(v)
	return rbxtype(v) or type(v)
end

local function lerpn(a, b, t)
	return a + (b - a) * t
end

---- Enum
local EnumItemMT = class("EnumItem", {
	IsA = function(self, n)
		return self.EnumType.__name == n
	end,
})
EnumItemMT.__tostring = function(s)
	return "Enum." .. rawget(s, "EnumType").__name .. "." .. rawget(s, "Name")
end
local EnumTypeMT = { __rbxtype = "Enum" }
EnumTypeMT.__index = function(self, k)
	if k == "GetEnumItems" then
		return function()
			return table.clone(rawget(self, "__list"))
		end
	elseif k == "FromName" then
		return function(_, n)
			return rawget(self, "__items")[n]
		end
	elseif k == "FromValue" then
		return function(_, v)
			return rawget(self, "__list")[v + 1]
		end
	end
	local item = rawget(self, "__items")[k]
	if item == nil then
		error(`"{tostring(k)}" is not a valid member of "Enum.{rawget(self, "__name")}"`, 2)
	end
	return item
end
EnumTypeMT.__tostring = function(s)
	return rawget(s, "__name")
end

local enumTypes = {}
local function enumType(name)
	local t = enumTypes[name]
	if t then
		return t
	end
	local src = api.enums[name]
	if src == nil then
		return nil
	end
	t = setmetatable({ __name = name, __items = {}, __list = {} }, EnumTypeMT)
	local i = 0
	for item in string.gmatch(src, "%S+") do
		local e = setmetatable({ Name = item, Value = i, EnumType = t }, EnumItemMT)
		t.__items[item] = e
		table.insert(t.__list, e)
		i += 1
	end
	enumTypes[name] = t
	return t
end
D.enumType = enumType
D.Enum = setmetatable({}, {
	__index = function(_, k)
		if k == "GetEnums" then
			return function()
				local r = {}
				for n in api.enums do
					table.insert(r, enumType(n))
				end
				return r
			end
		end
		local t = enumType(k)
		if not t then
			error(`{tostring(k)} is not a valid member of "Enums"`, 2)
		end
		return t
	end,
})

---- Vector2
local V2 = {}
local V2MT
local function v2(x, y)
	return make(V2MT, { X = x or 0, Y = y or 0 })
end
V2MT = class("Vector2", V2, {
	x = function(s)
		return s.X
	end,
	y = function(s)
		return s.Y
	end,
	Magnitude = function(s)
		return math.sqrt(s.X * s.X + s.Y * s.Y)
	end,
	Unit = function(s)
		local m = s.Magnitude
		return m == 0 and v2(0, 0) or v2(s.X / m, s.Y / m)
	end,
})
V2MT.__add = function(a, b)
	return v2(a.X + b.X, a.Y + b.Y)
end
V2MT.__sub = function(a, b)
	return v2(a.X - b.X, a.Y - b.Y)
end
V2MT.__mul = function(a, b)
	if type(a) == "number" then
		return v2(a * b.X, a * b.Y)
	elseif type(b) == "number" then
		return v2(a.X * b, a.Y * b)
	end
	return v2(a.X * b.X, a.Y * b.Y)
end
V2MT.__div = function(a, b)
	if type(a) == "number" then
		return v2(a / b.X, a / b.Y)
	elseif type(b) == "number" then
		return v2(a.X / b, a.Y / b)
	end
	return v2(a.X / b.X, a.Y / b.Y)
end
V2MT.__unm = function(a)
	return v2(-a.X, -a.Y)
end
V2MT.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y
end
V2MT.__tostring = function(a)
	return `{a.X}, {a.Y}`
end
function V2.Dot(a, b)
	return a.X * b.X + a.Y * b.Y
end
function V2.Cross(a, b)
	return a.X * b.Y - a.Y * b.X
end
function V2.Lerp(a, b, t)
	return v2(lerpn(a.X, b.X, t), lerpn(a.Y, b.Y, t))
end
function V2.Abs(a)
	return v2(math.abs(a.X), math.abs(a.Y))
end
function V2.Floor(a)
	return v2(math.floor(a.X), math.floor(a.Y))
end
function V2.Ceil(a)
	return v2(math.ceil(a.X), math.ceil(a.Y))
end
function V2.Max(a, b)
	return v2(math.max(a.X, b.X), math.max(a.Y, b.Y))
end
function V2.Min(a, b)
	return v2(math.min(a.X, b.X), math.min(a.Y, b.Y))
end
function V2.FuzzyEq(a, b, e)
	return (a - b).Magnitude <= (e or 1e-5)
end
D.Vector2 = { new = v2, zero = v2(0, 0), one = v2(1, 1), xAxis = v2(1, 0), yAxis = v2(0, 1) }

---- Vector3
local V3 = {}
local V3MT
local function v3(x, y, z)
	return make(V3MT, { X = x or 0, Y = y or 0, Z = z or 0 })
end
V3MT = class("Vector3", V3, {
	x = function(s)
		return s.X
	end,
	y = function(s)
		return s.Y
	end,
	z = function(s)
		return s.Z
	end,
	Magnitude = function(s)
		return math.sqrt(s.X ^ 2 + s.Y ^ 2 + s.Z ^ 2)
	end,
	Unit = function(s)
		local m = s.Magnitude
		return m == 0 and v3() or v3(s.X / m, s.Y / m, s.Z / m)
	end,
})
V3MT.__add = function(a, b)
	return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3MT.__sub = function(a, b)
	return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3MT.__mul = function(a, b)
	if type(a) == "number" then
		return v3(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return v3(a.X * b, a.Y * b, a.Z * b)
	end
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3MT.__div = function(a, b)
	if type(b) == "number" then
		return v3(a.X / b, a.Y / b, a.Z / b)
	end
	return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3MT.__unm = function(a)
	return v3(-a.X, -a.Y, -a.Z)
end
V3MT.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
V3MT.__tostring = function(a)
	return `{a.X}, {a.Y}, {a.Z}`
end
function V3.Dot(a, b)
	return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end
function V3.Cross(a, b)
	return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end
function V3.Lerp(a, b, t)
	return v3(lerpn(a.X, b.X, t), lerpn(a.Y, b.Y, t), lerpn(a.Z, b.Z, t))
end
D.Vector3 = {
	new = v3,
	zero = v3(0, 0, 0),
	one = v3(1, 1, 1),
	xAxis = v3(1, 0, 0),
	yAxis = v3(0, 1, 0),
	zAxis = v3(0, 0, 1),
}

---- CFrame: a position and a rotation, kept as the right, up and back columns
local CFMT
local CF = {}
local IDENTITY = { v3(1, 0, 0), v3(0, 1, 0), v3(0, 0, 1) }
local function cf(p, r)
	return make(CFMT, { Position = p, R = r or IDENTITY })
end
local function turn(r, v)
	return r[1] * v.X + r[2] * v.Y + r[3] * v.Z
end
CFMT = class("CFrame", CF, {
	X = function(s)
		return s.Position.X
	end,
	Y = function(s)
		return s.Position.Y
	end,
	Z = function(s)
		return s.Position.Z
	end,
	RightVector = function(s)
		return s.R[1]
	end,
	UpVector = function(s)
		return s.R[2]
	end,
	LookVector = function(s)
		return -s.R[3]
	end,
})
CFMT.__mul = function(a, b)
	if rbxtype(b) == "CFrame" then
		return cf(
			a.Position + turn(a.R, b.Position),
			{ turn(a.R, b.R[1]), turn(a.R, b.R[2]), turn(a.R, b.R[3]) }
		)
	end
	return a.Position + turn(a.R, b)
end
CFMT.__add = function(a, b)
	return cf(a.Position + b, a.R)
end
CFMT.__eq = function(a, b)
	return a.Position == b.Position and a.R[1] == b.R[1] and a.R[2] == b.R[2] and a.R[3] == b.R[3]
end
function CF.ToObjectSpace(a, b)
	local d = b.Position - a.Position
	return cf(v3(a.R[1]:Dot(d), a.R[2]:Dot(d), a.R[3]:Dot(d)))
end
-- position only: the rotation snaps at the far end
function CF.Lerp(a, b, t)
	return cf(a.Position:Lerp(b.Position, t), t < 1 and a.R or b.R)
end
local function lookAt(from, to, up)
	local back = (from - to).Unit
	local right = (up or v3(0, 1, 0)):Cross(back).Unit
	return cf(from, { right, back:Cross(right), back })
end
local function angles(x, y, z)
	local c, s = math.cos, math.sin
	local rx = cf(v3(), { v3(1, 0, 0), v3(0, c(x), s(x)), v3(0, -s(x), c(x)) })
	local ry = cf(v3(), { v3(c(y), 0, -s(y)), v3(0, 1, 0), v3(s(y), 0, c(y)) })
	local rz = cf(v3(), { v3(c(z), s(z), 0), v3(-s(z), c(z), 0), v3(0, 0, 1) })
	return rx * ry * rz
end
D.CFrame = {
	new = function(x, y, z)
		if rbxtype(x) == "Vector3" then
			return cf(x)
		end
		return cf(v3(x, y, z))
	end,
	lookAt = lookAt,
	Angles = angles,
	identity = cf(v3()),
}

---- UDim / UDim2
local UD = {}
local UDMT
local function udim(s, o)
	return make(UDMT, { Scale = s or 0, Offset = o or 0 })
end
UDMT = class("UDim", UD)
UDMT.__add = function(a, b)
	return udim(a.Scale + b.Scale, a.Offset + b.Offset)
end
UDMT.__sub = function(a, b)
	return udim(a.Scale - b.Scale, a.Offset - b.Offset)
end
UDMT.__unm = function(a)
	return udim(-a.Scale, -a.Offset)
end
UDMT.__eq = function(a, b)
	return a.Scale == b.Scale and a.Offset == b.Offset
end
UDMT.__tostring = function(a)
	return `{a.Scale}, {a.Offset}`
end
function UD.Lerp(a, b, t)
	return udim(lerpn(a.Scale, b.Scale, t), lerpn(a.Offset, b.Offset, t))
end
D.UDim = { new = udim }

local U2 = {}
local U2MT
local function u2(x, y)
	return make(U2MT, { X = x, Y = y })
end
U2MT = class("UDim2", U2, {
	Width = function(s)
		return s.X
	end,
	Height = function(s)
		return s.Y
	end,
})
U2MT.__add = function(a, b)
	return u2(a.X + b.X, a.Y + b.Y)
end
U2MT.__sub = function(a, b)
	return u2(a.X - b.X, a.Y - b.Y)
end
U2MT.__unm = function(a)
	return u2(-a.X, -a.Y)
end
U2MT.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y
end
U2MT.__tostring = function(a)
	return "{" .. tostring(a.X) .. "}, {" .. tostring(a.Y) .. "}"
end
function U2.Lerp(a, b, t)
	return u2(a.X:Lerp(b.X, t), a.Y:Lerp(b.Y, t))
end
D.UDim2 = {
	new = function(a, b, c, d)
		if rbxtype(a) == "UDim" then
			return u2(a, b)
		end
		return u2(udim(a, b), udim(c, d))
	end,
	fromScale = function(x, y)
		return u2(udim(x, 0), udim(y, 0))
	end,
	fromOffset = function(x, y)
		return u2(udim(0, x), udim(0, y))
	end,
}

---- Color3
local C = {}
local C3MT
local function c3(r, g, b)
	return make(C3MT, { R = r or 0, G = g or 0, B = b or 0 })
end
C3MT = class("Color3", C, {
	r = function(s)
		return s.R
	end,
	g = function(s)
		return s.G
	end,
	b = function(s)
		return s.B
	end,
})
C3MT.__eq = function(a, b)
	return a.R == b.R and a.G == b.G and a.B == b.B
end
C3MT.__tostring = function(a)
	return `{a.R}, {a.G}, {a.B}`
end
local function byte(v)
	return math.clamp(math.floor(v * 255 + 0.5), 0, 255)
end
function C.Lerp(a, b, t)
	return c3(lerpn(a.R, b.R, t), lerpn(a.G, b.G, t), lerpn(a.B, b.B, t))
end
function C.ToHex(a)
	return string.format("%02X%02X%02X", byte(a.R), byte(a.G), byte(a.B))
end
function C.ToHSV(a)
	local mx, mn = math.max(a.R, a.G, a.B), math.min(a.R, a.G, a.B)
	local d = mx - mn
	local h = 0
	if d > 0 then
		if mx == a.R then
			h = ((a.G - a.B) / d) % 6
		elseif mx == a.G then
			h = (a.B - a.R) / d + 2
		else
			h = (a.R - a.G) / d + 4
		end
		h /= 6
	end
	return h, mx == 0 and 0 or d / mx, mx
end
D.Color3 = {
	new = c3,
	fromRGB = function(r, g, b)
		return c3((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
	end,
	fromHex = function(h)
		h = (h:gsub("^#", ""))
		if #h == 3 then
			h = h:gsub(".", "%0%0")
		end
		assert(#h == 6 and tonumber(h, 16), "Unable to convert characters to hex value")
		return c3(
			tonumber(h:sub(1, 2), 16) / 255,
			tonumber(h:sub(3, 4), 16) / 255,
			tonumber(h:sub(5, 6), 16) / 255
		)
	end,
	fromHSV = function(h, s, v)
		local i = math.floor(h * 6)
		local f = h * 6 - i
		local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
		i %= 6
		local r = ({ v, q, p, p, t, v })[i + 1]
		local g = ({ t, v, v, q, p, p })[i + 1]
		local b = ({ p, p, t, v, v, q })[i + 1]
		return c3(r, g, b)
	end,
}

---- Sequences, ranges
local CSKMT, NSKMT = class("ColorSequenceKeypoint"), class("NumberSequenceKeypoint")
local CSMT, NSMT, NRMT = class("ColorSequence"), class("NumberSequence"), class("NumberRange")
local function csk(t, v)
	return make(CSKMT, { Time = t, Value = v })
end
local function nsk(t, v, e)
	return make(NSKMT, { Time = t, Value = v, Envelope = e or 0 })
end
local function sequence(mt, kp, keypointType, a, b)
	local keys
	if type(a) == "table" and rbxtype(a) == nil then
		keys = table.clone(a)
		assert(#keys >= 2, "Sequence requires at least two keypoints")
		assert(keys[1].Time == 0 and keys[#keys].Time == 1, "Sequence time must start at 0 and end at 1")
		for i = 2, #keys do
			assert(keys[i].Time >= keys[i - 1].Time, "Sequence keypoints out of order")
		end
	else
		assert(a ~= nil, "Sequence needs a value")
		if b == nil then
			b = a
		end
		keys = { kp(0, a), kp(1, b) }
	end
	return make(mt, { Keypoints = table.freeze(keys) })
end
D.ColorSequenceKeypoint = { new = csk }
D.NumberSequenceKeypoint = { new = nsk }
D.ColorSequence = {
	new = function(a, b)
		return sequence(CSMT, csk, "ColorSequenceKeypoint", a, b)
	end,
}
D.NumberSequence = {
	new = function(a, b)
		return sequence(NSMT, nsk, "NumberSequenceKeypoint", a, b)
	end,
}
D.NumberRange = {
	new = function(a, b)
		return make(NRMT, { Min = a, Max = b or a })
	end,
}

local RectMT = class("Rect", nil, {
	Width = function(s)
		return s.Max.X - s.Min.X
	end,
	Height = function(s)
		return s.Max.Y - s.Min.Y
	end,
})
D.Rect = {
	new = function(a, b, c, d)
		if rbxtype(a) == "Vector2" then
			return make(RectMT, { Min = a, Max = b })
		end
		return make(RectMT, { Min = v2(a, b), Max = v2(c, d) })
	end,
}

local TIMT = class("TweenInfo")
D.TweenInfo = {
	new = function(time, style, dir, repeatCount, reverses, delayTime)
		return make(TIMT, {
			Time = time or 1,
			EasingStyle = style or D.Enum.EasingStyle.Quad,
			EasingDirection = dir or D.Enum.EasingDirection.Out,
			RepeatCount = repeatCount or 0,
			Reverses = reverses or false,
			DelayTime = delayTime or 0,
		})
	end,
}

---- Font
local FontMT = class("Font", nil, {
	Bold = function(s)
		return s.Weight.Value >= D.Enum.FontWeight.SemiBold.Value
	end,
})
FontMT.__eq = function(a, b)
	return a.Family == b.Family and a.Weight == b.Weight and a.Style == b.Style
end
local function font(family, weight, style)
	return make(FontMT, {
		Family = family,
		Weight = weight or D.Enum.FontWeight.Regular,
		Style = style or D.Enum.FontStyle.Normal,
	})
end
D.Font = {
	new = font,
	fromName = function(n, w, s)
		return font(`rbxasset://fonts/families/{n}.json`, w, s)
	end,
	fromId = function(id, w, s)
		return font(`rbxassetid://{id}`, w, s)
	end,
	fromEnum = function(e)
		local n = e.Name
		local weight = D.Enum.FontWeight.Regular
		for _, suffix in { "ExtraBold", "Black", "Bold", "SemiBold", "Semibold", "Medium", "Light" } do
			if #n > #suffix and n:sub(-#suffix) == suffix then
				n = n:sub(1, -#suffix - 1)
				local w = suffix == "Semibold" and "SemiBold" or suffix == "Black" and "Heavy" or suffix
				weight = D.Enum.FontWeight[w]
				break
			end
		end
		return font(`rbxasset://fonts/families/{n}.json`, weight)
	end,
}

---- Random (deterministic PCG-like via LCG on doubles)
local RandomMT = class("Random", {
	NextNumber = function(self, a, b)
		local st = rawget(self, "_s")
		-- xorshift32
		local x = st[1]
		x = bit32.bxor(x, bit32.lshift(x, 13))
		x = bit32.bxor(x, bit32.rshift(x, 17))
		x = bit32.bxor(x, bit32.lshift(x, 5))
		st[1] = x
		local r = x / 4294967296
		if a then
			return a + (b - a) * r
		end
		return r
	end,
	NextInteger = function(self, a, b)
		assert(a <= b, "interval is empty")
		return a + math.floor(self:NextNumber() * (b - a + 1))
	end,
	Shuffle = function(self, t)
		for i = #t, 2, -1 do
			local j = self:NextInteger(1, i)
			t[i], t[j] = t[j], t[i]
		end
	end,
	NextUnitVector = function(self)
		local v = v3(self:NextNumber(-1, 1), self:NextNumber(-1, 1), self:NextNumber(-1, 1))
		return v.Unit
	end,
	Clone = function(self)
		return make(getmetatable(self), { _s = { rawget(self, "_s")[1] } })
	end,
})
local autoSeed = 0
local function newRandom(seed)
	if seed == nil then
		autoSeed += 1
		seed = 7919 * autoSeed
	end
	local s = bit32.bxor(math.floor(seed) % 4294967296, 0x9E3779B9)
	if s == 0 then
		s = 1
	end
	local r = make(RandomMT, { _s = { s } })
	for _ = 1, 8 do
		r:NextNumber()
	end
	return r
end
D.Random = { new = newRandom }
function D.resetRandomSeed()
	autoSeed = 0
end

local RPMT = { __rbxtype = "RaycastParams" }
D.RaycastParams = {
	new = function()
		return setmetatable(
			{ FilterDescendantsInstances = {}, FilterType = D.Enum.RaycastFilterType.Exclude },
			RPMT
		)
	end,
}

---- DateTime (virtual clock supplied by the context)
local DTMT
local function dateTable(ms, utc)
	local t = os.date(utc and "!*t" or "*t", math.floor(ms / 1000))
	return {
		Year = t.year,
		Month = t.month,
		Day = t.day,
		Hour = t.hour,
		Minute = t.min,
		Second = t.sec,
		Millisecond = ms % 1000,
	}
end
local DT = {}
local function dt(ms)
	ms = math.floor(ms)
	return make(DTMT, { UnixTimestampMillis = ms, UnixTimestamp = math.floor(ms / 1000) })
end
DTMT = class("DateTime", DT)
DTMT.__eq = function(a, b)
	return a.UnixTimestampMillis == b.UnixTimestampMillis
end
DTMT.__lt = function(a, b)
	return a.UnixTimestampMillis < b.UnixTimestampMillis
end
DTMT.__le = function(a, b)
	return a.UnixTimestampMillis <= b.UnixTimestampMillis
end
function DT.ToIsoDate(self)
	return os.date("!%Y-%m-%dT%H:%M:%SZ", self.UnixTimestamp)
end
function DT.ToUniversalTime(self)
	return dateTable(self.UnixTimestampMillis, true)
end
function DT.ToLocalTime(self)
	return dateTable(self.UnixTimestampMillis, true)
end
function DT.FormatUniversalTime(self, fmt)
	local t = self:ToUniversalTime()
	local out = fmt:gsub("YYYY", t.Year)
		:gsub("MM", string.format("%02d", t.Month))
		:gsub("DD", string.format("%02d", t.Day))
	out = out:gsub("HH", string.format("%02d", t.Hour))
		:gsub("mm", string.format("%02d", t.Minute))
		:gsub("ss", string.format("%02d", t.Second))
	return (out:gsub("D", t.Day))
end
DT.FormatLocalTime = DT.FormatUniversalTime
function D.DateTimeFor(nowFn)
	return {
		now = function()
			return dt(nowFn() * 1000)
		end,
		fromUnixTimestamp = function(s)
			return dt(s * 1000)
		end,
		fromUnixTimestampMillis = dt,
		fromUniversalTime = function(y, mo, d, h, mi, s, ms)
			return dt(os.time({
				year = y or 1970,
				month = mo or 1,
				day = d or 1,
				hour = h or 0,
				min = mi or 0,
				sec = s or 0,
			}) * 1000 + (ms or 0))
		end,
		fromIsoDate = function(str)
			local y, mo, d, h, mi, s = str:match("(%d+)-(%d+)-(%d+)T?(%d*):?(%d*):?(%d*)")
			if not y then
				return nil
			end
			return dt(os.time({
				year = y,
				month = mo,
				day = d,
				hour = tonumber(h) or 0,
				min = tonumber(mi) or 0,
				sec = tonumber(s) or 0,
			}) * 1000)
		end,
	}
end

return D
