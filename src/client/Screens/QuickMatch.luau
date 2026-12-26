--!strict
-- Tick the games you would play, then find a match in any of them.
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Games = require(script.Parent.Parent.Core.Games)
local Layout = require(script.Parent.Parent.Core.Layout)
local Listing = require(script.Parent.Parent.Core.Listing)
local Router = require(script.Parent.Parent.Core.Router)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)

local QuickMatch = {}

-- Games left unticked, remembered while you are here. A new game starts ticked.
local skipped: { [string]: boolean } = {}

type Rings = { [string]: { UIStroke | Frame } }

-- The tiles, ticked or not; also the lobby's game picker. Sizes itself and `holder`
-- to the screen, and paints again whenever the tiles are rebuilt.
function QuickMatch.tiles(
	maid: Maid.Maid,
	holder: Frame,
	grid: Frame,
	layout: UIGridLayout,
	games: { any },
	isOn: (string) -> boolean,
	onTap: (string) -> (),
	rings: Rings,
	paint: () -> (),
	resized: (width: number, wide: boolean) -> ()
)
	local tiles = maid:add(Maid.new())
	local shownSize = 0
	maid:add(Layout.watch(function()
		local wide = Layout.wide()
		local width = math.min(Layout.size().X - Theme.Gap.l * 2, 1424)
		holder.Size = UDim2.new(0, width, 1, 0)
		resized(width, wide)
		-- Big tiles on wide screens, bigger still on tall ones.
		local big = if Layout.size().Y > 900 then 176 else 128
		local cell = if wide then big + 40 else (width - 36) // 4
		local size = if wide then big else math.min(64, cell - 16)
		-- The name sits 8 px under the ring round the picture.
		layout.CellSize = UDim2.fromOffset(cell, size + 52)
		layout.HorizontalAlignment = if wide
			then Enum.HorizontalAlignment.Center
			else Enum.HorizontalAlignment.Left
		layout.CellPadding = if wide then UDim2.fromOffset(16, 24) else UDim2.fromOffset(12, 12)
		if size == shownSize then
			return
		end
		shownSize = size
		tiles:clean()
		table.clear(rings)
		for i, info in games do
			local tile = tiles:add(Kit.new("TextButton", {
				Name = info.id,
				LayoutOrder = i,
				BackgroundTransparency = 1,
				Parent = grid,
			}))
			local ring = Kit.group({
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 3),
				Size = UDim2.fromOffset(size + 8, size + 8),
				Parent = tile,
			})
			Kit.new("UICorner", { CornerRadius = UDim.new(0, Theme.Corner.card), Parent = ring })
			local stroke = Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "accent" }, Parent = ring })
			Icons.draw(info.id, size, { Position = UDim2.fromOffset(4, 4), Parent = ring })
			local badge = Kit.new("Frame", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 1, 0, 0), -- its outline stays inside the grid
				Size = UDim2.fromOffset(20, 20),
				Corner = 1,
				Theme = { BackgroundColor3 = "accent" },
				Parent = ring,
			})
			Kit.outline(badge)
			local drawn = Icons.centre(badge, "check", 12, "onAccent")
			for _, bar in if drawn then {} else { { 7, 12, 6, 45 }, { 12, 10, 11, -50 } } do
				Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(bar[1], bar[2]),
					Size = UDim2.fromOffset(bar[3], 3),
					Rotation = bar[4],
					Corner = 1,
					Theme = { BackgroundColor3 = "onAccent" },
					Parent = badge,
				})
			end
			rings[info.id] = { stroke, badge }
			Kit.text(info.name, if size > 64 then 14 else 12, {
				Position = UDim2.fromOffset(0, size + 19),
				Size = UDim2.new(1, 0, 0, 32),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextWrapped = true,
				Parent = tile,
			})
			Common.tappable(tile, function()
				onTap(info.id)
			end)
		end
		paint()
	end))
	-- A tile already ticked shows it at once.
	for id, parts in rings do
		local on = isOn(id);
		(parts[1] :: UIStroke).Transparency = if on then 0 else 1
		(parts[2] :: Frame).Visible = on
	end
end

function QuickMatch.open(app: any)
	Router.push("Quick", "side", function(screen)
		local frame = screen.frame
		local holder = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Parent = frame,
		})
		local head = Common.titleBar(holder, "Quick Match", screen.close, nil, 126)
		head.Position = UDim2.fromOffset(0, 8)
		local title = head:FindFirstChildOfClass("TextLabel") :: TextLabel
		local toggle: TextButton
		local find: TextButton

		local scroll = Kit.new("ScrollingFrame", {
			Position = UDim2.fromOffset(0, 64),
			Size = UDim2.new(1, 0, 1, -148),
			Parent = holder,
		})
		local layout = Kit.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(12, 12),
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
		})
		local grid = Kit.group({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = scroll,
		}, { layout, Kit.pad(0, Theme.Gap.s) })

		local games = Listing.popular()
		-- A tile stands for every way of playing its game.
		local function chosen(): ({ string }, number)
			local ids, count = {}, 0
			for _, info in games do
				if not skipped[info.id] then
					count += 1
					for _, id in Games.family(info.id) do
						table.insert(ids, id)
					end
				end
			end
			return ids, count
		end

		local rings: { [string]: { UIStroke | Frame } } = {}
		local function paint()
			for id, parts in rings do
				local on = not skipped[id];
				(parts[1] :: UIStroke).Transparency = if on then 0 else 1
				(parts[2] :: Frame).Visible = on
			end
			local _, count = chosen()
			toggle.Text = if count == #games then "Select none" else "Select all"
			find.Text = if count == 0
				then "Pick a game first"
				else `Find a Match · {count} {if count == 1 then "game" else "games"}`
			find.Interactable = count > 0
			find.BackgroundTransparency = if count > 0 then 0 else 0.6
		end

		toggle = Common.button("Select all", "plain", function()
			local _, count = chosen()
			for _, info in games do
				skipped[info.id] = if count == #games then true else nil
			end
			paint()
		end, {
			Name = "SelectAll",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -3, 0, 2),
			Size = UDim2.fromOffset(118, 44),
			TextSize = 16,
			Parent = head,
		})

		local function go()
			local ids = chosen()
			if #ids > 0 then
				app.quickMatch(ids)
			end
		end
		screen.primary = go
		find = Common.button("", "main", go, {
			Name = "Find a match",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -16),
			Parent = holder,
		})

		QuickMatch.tiles(
			screen.maid,
			holder,
			grid,
			layout,
			games,
			function(id)
				return not skipped[id]
			end,
			function(id)
				skipped[id] = if skipped[id] then nil else true
				paint()
			end,
			rings,
			paint,
			function(width, wide)
				local tight = width < 350
				title.TextSize = if tight then Theme.Size.Heading else Theme.Size.Title
				find.Size = UDim2.fromOffset(if wide then 400 else width - 6, 52)
			end
		)
		paint()
	end)
end

return QuickMatch
