--!strict
-- Pieces the screens share, built on Ui/Kit.
local Icons = require(script.Parent.Icons)
local Layout = require(script.Parent.Parent.Core.Layout)
local Router = require(script.Parent.Parent.Core.Router)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Images = require(script.Parent.Parent.Ui.Images)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Flairs = require(game:GetService("ReplicatedStorage").Shared.Flairs)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local Xp = require(game:GetService("ReplicatedStorage").Shared.Xp)

local Common = {}

local CENTER = Enum.TextXAlignment.Center

-- The layout gap that leaves `seen` pixels showing between two outlined things:
-- the outline is drawn outside each of them.
function Common.apart(seen: number): number
	return seen + 2 * Theme.Outline
end

local BETWEEN = Common.apart(Theme.Gap.s)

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

function Common.button(text: string, kind: Kit.ButtonKind, onClick: () -> (), props: Kit.Props?): TextButton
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
		Theme = { BackgroundColor3 = "card" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	local button = Kit.new("TextButton", all)
	Kit.outline(button)
	local drawn = Icons.centre(button, "back", 20, "text")
	for _, side in if drawn then {} else { -1, 1 } do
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
	Kit.text(title, Theme.Size.Heading, {
		Position = UDim2.fromOffset(56, 0),
		Size = UDim2.new(1, -112, 1, 0),
		TextXAlignment = CENTER,
		Parent = row,
	})
	return row
end

-- A raised surface with the outline and bottom edge.
function Common.card(props: Kit.Props?, children: { Instance }?): Frame
	local all: Kit.Props = {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Corner = Theme.Corner.card,
		Theme = { BackgroundColor3 = "card" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	local card = Kit.new("Frame", all, children)
	Kit.raise(card)
	return card
end

-- A card holding a padded vertical list.
function Common.panel(parent: Instance, gap: number, order: number?): Frame
	return Common.card({ LayoutOrder = order or 0, Parent = parent }, {
		Kit.stack("y", gap),
		Kit.pad(Theme.Gap.l),
	})
end

function Common.section(parent: Instance, title: string, order: number): TextLabel
	return Kit.text(
		title,
		Theme.Size.Heading,
		{ Size = UDim2.new(1, 0, 0, 32), LayoutOrder = order, Parent = parent }
	)
end

function Common.chip(text: string, props: Kit.Props?): TextLabel
	local all: Kit.Props = {
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		Corner = 1,
		TextXAlignment = CENTER,
		FontFace = Theme.Bold,
		Theme = { TextColor3 = "text", BackgroundColor3 = "well" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	local label = Kit.text(text, Theme.Size.Tag, all)
	Kit.pad(Theme.Gap.m, 0).Parent = label
	return label
end

function Common.empty(parent: Instance, title: string, line: string, order: number?): Frame
	local box = Kit.group({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 0,
		Parent = parent,
	}, { Kit.stack("y", Theme.Gap.s, Enum.HorizontalAlignment.Center), Kit.pad(Theme.Gap.l, Theme.Gap.xxl) })
	Common.centered(title, Theme.Size.Heading, nil, { LayoutOrder = 1, Parent = box })
	Common.centered(line, Theme.Size.Body, "quiet", { LayoutOrder = 2, Parent = box })
	return box
end

-- A row of choices in one track. Returns a function that moves the highlight.
local function choices(
	parent: Instance,
	labels: { string },
	selected: number?,
	onPick: (number) -> (),
	order: number?,
	chosen: Theme.Token,
	onChosen: Theme.Token
): (number) -> ()
	local row = Kit.new("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		Corner = Theme.Corner.button,
		LayoutOrder = order or 0,
		Theme = { BackgroundColor3 = "well" },
		Parent = parent,
	}, { Kit.pad(Theme.Gap.xs) })
	Kit.outline(row)
	local buttons: { TextButton } = {}
	local function show(index: number)
		for i, button in buttons do
			button.BackgroundTransparency = if i == index then 0 else 1
			Theme.bind(button, { TextColor3 = if i == index then onChosen else "text" })
		end
	end
	for i, label in labels do
		local button = Kit.new("TextButton", {
			Name = label,
			Text = label,
			TextSize = Theme.Size.Body,
			FontFace = Theme.Title,
			Position = UDim2.new((i - 1) / #labels, 0, 0, 0),
			Size = UDim2.fromScale(1 / #labels, 1),
			Corner = 12,
			Theme = { BackgroundColor3 = chosen },
			Parent = row,
		})
		Common.tappable(button, function()
			show(i)
			onPick(i)
		end)
		buttons[i] = button
	end
	show(selected or 0)
	return show
end

-- One choice out of a few: rounds, sort, level.
function Common.segmented(
	parent: Instance,
	labels: { string },
	selected: number?,
	onPick: (number) -> (),
	order: number?
): (number) -> ()
	return choices(parent, labels, selected, onPick, order, "brand", "onBrand")
end

-- The same shape for switching between views of one screen.
function Common.tabs(
	parent: Instance,
	labels: { string },
	selected: number?,
	onPick: (number) -> (),
	order: number?
): (number) -> ()
	return choices(parent, labels, selected, onPick, order, "accent", "onAccent")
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
	Kit.text(label, Theme.Size.Body, { Size = UDim2.new(1, -64, 1, 0), Parent = row })
	local track = Kit.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -Theme.Outline, 0.5, 0),
		Size = UDim2.fromOffset(52, 30),
		Corner = 1,
		Theme = { BackgroundColor3 = if value then "brand" else "line" },
		Parent = row,
	})
	Kit.outline(track)
	local knob = Kit.new("Frame", {
		Position = UDim2.fromOffset(if value then 25 else 3, 3),
		Size = UDim2.fromOffset(24, 24),
		Corner = 1,
		Theme = { BackgroundColor3 = "onBrand" },
		Parent = track,
	})
	Common.tappable(row, function()
		value = not value
		Theme.glide(track, { BackgroundColor3 = if value then "brand" else "line" })
		Motion.to(knob, 0.18, { Position = UDim2.fromOffset(if value then 25 else 3, 3) })
		onChange(value)
	end)
end

-- One part of a flair drawn from frames, on a 20 px grid.
local function shape(
	root: Frame,
	s: number,
	x: number,
	y: number,
	w: number,
	h: number,
	token: Theme.Token,
	round: number,
	turn: number?
): Frame
	return Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x / 20, y / 20),
		Size = UDim2.fromOffset(math.max(1, math.round(w * s)), math.max(1, math.round(h * s))),
		Rotation = turn or 0,
		Corner = if round >= 10 then 1 else math.round(round * s),
		Theme = { BackgroundColor3 = token },
		Parent = root,
	})
