--!strict
-- Capitals: Flags' screen with the country's name on a card in place of the flag.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlagsView = require(script.Parent.FlagsView)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

-- A long single word would break in two on a small phone's answer button.
local function answerSize(name: string): number
	for word in string.gmatch(name, "%S+") do
		if #(word :: string) >= 11 then
			return Theme.Size.Label
		end
	end
	return 17 -- as on the other picture quizzes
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
	Kit.text("Capital of", Theme.Size.Label, {
		Name = "Caption",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = words,
	})
	local long = #state.country > 16
	Kit.text(state.country, if long then Theme.Size.Heading else Theme.Size.Title, {
		Name = "Country",
		Position = UDim2.fromOffset(8, 28),
		Size = UDim2.new(1, -16, 1, -34),
		FontFace = Theme.Title,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = words,
	})
	return root, 1.9
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	return FlagsView.mount(ctx, {
		name = "Capitals",
		noun = "Country",
		flag = false,
		named = false,
		show = show,
		answerSize = answerSize,
	})
end

return View
