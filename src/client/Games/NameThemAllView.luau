--!strict
-- Name Them All: the category, what you have named so far, a box to type in and a
-- keyboard. Every answer is judged by whoever runs the rules; this screen holds no
-- list, and sees the other player's answers only as a count.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

local KEY_ROWS = { "qwertyuiop", "asdfghjkl", "+zxcvbnm-" } -- + is Enter, - is Delete
local LONGEST = 30
local HINT = "Type one. No spaces needed."

local function count(n: number): string
	return if n == 1 then "1 answer" else n .. " answers"
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local alive = true
	local mine = false
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local typed = ""
	local verdict: string? = nil -- what became of the last answer sent
	local tone: Theme.Token = "text"
	local flash = 0

	local root = maid:add(Kit.group({ Name = "NameThemAll", Parent = ctx.parent }))
	local title = Kit.text(state.category, 20, {
		Name = "Category",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		FontFace = Theme.Title,
		TextWrapped = true,
		Parent = root,
	})
	local tally = Kit.text("", 16, { Name = "Tally", FontFace = Theme.Title, Parent = root })
	local rival = Kit.text("", 13, {
		Name = "Rival",
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = not solo,
		Theme = { TextColor3 = "opp" },
		Parent = root,
	})

	local play = Kit.group({ Name = "Play", Parent = root })
	local list = Kit.new("ScrollingFrame", { Name = "Found", ScrollBarThickness = 3, Parent = play })
	local grid = Kit.new("UIGridLayout", { CellPadding = UDim2.fromOffset(6, 6), Parent = list })
	local box = Kit.new("Frame", {
		Name = "Box",
		Corner = 12,
		Theme = { BackgroundColor3 = "well" },
		Parent = play,
	})
	local entry = Kit.text(HINT, 16, {
		Name = "Entry",
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Title,
		Parent = box,
	})
	local keyboard = Kit.group({ Name = "Keyboard", Parent = play })

	local function paintEntry()
		if typed ~= "" then
			entry.Text = string.upper(typed)
			Theme.bind(entry, { TextColor3 = "text" })
		else
			entry.Text = verdict or HINT
			Theme.bind(entry, { TextColor3 = if verdict then tone else "quiet" })
		end
	end

	local function say(text: string?, colour: Theme.Token)
		flash += 1
		local mineNow = flash
		verdict, tone = text, colour
		paintEntry()
		task.delay(1.6, function()
			if alive and flash == mineNow then
				verdict = nil
				paintEntry()
			end
		end)
	end

	local function paintHead()
		tally.Text = count(#state.found)
		if not solo then
			rival.Text = "Them: " .. state.theirCount
		end
	end

	-- A chip for each answer, newest first. Only what is new gets built.
	local listed = 0
	local function paintList(animate: boolean)
		if #state.found < listed then
			for _, child in list:GetChildren() do
				if child:IsA("Frame") then
					child:Destroy()
				end
			end
			listed = 0
		end
		for i = listed + 1, #state.found do
			local item = Kit.new("Frame", {
				Name = "Answer" .. i,
				LayoutOrder = -i,
				Corner = 8,
				Theme = { BackgroundColor3 = "youSoft" },
				Parent = list,
			})
			Kit.text(state.found[i], 13, {
				Position = UDim2.fromOffset(6, 0),
				Size = UDim2.new(1, -12, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = item,
			})
			if animate then
				Motion.pop(item, 0.6, 0.2)
			end
		end
		listed = #state.found
		list.CanvasPosition = Vector2.zero
	end

	-- Input ------------------------------------------------------------------
	local function press(key: string)
		if not mine or state.done then
			return
		end
		if key == "+" then
			if typed ~= "" then
				local word = typed
				typed = ""
				paintEntry()
				ctx.act({ word = word })
			end
			return
		elseif key == "-" then
			typed = string.sub(typed, 1, -2)
		elseif #typed < LONGEST then
			typed ..= key
			Sound.play("tap")
		end
		paintEntry()
	end

	local keys: { [string]: TextButton } = {}
	for _, row in KEY_ROWS do
		for key in string.gmatch(row, ".") do
			local text = if key == "+" then "Enter" elseif key == "-" then "Del" else string.upper(key)
			local button = Kit.new("TextButton", {
				Name = "Key" .. (if key == "+" then "Enter" elseif key == "-" then "Delete" else text),
				Text = text,
				TextSize = if #text > 1 then 13 else 18,
				FontFace = Theme.Title,
				Corner = Theme.Corner.key,
				Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
				Parent = keyboard,
			})
			Kit.key(button)
			Motion.press(button)
			keys[key] = button
			maid:add(button.Activated:Connect(function()
				press(key)
			end))
		end
	end

	-- Space is swallowed too, so that it does not make the character jump.
	local typing = Keys.letters()
	for _, code in
		{ Enum.KeyCode.Backspace, Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter, Enum.KeyCode.Space }
	do
		table.insert(typing, code)
	end
	Keys.bind(maid, typing, function(code)
		if code == Enum.KeyCode.Backspace then
			press("-")
		elseif code == Enum.KeyCode.Space then
			return
		elseif #code.Name > 1 then
			press("+")
		else
			press(string.lower(code.Name))
		end
	end)

	-- End of the match and layout ---------------------------------------------
	local lists: Frame? = nil
	local columns: Frame? = nil
	local bottom: Frame? = nil
	local rows = 1

	local function layout()
		local width, height = ctx.parent.AbsoluteSize.X, ctx.parent.AbsoluteSize.Y
		if width < 1 or height < 1 then
			return
		end
		local tight = height < 330
		local wide = math.min(width, if height > 500 and width >= 640 then 640 else 540)
		local left = (width - wide) // 2
		local head = if tight then 24 else 32
		title.Position = UDim2.fromOffset(left, 0)
		title.Size = UDim2.fromOffset(wide, head)
		title.TextSize = if #state.category > 28 or tight then 16 else 20
		tally.Position = UDim2.fromOffset(left + 2, head)
		tally.Size = UDim2.fromOffset(wide // 2, 20)
		rival.Position = UDim2.fromOffset(left + wide // 2, head)
		rival.Size = UDim2.fromOffset(wide - wide // 2 - 2, 20)
		local top = head + 26

		if lists and columns and bottom then
			lists.Position = UDim2.fromOffset(left, top)
			lists.Size = UDim2.fromOffset(wide, height - top)
			local tall = math.min(height - top - 66, 26 + rows * 22)
			columns.Size = UDim2.new(1, 0, 0, tall)
			bottom.Position = UDim2.fromOffset(0, tall + 8)
			return
		end

		local keyHeight = if tight then 40 else math.clamp(math.floor(height * 0.095), 44, 58)
		local rowGap = if tight then 3 else 6
		local boxHeight = if tight then 34 else 44
		local keyboardHeight = keyHeight * 3 + rowGap * 2
		local keysTop = height - keyboardHeight
		local boxTop = keysTop - boxHeight - 8
		list.Position = UDim2.fromOffset(left, top)
		list.Size = UDim2.fromOffset(wide, math.max(0, boxTop - top - 8))
		local across = if wide >= 500 then 3 else 2
		grid.CellSize = UDim2.new(1 / across, -6, 0, 24)
		box.Position = UDim2.fromOffset(left, boxTop)
		box.Size = UDim2.fromOffset(wide, boxHeight)
		keyboard.Position = UDim2.fromOffset(left, keysTop)
		keyboard.Size = UDim2.fromOffset(wide, keyboardHeight)
		local unit = (wide - 4 * 9) / 10
		for i, row in KEY_ROWS do
			-- Enter and Delete share what the seven letters between them leave over.
			local side = (wide - unit * 7 - 4 * 8) / 2
			local rowWidth = if i == 3 then wide else unit * #row + 4 * (#row - 1)
			local x = (wide - rowWidth) / 2
			for key in string.gmatch(row, ".") do
				local keyWidth = if key == "+" or key == "-" then side else unit
				keys[key].Position = UDim2.fromOffset(math.round(x), (i - 1) * (keyHeight + rowGap))
				keys[key].Size = UDim2.fromOffset(math.floor(keyWidth), keyHeight)
				x += keyWidth + 4
			end
		end
	end

	-- Your answers beside theirs (alone, in two columns), then some left unsaid.
	local function finish()
		if lists or not state.done or not state.missed then
			return
		end
		play.Visible = false
		local panel = Kit.group({ Name = "Lists", Parent = root })
		local both = Kit.group({ Name = "Both", Parent = panel })

		local function column(x: number, share: number, heading: string, ink: Theme.Token, names: { string })
			Kit.text(heading, 16, {
				Position = UDim2.new(x, 4, 0, 0),
				Size = UDim2.new(share, -8, 0, 22),
				FontFace = Theme.Title,
				Theme = { TextColor3 = ink },
				Parent = both,
			})
			local scroll = Kit.new("ScrollingFrame", {
				Name = heading,
				Position = UDim2.new(x, 4, 0, 26),
				Size = UDim2.new(share, -8, 1, -26),
				ScrollBarThickness = 3,
				Parent = both,
			})
			local across = if share == 1 then 2 else 1
			Kit.new("UIGridLayout", {
				CellSize = UDim2.new(1 / across, -8, 0, 20),
				CellPadding = UDim2.fromOffset(8, 2),
				Parent = scroll,
			})
			for i, name in names do
				local line = Kit.group({ LayoutOrder = i, Parent = scroll })
				-- Long country names shrink a little before they are cut short.
				Kit.text(name, if #name > 20 then 13 else 15, {
					Size = UDim2.fromScale(1, 1),
					Parent = line,
				})
			end
			if #names == 0 then
				Kit.text("None this time", 15, {
					Position = scroll.Position,
					Size = UDim2.new(share, -8, 0, 20),
					Theme = { TextColor3 = "quiet" },
					Parent = both,
				})
			end
		end

		if state.theirs then
			column(0, 0.5, "You", "you", state.found)
			column(0.5, 0.5, "Them", "opp", state.theirs)
			rows = math.max(#state.found, #state.theirs, 1)
		else
			column(0, 1, "You", "you", state.found)
			rows = math.max(math.ceil(#state.found / 2), 1)
		end

		local under = Kit.group({ Name = "Bottom", Size = UDim2.new(1, 0, 0, 58), Parent = panel })
		Kit.text(if #state.missed == 0 then "Every one was named" else "Some you missed", 13, {
			Position = UDim2.fromOffset(4, 0),
			Theme = { TextColor3 = "quiet" },
			Parent = under,
		})
		Kit.text(table.concat(state.missed, ", "), 15, {
			Name = "Missed",
			Position = UDim2.fromOffset(4, 18),
			Size = UDim2.new(1, -8, 0, 40),
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = under,
		})
		lists, columns, bottom = panel, both, under
		Motion.pop(panel, 0.9)
		layout()
	end

	maid:add(ctx.parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	paintHead()
	paintEntry()
	paintList(false)
	finish()

	local function update(newState: any, events: { Types.Event })
		state = newState
		paintList(true)
		paintHead()
		for _, event in events do
			if event.kind == "resync" then
				typed = ""
				say(nil, "text")
			elseif event.kind == "found" then
				say("Yes: " .. event.word, "good")
				Sound.play("good")
				Motion.pulse(tally, 1, 1.08)
			elseif event.kind == "already" then
				say("Already named: " .. event.word, "quiet")
				Sound.play("bad")
				Motion.shake(box)
			elseif event.kind == "unknown" then
				say("Not on the list: " .. string.upper(event.word), "bad")
				Sound.play("bad")
				Motion.shake(box)
			end
		end
		finish()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
