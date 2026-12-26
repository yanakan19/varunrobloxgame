--!strict
-- Air Hockey from above, your end always at the bottom. Your mallet follows your
-- finger at once; the puck is worked out here from the server's last settled one
-- and eased over when the server knows better.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.AirHockey.Physics)
local Predict = require(ReplicatedStorage.Shared.Games.AirHockey.Predict)
local Types = require(ReplicatedStorage.Shared.Types)

local WIDTH, LENGTH = Physics.WIDTH, Physics.LENGTH
local RAIL = 10 -- pixels
local LIFT = 0.09 -- a finger's mallet sits this far above it, so it can be seen
local EASE = 0.09 -- seconds for a correction to mostly fade
local SNAP = 0.4 -- a correction this big is a serve, not a slip

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local them = 3 - seat
	local predict = Predict.new(seat, ctx.state)
	local score: { number } = table.clone(ctx.state.score)
	local over: boolean = ctx.state.done == true
	local enabled = false

	local own = predict.keys[seat]
	local x, y = own[#own].x, own[#own].y -- where our mallet is
	local tx, ty = x, y -- and where the finger wants it
	local sentX, sentY, sentAt = x, y, -math.huge
	local holding: InputObject? = nil
	local offX, offY = 0, 0 -- what is left of the last correction
	local theirX, theirY: number? = 0, nil
	local lastHits = predict.base.hits
	local noteUntil = 0

	local pictures = Pictures.has("play-airhockey")

	local root = maid:add(Kit.group({ Name = "AirHockey", Parent = ctx.parent }))
	local board = Kit.new("Frame", {
		Name = "Table",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "card" },
		Parent = root,
	}) :: Frame

	-- World to the screen: seat 1 sees y = 0 at the bottom, seat 2 is turned round.
	local function show(wx: number, wy: number): UDim2
		if seat == 1 then
			return UDim2.fromScale(wx / WIDTH, 1 - wy / LENGTH)
		end
		return UDim2.fromScale(1 - wx / WIDTH, wy / LENGTH)
	end

	local function dot(name: string, radius: number, token: Theme.Token, parent: Instance, z: number): Frame
		local frame = Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromScale(radius * 2 / WIDTH, radius * 2 / LENGTH),
			BorderSizePixel = 0,
			ZIndex = z,
			Theme = { BackgroundColor3 = token },
			Parent = parent,
		}) :: Frame
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = frame })
		return frame
	end

	local function bar(name: string, position: UDim2, size: UDim2, token: Theme.Token, z: number): Frame
		return Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = size,
			BorderSizePixel = 0,
			ZIndex = z,
			Theme = { BackgroundColor3 = token },
			Parent = board,
		}) :: Frame
	end

	local function mallet(name: string, mine: boolean): GuiObject
		if pictures then
			local art = Pictures.new(if mine then "airMalletYou" else "airMalletOpp", {
				Name = name,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromScale(Physics.MALLET * 2 / WIDTH, Physics.MALLET * 2 / LENGTH),
				ZIndex = 4,
				Parent = board,
			})
			return art
		end
		local token: Theme.Token = if mine then "you" else "opp"
		local body = dot(name, Physics.MALLET, token, board, 4)
		Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "edge" }, Parent = body })
		-- a round knob for you, a square one for them
		local knob = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(if mine then 0.46 else 0.4, if mine then 0.46 else 0.4),
			BorderSizePixel = 0,
			ZIndex = 4,
			Theme = { BackgroundColor3 = "onColor" },
			Parent = body,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(if mine then 1 else 0.15, 0), Parent = knob })
		return body
	end

	if pictures then
		board.BackgroundTransparency = 1
		Pictures.new("airTable", { ZIndex = 1, Parent = board })
	else
		Kit.new("UICorner", { CornerRadius = UDim.new(0, 18), Parent = board })
		Kit.new("UIStroke", { Thickness = RAIL, Theme = { Color = "line" }, Parent = board })
		bar("Middle", UDim2.fromScale(0.5, 0.5), UDim2.new(1, 0, 0, 3), "line", 1)
		local ring = dot("Circle", 0.17, "card", board, 2)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "line" }, Parent = ring })
		local mouth = Physics.GOAL / WIDTH
		bar("GoalYou", UDim2.new(0.5, 0, 1, RAIL / 2), UDim2.new(mouth, 0, 0, RAIL), "you", 2)
		bar("GoalOpp", UDim2.new(0.5, 0, 0, -RAIL / 2), UDim2.new(mouth, 0, 0, RAIL), "opp", 2)
	end

	local mine = mallet("Mine", true)
	local other = mallet("Theirs", false)
	local puck: GuiObject
	if pictures then
		puck = Pictures.new("airPuck", {
			Name = "Puck",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromScale(Physics.PUCK * 2 / WIDTH, Physics.PUCK * 2 / LENGTH),
			ZIndex = 5,
			Parent = board,
		})
	else
		local body = dot("Puck", Physics.PUCK, "ink", board, 5)
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "accent" }, Parent = body })
		puck = body
	end

	local note = Kit.text("", Theme.Size.Title, {
		Name = "Note",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, 40),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Title,
		ZIndex = 6,
		Visible = false,
		Parent = board,
	})
	Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "card" }, Parent = note })

	local zone = Kit.new("TextButton", {
		Name = "Zone",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 7,
		Parent = root,
	}) :: TextButton

	local function fit()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local room = math.min((size.X - RAIL * 2) / WIDTH, (size.Y - RAIL * 2) / LENGTH)
		board.Size = UDim2.fromOffset(math.floor(room * WIDTH), math.floor(room * LENGTH))
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	fit()

	local function aim(input: InputObject)
		local corner, size = board.AbsolutePosition, board.AbsoluteSize
		if size.X < 1 then
			return
		end
		local u = (input.Position.X - corner.X) / size.X
		local v = (input.Position.Y - corner.Y) / size.Y
		if input.UserInputType == Enum.UserInputType.Touch then
			v -= LIFT / LENGTH
		end
		local wx, wy = u * WIDTH, (1 - v) * LENGTH
		if seat == 2 then
			wx, wy = WIDTH - wx, LENGTH - wy
		end
		tx, ty = Physics.clamp(seat, wx, wy)
	end

	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			holding = input
			aim(input)
		end
	end))
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		local held = holding
		if
			held
			and (
				input == held
				or (
					held.UserInputType == Enum.UserInputType.MouseButton1
					and input.UserInputType == Enum.UserInputType.MouseMovement
				)
			)
		then
			aim(input)
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		local held = holding
		if held and (input == held or input.UserInputType == held.UserInputType) then
			holding = nil
		end
	end))

	local function say(text: string, token: Theme.Token)
		note.Text = text
		note.Visible = true
		Theme.bind(note, { TextColor3 = token })
		noteUntil = os.clock() + 1.2
		Motion.pop(note, 0.6, 0.2)
	end

	local function place(object: GuiObject, position: UDim2)
		if object.Position ~= position then
			object.Position = position
		end
	end

	local function frame(delta: number)
		local now = ctx.now()
		if note.Visible and os.clock() > noteUntil then
			note.Visible = false
		end
		local live: Physics.Key? = nil
		if now >= 0 and not over then
			local step = Physics.MALLET_SPEED * delta
			local dx, dy = tx - x, ty - y
			local far = math.sqrt(dx * dx + dy * dy)
			if far > step then
				x, y = x + dx * step / far, y + dy * step / far
			else
				x, y = tx, ty
			end
			local moved = math.abs(x - sentX) + math.abs(y - sentY) > 0.002
			if enabled and moved and now - sentAt >= Physics.SEND then
				sentX, sentY, sentAt = x, y, now
				predict:sent(now, x, y)
				ctx.act({ x = x, y = y, t = now })
			end
			if moved then
				live = { t = now, x = x, y = y }
			end
		end

		local head = predict:head(math.max(now, 0), live)
		local fade = math.exp(-delta / EASE)
		offX, offY = offX * fade, offY * fade
		place(puck, show(head.x + offX, head.y + offY))
		puck.Visible = head.goalAt < 0 or head.n - head.goalAt < Physics.COUNT / 4
		if head.hits > lastHits then
			Sound.play("place")
		end
		lastHits = head.hits

		local ox, oy = Physics.mallet(predict.keys[them], math.max(now, 0))
		if theirY == nil or Motion.reduced() then
			theirX, theirY = ox, oy
		else
			local u = math.min(1, delta * 20)
			theirX += (ox - theirX) * u
			theirY += (oy - (theirY :: number)) * u
		end
		place(other, show(theirX, theirY :: number))
		place(mine, show(x, y))
	end
	frame(0)
	maid:add(RunService.Heartbeat:Connect(frame))

	local function adopt(state: any)
		local t = math.max(ctx.now(), 0)
		local before = predict:head(t)
		predict:adopt(state)
		local after = predict:head(t)
		offX += before.x - after.x
		offY += before.y - after.y
		if offX * offX + offY * offY > SNAP * SNAP then
			offX, offY = 0, 0
		end
		over = state.done == true
		if state.score[seat] > score[seat] then
			say("Goal!", "you")
			Sound.play("good")
		elseif state.score[them] > score[them] then
			say("Their goal", "opp")
			Sound.play("bad")
		end
		score = table.clone(state.score)
	end

	return {
		update = function(state: any, events: { Types.Event })
			for _, event in events do
				if event.kind == "resync" then
					offX, offY = 0, 0
				end
			end
			adopt(state)
		end,
		setTurn = function(value: boolean)
			enabled = value
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return View
