--!strict
-- Every game in a grid, with search, sorting and a group filter.
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local GameCard = require(script.Parent.GameCard)
local Games = require(script.Parent.Parent.Core.Games)
local Layout = require(script.Parent.Parent.Core.Layout)
local Listing = require(script.Parent.Parent.Core.Listing)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)

local SORTS = { "popular", "az", "newest", "favourites" }
local SORT_NAMES = { "Popular", "A to Z", "Newest", "Favourites" }
local GROUPS = { "all", "board", "brain", "arcade" }
local GROUP_NAMES = { "All", "Board", "Brain", "Arcade" }

local AllGames = {}

function AllGames.open(app: any, group: string?, sort: string?)
	Router.push("AllGames", "side", function(screen)
		local column = Common.page(screen.frame, Layout.PAGE + Theme.Gap.l * 2, 16)
		Common.titleBar(column, "All Games", screen.close, 1)

		local chosenGroup, chosenSort = group or "all", sort or "popular"
		local query = ""
		local refresh: () -> ()

		local tools = Kit.group({ LayoutOrder = 2, Parent = column })
		local field = Kit.new("Frame", {
			Corner = Theme.Corner.button,
			Theme = { BackgroundColor3 = "well" },
			Parent = tools,
		})
		Kit.outline(field)
		local drawn = Icons.ui("search", 20, "quiet", { Position = UDim2.fromOffset(12, 12), Parent = field })
		if not drawn then
			local lens = Kit.new("Frame", {
				Position = UDim2.fromOffset(14, 14),
				Size = UDim2.fromOffset(12, 12),
				BackgroundTransparency = 1,
				Corner = 1,
				Parent = field,
			})
			Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "quiet" }, Parent = lens })
			Kit.new("Frame", {
				Position = UDim2.fromOffset(25, 27),
				Size = UDim2.fromOffset(7, 2),
				Rotation = 45,
				Theme = { BackgroundColor3 = "quiet" },
				Parent = field,
			})
		end
		local search = Kit.new("TextBox", {
			Name = "Search",
			PlaceholderText = "Search games",
			Position = UDim2.fromOffset(40, 0),
			Size = UDim2.new(1, -52, 1, 0),
			BackgroundTransparency = 1,
			TextSize = 16,
			FontFace = Theme.Medium,
			TextXAlignment = Enum.TextXAlignment.Left,
			Theme = { TextColor3 = "text", PlaceholderColor3 = "quiet" },
			Parent = field,
		})

		local pills = screen.maid:add(Maid.new())
		local function drawPills(wide: boolean)
			pills:clean()
			local sorts = pills:add(Kit.group({ Size = UDim2.new(1, 0, 0, 44), Parent = tools }))
			local groups = pills:add(Kit.group({ Size = UDim2.new(1, 0, 0, 44), Parent = tools }))
			Common.pills(sorts, SORT_NAMES, table.find(SORTS, chosenSort), function(i)
				chosenSort = SORTS[i]
				refresh()
			end, nil, wide)
			Common.pills(groups, GROUP_NAMES, table.find(GROUPS, chosenGroup), function(i)
				chosenGroup = GROUPS[i]
				refresh()
			end, nil, wide)
			if wide then
				-- Field on the left, the two sets of choices on the right.
				local function across(row: Frame): number
					return (row:FindFirstChildWhichIsA("Frame") :: Frame).Size.X.Offset
				end
				local sortsWide, groupsWide = across(sorts), across(groups)
				local width = math.min(Layout.size().X, Layout.PAGE + 32) - 32
				local narrow = width < 320 + sortsWide + groupsWide + 64 -- no room for one line
				field.Size = UDim2.fromOffset(if narrow then 200 else 320, 44)
				sorts.Size, groups.Size = UDim2.fromOffset(sortsWide, 44), UDim2.fromOffset(groupsWide, 44)
				groups.AnchorPoint, sorts.AnchorPoint = Vector2.new(1, 0), Vector2.new(1, 0)
				groups.Position = UDim2.new(1, -Theme.Outline, 0, if narrow then 56 else 0)
				sorts.Position = if narrow
					then UDim2.new(1, -Theme.Outline, 0, 0)
					else UDim2.new(1, -Theme.Outline - groupsWide - 33, 0, 0)
				if not narrow then
					pills:add(Kit.new("Frame", {
						Position = UDim2.new(1, -Theme.Outline - groupsWide - 18, 0, 6),
						Size = UDim2.fromOffset(3, 32),
						Theme = { BackgroundColor3 = "line" },
						Parent = tools,
					}))
				end
				tools.Size = UDim2.new(1, 0, 0, if narrow then 100 else 44)
			else
				field.Size = UDim2.new(1, -Theme.Outline * 2, 0, 44)
				sorts.Position, groups.Position = UDim2.fromOffset(0, 56), UDim2.fromOffset(0, 112)
				tools.Size = UDim2.new(1, 0, 0, 156)
			end
			field.Position = UDim2.fromOffset(Theme.Outline, 0)
		end

		local layout = Kit.new("UIGridLayout", {})
		local grid = Kit.group({
			Name = "Grid",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 3,
			Parent = column,
		}, { layout, Kit.pad(Theme.Gap.xs) })
		local empty = Common.empty(column, "No games found", "Try another name or group.", 4)

		local cards: { [string]: GuiObject } = {}
		local cardMaid = screen.maid:add(Maid.new())

		function refresh()
			local list = if chosenSort == "az"
				then Listing.alphabetical()
				elseif chosenSort == "newest" then Listing.newest()
				elseif chosenSort == "favourites" then Listing.favouritesFirst()
				else Listing.popular()
			-- Games on the way go last, or in their place from A to Z.
			if chosenSort ~= "favourites" then
				for _, info in Games.soon() do
					table.insert(list, info)
				end
				if chosenSort == "az" then
					table.sort(list, function(a, b)
						return string.lower(a.name) < string.lower(b.name)
					end)
				end
			end
			for id, card in cards do
				card.Visible = false
			end
			local shown = 0
			for i, info in list do
				local card = cards[info.id]
				if card then
					local fits = (chosenGroup == "all" or info.category == chosenGroup)
						and (query == "" or string.find(string.lower(info.name), query, 1, true) ~= nil)
					card.LayoutOrder = i
					card.Visible = fits
					shown += if fits then 1 else 0
				end
			end
			empty.Visible = shown == 0
		end

		local mode: boolean? = nil
		local iconSize = 0
		screen.maid:add(Layout.watch(function()
			local wide = Layout.wide()
			if mode ~= wide or wide then
				drawPills(wide)
				mode = wide
			end
			local width = math.min(Layout.size().X - Theme.Gap.l * 2, Layout.PAGE) - Theme.Gap.s
			local least = if wide then 200 else 150
			local across = math.max(2, (width + Theme.Gap.l) // (least + Theme.Gap.l))
			local cell = (width - Theme.Gap.l * (across - 1)) // across
			local icon = if not wide then 88 elseif cell >= 180 then 112 else 88
			layout.CellSize = UDim2.fromOffset(cell, GameCard.height(icon))
			layout.CellPadding = if wide then UDim2.fromOffset(16, 24) else UDim2.fromOffset(16, 16)
			if icon ~= iconSize then
				iconSize = icon
				cardMaid:clean()
				table.clear(cards)
				for _, info in Listing.popular() do
					cards[info.id] = cardMaid:add(GameCard.new(app, info, cell, icon, cardMaid, grid))
				end
				for _, info in Games.soon() do
					cards[info.id] = cardMaid:add(GameCard.soon(info, cell, icon, grid))
				end
				refresh()
			end
		end))

		screen.maid:add(search:GetPropertyChangedSignal("Text"):Connect(function()
			query = string.lower((string.gsub(search.Text, "^%s*(.-)%s*$", "%1")))
			refresh()
		end))
		-- A new favourite moves up only in the Favourites order.
		screen.maid:add(Store.watch("profile", function()
			if chosenSort == "favourites" then
				refresh()
			end
		end))
	end)
end

return AllGames
