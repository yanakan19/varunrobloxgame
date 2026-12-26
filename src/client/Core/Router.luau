--!strict
-- Full-screen layers and bottom sheets above the tabs, and what Escape and Enter do.
local Layout = require(script.Parent.Layout)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)

export type Screen = {
	name: string,
	frame: GuiObject, -- what to build into
	maid: Maid.Maid,
	alive: boolean,
	back: (() -> ())?, -- Escape; closes the screen when unset
	primary: (() -> ())?, -- Enter
	close: () -> (),
}

export type Transition = "side" | "up" | "none"

local Router = {}

local screens: { Screen } = {}
local arrived: { [Screen]: boolean } = {} -- slid in all the way
local sheet: Screen? = nil
local shell: GuiObject
local screenLayer: Frame
local sheetLayer: Frame
local kept = 0 -- pixels at the top that sheets stay out of
local replace: (() -> ())? = nil -- the open sheet's

function Router.start(root: Frame, tabs: GuiObject)
	shell = tabs
	screenLayer = Kit.group({ Name = "Screens", ZIndex = 10, Parent = root })
	sheetLayer = Kit.group({ Name = "Sheets", ZIndex = 20, Parent = root })
end

-- An opaque layer that swallows taps meant for whatever is under it.
local function blocker(props: Kit.Props): TextButton
	props.Selectable = false
	return Kit.new("TextButton", props)
end

-- Only what can be seen renders: nothing under a screen that has slid in, so not
-- even its edge shows on displays with uneven pixels.
local function settle()
	shell.Visible = #screens == 0
	local covered = false
	for i = #screens, 1, -1 do
		local screen = screens[i]
		screen.frame.Visible = not covered
		covered = covered or arrived[screen] == true
	end
end

-- Something stands at the top (an invite): sheets make room under it.
function Router.keepClear(pixels: number)
	if kept ~= pixels then
		kept = pixels
		if replace then
			replace()
		end
	end
end

function Router.find(name: string): Screen?
	for _, screen in screens do
		if screen.name == name then
			return screen
		end
	end
	return nil
end

function Router.top(): Screen?
	return screens[#screens]
end

function Router.sheetName(): string?
	return if sheet then sheet.name else nil
end

function Router.dismiss()
	if sheet then
		sheet.close()
	end
end

function Router.push(name: string, transition: Transition, build: (Screen) -> ()): Screen
	local existing = Router.find(name)
	if existing then
		existing.close()
	end
	Router.dismiss()

	local page = blocker({
		Name = name,
		Size = UDim2.fromScale(1, 1),
		Theme = { BackgroundColor3 = "bg" },
		Parent = screenLayer,
	})
	local screen = { name = name, frame = page, maid = Maid.new(), alive = true } :: Screen
	function screen.close()
		if not screen.alive then
			return
		end
		screen.alive = false
		local index = table.find(screens, screen)
		if index then
			table.remove(screens, index)
		end
		arrived[screen] = nil
		settle()
		if #screens == 0 then
			Router.dismiss()
		end
		screen.maid:clean()
		page.Active = false
		page.Interactable = false
		local away = if transition == "up" then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 0)
		if transition == "none" then
			page:Destroy()
		else
			Motion.to(page, 0.2, { Position = away }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(0.22, page.Destroy, page)
		end
	end
	table.insert(screens, screen)
	build(screen)

	if transition ~= "none" and not Motion.reduced() then
		page.Position = if transition == "up" then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 0)
		Motion.to(page, 0.26, { Position = UDim2.new() })
	end
	task.delay(0.28, function()
		if screen.alive then
			arrived[screen] = true
			settle()
		end
	end)
	return screen
end

-- The code screen has done its job once a room appears by any route.
function Router.dismissJoin()
	for _, name in { "Join", "Moving" } do
		local screen = Router.find(name)
		if screen then
			screen.close()
		end
	end
end

function Router.closeAll()
	Router.dismiss()
	for i = #screens, 1, -1 do
		screens[i].close()
	end
end

