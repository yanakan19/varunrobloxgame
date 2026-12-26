--!strict
-- Which flairs show next to your name: three places, filled from the first.
local Players = game:GetService("Players")

local Common = require(script.Parent.Common)
local Icons = require(script.Parent.Icons)
local ShopScreen = require(script.Parent.Shop)
local Games = require(script.Parent.Parent.Core.Games)
local Layout = require(script.Parent.Parent.Core.Layout)
local Net = require(script.Parent.Parent.Core.Net)
local Router = require(script.Parent.Parent.Core.Router)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Flairs = require(game:GetService("ReplicatedStorage").Shared.Flairs)
local Shop = require(game:GetService("ReplicatedStorage").Shared.Shop)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local PLACES = { "1st", "2nd", "3rd" }
local CARD = 104
local APART = Theme.Gap.l -- between flair cards, so about 12 shows
local WIDTH = 1400 -- the page on wide screens
local LEFT = 320 -- the preview and places there

local Personalise = {}

local function progress(flair: Flairs.Flair, status: Types.FlairStatus): string
	if flair.kind == "founder" then
		return "First month"
	elseif flair.kind == "supporter" then
		return "Supporter pass"
	elseif flair.kind == "level" then
		return `Level {status.have} of {status.need}`
	end
	local count = `{status.have} of {status.need}`
	if flair.id == "champion" then
		return count .. " wins"
	elseif flair.id == "explorer" or flair.id == "cpuCrusher" then
		return count .. " games"
	end
	return count
end

local function shortName(flair: Flairs.Flair): string
	if flair.gameId then
		return Games.name(flair.gameId) .. " fan"
	end
	return flair.name
end

local function chosen(): { string }
	local profile: any = Store.get("profile")
	return table.clone(profile and profile.flairs or {})
end

local function keep(list: { string })
	local profile: any = Store.get("profile")
	if profile then
		local updated = table.clone(profile)
		updated.flairs = list
		Store.set("profile", updated)
	end
end

local latest = 0

-- Shown at once; put back if the server says no to the last choice made.
local function save(app: any, list: { string }, before: { string })
	latest += 1
	local mine = latest
	keep(list)
	task.spawn(function()
		local reply = Net.call("SetFlairs", { flairs = list })
		if not reply.ok and mine == latest then
			keep(before)
			app.toast(reply.err or "That did not work. Try again.")
		end
	end)
end

local function cross(parent: Instance, onClick: () -> ())
	local button = Kit.new("TextButton", {
		Name = "Clear",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 44),
		Parent = parent,
	})
	local drawn = Icons.ui("close", 12, "text", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -12, 0, 12),
		Parent = button,
	})
	for _, turn in if drawn then {} else { -45, 45 } do
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -12, 0, 12),
			Size = UDim2.fromOffset(12, 2),
			Rotation = turn,
			Corner = 1,
			Theme = { BackgroundColor3 = "text" },
			Parent = button,
		})
	end
	Common.tappable(button, onClick)
end

