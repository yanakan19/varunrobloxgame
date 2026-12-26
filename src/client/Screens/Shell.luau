--!strict
-- The four tabs: a bottom bar on phones, a row of buttons on wide screens.
local Settings = require(script.Parent.Settings)
local Social = require(script.Parent.Social)
local Play = require(script.Parent.Play)
local Profile = require(script.Parent.Profile)
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Layout = require(script.Parent.Parent.Core.Layout)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)

local PHONE_BAR = 75
local WIDE_BAR = 84
local NAMES = { "Play", "Social", "Profile", "Settings" }

local Shell = {}

export type Shell = { frame: Frame, show: (name: string) -> (), current: () -> string }

-- Small tab pictures made of frames, on a 20 px grid. `hole` is the colour behind.
local function glyph(name: string, ink: Theme.Token, hole: Theme.Token): GuiObject
	local picture = Icons.ui(string.lower(name), 20, ink)
	if picture then
		return picture
	end
	local root = Kit.group({ Size = UDim2.fromOffset(20, 20) })
	local function part(
		x: number,
		y: number,
		w: number,
		h: number,
		round: number,
		turn: number?,
		token: Theme.Token?
	)
		Kit.new("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			Rotation = turn or 0,
			Corner = round,
			Theme = { BackgroundColor3 = token or ink },
			Parent = root,
		})
	end
	if name == "Play" then
		-- A triangle in rows a pixel high, so its sides are straight.
		for i = 0, 15 do
			part(5, 2 + i, math.round(14 * (1 - math.abs(i - 7.5) / 8)), 1, 0)
		end
	elseif name == "Social" then
		part(3, 2, 8, 8, 4)
		part(0, 11, 14, 8, 4)
		part(12, 4, 6, 6, 3)
		part(15, 12, 5, 7, 2)
	elseif name == "Profile" then
		part(5, 1, 10, 10, 5)
		part(2, 12, 16, 8, 4)
	else
		for _, turn in { 0, 45, 90, 135 } do
			part(0, 8, 20, 4, 1, turn)
		end
		part(3, 3, 14, 14, 7)
		part(7, 7, 6, 6, 3, 0, hole)
	end
	return root
end

function Shell.build(parent: Frame, app: any): Shell
	local maid = Maid.new()
	local frame = Kit.group({ Name = "Shell", Parent = parent })
	local body = Kit.group({ Name = "Body", ClipsDescendants = true, Parent = frame })
	local bar = Kit.group({ Name = "Tabs", Parent = frame })
	local drawn = maid:add(Maid.new())

	local current = ""
	local pageMaid = maid:add(Maid.new())

	local builders: { [string]: (Frame, any, Maid.Maid) -> () } = {
		Play = Play.build,
		Social = Social.build,
		Profile = Profile.tab,
		Settings = Settings.build,
	}

	local show: (name: string) -> ()
	local shownWide: boolean? = nil

	local function drawBar()
		drawn:clean()
		local wide = Layout.wide()
		shownWide = wide
		bar.Size = UDim2.new(1, 0, 0, if wide then WIDE_BAR else PHONE_BAR)
		bar.Position = if wide then UDim2.new() else UDim2.new(0, 0, 1, -PHONE_BAR)
		body.Position = UDim2.fromOffset(0, if wide then WIDE_BAR else 0)
		body.Size = UDim2.new(1, 0, 1, if wide then -WIDE_BAR else -PHONE_BAR)
		if not wide then
			local back = drawn:add(Kit.new("Frame", {
				Size = UDim2.fromScale(1, 1),
				Theme = { BackgroundColor3 = "card" },
				Parent = bar,
			}))
			Kit.new(
				"Frame",
				{ Size = UDim2.new(1, 0, 0, 3), Theme = { BackgroundColor3 = "edge" }, Parent = back }
			)
		end
		for i, name in NAMES do
			local on = name == current
			if wide then
				local button = drawn:add(Kit.button("", if on then "main" else "plain", function()
					show(name)
				end, {
					Name = name,
					AnchorPoint = Vector2.new(0.5, 0),
					-- Four 160 px buttons, 16 apart, in the middle.
					Position = UDim2.new(0.5, (i - 2.5) * 176, 0, Theme.Gap.s),
					Size = UDim2.fromOffset(160, 52),
					Parent = bar,
				}))
				local row = Kit.group(
					{ Parent = button },
					{ Kit.stack("x", 8, Enum.HorizontalAlignment.Center) }
				)
				local ink: Theme.Token = if on then "onAccent" else "text"
				local icon = glyph(name, ink, if on then "accent" else "card")
				icon.LayoutOrder = 1
				icon.Parent = row
				Kit.text(name, 20, {
					Size = UDim2.new(0, 0, 1, 0),
					AutomaticSize = Enum.AutomaticSize.X,
					LayoutOrder = 2,
					Theme = { TextColor3 = ink },
					Parent = row,
				})
			else
				local button = drawn:add(Kit.new("TextButton", {
					Name = name,
					BackgroundTransparency = 1,
					Position = UDim2.new((i - 1) / #NAMES, 0, 0, 3),
					Size = UDim2.new(1 / #NAMES, 0, 1, -3),
					Parent = bar,
				}))
				local pill = Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 9),
					Size = UDim2.fromOffset(56, 32),
					Corner = 1,
					BackgroundTransparency = if on then 0 else 1,
					Theme = { BackgroundColor3 = "accent" },
					Parent = button,
				})
				local icon = glyph(name, if on then "onAccent" else "quiet", if on then "accent" else "card")
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = UDim2.fromScale(0.5, 0.5)
				icon.Parent = pill
				Kit.text(name, 12, {
					Position = UDim2.fromOffset(0, 45),
					Size = UDim2.new(1, 0, 0, 18),
					TextXAlignment = Enum.TextXAlignment.Center,
					FontFace = Theme.Bold,
					Theme = { TextColor3 = if on then "text" else "quiet" },
					Parent = button,
				})
				Common.tappable(button, function()
					show(name)
				end)
			end
		end
	end

	function show(name: string)
		if name == current then
			return
		end
		local from = table.find(NAMES, current)
		current = name
		drawBar()
		pageMaid:clean()
		local page = pageMaid:add(Kit.group({ Name = name, Parent = body }))
		builders[name](page, app, pageMaid)
		if from and not Motion.reduced() then
			local direction = if table.find(NAMES, name) :: number > from then 1 else -1
			page.Position = UDim2.fromOffset(28 * direction, 0)
			Motion.to(page, 0.22, { Position = UDim2.new() })
		end
	end

	Layout.watch(function()
		if shownWide ~= nil and shownWide ~= Layout.wide() then
			drawBar()
		end
	end)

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
