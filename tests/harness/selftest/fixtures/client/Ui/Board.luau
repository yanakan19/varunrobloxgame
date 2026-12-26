--!strict
local TweenService = game:GetService("TweenService")

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class) :: any
	for k, v in props do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(parent: Instance, r: number)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

local Board = {}

function Board.build(playerGui: Instance, ping: RemoteEvent)
	local gui = make("ScreenGui", { Name = "Main", IgnoreGuiInset = true, ResetOnSpawn = false }, playerGui)
	local bg = make("Frame", {
		Name = "Bg",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromHex("#101418"),
		BorderSizePixel = 0,
	}, gui)
	local column = make("Frame", {
		Name = "Column",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.new(1, -32, 1, -86),
		BackgroundTransparency = 1,
	}, bg)
	make("UISizeConstraint", { MaxSize = Vector2.new(420, math.huge) }, column)
	make("UIListLayout", {
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, column)

	local title = make("TextLabel", {
		Name = "Title",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "Tic-Tac-Toe",
		Font = Enum.Font.GothamBold,
		TextSize = 30,
		TextColor3 = Color3.new(1, 1, 1),
	}, column)

	local board = make("Frame", {
		Name = "Grid",
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(33, 40, 48),
	}, column)
	corner(board, 16)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, board)
	make("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -8, 0, 100),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, board)
	local turn = "X"
	for i = 1, 9 do
		local cell = make("TextButton", {
			Name = "Cell" .. i,
			LayoutOrder = i,
			Text = "",
			TextSize = 48,
			Font = Enum.Font.GothamBold,
			BackgroundColor3 = Color3.fromRGB(51, 61, 73),
			BorderSizePixel = 0,
			AutoButtonColor = false,
		}, board)
		corner(cell, 10)
		cell.Activated:Connect(function()
			if cell.Text ~= "" then
				return
			end
			cell.Text = turn
			cell.TextColor3 = turn == "X" and Color3.fromRGB(255, 120, 100) or Color3.fromRGB(90, 190, 255)
			turn = turn == "X" and "O" or "X"
			ping:FireServer(i)
		end)
	end

	local status = make("TextLabel", {
		Name = "Status",
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		TextWrapped = true,
		RichText = true,
		TextSize = 16,
		TextColor3 = Color3.fromRGB(180, 190, 200),
		Font = Enum.Font.Gotham,
		Text = "Waiting for <b>your</b> move. This line is long enough that it has to wrap onto a second line on a phone screen.",
	}, column)
	ping.OnClientEvent:Connect(function(v)
		status.Text = 'Server says <font color="#7CFC8A">' .. v .. "</font>"
	end)

	local entry = make("TextBox", {
		Name = "Entry",
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, 44),
		Text = "",
		PlaceholderText = "Lobby code",
		TextSize = 18,
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, column)
	corner(entry, 8)
	make(
		"UIStroke",
		{ Color = Color3.fromRGB(90, 190, 255), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border },
		entry
	)

	local play = make("TextButton", {
		Name = "Play",
		LayoutOrder = 5,
		Size = UDim2.new(0.7, 0, 0, 52),
		Text = "Play again",
		TextSize = 20,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, column)
	corner(play, 26)
	make(
		"UIGradient",
		{ Color = ColorSequence.new(Color3.fromRGB(46, 204, 113), Color3.fromRGB(26, 140, 190)) },
		play
	)

	local row = make("CanvasGroup", {
		Name = "Row",
		LayoutOrder = 6,
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		GroupTransparency = 0.3,
	}, column)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, row)
	make("ImageLabel", {
		Name = "Avatar",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(48, 48),
		Image = "rbxthumb://type=AvatarHeadShot&id=1&w=48&h=48",
		BackgroundTransparency = 1,
	}, row)
	local name = make("TextLabel", {
		Name = "PlayerName",
		LayoutOrder = 2,
		Size = UDim2.new(0, 0, 1, 0),
		Text = "A very long display name that truncates 🏆",
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 18,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
	}, row)
	make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, name)
	make("ImageLabel", {
		Name = "Icon",
		LayoutOrder = 3,
		Size = UDim2.fromOffset(48, 48),
		Image = "rbxassetid://123456",
		BackgroundTransparency = 1,
	}, row)

	title.TextTransparency = 1
	TweenService:Create(title, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
end

return Board
