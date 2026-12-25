--!strict
-- Pieces the screens share, built on Ui/Kit.
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local Xp = require(game:GetService("ReplicatedStorage").Shared.Xp)

local Common = {}

local CENTER = Enum.TextXAlignment.Center

-- A light lift under a mouse pointer. Motion.press puts it back on leave.
function Common.hover(button: GuiButton)
	button.MouseEnter:Connect(function()
		local scale = button:FindFirstChildOfClass("UIScale")
		if scale and button.Interactable then
			Motion.to(scale, 0.12, { Scale = 1.02 })
		end
	end)
end

function Common.tappable(button: GuiButton, onClick: () -> ())
	Motion.press(button)
	Common.hover(button)
	button.Activated:Connect(function()
		Sound.play("tap")
		onClick()
	end)
end

function Common.button(
	text: string,
	kind: "primary" | "soft" | "plain",
	onClick: () -> (),
	props: Kit.Props?
): TextButton
	local button = Kit.button(text, kind, function()
		Sound.play("tap")
		onClick()
	end, props)
	Common.hover(button)
	return button
end

-- Wrapping text that takes the height it needs.
function Common.lines(text: string, size: number, token: Theme.Token?, props: Kit.Props?): TextLabel
	local all: Kit.Props = {
		Size = UDim2.new(1, 0, 0, math.ceil(size * 1.3)),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Theme = { TextColor3 = token or "text" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	return Kit.text(text, size, all)
end

function Common.centered(text: string, size: number, token: Theme.Token?, props: Kit.Props?): TextLabel
	local all: Kit.Props = { TextXAlignment = CENTER }
	for key, value in props or {} do
		all[key] = value
	end
	return Common.lines(text, size, token, all)
end

-- A vertical scrolling page, content centred and no wider than `width`.
function Common.page(parent: Instance, width: number, gap: number, top: number?): (Frame, ScrollingFrame)
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), Parent = parent })
	local column = Kit.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = scroll,
	}, {
		Kit.new("UISizeConstraint", { MaxSize = Vector2.new(width, math.huge) }),
		Kit.stack("y", gap),
		Kit.new("UIPadding", {
			PaddingLeft = UDim.new(0, 16),
			PaddingRight = UDim.new(0, 16),
			PaddingTop = UDim.new(0, top or 12),
			PaddingBottom = UDim.new(0, 32),
		}),
	})
	return column, scroll
end

-- A back arrow drawn from two bars, so it needs no image or font glyph.
function Common.backButton(onClick: () -> (), props: Kit.Props?): TextButton
	local all: Kit.Props = {
		Name = "Back",
		Size = UDim2.fromOffset(44, 44),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	local button = Kit.new("TextButton", all)
	for _, side in { -1, 1 } do
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, -1, 0.5, side * 4),
			Size = UDim2.fromOffset(13, 3),
			Rotation = side * 45,
			Corner = 1,
			Theme = { BackgroundColor3 = "text" },
			Parent = button,
		})
	end
	Common.tappable(button, onClick)
	return button
end

function Common.header(parent: Instance, title: string, onBack: () -> (), order: number?): Frame
	local row = Kit.group({ Size = UDim2.new(1, 0, 0, 48), LayoutOrder = order or 0, Parent = parent })
	Common.backButton(onBack, { Position = UDim2.fromOffset(0, 2), Parent = row })
	Kit.text(title, 20, {
		Position = UDim2.fromOffset(56, 0),
		Size = UDim2.new(1, -112, 1, 0),
		TextXAlignment = CENTER,
		Parent = row,
	})
	return row
end

