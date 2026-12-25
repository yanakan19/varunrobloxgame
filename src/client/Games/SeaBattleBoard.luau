--!strict
-- One 8 by 8 sea. Everything is placed by scale, so the same drawing serves as the
-- big board and, shrunk, as the live miniature.
--   miss  a hollow ring       hit  a disc with a cross      sunk  a hollow hull, crosses
--   smoke water known to be empty round a sunk ship     shaded: no room for a ship
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.SeaBattle.Rules)

local SIZE = Rules.SIZE

local Board = {}

export type Ship = { c: number, v: boolean }
-- "afloat": solid. "sunk": outline. "found": shown after the end, never sunk.
export type Style = "afloat" | "sunk" | "found"

export type Board = {
	frame: TextButton,
	ship: (i: number, ship: Ship, style: Style) -> Frame,
	removeShip: (i: number) -> (),
	mark: (cell: number, hit: boolean, sunk: boolean) -> (),
	smoke: (cell: number, puff: boolean) -> (),
	block: (cells: { [number]: boolean }) -> (), -- squares a ship may not use
	drop: (cell: number) -> (), -- the marker falling on to a square
	splash: (cell: number, hit: boolean) -> (),
	target: (cell: number?, sure: boolean?) -> (),
	edge: (strong: boolean) -> (),
	clear: () -> (),
}

function Board.at(cell: number): (number, number)
	return (cell - 1) % SIZE, (cell - 1) // SIZE
end

local function square(cell: number, size: number, parent: Instance, zindex: number): Frame
	local x, y = Board.at(cell)
	return Kit.group({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale((x + 0.5) / SIZE, (y + 0.5) / SIZE),
		Size = UDim2.fromScale(size / SIZE, size / SIZE),
		ZIndex = zindex,
		Parent = parent,
	})
end

local function ring(parent: Instance, token: Theme.Token, thickness: number, size: number): (Frame, UIStroke)
	local frame = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		BackgroundTransparency = 1,
		Corner = 1,
		Parent = parent,
	})
	local stroke = Kit.new("UIStroke", { Thickness = thickness, Theme = { Color = token }, Parent = frame })
	return frame, stroke
end

local function cross(parent: Instance, token: Theme.Token, length: number, width: number)
	for _, angle in { 45, -45 } do
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(length, width),
			Rotation = angle,
			Corner = 1,
			Theme = { BackgroundColor3 = token },
			Parent = parent,
		})
	end
end

