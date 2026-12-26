--!strict
-- Country Shapes: Flags' screen with an outline in place of the flag. The outline
-- is a cell of a shapes sheet, or bars until that sheet is uploaded.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.CountryShapesArt)
local FlagsView = require(script.Parent.FlagsView)
local Images = require(script.Parent.Parent.Ui.Images)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Types = require(ReplicatedStorage.Shared.Types)

-- A sheet is 4 x 4 cells.
local CELL, ACROSS, ON_SHEET = 256, 4, 16

local View = {}

local function value(code: number): number
	return if code > 92 then code - 36 else code - 35
end

-- The uploaded picture of a sheet, or nil while it has none.
local function sheet(n: number): string?
	local id = (Images.sheets :: { [string]: string })["shapes-" .. n]
	return if id and id ~= "" then id else nil
end

-- Fetches this match's sheets ahead of their questions. Which question is on
-- which is not said: the list is in sheet order.
local function preload(sheets: { number })
	local labels = {}
	for _, n in sheets do
		local id = sheet(n)
		if id then
			table.insert(labels, Kit.new("ImageLabel", { Image = id }))
		end
	end
	if #labels > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(labels)
			end)
			for _, label in labels do
				label:Destroy()
			end
		end)
	end
end

local function show(cloth: GuiObject, state: any): (GuiObject, number)
	local root = Kit.group({ Name = "Shape", Parent = cloth })
	local at = state.shape - 1
	local id = sheet(at // ON_SHEET + 1)
	if id then
		Kit.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = id,
			ImageRectOffset = Vector2.new(at % ACROSS, at % ON_SHEET // ACROSS) * CELL,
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
	preload(ctx.state.sheets)
	return FlagsView.mount(ctx, {
		name = "CountryShapes",
		noun = "Country",
		flag = false,
		named = true,
		show = show,
	})
end

return View