end

-- The main shape of a flair gets a line round it, light on the dark theme.
local function ringed(frame: Frame)
	Kit.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1,
		Theme = { Color = "text" },
		Parent = frame,
	})
end

type Draw = (root: Frame, s: number) -> ()

local DRAW: { [string]: Draw } = {
	bronze = function(root, s)
		shape(root, s, 7, 5, 4, 8, "you", 1, -25)
		shape(root, s, 13, 5, 4, 8, "opp", 1, 25)
		ringed(shape(root, s, 10, 13, 12, 12, "near", 10))
	end,
	silver = function(root, s)
		ringed(shape(root, s, 10, 10, 15, 18, "quiet", 6))
		shape(root, s, 8, 10, 7, 3, "card", 1, 35)
		shape(root, s, 12, 10, 7, 3, "card", 1, -35)
	end,
	gold = function(root, s)
		ringed(shape(root, s, 10, 10, 13, 13, "accent", 2))
		ringed(shape(root, s, 10, 10, 13, 13, "accent", 2, 45))
		shape(root, s, 10, 10, 6, 6, "near", 1, 45)
	end,
	platinum = function(root, s)
		shape(root, s, 4, 8, 7, 5, "good", 2, 20)
		shape(root, s, 16, 8, 7, 5, "good", 2, -20)
		ringed(shape(root, s, 10, 10, 11, 17, "good", 4))
		shape(root, s, 10, 10, 4, 6, "card", 2)
	end,
	diamond = function(root, s)
		ringed(shape(root, s, 10, 10, 13, 13, "you", 1, 45))
		shape(root, s, 10, 8, 8, 3, "youSoft", 1)
	end,
	ruby = function(root, s)
		ringed(shape(root, s, 10, 10, 14, 18, "opp", 5))
		shape(root, s, 10, 10, 7, 10, "oppSoft", 3)
	end,
	legend = function(root, s)
		shape(root, s, 4, 7, 4, 10, "accent", 1, -20)
		shape(root, s, 10, 6, 4, 11, "accent", 1)
		shape(root, s, 16, 7, 4, 10, "accent", 1, 20)
		ringed(shape(root, s, 10, 13, 17, 8, "accent", 2))
		shape(root, s, 10, 16, 17, 3, "brand", 1)
	end,
	hotStreak = function(root, s)
		shape(root, s, 10, 8, 9, 9, "near", 1, 45)
		ringed(shape(root, s, 10, 12, 13, 13, "near", 10))
		shape(root, s, 10, 14, 6, 7, "accent", 10)
	end,
	champion = function(root, s)
		shape(root, s, 10, 8, 18, 6, "accent", 3)
		ringed(shape(root, s, 10, 8, 11, 12, "accent", 4))
		shape(root, s, 10, 15, 3, 4, "accent", 0)
		shape(root, s, 10, 18, 11, 3, "brand", 1)
	end,
	explorer = function(root, s)
		for i, token in { "opp", "accent", "good", "you" } :: { Theme.Token } do
			local x, y = if i == 2 or i == 3 then 14 else 6, if i >= 3 then 14 else 6
			ringed(shape(root, s, x, y, 7, 7, token, 2))
		end
		shape(root, s, 10, 10, 5, 5, "card", 10)
	end,
	cpuCrusher = function(root, s)
		shape(root, s, 10, 3, 3, 5, "opp", 10)
		ringed(shape(root, s, 10, 12, 17, 13, "quiet", 3))
		shape(root, s, 7, 11, 3, 3, "card", 1, 45)
		shape(root, s, 13, 11, 3, 3, "card", 1, 45)
		shape(root, s, 10, 15, 8, 2, "card", 1)
	end,
	cardAce = function(root, s)
		ringed(shape(root, s, 7, 10, 9, 14, "you", 2, -16))
		ringed(shape(root, s, 12, 10, 10, 15, "card", 2, 10))
		shape(root, s, 12, 10, 5, 5, "accent", 1, 45)
	end,
	founder = function(root, s)
		shape(root, s, 5, 14, 5, 7, "opp", 2, 30)
		shape(root, s, 15, 14, 5, 7, "opp", 2, -30)
		ringed(shape(root, s, 10, 9, 9, 17, "card", 10))
		shape(root, s, 10, 4, 6, 5, "brand", 10)
		shape(root, s, 10, 10, 5, 5, "you", 10)
	end,
	supporter = function(root, s)
		shape(root, s, 10, 11, 11, 11, "opp", 1, 45)
		shape(root, s, 7, 8, 9, 9, "opp", 10)
		shape(root, s, 13, 8, 9, 9, "opp", 10)
	end,
}