function Common.card(props: Kit.Props?, children: { Instance }?): Frame
	local all: Kit.Props = {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Corner = 18,
		Theme = { BackgroundColor3 = "card" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	return Kit.new("Frame", all, children)
end

-- A card holding a padded vertical list.
function Common.panel(parent: Instance, gap: number, order: number?): Frame
	return Common.card({ LayoutOrder = order or 0, Parent = parent }, {
		Kit.stack("y", gap),
		Kit.pad(16),
	})
end

function Common.section(parent: Instance, title: string, order: number): TextLabel
	return Kit.text(title, 20, { Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order, Parent = parent })
end

function Common.chip(text: string, props: Kit.Props?): TextLabel
	local all: Kit.Props = {
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		Corner = 1,
		TextXAlignment = CENTER,
		Theme = { TextColor3 = "text", BackgroundColor3 = "well" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	local label = Kit.text(text, 13, all)
	Kit.pad(12, 0).Parent = label
	return label
end

function Common.empty(parent: Instance, title: string, line: string, order: number?): Frame
	local box = Kit.group({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 0,
		Parent = parent,
	}, { Kit.stack("y", 10, Enum.HorizontalAlignment.Center), Kit.pad(16, 32) })
	Common.centered(title, 20, nil, { LayoutOrder = 1, Parent = box })
	Common.centered(line, 16, "quiet", { LayoutOrder = 2, Parent = box })
	return box
end

-- Buttons side by side, sharing the width. Returns a function that moves the highlight.
function Common.segmented(
	parent: Instance,
	labels: { string },
	selected: number?,
	onPick: (number) -> (),
	order: number?
): (number) -> ()
	local row = Kit.new("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		Corner = 14,
		LayoutOrder = order or 0,
		Theme = { BackgroundColor3 = "well" },
		Parent = parent,
	}, { Kit.pad(4) })
	local buttons: { TextButton } = {}
	local function show(index: number)
		for i, button in buttons do
			button.BackgroundTransparency = if i == index then 0 else 1
		end
	end
	for i, label in labels do
		buttons[i] = Common.button(label, "soft", function()
			show(i)
			onPick(i)
		end, {
			Name = label,
			Position = UDim2.new((i - 1) / #labels, 0, 0, 0),
			Size = UDim2.fromScale(1 / #labels, 1),
			Corner = 10,
			TextSize = 16,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = row,
		})
	end
	show(selected or 0)
	return show
end

function Common.switch(
	parent: Instance,
	label: string,
	value: boolean,
	onChange: (boolean) -> (),
	order: number
)
	local row = Kit.new("TextButton", {
		Name = label,
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.text(label, 16, { Size = UDim2.new(1, -64, 1, 0), Parent = row })
	local track = Kit.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(52, 30),
		Corner = 1,
		Theme = { BackgroundColor3 = if value then "ink" else "line" },
		Parent = row,
	})
	local knob = Kit.new("Frame", {
		Position = UDim2.fromOffset(if value then 25 else 3, 3),
		Size = UDim2.fromOffset(24, 24),
		Corner = 1,
		Theme = { BackgroundColor3 = "card" },
		Parent = track,
	})
	Common.tappable(row, function()
		value = not value
		Theme.glide(track, { BackgroundColor3 = if value then "ink" else "line" })
		Motion.to(knob, 0.18, { Position = UDim2.fromOffset(if value then 25 else 3, 3) })
		onChange(value)
	end)
end

export type XpBar = { frame: Frame, set: (xp: number) -> (), fill: (from: number, to: number) -> () }

-- Level number, a bar and "x / y XP". `fill` animates, rolling over on level up. It yields.
function Common.xpBar(parent: Instance, xp: number, order: number?): XpBar
	local frame = Kit.group({ Size = UDim2.new(1, 0, 0, 36), LayoutOrder = order or 0, Parent = parent })
	local level = Kit.text("", 16, { FontFace = Theme.Bold, Size = UDim2.new(0.5, 0, 0, 20), Parent = frame })
	local amount = Kit.text("", 13, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "quiet" },
		Parent = frame,
	})
	local track = Kit.new("Frame", {
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 10),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
		Parent = frame,
	})
	local bar = Kit.new("Frame", { Corner = 1, Theme = { BackgroundColor3 = "you" }, Parent = track })

	local function set(value: number)
		local n, into, need = Xp.progress(value)
		level.Text = `Level {n}`
		amount.Text = `{into} / {need} XP`
		bar.Size = UDim2.fromScale(into / need, 1)
		bar.Visible = into > 0
	end
	set(xp)

	local function fill(from: number, to: number)
		set(from)
		local startLevel = Xp.progress(from)
		local endLevel, into, need = Xp.progress(to)
		bar.Visible = true
		if endLevel > startLevel then
			Motion.to(bar, 0.45, { Size = UDim2.fromScale(1, 1) })
			Motion.wait(0.5)
			if not frame.Parent then
				return
			end
			level.Text = `Level {endLevel} reached`
			Motion.pulse(level, 2, 1.18)
			Sound.play("win")
			bar.Size = UDim2.fromScale(0, 1)
		end
		amount.Text = `{into} / {need} XP`
		Motion.to(bar, 0.8, { Size = UDim2.fromScale(into / need, 1) })
	end

	return { frame = frame, set = set, fill = fill }
end

function Common.record(tally: Types.Tally): string
	return `{tally.w} W · {tally.l} L · {tally.d} D`
end

function Common.played(tally: Types.Tally): number
	return tally.w + tally.l + tally.d
end

-- "You lead 7-4", from the asker's side.
function Common.headline(tally: Types.Tally, them: string): string
	if Common.played(tally) == 0 then
		return "No games between you yet"
	elseif tally.w > tally.l then
		return `You lead {tally.w}-{tally.l}`
	elseif tally.l > tally.w then
		return `{them} leads {tally.l}-{tally.w}`
	end
	return `Tied {tally.w}-{tally.l}`
end

-- 1234567 -> "1,234,567"
function Common.number(value: number): string
	local text = if value == math.floor(value)
		then string.format("%d", value)
		else string.format("%.1f", value)
	local sign, digits, rest = string.match(text, "^(%-?)(%d+)(.*)$")
	local grouped = string.reverse((string.gsub(string.reverse(digits :: string), "(%d%d%d)", "%1,")))
	return (sign :: string) .. (string.gsub(grouped, "^,", "")) .. (rest :: string)
end

local UNITS = { guesses = "guess", points = "point", strokes = "stroke" }

function Common.amount(value: number, unit: string?): string
	local word = unit or "points"
	return `{Common.number(value)} {if value == 1 then UNITS[word] or word else word}`
end

-- "Best today 1,200 · All time 1,500". Empty when there is nothing worth showing:
-- a missing or zero best is no best.
function Common.bests(kind: "score" | "streak", today: number?, all: number?): string
	local head = if kind == "streak" then "Best streak" else "Best"
	local day = if today and today > 0 then Common.number(today) else nil
	local ever = if all and all > 0 then Common.number(all) else nil
	if day and ever then
		return `{head} today {day} · All time {ever}`
	elseif ever then
		return `{head} all time {ever}`
	elseif day then
		return `{head} today {day}`
	end
	return ""
end

function Common.clock(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

return Common