-- `mine`: the local player's sea, so its ships are `you` and shots on it `opp`.
function Board.new(parent: Instance, mine: boolean): Board
	local side: Theme.Token = if mine then "you" else "opp"
	local soft: Theme.Token = if mine then "youSoft" else "oppSoft"
	local shooter: Theme.Token = if mine then "opp" else "you"

	local frame = Kit.new("TextButton", {
		Name = if mine then "MySea" else "TheirSea",
		Corner = 12,
		Theme = { BackgroundColor3 = "well" },
		Parent = parent,
	})
	local edge = Kit.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1.5,
		Theme = { Color = side },
		Parent = frame,
	})
	-- A wash of blue over the well reads as water in both themes.
	Kit.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.6,
		Corner = 12,
		Theme = { BackgroundColor3 = "youSoft" },
		Parent = frame,
	})
	for i = 1, SIZE - 1 do
		for _, across in { true, false } do
			Kit.new("Frame", {
				Position = if across then UDim2.new(0, 0, i / SIZE, 0) else UDim2.new(i / SIZE, 0, 0, 0),
				Size = if across then UDim2.new(1, 0, 0, 1) else UDim2.new(0, 1, 1, 0),
				BackgroundTransparency = 0.25,
				Theme = { BackgroundColor3 = "card" },
				Parent = frame,
			})
		end
	end

	local ships: { [number]: Frame } = {}
	local marks: { [number]: Frame } = {}
	local reticle: Frame? = nil
	local blocked: { Frame } = {}
	local board = { frame = frame } :: Board

	function board.removeShip(i: number)
		if ships[i] then
			ships[i]:Destroy()
			ships[i] = nil
		end
	end

	function board.ship(i: number, ship: Ship, style: Style): Frame
		board.removeShip(i)
		local length = Rules.FLEET[i]
		local x, y = Board.at(ship.c)
		local w, h = if ship.v then 1 else length, if ship.v then length else 1
		local hull = Kit.new("Frame", {
			Name = "Ship" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((x + w / 2) / SIZE, (y + h / 2) / SIZE),
			Size = UDim2.fromScale((w - 0.18) / SIZE, (h - 0.18) / SIZE),
			BackgroundTransparency = if style == "found" then 0.55 else 0,
			ZIndex = 2,
			Corner = 1,
			Theme = { BackgroundColor3 = if style == "sunk" then soft else side },
			Parent = frame,
		})
		if style == "sunk" then
			Kit.new("UIStroke", { Thickness = 2, Theme = { Color = side }, Parent = hull })
		elseif style == "afloat" then
			-- Deck and funnel.
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = if ship.v
					then UDim2.fromScale(0.42, 1 - 0.7 / length)
					else UDim2.fromScale(1 - 0.7 / length, 0.42),
				BackgroundTransparency = 0.7,
				Corner = 1,
				Theme = { BackgroundColor3 = "onColor" },
				Parent = hull,
			})
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = if ship.v
					then UDim2.fromScale(0.5, 0.5 / length + 0.06)
					else UDim2.fromScale(0.5 / length + 0.06, 0.5),
				Size = if ship.v
					then UDim2.fromScale(0.24, 0.24 / length)
					else UDim2.fromScale(0.24 / length, 0.24),
				BackgroundTransparency = 0.2,
				Corner = 1,
				Theme = { BackgroundColor3 = "onColor" },
				Parent = hull,
			})
		end
		ships[i] = hull
		return hull
	end

	function board.mark(cell: number, hit: boolean, sunk: boolean)
		if marks[cell] then
			marks[cell]:Destroy()
		end
		local mark = square(cell, 1, frame, 3)
		mark.Name = (if sunk then "Sunk" elseif hit then "Hit" else "Miss") .. cell
		if sunk then
			cross(mark, shooter, 0.6, 0.11)
		elseif hit then
			local disc = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.68, 0.68),
				Corner = 1,
				Theme = { BackgroundColor3 = shooter },
				Parent = mark,
			})
			cross(disc, "onColor", 0.66, 0.15)
		else
			ring(mark, "quiet", 2, 0.3)
		end
		marks[cell] = mark
	end

	-- Three soft circles. They swell once and settle; nothing keeps moving.
	function board.smoke(cell: number, puff: boolean)
		if marks[cell] then
			marks[cell]:Destroy()
		end
		local mark = square(cell, 1, frame, 3)
		mark.Name = "Smoke" .. cell
		for _, blob in { { 0.4, 0.55, 0.38 }, { 0.6, 0.56, 0.34 }, { 0.5, 0.4, 0.36 } } do
			local size = UDim2.fromScale(blob[3], blob[3])
			local circle = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(blob[1], blob[2]),
				Size = size,
				BackgroundTransparency = 0.6,
				Corner = 1,
				Theme = { BackgroundColor3 = "quiet" },
				Parent = mark,
			})
			if puff and not Motion.reduced() then
				circle.Size = UDim2.fromScale(0.1, 0.1)
				circle.BackgroundTransparency = 0.2
				Motion.to(
					circle,
					0.45,
					{ Size = size, BackgroundTransparency = 0.6 },
					Enum.EasingStyle.Back,
					Enum.EasingDirection.Out
				)
			end
		end
		marks[cell] = mark
	end

	function board.block(cells: { [number]: boolean })
		for _, shade in blocked do
			shade:Destroy()
		end
		blocked = {}
		for cell in cells do
			local shade = square(cell, 1, frame, 1)
			shade.Name = "Blocked" .. cell
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -3, 1, -3),
				BackgroundTransparency = 0.82,
				Corner = 6,
				Theme = { BackgroundColor3 = "quiet" },
				Parent = shade,
			})
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.34, 0.06),
				Rotation = -45,
				BackgroundTransparency = 0.45,
				Theme = { BackgroundColor3 = "quiet" },
				Parent = shade,
			})
			table.insert(blocked, shade)
		end
	end

	function board.drop(cell: number)
		local holder = square(cell, 1, frame, 5)
		local shell = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, -0.8),
			Size = UDim2.fromScale(0.8, 0.8),
			Corner = 1,
			Theme = { BackgroundColor3 = shooter },
			Parent = holder,
		})
		Motion.to(
			shell,
			0.2,
			{ Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.34, 0.34) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.delay(0.22, holder.Destroy, holder)
	end

	-- A spreading ring for water; a ring and a star of sparks for a hit.
	function board.splash(cell: number, hit: boolean)
		if Motion.reduced() then
			return
		end
		local holder = square(cell, 1, frame, 5)
		local token: Theme.Token = if hit then shooter else "quiet"
		local wave, stroke = ring(holder, token, if hit then 4 else 2, 0.3)
		local size = if hit then 1.7 else 1.4
		Motion.to(wave, 0.4, { Size = UDim2.fromScale(size, size) })
		Motion.to(stroke, 0.4, { Transparency = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		if hit then
			for i, d in
				{
					{ 0, -1 },
					{ 0.7, -0.7 },
					{ 1, 0 },
					{ 0.7, 0.7 },
					{ 0, 1 },
					{ -0.7, 0.7 },
					{ -1, 0 },
					{ -0.7, -0.7 },
				}
			do
				local spark = Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.16, 0.16),
					Corner = 1,
					Theme = { BackgroundColor3 = if i % 2 == 0 then "near" else shooter },
					Parent = holder,
				})
				Motion.to(spark, 0.35, {
					Position = UDim2.fromScale(0.5 + d[1], 0.5 + d[2]),
					Size = UDim2.fromScale(0.04, 0.04),
				})
			end
		end
		task.delay(0.45, holder.Destroy, holder)
	end

	-- The square being aimed at. `sure` fills it, for the second tap.
	function board.target(cell: number?, sure: boolean?)
		if reticle then
			reticle:Destroy()
			reticle = nil
		end
		if not cell then
			return
		end
		local made = square(cell, 1, frame, 4)
		made.Name = "Target"
		local box = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -6, 1, -6),
			BackgroundTransparency = if sure then 0.55 else 1,
			Corner = 8,
			Theme = { BackgroundColor3 = shooter },
			Parent = made,
		})
		Kit.new("UIStroke", { Thickness = 2.5, Theme = { Color = shooter }, Parent = box })
		ring(made, shooter, 2, 0.24)
		reticle = made
	end

	function board.edge(strong: boolean)
		edge.Thickness = if strong then 2.5 else 1.5
	end

	function board.clear()
		for i in ships do
			board.removeShip(i)
		end
		for _, mark in marks do
			mark:Destroy()
		end
		marks = {}
		board.block({})
		board.target(nil)
	end

	return board
end

return Board
