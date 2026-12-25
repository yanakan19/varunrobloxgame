--!strict
-- Anagrams: six letter tiles that glide up into the answer row and back. A word is
-- checked here the moment it is entered, so it lands without waiting for the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local WordHuntView = require(script.Parent.WordHuntView)
local Types = require(ReplicatedStorage.Shared.Types)
local Dictionary = require(ReplicatedStorage.Shared.Words.Dictionary)
local Rules = require(ReplicatedStorage.Shared.Games.Anagrams.Rules)

local View = {}

local COUNT = 6
local GAP = 8
local HEAD = 24
local CHIP = 32
local BUTTON = 52
local GLIDE = 0.14

local function count(n: number): string
	return if n == 1 then "1 word" else n .. " words"
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local alive = true
	local mine = false
	local state: any = ctx.state
	local letters: string = state.letters
	local solo: boolean = state.solo == true
	local found: { string } = table.clone(state.found)
	local points = 0

	local home: { number } = { 1, 2, 3, 4, 5, 6 } -- the rack slot each tile belongs to
	local answer: { number } = {} -- tiles in the answer row, in order
	local flashing = false -- the answer row is still showing its verdict
	local flash = 0 -- bumps to cancel a delayed clear
	local random = Random.new()

	local root = maid:add(Kit.group({ Name = "Anagrams", Parent = ctx.parent }))
	local play = Kit.group({ Name = "Play", Parent = root })
	local tally = Kit.text("", 16, { Name = "Tally", FontFace = Theme.Bold, Parent = play })
	local side = Kit.text("", if solo then 16 else 13, {
		Name = if solo then "Points" else "Rival",
		TextXAlignment = Enum.TextXAlignment.Right,
		FontFace = if solo then Theme.Bold else Theme.Medium,
		Theme = { TextColor3 = if solo then "you" else "opp" },
		Parent = play,
	})
	local list = Kit.new("ScrollingFrame", { Name = "Found", ScrollBarThickness = 3, Parent = play })
	Kit.new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -5, 0, 24),
		CellPadding = UDim2.fromOffset(6, 6),
		Parent = list,
	})
	local hint = Kit.text("Words you find appear here", 13, {
		Name = "Hint",
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = play,
	})
	local chip = Kit.new("Frame", {
		Name = "Verdict",
		AnchorPoint = Vector2.new(0.5, 0),
		Corner = 1,
		Visible = false,
		Theme = { BackgroundColor3 = "well" },
		Parent = play,
	})
	local verdict = Kit.text("", 17, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Bold,
		Parent = chip,
	})

	local answerSlots: { Frame } = {}
	local rackSlots: { Frame } = {}
	for i = 1, COUNT do
		answerSlots[i] = Kit.new("Frame", {
			Name = "Answer" .. i,
			Corner = 12,
			Theme = { BackgroundColor3 = "well" },
			Parent = play,
		})
		rackSlots[i] = Kit.new("Frame", {
			Name = "Rack" .. i,
			Corner = 12,
			BackgroundTransparency = 1,
			Parent = play,
		})
		Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "line" }, Parent = rackSlots[i] })
	end

	local tiles: { TextButton } = {}
	local strokes: { UIStroke } = {}
	for i = 1, COUNT do
		tiles[i] = Kit.new("TextButton", {
			Name = "Tile" .. i,
			Text = string.upper(string.sub(letters, i, i)),
			FontFace = Theme.Bold,
			Corner = 12,
			ZIndex = 3,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = play,
		})
		strokes[i] = Kit.new("UIStroke", {
			Thickness = 2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Theme = { Color = "quiet" },
			Parent = tiles[i],
		})
		Motion.press(tiles[i])
	end

	-- Tiles ------------------------------------------------------------------
	local function place(tile: number, animate: boolean)
		local at = table.find(answer, tile)
		local slot = if at then answerSlots[at] else rackSlots[home[tile]]
		if animate then
			Motion.to(tiles[tile], GLIDE, { Position = slot.Position }, Enum.EasingStyle.Quad)
		else
			tiles[tile].Position = slot.Position
		end
	end

	local function paint(tile: number, tone: Theme.Token?)
		local up = table.find(answer, tile) ~= nil
		local fill: Theme.Token = tone or if up then "youSoft" else "card"
		Theme.bind(tiles[tile], { BackgroundColor3 = fill, TextColor3 = if tone then "onColor" else "text" })
		Theme.bind(strokes[tile], { Color = tone or if up then "you" else "quiet" })
	end

	local function arrange(animate: boolean)
		for tile = 1, COUNT do
			place(tile, animate)
			paint(tile)
		end
	end

	local function empty()
		flashing = false
		table.clear(answer)
		arrange(true)
	end

	-- Anything pressed while a verdict is showing sends those letters home first.
	local function settle()
		if flashing then
			empty()
		end
	end

	local function say(text: string, tone: Theme.Token?)
		flash += 1
		local mineNow = flash
		verdict.Text = text
		chip.Visible = true
		Theme.bind(chip, { BackgroundColor3 = tone or "well" })
		Theme.bind(verdict, { TextColor3 = if tone then "onColor" else "quiet" })
		Motion.pop(chip, 0.85, 0.15)
		task.delay(1.1, function()
			if alive and flash == mineNow then
				chip.Visible = false
			end
		end)
	end

	-- Score and list ---------------------------------------------------------
	local function paintHead()
		if solo then
			tally.Text = count(#found)
			side.Text = points .. " points"
		else
			tally.Text = `{count(#found)} · {points}`
			side.Text = "Them: " .. count(state.theirCount)
		end
	end

	local listed: { [string]: boolean } = {}
	local function chipFor(word: string, order: number, animate: boolean)
		listed[word] = true
		local item = Kit.new("Frame", {
			Name = word,
			LayoutOrder = -order, -- newest first
			Corner = 8,
			Theme = { BackgroundColor3 = "well" },
			Parent = list,
		})
		Kit.text(string.upper(word), 13, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = item,
		})
		hint.Visible = false
		if animate then
			Motion.pop(item, 0.6, 0.2)
		end
	end

	local function adopt()
		found = table.clone(state.found)
		points = 0
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		table.clear(listed)
		hint.Visible = #found == 0
		for i, word in found do
			points += Rules.points(word)
			chipFor(word, i, false)
		end
		paintHead()
	end

	-- Input ------------------------------------------------------------------
	local function canPlay(): boolean
		return mine and not state.done
	end

	local function toggle(tile: number)
		if not canPlay() then
			return
		end
		local at = table.find(answer, tile)
		if flashing then
			empty()
			if at then
				return -- it was on its way home anyway
			end
		end
		if at then
			table.remove(answer, at)
		else
			table.insert(answer, tile)
		end
		Sound.play("tap")
		arrange(true)
	end

	-- A typed letter takes the leftmost tile in the rack that carries it.
	local function typeLetter(letter: string)
		if not canPlay() then
			return
		end
		settle()
		local pick: number? = nil
		for tile = 1, COUNT do
			if
				string.sub(letters, tile, tile) == letter
				and not table.find(answer, tile)
				and (not pick or home[tile] < home[pick])
			then
				pick = tile
			end
		end
		if pick then
			toggle(pick)
		end
	end

	local function backspace()
		if canPlay() then
			settle()
			local last = answer[#answer]
			if last then
				toggle(last)
			end
		end
	end

	local function clear()
		if canPlay() then
			settle()
			empty()
		end
	end

	local function shuffle()
		if not canPlay() then
			return
		end
		settle()
		local before = table.concat(home)
		repeat
			for i = COUNT, 2, -1 do
				local j = random:NextInteger(1, i)
				home[i], home[j] = home[j], home[i]
			end
		until table.concat(home) ~= before
		Sound.play("tap")
		arrange(true)
	end

	local function enter()
		if not canPlay() or flashing or #answer == 0 then
			return
		end
		local parts = {}
		for i, tile in answer do
			parts[i] = string.sub(letters, tile, tile)
		end
		local word = table.concat(parts)
		if #word < 3 then
			say("3 letters or more")
			Sound.play("bad")
			Motion.shake(chip)
			return
		end
		local tone: Theme.Token
		if table.find(found, word) then
			tone = "near"
			say("Already found", tone)
		elseif Dictionary.has(word) then
			tone = "good"
			local worth = Rules.points(word)
			table.insert(found, word)
			points += worth
			say(`{string.upper(word)}  +{worth}`, tone)
			chipFor(word, #found, true)
			paintHead()
			Motion.pulse(if solo then side else tally, 1, 1.08)
			ctx.act({ word = word })
		else
			tone = "bad"
			say("Not a word", tone)
		end
		Sound.play(if tone == "good" then "good" else "bad")
		if tone ~= "good" then
			Motion.shake(chip)
		end
		for _, tile in answer do
			paint(tile, tone)
		end
		flashing = true
		local mineNow = flash
		task.delay(0.3, function()
			if alive and flashing and flash == mineNow then
				empty()
			end
		end)
	end

	for i, tile in tiles do
		tile.Activated:Connect(function()
			toggle(i)
		end)
	end

	local function button(name: string, kind: "primary" | "soft", onClick: () -> ()): TextButton
		return Kit.button(name, kind, onClick, { Name = name, Parent = play })
	end
	local shuffleButton = button("Shuffle", "soft", shuffle)
	local clearButton = button("Clear", "soft", clear)
	local enterButton = button("Enter", "primary", enter)

	local typing = Keys.letters()
	for _, code in
		{ Enum.KeyCode.Backspace, Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter, Enum.KeyCode.Space }
	do
		table.insert(typing, code)
	end
	Keys.bind(maid, typing, function(code)
		if code == Enum.KeyCode.Backspace then
			backspace()
		elseif code == Enum.KeyCode.Space then
			shuffle()
		elseif #code.Name > 1 then
			enter()
		else
			typeLetter(string.lower(code.Name))
		end
	end)

	-- End of the match and layout ---------------------------------------------
	local fit: ((number) -> ())? = nil

	local function layout()
		local width, height = ctx.parent.AbsoluteSize.X, ctx.parent.AbsoluteSize.Y
		if width < 1 or height < 1 then
			return
		end
		if fit then
			fit(height)
			return
		end
		local tile = math.min(64, (math.min(width, 480) - GAP * (COUNT - 1)) // COUNT)
		local wide = tile * COUNT + GAP * (COUNT - 1)
		local left = (width - wide) // 2
		-- Everything but the list of words has a set height.
		local fixed = HEAD + 8 + 8 + CHIP + 8 + tile + 12 + tile + 14 + BUTTON
		local room = math.clamp(height - fixed, 54, 210)
		local y = math.max(0, (height - fixed - room) // 2)

		tally.Position = UDim2.fromOffset(left + 2, y)
		tally.Size = UDim2.fromOffset(wide // 2, HEAD)
		side.Position = UDim2.fromOffset(left + wide // 2, y)
		side.Size = UDim2.fromOffset(wide - wide // 2 - 2, HEAD)
		y += HEAD + 8
		list.Position = UDim2.fromOffset(left, y)
		list.Size = UDim2.fromOffset(wide, room)
		hint.Position = UDim2.fromOffset(left, y + room // 2 - 10)
		hint.Size = UDim2.fromOffset(wide, 20)
		y += room + 8
		chip.Position = UDim2.fromOffset(width // 2, y)
		chip.Size = UDim2.fromOffset(math.min(220, width), CHIP)
		y += CHIP + 8
		for i = 1, COUNT do
			local x = left + (i - 1) * (tile + GAP)
			answerSlots[i].Position = UDim2.fromOffset(x, y)
			answerSlots[i].Size = UDim2.fromOffset(tile, tile)
			rackSlots[i].Position = UDim2.fromOffset(x, y + tile + 12)
			rackSlots[i].Size = UDim2.fromOffset(tile, tile)
			tiles[i].Size = UDim2.fromOffset(tile, tile)
			tiles[i].TextSize = math.floor(tile * 0.55)
		end
		y += tile * 2 + 12 + 14
		local third = (wide - 16) / 3.4
		local x = left
		for i, item in { shuffleButton, clearButton, enterButton } do
			local each = math.floor(third * (if i == 3 then 1.4 else 1))
			item.Position = UDim2.fromOffset(x, y)
			item.Size = UDim2.fromOffset(if i == 3 then left + wide - x else each, BUTTON)
			x += each + 8
		end
		for i = 1, COUNT do
			place(i, false)
		end
	end

	local function finish()
		if fit or not state.done or not state.missed then
			return
		end
		play.Visible = false
		local _, fitted = WordHuntView.endLists(root, Rules.points, found, state.theirs, state.missed)
		fit = fitted
		layout()
	end

	maid:add(ctx.parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	arrange(false)
	adopt()
	finish()

	local function update(newState: any, events: { Types.Event })
		state = newState
		for _, event in events do
			if event.kind == "resync" then
				empty()
				adopt()
			end
		end
		-- Words show the moment they are entered, so ours may be ahead of the
		-- server's for a while. At the end only the server's list counts.
		if state.done or #state.found > #found then
			adopt()
		end
		paintHead()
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
