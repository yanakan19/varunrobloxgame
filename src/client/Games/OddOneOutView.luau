--!strict
-- Odd One Out: Flags' screen with the question on a card, and the reason there afterwards.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlagsView = require(script.Parent.FlagsView)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.OddOneOut.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

local function show(cloth: GuiObject, _state: any): (GuiObject, number)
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
	Kit.text("Which is the odd one out?", Theme.Size.Heading, {
		Name = "Prompt",
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 1, -8),
		FontFace = Theme.Title,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = card,
	})
	return root, 1.9
end

local function revealed(cloth: GuiObject, state: any)
	local prompt = cloth:FindFirstChild("Prompt", true)
	if prompt then
		(prompt :: TextLabel).Text = state.reveal.why
	end
end

-- A long word would break in two on a small phone's answer button.
local function answerSize(word: string): number
	return if #word >= 10 then Theme.Size.Label else 17 -- as on the other quizzes
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	return FlagsView.mount(ctx, {
		name = "OddOneOut",
		noun = "Question",
		flag = false,
		named = false,
		show = show,
		revealed = revealed,
		answerSize = answerSize,
		ask = Rules.ASK,
	})
end

return View
