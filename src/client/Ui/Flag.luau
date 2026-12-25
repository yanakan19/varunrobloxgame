--!strict
-- Draws a flag spec (see Games/Flags/Countries) out of Frames. Everything is in
-- scale, so it follows its parent, which must have the flag's proportions.
-- Colours are the real ones on purpose: flags do not follow the theme.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Countries = require(ReplicatedStorage.Shared.Games.Flags.Countries)
local Kit = require(script.Parent.Kit)

local Flag = {}

-- Returns a frame filling `parent`. It should clip (a CanvasGroup): edge
-- smoothing may spill half a pixel past the flag.
function Flag.draw(parent: GuiObject, spec: Countries.Spec): Frame
	local W, H = spec.w, spec.h
	local root = Kit.group({ Name = "Flag", Parent = parent })

	local function frame(colour: Color3, props: { [string]: any }): Frame
		props.BackgroundColor3 = colour
		props.Parent = root
		return Kit.new("Frame", props)
	end

	local function rect(colour: Color3, x: number, y: number, w: number, h: number)
		frame(colour, { Position = UDim2.fromScale(x / W, y / H), Size = UDim2.fromScale(w / W, h / H) })
	end

	-- A rotated bar. Rotated frames are antialiased, so these also smooth edges.
	local function segment(colour: Color3, x1: number, y1: number, x2: number, y2: number, t: number)
		local dx, dy = x2 - x1, y2 - y1
		frame(colour, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((x1 + x2) / 2 / W, (y1 + y2) / 2 / H),
			Size = UDim2.fromScale(math.sqrt(dx * dx + dy * dy) / W, t / H),
			Rotation = math.deg(math.atan2(dy, dx)),
		})
	end

	-- Roblox has no polygons: fill with thin rows, then run a bar along each edge
	-- to hide the steps.
	local function polygon(colour: Color3, p: { number })
		local count = #p // 2
		local top: number, bottom: number = math.huge, -math.huge
		for i = 1, count do
			local y = p[2 * i] :: number
			top = if y < top then y else top
			bottom = if y > bottom then y else bottom
		end
		if bottom <= top then
			return
		end
		local rows = math.ceil((bottom - top) / math.min(H / 100, (bottom - top) / 8))
		local step = (bottom - top) / rows
		for row = 0, rows - 1 do
			local y = top + (row + 0.5) * step
			local hits: { number } = {}
			for i = 1, count do
				local j = i % count + 1
				local x1, y1, x2, y2 = p[2 * i - 1], p[2 * i], p[2 * j - 1], p[2 * j]
				if (y1 <= y) ~= (y2 <= y) then
					table.insert(hits, x1 + (x2 - x1) * (y - y1) / (y2 - y1))
				end
			end
			table.sort(hits)
			for i = 1, #hits - 1, 2 do
				local from = top + row * step
				rect(colour, hits[i], from, hits[i + 1] - hits[i], math.min(step * 1.3, bottom - from))
			end
		end
		for i = 1, count do
			local j = i % count + 1
			segment(colour, p[2 * i - 1], p[2 * i], p[2 * j - 1], p[2 * j], step * 1.1)
		end
	end

	-- Outer arc, then back along the arc of the circle that bites into it.
	local function crescent(
		colour: Color3,
		x: number,
		y: number,
		r: number,
		ix: number,
		iy: number,
		ir: number
	)
		local d = math.sqrt((ix - x) ^ 2 + (iy - y) ^ 2)
		local towards = math.atan2(iy - y, ix - x)
		local alpha = math.acos(math.clamp((d * d + r * r - ir * ir) / (2 * d * r), -1, 1))
		local hx, hy = x + r * math.cos(towards + alpha), y + r * math.sin(towards + alpha)
		local beta = math.abs((math.atan2(hy - iy, hx - ix) - towards + math.pi) % (2 * math.pi) - math.pi)
		local p: { number } = {}
		local STEPS = 36
		for i = 0, STEPS do
			local a = towards + alpha + (2 * math.pi - 2 * alpha) * i / STEPS
			table.insert(p, x + r * math.cos(a))
			table.insert(p, y + r * math.sin(a))
		end
		for i = 1, STEPS - 1 do
			local a = towards - beta - (2 * math.pi - 2 * beta) * i / STEPS
			table.insert(p, ix + ir * math.cos(a))
			table.insert(p, iy + ir * math.sin(a))
		end
		polygon(colour, p)
	end

	rect(Color3.fromHex(spec.bg), 0, 0, W, H)
	for _, part in spec.parts do
		local colour = Color3.fromHex(part.c)
		if part.k == "rect" then
			rect(colour, part.x :: number, part.y :: number, part.w :: number, part.h :: number)
		elseif part.k == "disc" then
			local r = part.r :: number
			Kit.new("UICorner", {
				CornerRadius = UDim.new(0.5, 0),
				Parent = frame(colour, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(part.x :: number / W, part.y :: number / H),
					Size = UDim2.fromScale(2 * r / W, 2 * r / H),
				}),
			})
		elseif part.k == "poly" then
			polygon(colour, part.p :: { number })
		elseif part.k == "line" then
			local p, t = part.p :: { number }, part.t :: number
			local count = #p // 2
			for i = 1, count do
				local j = i % count + 1
				segment(colour, p[2 * i - 1], p[2 * i], p[2 * j - 1], p[2 * j], t)
			end
		elseif part.k == "crescent" then
			crescent(
				colour,
				part.x :: number,
				part.y :: number,
				part.r :: number,
				part.ix :: number,
				part.iy :: number,
				part.ir :: number
			)
		end
	end
	return root
end

return Flag
