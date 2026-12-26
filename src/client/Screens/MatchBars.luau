--!strict
-- A player's bar in a match: their mark, name, flairs, level, dots and score.
local Common = require(script.Parent.Common)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Flairs = require(game:GetService("ReplicatedStorage").Shared.Flairs)

local FLAIR = 16
local NAME_ROOM = 72 -- kept for the name before any flair
local MatchBars = {}

export type Bar = {
	frame: Frame,
	card: Frame,
	name: TextLabel,
	sub: TextLabel,
	score: TextLabel,
	-- Rounds or points still to win, as dots; 0 for none.
	dots: (of: number, won: number) -> (),
	-- Their turn: the card takes their colour.
	turn: (on: boolean) -> (),
}

local function circle(size: number, token: Theme.Token, parent: Instance): Frame
	return Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		Corner = 1,
		Theme = { BackgroundColor3 = token },
		Parent = parent,
	})
end

-- The same marks as the pieces: a ring for you, a diamond for them.
function MatchBars.mark(mine: boolean, size: number, parent: Instance): Frame
	local token: Theme.Token = if mine then "you" else "opp"
	local mark = Kit.new("Frame", {
		Name = "PlayerMark",
		Size = UDim2.fromOffset(size, size),
		Corner = 1,
		Theme = { BackgroundColor3 = token },
		Parent = parent,
	})
	Kit.outline(mark).Thickness = 2
	if mine then
		circle(size // 3, token, circle(size // 2, "onColor", mark))
	else
		local diamond = circle(size // 3, "onColor", mark)
		diamond.Rotation = 45
		local corner = diamond:FindFirstChildOfClass("UICorner") :: UICorner
		corner.CornerRadius = UDim.new(0, 0)
	end
	return mark
end

function MatchBars.new(
	parent: Instance,
	name: string,
	mine: boolean?,
	title: string,
	flairs: { string }?
): Bar
	local token: Theme.Token = if mine then "you" else "opp"
	local frame = Kit.group({ Name = name, Parent = parent })
	local card = Kit.new("Frame", {
		Name = "Card",
		Size = UDim2.fromScale(1, 1),
		Corner = 16,
		Theme = { BackgroundColor3 = "card" },
		Parent = frame,
	})
	local stroke = Kit.outline(card)
	Kit.lip(card)
	-- With no side (practice), there is no mark and no score to colour.
	local left = 12
	if mine ~= nil then
		MatchBars.mark(mine, 32, card).Position = UDim2.new(0, 12, 0.5, -18)
		left = 56
	end

	-- An id this version does not know is left out, not drawn as a blank.
	local known: { string } = {}
	for _, id in flairs or {} do
		if Flairs.byId[id] then
			table.insert(known, id)
		end
	end
	local shown = math.min(#known, 3)
	local row = Kit.group({
		Name = "NameTag",
		Position = UDim2.new(0, left, 0.5, -22),
		Size = UDim2.new(1, -left - 68, 0, 24),
		Parent = card,
	})
	local label = Kit.text(title, Theme.Size.Heading, { Size = UDim2.fromScale(1, 1), Parent = row })
	if shown > 0 then
		local pictures = Kit.group({
			Name = "Flairs",
			Size = UDim2.fromOffset(shown * (FLAIR + 4), FLAIR),
			Parent = row,
		}, { Kit.stack("x", 4) })
		local drawn: { GuiObject } = {}
		for i = 1, shown do
			drawn[i] = Common.flair(known[i], FLAIR, { Parent = pictures })
			drawn[i].LayoutOrder = i
		end
		-- The name comes first: on a narrow bar there are fewer flairs.
		local function fit()
			local count = math.clamp((row.AbsoluteSize.X - NAME_ROOM) // (FLAIR + 4), 0, shown)
			for i, picture in drawn do
				picture.Visible = i <= count
			end
			label.Size = UDim2.new(1, -count * (FLAIR + 4), 1, 0)
		end
		row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
		local function place()
			local width = math.min(label.TextBounds.X, label.AbsoluteSize.X)
			pictures.Position = UDim2.fromOffset(width + 4, 4)
		end
		label:GetPropertyChangedSignal("TextBounds"):Connect(place)
		label:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		place()
	end

	local below = Kit.group({
		Position = UDim2.new(0, left, 0.5, 2),
		Size = UDim2.new(1, -left - 68, 0, 18),
		Parent = card,
	}, { Kit.stack("x", 8) })
	local sub = Kit.text("", Theme.Size.Tag, {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 1,
		Theme = { TextColor3 = "quiet" },
		Parent = below,
	})
	local holder =
		Kit.group({ Name = "Dots", Size = UDim2.fromOffset(0, 12), LayoutOrder = 2, Parent = below })
	local score = Kit.text("", Theme.Size.Title, {
		Name = "Score",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, -2),
		Size = UDim2.fromOffset(56, 36),
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = token },
		Parent = card,
	})
	-- With no score, the name may use the room it would take.
	local function reserve()
		-- Four figures and more (Map Pin, 2048) need a wider place than the usual.
		local width = if #score.Text < 4 then 56 else 19 * #score.Text + 8
		score.Size = UDim2.fromOffset(width, 36)
		local right = if score.Text == "" then 12 else width - 4
		row.Size = UDim2.new(1, -left - right, 0, 24)
	end
	score:GetPropertyChangedSignal("Text"):Connect(reserve)
	reserve()

	-- 12 px dots, 4 apart. Where they would reach the score they shrink, and the
	-- word before them goes first.
	local pips: { Frame } = {}
	local function fitDots()
		local of = #pips
		local width = card.AbsoluteSize.X
		if of == 0 or width <= 0 then
			sub.Visible = true
			return
		end
		local right = if score.Text == "" then 12 else 12 + math.max(score.TextBounds.X, 20) + 8
		local room = width - left - right
		local word = sub.TextBounds.X + 8
		sub.Visible = word + of * 16 - 4 <= room
		if sub.Visible then
			room -= word
		end
		local size = math.clamp((room + 4) // of - 4, 6, 12)
		holder.Size = UDim2.fromOffset(of * (size + 4) - 4, 12)
		for i, pip in pips do
			pip.Position = UDim2.fromOffset((i - 1) * (size + 4), (12 - size) // 2)
			pip.Size = UDim2.fromOffset(size, size)
		end
	end
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitDots)
	score:GetPropertyChangedSignal("Text"):Connect(fitDots)
	sub:GetPropertyChangedSignal("TextBounds"):Connect(fitDots)
	local function dots(of: number, won: number)
		if #pips ~= of then
			holder:ClearAllChildren()
			pips = {}
			holder.Size = UDim2.fromOffset(0, 12)
			for i = 1, of do
				pips[i] = Kit.new("Frame", {
					Name = "Dot" .. i,
					Corner = 1,
					Theme = { BackgroundColor3 = "line" },
					Parent = holder,
				})
			end
			fitDots()
		end
		for i, pip in pips do
			Theme.bind(pip, { BackgroundColor3 = if i <= won then token else "line" })
		end
	end

	return {
		frame = frame,
		card = card,
		name = label,
		sub = sub,
		score = score,
		dots = dots,
		turn = function(on: boolean)
			Theme.bind(stroke, { Color = if on then token else "edge" })
		end,
	}
end

return MatchBars
