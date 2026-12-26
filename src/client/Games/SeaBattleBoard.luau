--!strict
-- One 8 by 8 sea. Everything is placed by scale, so the same drawing serves as the
-- big board and, shrunk, as the live miniature.
--   miss  ripples      hit  a fire burst      sunk  the boat dark and broken
--   smoke water known to be empty round a sunk ship     shaded: no room for a ship
-- What is on a sea is kept and changed in place. SeaBattleArt draws it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.SeaBattleArt)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.SeaBattle.Rules)

local SIZE = Rules.SIZE

local Board = {}

export type Ship = { c: number, v: boolean }
-- "afloat": whole. "sunk": broken. "found": shown after the end, never sunk.
export type Style = "afloat" | "sunk" | "found"

export type Board = {
	frame: TextButton,
	ship: (i: number, ship: Ship, style: Style) -> Frame,
	mark: (cell: number, hit: boolean, sunk: boolean) -> Frame,
	smoke: (cell: number, puff: boolean) -> (),
	prune: (ships: { [number]: boolean }, cells: { [number]: boolean }) -> (), -- removes the rest
	last: (cell: number?) -> (), -- rings the latest shot
	block: (cells: { [number]: boolean }) -> (), -- squares a ship may not use
	drop: (cell: number) -> (), -- the marker falling on to a square
	splash: (cell: number, hit: boolean) -> (),
	target: (cell: number?, sure: boolean?) -> (),
	edge: (strong: boolean) -> (),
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

-- `mine`: the local player's sea, so its ships are blue and shots on it coral.
function Board.new(parent: Instance, mine: boolean): Board
	local side: Theme.Token = if mine then "you" else "opp"
	local shooter: Theme.Token = if mine then "opp" else "you"

	local frame = Kit.new("TextButton", {
		Name = if mine then "MySea" else "TheirSea",
		Corner = 12,
		Theme = { BackgroundColor3 = "well" },
		Parent = parent,
	})
	local edge = Kit.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 2,
		Theme = { Color = side },
		Parent = frame,
	})
	Art.sea(frame)
	for i = 1, SIZE - 1 do
		for _, across in { true, false } do
			Kit.new("Frame", {
				Position = if across then UDim2.new(0, 0, i / SIZE, 0) else UDim2.new(i / SIZE, 0, 0, 0),
				Size = if across then UDim2.new(1, 0, 0, 1) else UDim2.new(0, 1, 1, 0),
				BackgroundColor3 = Color3.fromRGB(205, 235, 255),
				BackgroundTransparency = 0.7,
				ZIndex = 0,
				Parent = frame,
			})
		end
	end

	local ships: { [number]: Frame } = {}
	local marks: { [number]: Frame } = {}
	local blocked: { [number]: Frame } = {}
	local reticle: Frame? = nil
	local reticleBox: Frame? = nil
	local latest: Frame? = nil
	local board = { frame = frame } :: Board

	local function place(object: GuiObject, cell: number)
		local x, y = Board.at(cell)
		object.Position = UDim2.fromScale((x + 0.5) / SIZE, (y + 0.5) / SIZE)
	end

	function board.ship(i: number, ship: Ship, style: Style): Frame
		local length = Rules.FLEET[i]
		local x, y = Board.at(ship.c)
		local w, h = if ship.v then 1 else length, if ship.v then length else 1
		local hull = ships[i]
		if not hull then
			hull = Kit.new("Frame", {
				Name = "Ship" .. i,
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 2,
				Corner = 8,
				Parent = frame,
			}) :: Frame
			ships[i] = hull
		end
		hull.BackgroundTransparency = 1
		hull.Position = UDim2.fromScale((x + w / 2) / SIZE, (y + h / 2) / SIZE)
		hull.Size = UDim2.fromScale(w / SIZE, h / SIZE)
		Art.boat(hull, i, length, mine, style, ship.v)
		return hull
	end

	local function markAt(cell: number, kind: string, art: string?): (Frame, GuiObject?)
		local name = kind .. cell
		local old = marks[cell]
		if old and old.Name == name then
			return old, old:FindFirstChild("Art") :: GuiObject?
		elseif old then
			old:Destroy()
		end
		local made = square(cell, 1, frame, 3)
		made.Name = name
		marks[cell] = made
		return made, if art then Art.mark(made, art) else nil
	end

	-- A sunk ship's squares need no burst: the broken boat says it.
	function board.mark(cell: number, hit: boolean, sunk: boolean): Frame
		local kind = if sunk then "Sunk" elseif hit then "Hit" else "Miss"
		return (markAt(cell, kind, if sunk then nil else kind))
	end

	-- It swells once and settles; nothing keeps moving.
	function board.smoke(cell: number, puff: boolean)
		local old = marks[cell]
		local new = not old or old.Name ~= "Smoke" .. cell
		local _, art = markAt(cell, "Smoke", "Smoke")
		if new and puff and art and not Motion.reduced() then
			art.Size = UDim2.fromScale(0.2, 0.2)
			Motion.to(
				art,
				0.45,
				{ Size = UDim2.fromScale(1, 1) },
				Enum.EasingStyle.Back,
				Enum.EasingDirection.Out
			)
		end
	end

	function board.prune(keep: { [number]: boolean }, cells: { [number]: boolean })
		for i, hull in ships do
			if not keep[i] then
				hull:Destroy()
				ships[i] = nil
			end
		end
		for cell, mark in marks do
			if not cells[cell] then
				mark:Destroy()
				marks[cell] = nil
			end
		end
	end

	function board.block(cells: { [number]: boolean })
		for cell, shade in blocked do
			shade.Visible = cells[cell] == true
		end
		for cell in cells do
			if blocked[cell] then
				continue
			end
			local shade = square(cell, 1, frame, 1)
			shade.Name = "Blocked" .. cell
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -4, 1, -4),
				BackgroundColor3 = Color3.fromRGB(5, 24, 46),
				BackgroundTransparency = 0.58,
				Corner = 6,
				Parent = shade,
			})
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.34, 0.06),
				Rotation = -45,
				BackgroundColor3 = Color3.fromRGB(205, 232, 250),
				BackgroundTransparency = 0.4,
				Corner = 1,
				Parent = shade,
			})
			blocked[cell] = shade
		end
	end

	function board.last(cell: number?)
		if not latest then
			if not cell then
				return
			end
			local made = square(1, 1, frame, 4)
			made.Name = "Last"
			local box = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -3, 1, -3),
				BackgroundTransparency = 1,
				Corner = 6,
				Parent = made,
			})
			Kit.new("UIStroke", { Thickness = 2.5, Theme = { Color = "accent" }, Parent = box })
			latest = made
		end
		local made = latest :: Frame
		made.Visible = cell ~= nil
		if cell then
			place(made, cell)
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
		if not cell then
			if reticle then
				reticle.Visible = false
				reticle.Name = "Aim"
			end
			return
		end
		if not reticle then
			local made = square(cell, 1, frame, 4)
			local box = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -6, 1, -6),
				Corner = 8,
				Theme = { BackgroundColor3 = shooter },
				Parent = made,
			}) :: Frame
			Kit.new("UIStroke", { Thickness = 2.5, Theme = { Color = shooter }, Parent = box })
			ring(made, shooter, 2, 0.24)
			reticle, reticleBox = made, box
		end
		local made = reticle :: Frame
		made.Name = "Target"
		made.Visible = true
		(reticleBox :: Frame).BackgroundTransparency = if sure then 0.55 else 1
		place(made, cell)
	end

	function board.edge(strong: boolean)
		edge.Thickness = if strong then 3 else 2
	end

	return board
end

return Board
