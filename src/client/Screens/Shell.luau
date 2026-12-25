--!strict
-- The three tabs: a bottom bar on phones, a compact top bar on wide screens.
local Friends = require(script.Parent.Friends)
local Play = require(script.Parent.Play)
local Profile = require(script.Parent.Profile)
local Common = require(script.Parent.Common)
local Layout = require(script.Parent.Parent.Core.Layout)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)

local BAR = 62
local NAMES = { "Play", "Friends", "Profile" }

local Shell = {}

export type Shell = { frame: Frame, show: (name: string) -> (), current: () -> string }

-- Small tab glyphs made of frames.
local function glyph(name: string): (Frame, { Frame })
	local root = Kit.group({ Size = UDim2.fromOffset(24, 24) })
	local parts: { Frame } = {}
	local function part(x: number, y: number, w: number, h: number, round: number)
		table.insert(
			parts,
			Kit.new("Frame", {
				Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(w, h),
				Corner = round,
				Theme = { BackgroundColor3 = "quiet" },
				Parent = root,
			})
		)
	end
	if name == "Play" then
		for _, at in { { 2, 2 }, { 13, 2 }, { 2, 13 }, { 13, 13 } } do
			part(at[1], at[2], 9, 9, 3)
		end
	elseif name == "Friends" then
		part(4, 3, 9, 9, 5)
		part(1, 14, 15, 8, 4)
		part(15, 5, 7, 7, 4)
		part(18, 14, 5, 8, 2)
	else
		part(7, 2, 10, 10, 5)
		part(3, 14, 18, 8, 4)
	end
	return root, parts
end

function Shell.build(parent: Frame, app: any): Shell
	local maid = Maid.new()
	local frame = Kit.group({ Name = "Shell", Parent = parent })
	local body = Kit.group({ Name = "Body", ClipsDescendants = true, Parent = frame })
	local bar = Kit.new("Frame", { Name = "Tabs", Theme = { BackgroundColor3 = "card" }, Parent = frame })
	local edge = Kit.new("Frame", { Theme = { BackgroundColor3 = "well" }, Parent = bar })
	local holder = Kit.group({ AnchorPoint = Vector2.new(0.5, 0), Parent = bar })

	local current = ""
	local pageMaid = maid:add(Maid.new())
	local tabs: { [string]: { button: TextButton, label: TextLabel, parts: { Frame }, icon: Frame, pill: Frame } } =
		{}

	local builders: { [string]: (Frame, any, Maid.Maid) -> () } = {
		Play = Play.build,
		Friends = Friends.build,
		Profile = Profile.tab,
	}

	local function paint()
		for name, tab in tabs do
			local on = name == current
			tab.pill.BackgroundTransparency = if on then 0 else 1
			Theme.bind(tab.label, { TextColor3 = if on then "text" else "quiet" })
			for _, part in tab.parts do
				Theme.bind(part, { BackgroundColor3 = if on then "text" else "quiet" })
			end
		end
	end

	local function show(name: string)
		if name == current then
			return
		end
		local from = table.find(NAMES, current)
		current = name
		paint()
		pageMaid:clean()
		local page = pageMaid:add(Kit.group({ Name = name, Parent = body }))
		builders[name](page, app, pageMaid)
		if from and not Motion.reduced() then
			local direction = if table.find(NAMES, name) :: number > from then 1 else -1
			page.Position = UDim2.fromOffset(28 * direction, 0)
			Motion.to(page, 0.22, { Position = UDim2.new() })
		end
	end

	for i, name in NAMES do
		local button = Kit.new("TextButton", { Name = name, BackgroundTransparency = 1, Parent = holder })
		local pill = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Corner = 14,
			BackgroundTransparency = 1,
			Theme = { BackgroundColor3 = "well" },
			Parent = button,
		})
		local icon, parts = glyph(name)
		icon.Parent = button
		local label = Kit.text(name, 13, { FontFace = Theme.Bold, Parent = button })
		tabs[name] = { button = button, label = label, parts = parts, icon = icon, pill = pill }
		Common.tappable(button, function()
			show(name)
		end)
		button.LayoutOrder = i
	end

	local function layout()
		local wide = Layout.wide()
		bar.Size = UDim2.new(1, 0, 0, BAR)
		bar.Position = if wide then UDim2.new() else UDim2.new(0, 0, 1, -BAR)
		edge.Size = UDim2.new(1, 0, 0, 1)
		edge.Position = if wide then UDim2.new(0, 0, 1, -1) else UDim2.new()
		body.Position = UDim2.fromOffset(0, if wide then BAR else 0)
		body.Size = UDim2.new(1, 0, 1, -BAR)
		holder.Position = UDim2.fromScale(0.5, 0)
		holder.Size = if wide then UDim2.new(0, 420, 1, 0) else UDim2.fromScale(1, 1)
		for i, name in NAMES do
			local tab = tabs[name]
			tab.button.Position = UDim2.fromScale((i - 1) / 3, 0)
			tab.button.Size = UDim2.fromScale(1 / 3, 1)
			tab.pill.Size = if wide then UDim2.new(1, -16, 0, 44) else UDim2.fromOffset(84, 52)
			tab.label.TextSize = if wide then 16 else 13
			tab.label.TextXAlignment = if wide then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
			if wide then
				tab.icon.AnchorPoint = Vector2.new(1, 0.5)
				tab.icon.Position = UDim2.new(0.5, -12, 0.5, 0)
				tab.label.Position = UDim2.new(0.5, -4, 0.5, -11)
				tab.label.Size = UDim2.new(0.5, 0, 0, 22)
			else
				tab.icon.AnchorPoint = Vector2.new(0.5, 0)
				tab.icon.Position = UDim2.new(0.5, 0, 0, 9)
				tab.label.Position = UDim2.fromOffset(0, 36)
				tab.label.Size = UDim2.new(1, 0, 0, 18)
			end
		end
	end
	Layout.watch(layout)

	show("Play")
	return {
		frame = frame,
		show = show,
		current = function()
			return current
		end,
	}
end

return Shell
