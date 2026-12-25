--!strict
-- Five boxes. A see-through text box lies over them, so tapping opens the keyboard.
local Common = require(script.Parent.Common)
local Router = require(script.Parent.Parent.Core.Router)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)

local LENGTH = 5

local JoinCode = {}

function JoinCode.open(app: any)
	Router.push("Join", "side", function(screen)
		local column = Common.page(screen.frame, 420, 14)
		Common.header(column, "Join with code", screen.close, 1)
		Common.centered("Type the five characters your friend sees.", 16, "quiet", {
			LayoutOrder = 2,
			Parent = column,
		})

		local area = Kit.group({ Size = UDim2.new(1, 0, 0, 72), LayoutOrder = 3, Parent = column })
		local row = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(LENGTH * 56 + (LENGTH - 1) * 10, 72),
			Parent = area,
		})
		local boxes: { TextLabel } = {}
		local strokes: { UIStroke } = {}
		for i = 1, LENGTH do
			local box = Kit.new("Frame", {
				Position = UDim2.fromOffset((i - 1) * 66, 0),
				Size = UDim2.fromOffset(56, 72),
				Corner = 14,
				Theme = { BackgroundColor3 = "card" },
				Parent = row,
			})
			strokes[i] = Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "line" }, Parent = box })
			boxes[i] = Kit.text("", 44, {
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.None,
				Parent = box,
			})
		end
		local input = Kit.new("TextBox", {
			Name = "CodeInput",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			TextTransparency = 1,
			TextSize = 14,
			Parent = row,
		})
		local note = Common.centered(" ", 16, "quiet", { LayoutOrder = 4, Parent = column })

		local busy = false
		local shown = ""
		local function draw(code: string)
			for i, box in boxes do
				local char = string.sub(code, i, i)
				if char ~= "" and string.sub(shown, i, i) ~= char then
					Motion.pop(box, 0.6, 0.18)
				end
				box.Text = char
				Theme.bind(strokes[i], { Color = if i == #code + 1 then "you" else "line" })
			end
			shown = code
		end

		local function join(code: string)
			busy = true
			note.Text = "Joining..."
			Theme.bind(note, { TextColor3 = "quiet" })
			task.spawn(function()
				local err = app.joinCode(code)
				if not screen.alive then
					return
				end
				busy = false
				if err then
					note.Text = err
					Theme.bind(note, { TextColor3 = "opp" })
					Motion.shake(row)
					Sound.play("bad")
					input.Text = ""
					input:CaptureFocus()
				else
					screen.close()
				end
			end)
		end

		screen.maid:add(input:GetPropertyChangedSignal("Text"):Connect(function()
			local code = string.sub(string.gsub(string.upper(input.Text), "[^%w]", ""), 1, LENGTH)
			if code ~= input.Text then
				input.Text = code -- fires again with the clean text
				return
			end
			if code == shown then
				return
			end
			draw(code)
			if #code > 0 then
				note.Text = " "
			end
			if #code == LENGTH and not busy then
				join(code)
			end
		end))
		screen.primary = function()
			if #input.Text == LENGTH and not busy then
				join(input.Text)
			end
		end
		draw("")
		task.delay(0.3, function()
			if screen.alive then
				input:CaptureFocus()
			end
		end)
	end)
end

return JoinCode
