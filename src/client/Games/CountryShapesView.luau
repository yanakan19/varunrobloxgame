--!strict
-- Country Shapes: Flags' screen with an outline in place of the flag. The outline
-- is a cell of a shapes sheet, or bars until that sheet is uploaded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.CountryShapesArt)
local FlagsView = require(script.Parent.FlagsView)
local Images = require(script.Parent.Parent.Ui.Images)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Types = require(ReplicatedStorage.Shared.Types)

local CELL = 128

local View = {}

local function value(code: number): number
	return if code > 92 then code - 36 else code - 35
end

local function show(cloth: GuiObject, state: any): (GuiObject, number)
	local root = Kit.group({ Name = "Shape", Parent = cloth })
	local at = state.shape - 1
	local id = (Images.sheets :: { [string]: string })["shapes-" .. (at // 64 + 1)]
	if id and id ~= "" then
		Kit.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = id,
			ImageRectOffset = Vector2.new(at % 8, at % 64 // 8) * CELL,
			ImageRectSize = Vector2.new(CELL, CELL),
			Theme = { ImageColor3 = "text" },
			Parent = root,
		})
		return root, 1
	end
	local bars, grid = Art.bars[state.shape], Art.grid
	for i = 1, #bars, 4 do
		local x, y, w, h = string.byte(bars, i, i + 3)
		Kit.new("Frame", {
			Position = UDim2.fromScale(value(x) / grid, value(y) / grid),
			Size = UDim2.fromScale(value(w) / grid, value(h) / grid),
			Theme = { BackgroundColor3 = "text" },
			Parent = root,
		})
	end
	return root, 1
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	return FlagsView.mount(ctx, {
		name = "CountryShapes",
		noun = "Country",
		flag = false,
		named = true,
		show = show,
	})
end

return View