local function build(app: any, screen: Router.Screen, column: Frame)
	local drawn = screen.maid:add(Maid.new())
	local selected: number? = nil
	local status = nil :: { [string]: Types.FlairStatus }?
	local failed: string? = nil
	local draw: () -> ()

	local function place(): number
		return selected or math.min(#chosen() + 1, Flairs.MAX)
	end

	local function put(id: string)
		local before = chosen()
		local list = table.clone(before)
		local at = math.min(place(), #list + 1)
		local old = table.find(list, id)
		if old then
			-- Already showing: it changes places.
			at = math.min(at, #list)
			list[old], list[at] = list[at], list[old]
		else
			list[at] = id
		end
		selected = nil
		save(app, list, before)
	end

	local function preview(parent: Instance)
		local profile: any = Store.get("profile")
		local card = Kit.new("Frame", {
			Size = UDim2.new(1, 0, 0, 96),
			LayoutOrder = 1,
			Corner = Theme.Corner.card,
			Theme = { BackgroundColor3 = "card" },
			Parent = parent,
		})
		card.Name = "Preview"
		Kit.raise(card)
		Kit.avatar(Players.LocalPlayer.UserId, 64, { Position = UDim2.fromOffset(16, 16), Parent = card })
		Kit.text("How others see you", Theme.Size.Tag, {
			Position = UDim2.fromOffset(96, 22),
			Size = UDim2.new(1, -112, 0, 16),
			Theme = { TextColor3 = "quiet" },
			Parent = card,
		})
		Common.nameTag(card, profile and profile.name or Players.LocalPlayer.DisplayName, chosen(), {
			Position = UDim2.fromOffset(96, 42),
			Size = UDim2.new(1, -112, 0, 36),
		}, Theme.Size.Title)
	end

	local function slots(parent: Instance)
		local row = Kit.group({ Size = UDim2.new(1, 0, 0, 92), LayoutOrder = 2, Parent = parent })
		local list = chosen()
		for i, label in PLACES do
			local cell = Kit.group({
				Position = UDim2.new((i - 1) / 3, (i - 1) * 6, 0, 0),
				Size = UDim2.new(1 / 3, -12, 1, 0),
				Parent = row,
			})
			local box = Kit.new("TextButton", {
				Name = "Place" .. i,
				Size = UDim2.new(1, 0, 0, 68),
				Corner = Theme.Corner.button,
				Theme = { BackgroundColor3 = "card" },
				Parent = cell,
			})
			Kit.new("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Thickness = Theme.Outline,
				Theme = { Color = if place() == i then "accent" else "line" },
				Parent = box,
			})
			Common.tappable(box, function()
				selected = i
				draw()
			end)
			if list[i] then
				Common.flair(list[i], 40, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Parent = box,
				})
				cross(box, function()
					local before = chosen()
					local rest = table.clone(before)
					table.remove(rest, i)
					selected = nil
					save(app, rest, before)
				end)
			else
				Kit.text("+", Theme.Size.Title, {
					Size = UDim2.fromScale(1, 1),
					TextXAlignment = Enum.TextXAlignment.Center,
					Theme = { TextColor3 = "quiet" },
					Parent = box,
				})
			end
			Kit.text(label, Theme.Size.Label, {
				Position = UDim2.fromOffset(0, 72),
				Size = UDim2.new(1, 0, 0, 20),
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = cell,
			})
		end
	end

	local function grid(parent: Instance, across: number)
		Common.section(parent, "Your flairs", 3)
		Common.lines(
			"Tap a place, then a flair.",
			Theme.Size.Label,
			"quiet",
			{ LayoutOrder = 4, Parent = parent }
		)
		local known = status
		if not known then
			local box = Common.empty(
				parent,
				if failed then "Could not load" else "Loading",
				failed or "One moment.",
				5
			)
			if failed then
				Common.button("Try again", "plain", function()
					failed = nil
					draw()
					screen.maid:add(task.spawn(Personalise.fetch, function(found, err)
						status, failed = found, err
						draw()
					end))
				end, { LayoutOrder = 3, Parent = box })
			end
			return
		end
		local listed: { [string]: boolean } = {}
		for _, game in Games.listed() do
			listed[game.id] = true
		end
		local owned: { Flairs.Flair }, locked: { Flairs.Flair } = {}, {}
		for _, flair in Flairs.list do
			local state = known[flair.id]
			-- With no Supporter pass on sale its flair is not mentioned.
			local offered = flair.id ~= "supporter"
				or (state ~= nil and state.unlocked)
				or (Shop.item("supporter") :: Shop.Item).id > 0
			if state and offered and (not flair.gameId or listed[flair.gameId]) then
				table.insert(if state.unlocked then owned else locked, flair)
			end
		end
		local all = table.move(locked, 1, #locked, #owned + 1, owned)
		local holder = Kit.group({
			Size = UDim2.new(1, 0, 0, math.ceil(#all / across) * (CARD + APART)),
			LayoutOrder = 5,
			Parent = parent,
		})
		local showing = chosen()
		for i, flair in all do
			local state = known[flair.id]
			local at = (i - 1) % across
			local card = Kit.new("TextButton", {
				Name = "Flair_" .. flair.id,
				Position = UDim2.new(at / across, at * APART / across, 0, (i - 1) // across * (CARD + APART)),
				Size = UDim2.new(1 / across, -APART * (across - 1) / across, 0, CARD),
				Corner = Theme.Corner.button,
				Theme = { BackgroundColor3 = if state.unlocked then "card" else "well" },
				Parent = holder,
			})
			local on = table.find(showing, flair.id) ~= nil
			Kit.new("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Thickness = if on then Theme.Outline else 1,
				Theme = { Color = if on then "accent" else "line" },
				Parent = card,
			})
			Common.flair(flair.id, 40, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 10),
				Parent = card,
			})
			if not state.unlocked then
				-- Greyed: a veil of the card's own colour over the picture.
				Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 8),
					Size = UDim2.fromOffset(44, 44),
					BackgroundTransparency = 0.35,
					Theme = { BackgroundColor3 = "well" },
					Parent = card,
				})
			end
			local function text(value: string, y: number, token: Theme.Token)
				return Kit.text(value, Theme.Size.Tag, {
					Position = UDim2.fromOffset(4, y),
					Size = UDim2.new(1, -8, 0, 16),
					TextXAlignment = Enum.TextXAlignment.Center,
					Theme = { TextColor3 = token },
					Parent = card,
				})
			end
			text(shortName(flair), 60, "text").FontFace = Theme.Bold
			text(
				if on then "Showing" elseif state.unlocked then "Owned" else progress(flair, state),
				80,
				"quiet"
			).Name =
				"State"
			Common.tappable(card, function()
				if state.unlocked then
					put(flair.id)
					draw()
				else
					app.toast(`{flair.text}. {progress(flair, state)}.`)
				end
			end)
		end
	end

	function draw()
		drawn:clean()
		local wide = Layout.wide()
		local function part(props: Kit.Props): Frame
			props.BackgroundTransparency = 1
			props.AutomaticSize = Enum.AutomaticSize.Y
			return Kit.new("Frame", props, { Kit.stack("y", Common.apart(Theme.Gap.m)) })
		end
		if wide then
			local row = drawn:add(Kit.group({
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 2,
				Parent = column,
			}))
			local left = part({ Size = UDim2.fromOffset(LEFT, 0), Parent = row })
			local right = part({
				Position = UDim2.fromOffset(LEFT + Theme.Gap.xl, 0),
				Size = UDim2.new(1, -LEFT - Theme.Gap.xl, 0, 0),
				Parent = row,
			})
			preview(left)
			slots(left)
			local room = math.min(Layout.size().X, WIDTH) - 32 - LEFT - Theme.Gap.xl
			grid(right, math.clamp((room + APART) // (112 + APART), 3, 8))
		else
			local body = drawn:add(part({ Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2, Parent = column }))
			preview(body)
			slots(body)
			grid(body, 3)
		end
	end

	local first = true
	screen.maid:add(Store.watch("profile", function(profile)
		status = profile and profile.flairStatus or status
		if not first then
			draw()
		end
	end))
	first = false
	draw()
	screen.maid:add(Layout.watch(function()
		if drawn.items[1] then
			draw()
		end
	end))
	screen.maid:add(task.spawn(Personalise.fetch, function(found, err)
		status, failed = found or status, err
		draw()
	end))
end

-- Fresh progress on every flair. Yields.
function Personalise.fetch(done: ({ [string]: Types.FlairStatus }?, string?) -> ())
	local reply = Net.call("Profile", { userId = Players.LocalPlayer.UserId })
	if reply.ok and reply.data then
		local found = reply.data.flairStatus
		local profile: any = Store.get("profile")
		if profile then
			local updated = table.clone(reply.data)
			-- A choice made while this was on its way stands.
			updated.flairs = profile.flairs
			Store.set("profile", updated)
		end
		done(found, nil)
	else
		done(nil, reply.err or "Try again.")
	end
end

function Personalise.open(app: any)
	Router.push("Personalise", "side", function(screen)
		local wide = Layout.wide()
		local column, scroll = Common.page(screen.frame, if wide then WIDTH else 560, 12)
		Common.titleBar(column, "Personalise", screen.close, 1)
		build(app, screen, column)
		if Shop.open() then
			-- Pinned under the page, as drawn.
			scroll.Size = UDim2.new(1, 0, 1, -76)
			Common.button("More in the Shop", "brand", function()
				ShopScreen.open(app)
			end, {
				Name = "Shop",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -12),
				Size = UDim2.new(1, -32, 0, 52),
				Parent = screen.frame,
			})
			Kit.new("UISizeConstraint", {
				MaxSize = Vector2.new(360, math.huge),
				Parent = screen.frame:FindFirstChild("Shop"),
			})
		end
		Common.centreColumn(column, scroll, screen.maid)
	end)
end

return Personalise
