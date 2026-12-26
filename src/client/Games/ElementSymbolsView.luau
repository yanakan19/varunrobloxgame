--!strict
-- Element Symbols: Flags' screen with a symbol (or a name) on a card for the flag.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlagsView = require(script.Parent.FlagsView)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

-- Symbols are short and can be big; the longest names would break in two on a
-- small phone's answer button.
local function answerSize(text: string): number
	if #text <= 2 then
		return Theme.Size.Title
	end
	return if #text >= 11 then Theme.Size.Label else Theme.Size.Body
end

local function show(cloth: GuiObject, state: any): (GuiObject, number)
	local root = Kit.group({ Name = "Question", Parent = cloth })
	-- Inset so that the edge is not clipped away by the cloth.
	local card = Kit.new("Frame", {
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		Corner = Theme.Corner.card,
		Theme = { BackgroundColor3 = "card" },
		Parent = root,
	})
	Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "edge" }, Parent = card })
	-- Kept together in the middle of a tall card.
	local words = Kit.group({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = card,
	}, { Kit.new("UISizeConstraint", { MaxSize = Vector2.new(math.huge, 120) }) })
	local reversed: boolean = state.reversed
	Kit.text(if reversed then "Symbol for" else "Which element is", Theme.Size.Label, {
		Name = "Caption",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = words,
	})
	local size = if not reversed
		then Theme.Size.Display
		elseif #state.question > 10 then Theme.Size.Heading
		else Theme.Size.Title
	Kit.text(state.question, size, {
		Name = "Asked",
		Position = UDim2.fromOffset(8, 28),
		Size = UDim2.new(1, -16, 1, -34),
		FontFace = Theme.Title,
		TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = words,
	})
	return root, 1.9
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	return FlagsView.mount(ctx, {
		name = "ElementSymbols",
		noun = "Element",
		flag = false,
		named = false,
		show = show,
		answerSize = answerSize,
	})
end

return View
