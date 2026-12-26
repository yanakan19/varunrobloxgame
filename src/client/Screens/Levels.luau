--!strict
-- Every level, what it takes and which give a medal. Only the rows in view exist.
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Layout = require(script.Parent.Parent.Core.Layout)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Flairs = require(game:GetService("ReplicatedStorage").Shared.Flairs)
local Xp = require(game:GetService("ReplicatedStorage").Shared.Xp)

local ROW = 36
local PITCH = ROW + Theme.Gap.xs
local TOP = 100

local Levels = {}

local medals: { [number]: Flairs.Flair } = {}
local order: { Flairs.Flair } = {}
for _, flair in Flairs.list do
	if flair.kind == "level" then
		medals[flair.need] = flair
		table.insert(order, flair)
	end
end

local function tick(parent: Instance)
	if
		Icons.ui("check", 16, "good", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Parent = parent,
		})
	then
		return
	end
	local function bar(x: number, y: number, long: number, turn: number)
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, x, 0.5, y),
			Size = UDim2.fromOffset(long, 3),
			Rotation = turn,
			Corner = 1,
			Theme = { BackgroundColor3 = "good" },
			Parent = parent,
		})
	end
	bar(-17, 2, 7, 45)
	bar(-11, 0, 12, -50)
end

local function row(n: number, level: number): Frame
	local medal = medals[n]
	local now = n == level
	local frame = Kit.new("Frame", {
		Name = "Level" .. n,
		Size = UDim2.new(1, -8, 0, ROW),
		Position = UDim2.fromOffset(4, (n - 1) * PITCH + 4),
		BackgroundTransparency = if medal then 0 else 1,
		Corner = Theme.Corner.button,
		Theme = { BackgroundColor3 = "well" },
	})
	if now then
		Kit.new("UIStroke", { Thickness = Theme.Outline, Theme = { Color = "you" }, Parent = frame })
	end
	local function text(value: string, x: number, width: number, size: number, token: Theme.Token?)
		return Kit.text(value, size, {
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.new(0, width, 1, 0),
			Theme = { TextColor3 = token or "text" },
			Parent = frame,
		})
	end
	text(`Level {n}`, 8, 80, Theme.Size.Body).FontFace = Theme.Title
	if now then
		text("YOU ARE HERE", 92, 110, Theme.Size.Tag, "you").FontFace = Theme.Bold
	end
	if medal then
		local x = if now then 204 else 92
		Common.flair(medal.id, 24, { Position = UDim2.fromOffset(x, 6), Parent = frame })
		if not now then
			text(medal.name, x + 32, 80, Theme.Size.Label)
		end
	end
	local cost =
		text(`{Common.number(Xp.cost(n))} XP`, 0, 80, Theme.Size.Label, if n < level then "text" else "quiet")
	cost.AnchorPoint = Vector2.new(1, 0)
	cost.Position = UDim2.new(1, -28, 0, 0)
	cost.TextXAlignment = Enum.TextXAlignment.Right
	if n < level then
		tick(frame)
	end
	return frame
end

function Levels.open(xp: number, from: GuiObject?)
	local level = Xp.progress(xp)
	local total = math.max(TOP, level + 10)
	local still = Motion.reduced()
	Common.popup("Levels", "Levels", function(content)
		local height = math.clamp(Layout.size().Y - 300, 160, 440)
		-- One group, so it can fade in instead of moving.
		local group = Kit.new("CanvasGroup", {
			Size = UDim2.new(1, 0, 0, height + 94),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = content,
		})
		Common.centered("XP shown is what it takes to reach the next level", Theme.Size.Label, "quiet", {
			Size = UDim2.new(1, 0, 0, 36),
			AutomaticSize = Enum.AutomaticSize.None,
			Parent = group,
		})
		for i, flair in order do
			local cell = Kit.group({
				Position = UDim2.new((i - 1) / #order, 0, 0, 40),
				Size = UDim2.new(1 / #order, 0, 0, 46),
				Parent = group,
			})
			Common.flair(flair.id, 28, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Parent = cell,
			})
			Kit.text(tostring(flair.need), Theme.Size.Tag, {
				Position = UDim2.fromOffset(0, 30),
				Size = UDim2.new(1, 0, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Center,
				Theme = { TextColor3 = "quiet" },
				Parent = cell,
			})
		end
		local list = Kit.new("ScrollingFrame", {
			Name = "LevelList",
			Position = UDim2.fromOffset(0, 94),
			Size = UDim2.new(1, 0, 0, height),
			AutomaticCanvasSize = Enum.AutomaticSize.None,
			CanvasSize = UDim2.fromOffset(0, total * PITCH + 8),
			Parent = group,
		})
		local rows: { [number]: Frame } = {}
		local function fill()
			local first = math.max(1, math.floor(list.CanvasPosition.Y / PITCH))
			local last = math.min(total, first + math.ceil(height / PITCH) + 2)
			for n, frame in rows do
				if n < first or n > last then
					frame:Destroy()
					rows[n] = nil
				end
			end
			for n = first, last do
				if not rows[n] then
					rows[n] = row(n, level)
					rows[n].Parent = list
				end
			end
		end
		list:GetPropertyChangedSignal("CanvasPosition"):Connect(fill)
		-- Where you are, with a little of what is behind you.
		list.CanvasPosition = Vector2.new(0, math.clamp((level - 4) * PITCH, 0, total * PITCH + 8 - height))
		fill()
		if still then
			group.GroupTransparency = 1
			Motion.to(group, 0.08, { GroupTransparency = 0 })
		end
	end, if still then nil else from)
end

return Levels
