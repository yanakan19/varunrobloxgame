return function(t)
	local function setup(vp)
		local world = t.World.new({ files = {} })
		local server = world:startServer()
		local client = server:join({ UserId = 1, viewport = vp or Vector2.new(400, 800) })
		return world, client
	end
	local function rect(o)
		local p, s = o.AbsolutePosition, o.AbsoluteSize
		return { math.round(p.X), math.round(p.Y), math.round(s.X), math.round(s.Y) }
	end

	t.test("viewport: parts and a turned camera are drawn as shaded faces", function()
		local _, client = setup()
		client:run(function()
			local gui = Instance.new("ScreenGui")
			local view = Instance.new("ViewportFrame")
			view.Size = UDim2.fromOffset(200, 200)
			view.LightDirection = Vector3.new(-0.3, -1, -0.5)
			view.Ambient = Color3.new(0.5, 0.5, 0.5)
			local camera = Instance.new("Camera")
			camera.FieldOfView = 20
			camera.CFrame = CFrame.lookAt(Vector3.new(20, 20, 20), Vector3.zero)
			view.CurrentCamera = camera
			local part = Instance.new("Part")
			part.Size = Vector3.new(4, 4, 4)
			part.Color = Color3.new(1, 0, 0)
			part.Parent = view
			view.Parent = gui
			gui.Parent = game:GetService("Players").LocalPlayer.PlayerGui
		end)
		local shot = client:shot("selftest_viewport")
		local faces = shot.roots[1].k[1].faces
		t.eq(#faces, 3)
		for _, face in faces do
			t.ok(face.c[1] > 0 and face.c[2] == 0)
			for _, v in face.p do
				t.ok(v > 0 and v < 200)
			end
		end
		local turned = CFrame.new(0, 0, 0)
		t.ok(turned.LookVector.Z == -1)
	end)

	t.test("layout: insets, anchors, padding, lists, flex, constraints, scale", function()
		local _, client = setup()
		client:run(function()
			local function make(class, props, parent)
				local i = Instance.new(class)
				for k, v in props do
					(i :: any)[k] = v
				end
				i.Parent = parent
				return i
			end
			local gui = make("ScreenGui", {}, game:GetService("Players").LocalPlayer.PlayerGui)
			local full = make("ScreenGui", { IgnoreGuiInset = true }, gui.Parent)
			t.eq(rect(make("Frame", { Size = UDim2.fromScale(1, 1) }, gui)), { 0, 0, 400, 742 })
			t.eq(rect(make("Frame", { Size = UDim2.fromScale(1, 1) }, full)), { 0, -58, 400, 800 })

			local box = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(200, 100),
			}, gui)
			t.eq(rect(box), { 100, 321, 200, 100 })
			make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0.1, 0) }, box)
			local inner = make("Frame", { Size = UDim2.fromScale(1, 1) }, box)
			t.eq(rect(inner), { 110, 331, 190, 90 })

			local row = make("Frame", { Size = UDim2.fromOffset(300, 50) }, gui)
			local list = make("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}, row)
			local b = make("Frame", { Name = "b", LayoutOrder = 2, Size = UDim2.fromOffset(50, 50) }, row)
			local a = make("Frame", { Name = "a", LayoutOrder = 1, Size = UDim2.fromOffset(40, 50) }, row)
			t.eq({ a.AbsolutePosition.X, b.AbsolutePosition.X }, { 0, 50 })
			t.eq(list.AbsoluteContentSize, Vector2.new(100, 50))
			list.HorizontalAlignment = Enum.HorizontalAlignment.Center
			t.eq(a.AbsolutePosition.X, 100)
			make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, b)
			t.eq({ a.AbsoluteSize.X, b.AbsoluteSize.X }, { 40, 250 })
			list.HorizontalFlex = Enum.UIFlexAlignment.Fill
			t.eq({ a.AbsoluteSize.X, b.AbsoluteSize.X }, { 140, 150 })
			list.Wraps = true
			row.Size = UDim2.fromOffset(60, 200)
			list.HorizontalFlex = Enum.UIFlexAlignment.None
			t.eq(b.AbsolutePosition.Y, 60)

			local auto =
				make("Frame", { Size = UDim2.fromOffset(100, 0), AutomaticSize = Enum.AutomaticSize.Y }, gui)
			make("UIListLayout", {}, auto)
			local label = make("TextLabel", {
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				TextSize = 20,
				Text = "several words that must wrap over lines",
			}, auto)
			t.ok(label.AbsoluteSize.Y >= 60, "wrapped")
			t.eq(auto.AbsoluteSize.Y, label.AbsoluteSize.Y)
			t.eq(label.TextBounds.Y, label.AbsoluteSize.Y)
			local wide = make("TextButton", {
				Size = UDim2.fromOffset(0, 30),
				AutomaticSize = Enum.AutomaticSize.X,
				TextSize = 20,
				Text = "Play",
			}, gui)
			t.near(wide.AbsoluteSize.X, 37, 6)

			local square = make("Frame", { Size = UDim2.fromScale(1, 1) }, gui)
			make("UIAspectRatioConstraint", {}, square)
			t.eq(square.AbsoluteSize, Vector2.new(400, 400))
			make("UISizeConstraint", { MaxSize = Vector2.new(300, 300) }, square)
			t.eq(square.AbsoluteSize, Vector2.new(300, 300))
			make("UIScale", { Scale = 0.5 }, square)
			t.eq(square.AbsoluteSize, Vector2.new(150, 150))

			local scroll = make("ScrollingFrame", {
				Size = UDim2.fromOffset(100, 100),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
			}, gui)
			make("UIListLayout", {}, scroll)
			local items = {}
			for i = 1, 5 do
				items[i] = make("Frame", { Name = "i" .. i, Size = UDim2.new(1, 0, 0, 40) }, scroll)
			end
			t.eq(scroll.AbsoluteCanvasSize, Vector2.new(100, 200))
			scroll.CanvasPosition = Vector2.new(0, 60)
			t.eq(items[1].AbsolutePosition.Y, -60)

			local scaled =
				make("TextLabel", { Size = UDim2.fromOffset(100, 40), TextScaled = true, Text = "HI" }, gui)
			t.ok(scaled.TextBounds.Y >= 36 and scaled.TextBounds.X <= 100)
			make("UITextSizeConstraint", { MaxTextSize = 18 }, scaled)
			t.eq(scaled.TextBounds.Y, 18)

			local changes = 0
			box:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				changes += 1
			end)
			box.Size = UDim2.fromOffset(10, 10)
			task.wait(0.1)
			t.eq(changes, 1)
		end)
	end)

	local UI = [[
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local gui = Instance.new("ScreenGui")
gui.Name = "G"
local log = Instance.new("Folder")
log.Name = "Log"
local function add(s) log:SetAttribute("v", (log:GetAttribute("v") or "") .. s .. ";") end
local function make(class, name, y, parent)
	local i = Instance.new(class)
	i.Name = name
	i.Position = UDim2.fromOffset(20, y)
	i.Size = UDim2.fromOffset(200, 40)
	i.Parent = parent or gui
	return i
end
local btn = make("TextButton", "Btn", 0)
btn.Text = "Go now"
btn.Activated:Connect(function() add("activated") end)
btn.MouseButton1Down:Connect(function() add("down") end)
btn.MouseButton1Up:Connect(function() add("up") end)
btn.MouseButton1Click:Connect(function() add("click") end)
local under = make("TextButton", "Under", 100)
local cover = make("Frame", "Cover", 100)
cover.Active = true
cover.ZIndex = 2
local off = make("TextButton", "Off", 2000)
local box = make("TextBox", "Box", 200)
box.Text = ""
box.FocusLost:Connect(function(enter) add("lost " .. tostring(enter) .. " " .. box.Text) end)
local pad = make("Frame", "Pad", 300)
pad.InputBegan:Connect(function(i) add("began " .. i.Position.X) end)
local moves = 0
UIS.InputChanged:Connect(function() moves += 1 log:SetAttribute("moves", moves) end)
UIS.InputEnded:Connect(function(i) if i.UserInputType ~= Enum.UserInputType.Keyboard then add("end " .. i.Position.X) end end)
UIS.InputBegan:Connect(function(i, gp) if i.KeyCode == Enum.KeyCode.Q then add("q " .. tostring(gp)) end end)
log.Parent = gui
gui.Parent = Players.LocalPlayer.PlayerGui
]]

	t.test("input: tap, covered/offscreen errors, drag, type, key, find", function()
		local world = t.World.new({ files = { ["client/init.client.luau"] = UI } })
		local client = world:startServer():join({ UserId = 1, viewport = Vector2.new(400, 800) })
		world:advance(0.1)
		local g = client.gui.G
		local function take()
			local v = g.Log:GetAttribute("v") or ""
			g.Log:SetAttribute("v", "")
			return v
		end
		client:tap(client:findText("Go"))
		t.eq(take(), "down;end 120;up;click;activated;")
		t.throws(function()
			client:tap(g.Under)
		end, "covered by")
		t.throws(function()
			client:tap(g.Off)
		end, "off screen")
		g.Cover.Visible = false
		client:tap(g.Under)
		t.throws(function()
			client:tap(g.Cover)
		end, "Visible = false")
		take()
		client:type(g.Box, "héllo", true)
		t.eq(take(), "end 120;lost true héllo;")
		client:key(Enum.KeyCode.Q)
		t.eq(take(), "q false;")
		client:drag({ Vector2.new(30, 320), Vector2.new(130, 320), Vector2.new(130, 340) }, 0.2)
		t.eq(take(), "began 30;end 130;")
		t.ok(g.Log:GetAttribute("moves") >= 10)
		t.eq(client:find({ ClassName = "TextButton", Text = "Go now" }).Name, "Btn")
		t.ok(client:tree():find('TextButton "Btn" [20,0 200x40] text="Go now"', 1, true))
	end)

	t.test("shot: every visual feature", function()
		local world, client = setup(Vector2.new(640, 480))
		client:run(function()
			local function make(class, props, parent)
				local i = Instance.new(class)
				for k, v in props do
					(i :: any)[k] = v
				end
				i.Parent = parent
				return i
			end
			local gui = make("ScreenGui", {}, game:GetService("Players").LocalPlayer.PlayerGui)
			local bg = make("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Color3.fromRGB(245, 245, 248),
				BorderSizePixel = 0,
			}, gui)
			local function card(x, y, props)
				props.Position = UDim2.fromOffset(x, y)
				props.Size = props.Size or UDim2.fromOffset(140, 90)
				props.BorderSizePixel = props.BorderSizePixel or 0
				local c = make(
					props.class or "Frame",
					(function()
						props.class = nil
						return props
					end)(),
					bg
				)
				return c
			end
			local a = card(10, 10, { Name = "stroke", BackgroundColor3 = Color3.new(1, 1, 1) })
			make("UICorner", { CornerRadius = UDim.new(0, 16) }, a)
			make("UIStroke", { Thickness = 4, Color = Color3.fromRGB(30, 30, 30) }, a)
			local b = card(170, 10, { Name = "grad", BackgroundColor3 = Color3.new(1, 1, 1) })
			make(
				"UIGradient",
				{ Rotation = 90, Color = ColorSequence.new(Color3.new(1, 0.4, 0.2), Color3.new(0.4, 0.2, 1)) },
				b
			)
			card(340, 20, {
				Name = "rot",
				Rotation = 15,
				BackgroundColor3 = Color3.fromRGB(40, 170, 90),
				Size = UDim2.fromOffset(100, 60),
			})
			local clip = card(
				470,
				10,
				{ Name = "clip", ClipsDescendants = true, BackgroundColor3 = Color3.fromRGB(220, 220, 225) }
			)
			make("Frame", {
				Position = UDim2.fromOffset(90, 50),
				Size = UDim2.fromOffset(100, 100),
				BackgroundColor3 = Color3.fromRGB(200, 30, 30),
			}, clip)
			local z = card(10, 120, { Name = "z", BackgroundTransparency = 1 })
			make("Frame", {
				ZIndex = 2,
				Size = UDim2.fromOffset(80, 60),
				BackgroundColor3 = Color3.fromRGB(255, 200, 0),
			}, z)
			make("Frame", {
				ZIndex = 1,
				Position = UDim2.fromOffset(40, 30),
				Size = UDim2.fromOffset(80, 60),
				BackgroundColor3 = Color3.fromRGB(0, 120, 255),
			}, z)
			card(170, 120, {
				class = "TextLabel",
				Name = "wrap",
				Text = "Wrapped left top text that runs over several lines",
				TextWrapped = true,
				TextSize = 18,
				TextColor3 = Color3.new(),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				BackgroundColor3 = Color3.new(1, 1, 1),
			})
			card(340, 120, {
				class = "TextLabel",
				Name = "scaled",
				Text = "SCALED",
				TextScaled = true,
				Font = Enum.Font.GothamBold,
				TextColor3 = Color3.new(),
				BackgroundColor3 = Color3.fromRGB(200, 240, 255),
			})
			card(470, 120, {
				class = "TextLabel",
				Name = "over",
				Text = "This unwrapped text overflows",
				TextSize = 20,
				TextColor3 = Color3.new(),
				BackgroundColor3 = Color3.fromRGB(255, 220, 220),
				TextXAlignment = Enum.TextXAlignment.Left,
			})
			card(10, 240, {
				class = "TextLabel",
				Name = "rich",
				RichText = true,
				Text = '<b>bold</b> <i>italic</i><br/><font color="#d00">red</font> &lt;ok&gt; 🇫🇷 🎉',
				TextSize = 18,
				TextColor3 = Color3.new(),
				BackgroundColor3 = Color3.new(1, 1, 1),
			})
			local o = card(170, 240, {
				class = "TextLabel",
				Name = "outline",
				Text = "Outline",
				TextSize = 34,
				Font = Enum.Font.GothamBlack,
				TextColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 1,
			})
			make("UIStroke", { Thickness = 2, Color = Color3.new() }, o)
			local cg = card(340, 240, {
				class = "CanvasGroup",
				Name = "group",
				GroupTransparency = 0.5,
				BackgroundColor3 = Color3.new(),
			})
			make("UICorner", { CornerRadius = UDim.new(0, 30) }, cg)
			make("Frame", {
				Size = UDim2.fromScale(0.5, 1),
				BackgroundColor3 = Color3.fromRGB(0, 200, 200),
				BorderSizePixel = 0,
			}, cg)
			card(490, 240, {
				class = "ImageLabel",
				Name = "img",
				Image = "rbxassetid://99",
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(90, 90),
			})
			local sf = card(10, 350, {
				class = "ScrollingFrame",
				Name = "scroll",
				Size = UDim2.fromOffset(140, 60),
				CanvasSize = UDim2.fromOffset(0, 200),
				BackgroundColor3 = Color3.fromRGB(225, 235, 225),
			})
			make("UIListLayout", {}, sf)
			for i = 1, 6 do
				make("TextLabel", { Size = UDim2.new(1, -12, 0, 24), Text = "row " .. i, TextSize = 16 }, sf)
			end
			card(170, 340, {
				Name = "border",
				BorderSizePixel = 3,
				BackgroundColor3 = Color3.new(1, 1, 1),
				Size = UDim2.fromOffset(100, 15),
			})
		end)
		local shot = client:shot("features")
		t.eq(shot.w, 640)
		t.ok(#shot.roots[1].k[1].k >= 14)
	end)
end
