--!strict
-- Five boxes. A see-through text box lies over them, so tapping opens the keyboard
-- and pasting works.
local Common = require(script.Parent.Common)
local Layout = require(script.Parent.Parent.Core.Layout)
local Router = require(script.Parent.Parent.Core.Router)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)

local LENGTH = 5

local JoinCode = {}

function JoinCode.open(app: any)
	Router.push("Join", "side", function(screen)
		local column, scroll = Common.page(screen.frame, 512, 24, 8)
		Common.titleBar(column, "Join with Code", screen.close, 1)
		Common.centreColumn(column, scroll, screen.maid)
		local card = Common.panel(column, 24, 2)

		local words = Kit.group({ Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 1, Parent = card })
		Common.centered("Got a code?", 20, nil, { FontFace = Theme.Title, Parent = words })
		Common.centered(`Type the {LENGTH}-character code your friend sent`, 14, "quiet", {
			Position = UDim2.fromOffset(0, 30),
			Parent = words,
		})

		local area = Kit.group({ Size = UDim2.new(1, 0, 0, 72), LayoutOrder = 2, Parent = card })
		local row = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Parent = area,
		})
		local boxes: { TextLabel } = {}
		local faces: { Frame } = {}
		local strokes: { UIStroke } = {}
		for i = 1, LENGTH do
			faces[i] = Kit.new("Frame", {
				Corner = Theme.Corner.button,
				Theme = { BackgroundColor3 = "well" },
				Parent = row,
			})
			strokes[i] = Kit.outline(faces[i])
			boxes[i] = Kit.text("", 40, {
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.None,
				Parent = faces[i],
			})
		end
		screen.maid:add(Layout.watch(function()
			local roomy = Layout.wide()
			local width, gap = if roomy then 64 else 52, if roomy then 12 else 8
			row.Size = UDim2.fromOffset(LENGTH * width + (LENGTH - 1) * gap, 72)
			for i, face in faces do
				face.Position = UDim2.fromOffset((i - 1) * (width + gap), 0)
				face.Size = UDim2.fromOffset(width, 72)
			end
		end))
		local input = Kit.new("TextBox", {
			Name = "CodeInput",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			TextTransparency = 1,
			TextSize = 14,
			Parent = row,
		})
		local note = Common.centered(" ", 16, "quiet", { LayoutOrder = 4, Parent = card })

		local busy = false
		local shown = ""
		local function draw(code: string)
			for i, box in boxes do
				local char = string.sub(code, i, i)
				if char ~= "" and string.sub(shown, i, i) ~= char then
					Motion.pop(box, 0.6, 0.18)
				end
				box.Text = char
				Theme.bind(strokes[i], { Color = if i == #code + 1 then "accent" else "edge" })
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

		local function submit()
			if #input.Text == LENGTH and not busy then
				join(input.Text)
			elseif not busy then
				input:CaptureFocus()
			end
		end
		screen.primary = submit
		Common.button("Join", "main", submit, { Name = "Join", LayoutOrder = 3, Parent = card })

		screen.maid:add(input:GetPropertyChangedSignal("Text"):Connect(function()
			-- A paste may carry spaces or other marks.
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
		draw("")
		task.delay(0.3, function()
			if screen.alive then
				input:CaptureFocus()
			end
		end)
	end)
end

return JoinCode
