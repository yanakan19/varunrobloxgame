--!strict
-- The reference view: copy its shape for new games.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local mine = false
	local predicted: number? = nil -- a move already drawn, waiting for the server to confirm it
	local cells: { number } = table.clone(ctx.state.cells)
	local marks: { [number]: Frame } = {}

	local board = maid:add(Kit.group({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = ctx.parent,
	}, { Kit.square() }))
	local buttons: { TextButton } = {}

	local function token(seat: number): Theme.Token
		return if seat == ctx.seat then "you" else "opp"
	end

	-- Seat 1 is a cross, seat 2 a ring, so colour is never the only clue.
	local function draw(cell: number, seat: number, animate: boolean)
		local mark = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.5, 0.5),
			Parent = buttons[cell],
		})
		marks[cell] = mark
		if seat == 1 then
			for i, angle in { 45, -45 } do
				local bar = Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(if animate then 0 else 1.2, 0.2),
					Rotation = angle,
					Corner = 1,
					Theme = { BackgroundColor3 = token(seat) },
					Parent = mark,
				})
				if animate then
					Motion.to(bar, 0.2, { Size = UDim2.fromScale(1.2, 0.2) }, nil, nil, (i - 1) * 0.08)
				end
			end
		else
			local ring = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.82, 0.82),
				BackgroundTransparency = 1,
				Corner = 1,
				Parent = mark,
			})
			Kit.new("UIStroke", {
				Thickness = math.max(4, math.floor(board.AbsoluteSize.X * 0.032)),
				Theme = { Color = token(seat) },
				Parent = ring,
			})
			if animate then
				Motion.pop(ring, 0.3)
			end
		end
		if animate then
			Sound.play("place")
		end
	end

	local function place(cell: number, seat: number, animate: boolean)
		cells[cell] = seat
		draw(cell, seat, animate)
	end

	local function redraw(newCells: { number })
		for _, mark in marks do
			mark:Destroy()
		end
		marks = {}
		cells = table.clone(newCells)
		for cell, seat in cells do
			if seat ~= 0 then
				draw(cell, seat, false)
			end
		end
	end

	for cell = 1, 9 do
		local column, row = (cell - 1) % 3, (cell - 1) // 3
		local button = Kit.new("TextButton", {
			Name = "Cell" .. cell,
			Position = UDim2.new(column / 3, 4, row / 3, 4),
			Size = UDim2.new(1 / 3, -8, 1 / 3, -8),
			Corner = Theme.Corner.key,
			Theme = { BackgroundColor3 = "card" },
			Parent = board,
		})
		Kit.key(button)
		buttons[cell] = button
		button.Activated:Connect(function()
			if not mine or cells[cell] ~= 0 then
				return
			end
			mine = false
			predicted = cell
			place(cell, ctx.seat, true) -- shown at once; the server confirms
			ctx.act({ cell = cell })
		end)
	end
	redraw(ctx.state.cells)

	local function update(state: any, events: { Types.Event })
		for _, event in events do
			if event.kind == "resync" then
				predicted = nil
				redraw(state.cells)
			elseif event.kind == "place" then
				if predicted ~= event.cell then
					place(event.cell, event.seat :: number, true)
				end
				predicted = nil
				Motion.wait(0.2)
			elseif event.kind == "round" then
				if event.line then
					for _, cell in event.line do
						Theme.glide(
							buttons[cell],
							{ BackgroundColor3 = if event.seat == ctx.seat then "youSoft" else "oppSoft" }
						)
						Motion.pulse(buttons[cell])
						Motion.wait(0.08)
					end
				end
				Sound.play(if event.seat == ctx.seat then "good" else "bad")
				Motion.wait(0.9)
				if not event.last then
					for _, button in buttons do
						Theme.glide(button, { BackgroundColor3 = "card" })
					end
					redraw(state.cells)
				end
			end
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return View
