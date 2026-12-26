--!strict
-- How to Play: a few short lines, each with a small picture. It opens by itself
-- the first time someone plays a game, and from the ? button after that.
local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local Games = require(script.Parent.Parent.Core.Games)
local Net = require(script.Parent.Parent.Core.Net)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)

local HowTo = {}

local function shape(parent: Instance, x: number, y: number, w: number, h: number, token: Theme.Token): Frame
	return Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		Corner = 1,
		Theme = { BackgroundColor3 = token },
		Parent = parent,
	})
end

type Picture = (tile: Frame) -> ()

local function drop(tile: Frame)
	shape(tile, 32, 16, 18, 18, "you")
	shape(tile, 32, 16, 8, 8, "onColor")
	shape(tile, 32, 36, 4, 14, "text")
	shape(tile, 28, 40, 4, 12, "text").Rotation = -45
	shape(tile, 36, 40, 4, 12, "text").Rotation = 45
	shape(tile, 32, 54, 32, 8, "brand")
end

local function line(tile: Frame)
	for i = 0, 3 do
		shape(tile, 11 + i * 14, 50 - i * 12, 14, 14, "you")
	end
	shape(tile, 32, 32, 56, 4, "accent").Rotation = math.deg(math.atan2(-36, 42))
end

local function clock(tile: Frame)
	local face = shape(tile, 32, 32, 40, 40, "well")
	Kit.new("UIStroke", { Thickness = 4, Theme = { Color = "text" }, Parent = face })
	shape(tile, 32, 26, 4, 14, "brand")
	shape(tile, 37, 35, 14, 4, "brand").Rotation = 30
end

-- Ultimate Tic-Tac-Toe: a move in a top right square, and the top right board
-- it sends them to.
local function sends(tile: Frame)
	for i = 0, 8 do
		local x, y = 13 + i % 3 * 19, 13 + i // 3 * 19
		local board = shape(tile, x, y, 17, 17, if i == 2 then "opp" else "card")
		board.Name = "Board" .. (i + 1)
		local corner = board:FindFirstChildOfClass("UICorner") :: UICorner
		corner.CornerRadius = UDim.new(0, 3)
		if i == 3 then
			for square = 0, 8 do
				local mark = square == 2
				local size = if mark then 5 else 3
				shape(
					tile,
					x - 5 + square % 3 * 5,
					y - 5 + square // 3 * 5,
					size,
					size,
					if mark then "you" else "quiet"
				)
			end
		end
	end
	local arrow = shape(tile, 34, 24, 26, 3, "text")
	arrow.Rotation = -32
	shape(tile, 44, 18, 8, 3, "text").Rotation = 8
	shape(tile, 42, 22, 3, 8, "text").Rotation = 16
end

local LINES: { [string]: { Picture } } = {
	FourInARow = { drop, line },
	FiveInARow = { drop, line },
	UltimateTicTacToe = { [2] = sends },
}

local function step(content: Frame, order: number, text: string, picture: Picture)
	local row = Kit.group({
		Size = UDim2.new(1, 0, 0, 64),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = content,
	})
	local tile = Kit.new("Frame", {
		Size = UDim2.fromOffset(64, 64),
		Corner = 16,
		Theme = { BackgroundColor3 = "well" },
		Parent = row,
	})
	picture(tile)
	Common.lines(text, Theme.Size.Body, nil, {
		Position = UDim2.fromOffset(76, 0),
		Size = UDim2.new(1, -76, 0, 64),
		Parent = row,
	})
end

function HowTo.open(gameId: string): Router.Screen
	local info = Games.info(gameId)
	local lines: { string } = if info then info.howTo else {}
	return Router.sheet("HowTo", function(content, sheet)
		local head = Kit.group({ Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 0, Parent = content })
		Kit.text("How to Play", Theme.Size.Title, { Size = UDim2.new(1, -52, 1, 0), Parent = head })
		HowTo.close(head, sheet.close)
		local pictures = LINES[gameId] or {}
		local order = 0
		for i, text in lines do
			order = i
			step(content, i, text, pictures[i] or function(tile: Frame)
				if i == 1 then
					Icons.draw(gameId, 48, { Position = UDim2.fromOffset(8, 8), Parent = tile })
				else
					Kit.text(tostring(i), Theme.Size.Title, {
						Size = UDim2.fromScale(1, 1),
						TextXAlignment = Enum.TextXAlignment.Center,
						Parent = tile,
					})
				end
			end)
		end
		if Games.rules(gameId).turnSeconds then
			step(content, order + 1, "Move before the timer runs out.", clock)
		end
		sheet.primary = sheet.close
		Common.button("Got it", "primary", sheet.close, {
			Name = "GotIt",
			LayoutOrder = 100,
			Parent = content,
		})
	end, nil, true)
end

-- The round X at the right of a popup's title.
function HowTo.close(head: Frame, onClose: () -> ())
	local close = Kit.new("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 0),
		Size = UDim2.fromOffset(44, 44),
		Corner = 16,
		Theme = { BackgroundColor3 = "card" },
		Parent = head,
	})
	Kit.outline(close)
	local drawn = Icons.centre(close, "close", 16, "text")
	for _, turn in if drawn then {} else { -45, 45 } do
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(16, 4),
			Rotation = turn,
			Corner = 1,
			Theme = { BackgroundColor3 = "text" },
			Parent = close,
		})
	end
	Common.tappable(close, onClose)
end

-- Opens it if this person has never seen it for this game, and remembers that
-- they now have. Returns the popup when it opened.
function HowTo.first(gameId: string): Router.Screen?
	local settings: any = Store.get("settings")
	if not settings or (settings.howToSeen and settings.howToSeen[gameId]) then
		return nil
	end
	local updated = table.clone(settings)
	updated.howToSeen = table.clone(settings.howToSeen or {})
	updated.howToSeen[gameId] = true
	Store.set("settings", updated)
	task.spawn(Net.call, "Settings", { seen = gameId })
	return HowTo.open(gameId)
end

return HowTo