-- A card from the bottom on phones, a dialog on wide screens. `from` is the thing
-- that was tapped; the sheet grows out of it. `centred`: a dialog on phones too.
function Router.sheet(
	name: string,
	build: (content: Frame, sheet: Screen) -> (),
	from: GuiObject?,
	centred: boolean?
): Screen
	if sheet and sheet.name == name then
		return sheet -- a double tap
	end
	Router.dismiss()

	local holder = Kit.group({ Name = name, Parent = sheetLayer })
	local scrim = blocker({
		Name = "Scrim",
		Position = UDim2.fromOffset(-200, -200),
		Size = UDim2.new(1, 400, 1, 400),
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local panel = blocker({
		Name = "Panel",
		ClipsDescendants = true,
		Corner = 24,
		Theme = { BackgroundColor3 = "card" },
		Parent = holder,
	})
	if centred then
		Kit.outline(panel)
	end
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), Parent = panel })
	local content = Kit.group({ Size = UDim2.new(1, 0, 0, 0), Parent = scroll })
	content.AutomaticSize = Enum.AutomaticSize.Y
	local list = Kit.stack("y", 12, Enum.HorizontalAlignment.Center)
	list.Parent = content
	Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, 20),
		PaddingRight = UDim.new(0, 20),
		PaddingTop = UDim.new(0, 20),
		PaddingBottom = UDim.new(0, 24),
		Parent = content,
	})

	local this = { name = name, frame = holder, maid = Maid.new(), alive = true } :: Screen
	local entered = false

	local function target(): (UDim2, UDim2)
		local area = Layout.size()
		local height = list.AbsoluteContentSize.Y + 44
		if Layout.wide() or centred then
			local width = if centred then math.min(480, area.X - 32) else 460
			height = math.min(height, area.Y - 40 - kept)
			return UDim2.fromOffset((area.X - width) // 2, math.max(kept, (area.Y - height) // 2)),
				UDim2.fromOffset(width, height)
		end
		height = math.min(height, area.Y - math.max(32, kept))
		-- 24 px hang below the screen so only the top corners look rounded.
		return UDim2.fromOffset(0, area.Y - height), UDim2.fromOffset(area.X, height + 24)
	end

	local function place(seconds: number)
		local position, size = target()
		if seconds == 0 then
			panel.Position, panel.Size = position, size
		else
			Motion.to(panel, seconds, { Position = position, Size = size })
		end
		-- Keep the scrolled area clear of the overhang.
		scroll.Size = UDim2.new(1, 0, 1, if Layout.wide() or centred then 0 else -24)
	end

	function this.close()
		if not this.alive then
			return
		end
		this.alive = false
		if sheet == this then
			sheet = nil
			replace = nil
		end
		this.maid:clean()
		scrim.Interactable = false
		panel.Interactable = false
		scrim.Active = false
		panel.Active = false
		Motion.to(scrim, 0.18, { BackgroundTransparency = 1 })
		Motion.to(
			panel,
			0.18,
			{ Position = UDim2.fromOffset(panel.Position.X.Offset, Layout.size().Y + 40) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.delay(0.2, holder.Destroy, holder)
	end
	scrim.Activated:Connect(function()
		this.close()
	end)

	sheet = this
	build(content, this)
	replace = function()
		if entered then
			place(0.18)
		end
	end

	this.maid:add(list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if entered then
			place(0.18)
		end
	end))
	this.maid:add(Layout.watch(function()
		if entered then
			place(0)
		end
	end))

	-- One frame for the layout to measure its content before it moves.
	panel.Position = UDim2.fromOffset(0, Layout.size().Y + 40)
	task.defer(function()
		if not this.alive then
			return
		end
		entered = true
		if from and from.Parent then
			local origin = from.AbsolutePosition - holder.AbsolutePosition
			panel.Position = UDim2.fromOffset(origin.X, origin.Y)
			panel.Size = UDim2.fromOffset(from.AbsoluteSize.X, from.AbsoluteSize.Y)
		else
			local position, size = target()
			panel.Size = size
			panel.Position = if Layout.wide() or centred
				then position + UDim2.fromOffset(0, 24)
				else UDim2.fromOffset(0, Layout.size().Y)
		end
		place(0.22)
		Motion.to(scrim, 0.22, { BackgroundTransparency = 0.45 })
	end)
	return this
end

function Router.back()
	if sheet then
		if sheet.back then
			sheet.back()
		else
			sheet.close()
		end
		return
	end
	local top = Router.top()
	if top then
		if top.back then
			top.back()
		else
			top.close()
		end
	end
end

function Router.enter()
	local current = sheet or Router.top()
	if current and current.primary then
		current.primary()
	end
end

return Router