-- A flair picture by its id (shared/Flairs). A game fan shows the game's icon; a
-- game id on its own does too.
function Common.flair(id: string, size: number, props: Kit.Props?): GuiObject
	local info = Flairs.byId[id]
	local gameId = if info then info.gameId else id
	if gameId then
		return Icons.draw(gameId, size, props)
	end
	local all: Kit.Props = { Name = "Flair", Size = UDim2.fromOffset(size, size) }
	for key, value in props or {} do
		all[key] = value
	end
	local picture, offset, cell = Images.icon("flair:" .. id)
	if picture then
		all.Image, all.ImageRectOffset, all.ImageRectSize = picture, offset, cell
		return Kit.new("ImageLabel", all)
	end
	local root = Kit.group(all)
	local draw = DRAW[id]
	if draw then
		draw(root, size / 20)
	end
	return root
end

-- A name with up to three flairs after it. A long name is shortened with "...".
function Common.nameTag(
	parent: Instance,
	name: string,
	flairs: { string }?,
	props: Kit.Props?,
	size: number?
): (Frame, TextLabel)
	local all: Kit.Props = { Name = "NameTag", Size = UDim2.new(1, 0, 0, 24), Parent = parent }
	for key, value in props or {} do
		all[key] = value
	end
	local row = Kit.group(all, { Kit.stack("x", Theme.Gap.xs) })
	local shown = math.min(flairs and #flairs or 0, Flairs.MAX)
	local label = Kit.text(name, size or Theme.Size.Heading, {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = row,
	})
	if shown == 0 then
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.fromScale(1, 1)
		return row, label
	end
	local each = if (size or Theme.Size.Heading) >= Theme.Size.Title then 24 else 20
	for i = 1, shown do
		Common.flair((flairs :: { string })[i], each, { LayoutOrder = 1 + i, Parent = row })
	end
	local limit = Kit.new("UISizeConstraint", { Parent = label })
	local function fit()
		local width = row.AbsoluteSize.X
		if width > 0 then
			limit.MaxSize = Vector2.new(math.max(24, width - shown * (each + Theme.Gap.xs)), math.huge)
		end
	end
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return row, label
end

-- Separate outlined choices: sort, group, rounds, CPU level. `compact` sizes each to
-- its words; otherwise they share the width. Returns a function that moves the highlight.
function Common.pills(
	parent: Instance,
	labels: { string },
	selected: number?,
	onPick: (number) -> (),
	props: Kit.Props?,
	compact: boolean?
): (number) -> ()
	local weights, total, width = {}, 0, 0
	for i, label in labels do
		weights[i] = #label + 4
		total += weights[i]
		width += #label * 9 + 32
	end
	local all: Kit.Props = {
		Size = if compact
			then UDim2.fromOffset(width + BETWEEN * (#labels - 1), 44)
			else UDim2.new(1, 0, 0, 44),
		Parent = parent,
	}
	for key, value in props or {} do
		all[key] = value
	end
	local row = Kit.group(all)
	local buttons: { TextButton } = {}
	local function show(index: number)
		for i, button in buttons do
			Theme.bind(button, {
				BackgroundColor3 = if i == index then "accent" else "card",
				TextColor3 = if i == index then "onAccent" else "text",
			})
		end
	end
	local before, gaps = 0, BETWEEN * (#labels - 1)
	for i, label in labels do
		local button = Kit.new("TextButton", {
			Name = label,
			Text = label,
			TextSize = Theme.Size.Body,
			FontFace = Theme.Title,
			Corner = Theme.Corner.button,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = row,
		})
		if compact then
			button.Position = UDim2.fromOffset(before, 0)
			button.Size = UDim2.fromOffset(#label * 9 + 32, 44)
			before += #label * 9 + 32 + BETWEEN
		else
			button.Position = UDim2.new(before / total, (i - 1) * BETWEEN - before / total * gaps, 0, 0)
			button.Size = UDim2.new(weights[i] / total, -weights[i] / total * gaps, 1, 0)
			before += weights[i]
		end
		Kit.outline(button)
		Common.tappable(button, function()
			show(i)
			onPick(i)
		end)
		buttons[i] = button
	end
	show(selected or 0)
	return show
end

-- A back button with the title beside it; `right` leaves room for a button.
function Common.titleBar(
	parent: Instance,
	title: string,
	onBack: () -> (),
	order: number?,
	right: number?
): Frame
	local row = Kit.group({ Size = UDim2.new(1, 0, 0, 48), LayoutOrder = order or 0, Parent = parent })
	Common.backButton(onBack, { Position = UDim2.fromOffset(3, 2), Parent = row })
	Kit.text(title, Theme.Size.Title, {
		Position = UDim2.fromOffset(62, 0),
		Size = UDim2.new(1, -62 - (right or 0), 1, 0),
		Parent = row,
	})
	return row
end

-- Keeps a page's column in the middle of a wide screen when it is shorter than it.
function Common.centreColumn(column: Frame, scroll: ScrollingFrame, maid: any)
	local function place()
		local spare = scroll.AbsoluteSize.Y - column.AbsoluteSize.Y
		local down = if Layout.wide() then math.max(0, math.floor(spare / 2)) else 0
		column.Position = UDim2.new(0.5, 0, 0, down)
	end
	maid:add(column:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
	maid:add(scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
	place()
end

-- A popup with a title and a close button, over everything else. `build` fills it;
-- its rows start at LayoutOrder 1.
function Common.popup(
	name: string,
	title: string,
	build: (content: Frame, sheet: Router.Screen) -> (),
	from: GuiObject?
)
	Router.sheet(name, function(content, sheet)
		local head = Kit.group({ Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 0, Parent = content })
		Kit.text(title, Theme.Size.Title, {
			Size = UDim2.new(1, -52, 1, 0),
			Parent = head,
		})
		local close = Kit.new("TextButton", {
			Name = "Close",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -Theme.Outline, 0, Theme.Outline),
			Size = UDim2.fromOffset(38, 38),
			Corner = 1,
			Theme = { BackgroundColor3 = "card" },
			Parent = head,
		})
		Kit.outline(close)
		local drawn = Icons.centre(close, "close", 16, "text")
		for _, turn in if drawn then {} else { -45, 45 } do
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(16, 3),
				Rotation = turn,
				Corner = 1,
				Theme = { BackgroundColor3 = "text" },
				Parent = close,
			})
		end
		Common.tappable(close, sheet.close)
		build(content, sheet)
	end, from)
end

export type XpBar = { frame: Frame, set: (xp: number) -> (), fill: (from: number, to: number) -> () }

-- Level number, a bar and "x / y XP". `fill` animates, rolling over on level up. It yields.
function Common.xpBar(parent: Instance, xp: number, order: number?): XpBar
	local frame = Kit.group({ Size = UDim2.new(1, 0, 0, 36), LayoutOrder = order or 0, Parent = parent })
	local level = Kit.text(
		"",
		Theme.Size.Body,
		{ FontFace = Theme.Title, Size = UDim2.new(0.5, 0, 0, 20), Parent = frame }
	)
	local amount = Kit.text("", Theme.Size.Label, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "quiet" },
		Parent = frame,
	})
	local progress = Kit.progress("you", { Position = UDim2.fromOffset(0, 24), Parent = frame })
	local bar = progress.bar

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

local UNITS = { guesses = "guess", points = "point", strokes = "stroke", seconds = "second" }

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
