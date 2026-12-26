--!strict
-- The shared building blocks. Every screen and game view is made from these.
local Players = game:GetService("Players")

local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)

local Kit = {}

export type Props = { [string]: any }

local DEFAULTS: { [string]: Props } = {
	Frame = { BorderSizePixel = 0 },
	CanvasGroup = { BorderSizePixel = 0 },
	ScrollingFrame = {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	},
	TextLabel = { BorderSizePixel = 0, BackgroundTransparency = 1 },
	TextButton = { BorderSizePixel = 0, AutoButtonColor = false, Text = "" },
	TextBox = { BorderSizePixel = 0, ClearTextOnFocus = false, Text = "" },
	ImageLabel = { BorderSizePixel = 0, BackgroundTransparency = 1 },
	UIListLayout = { SortOrder = Enum.SortOrder.LayoutOrder },
	UIGridLayout = { SortOrder = Enum.SortOrder.LayoutOrder },
}

-- Kit.new("Frame", { Size = ..., Theme = { BackgroundColor3 = "card" }, Parent = x }, { children })
-- `Theme` binds colour tokens, `Corner` adds a UICorner (pixels, or 1 for a pill).
function Kit.new(class: string, props: Props?, children: { Instance }?): any
	local instance = Instance.new(class :: any) :: any
	for key, value in DEFAULTS[class] or {} do
		instance[key] = value
	end
	local parent: Instance? = nil
	for key, value in props or {} do
		if key == "Theme" then
			Theme.bind(instance, value)
		elseif key == "Corner" then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = if value == 1 then UDim.new(1, 0) else UDim.new(0, value)
			corner.Parent = instance
		elseif key == "Parent" then
			parent = value
		else
			instance[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	instance.Parent = parent
	return instance
end

-- The dark line round a card or button.
function Kit.outline(object: GuiObject): UIStroke
	return Kit.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = Theme.Outline,
		Theme = { Color = "edge" },
		Parent = object,
	})
end

-- The thick bottom edge, painted by one UIGradient so it costs one instance and
-- follows the corners. It darkens the lowest pixels of the object's own face.
function Kit.lip(object: GuiObject): UIGradient
	local gradient: UIGradient = Kit.new("UIGradient", { Rotation = 90, Parent = object })
	local function paint()
		local height = object.AbsoluteSize.Y
		if height <= 0 then
			height = object.Size.Y.Offset
		end
		local at = math.clamp(1 - Theme.Edge / math.max(height, 1), 0.02, 0.98)
		local face, edge = object.BackgroundColor3, Theme.color("edge")
		-- A gradient multiplies, so this is the colour that turns the face into the edge.
		local shade = Color3.new(
			math.min(1, edge.R / math.max(face.R, 0.004)),
			math.min(1, edge.G / math.max(face.G, 0.004)),
			math.min(1, edge.B / math.max(face.B, 0.004))
		)
		local white = Color3.new(1, 1, 1)
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, white),
			ColorSequenceKeypoint.new(at, white),
			ColorSequenceKeypoint.new(at + 0.01, shade),
			ColorSequenceKeypoint.new(1, shade),
		})
	end
	object:GetPropertyChangedSignal("AbsoluteSize"):Connect(paint)
	object:GetPropertyChangedSignal("BackgroundColor3"):Connect(paint)
	Theme.watch(gradient, paint)
	paint()
	return gradient
end

-- Outline and bottom edge together.
function Kit.raise(object: GuiObject)
	Kit.outline(object)
	Kit.lip(object)
end

-- A key or tile in a game: a light outline and the bottom edge. The outline is
-- returned, for games that colour it to mark a choice.
function Kit.key(object: GuiObject): UIStroke
	local stroke = Kit.outline(object)
	stroke.Thickness = 2
	Kit.lip(object)
	return stroke
end

-- While held, the button drops onto its bottom edge. Instant, so reduced motion
-- needs nothing extra. A button placed by a layout cannot move, so it only flattens.
function Kit.sink(button: GuiButton, lip: UIGradient)
	local home: UDim2? = nil
	button.MouseButton1Down:Connect(function()
		lip.Enabled = false
		local parent = button.Parent
		if parent and not parent:FindFirstChildWhichIsA("UILayout") then
			home = button.Position
			button.Position = button.Position + UDim2.fromOffset(0, Theme.Edge - 2)
		end
	end)
	local function release()
		lip.Enabled = true
		if home then
			button.Position = home
			home = nil
		end
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
end

-- An invisible frame, for grouping.
function Kit.group(props: Props?, children: { Instance }?): Frame
	local all: Props = { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }
	for key, value in props or {} do
		all[key] = value
	end
	return Kit.new("Frame", all, children)
end

function Kit.stack(
	direction: "x" | "y",
	gap: number,
	align: Enum.HorizontalAlignment?,
	valign: Enum.VerticalAlignment?
): UIListLayout
	return Kit.new("UIListLayout", {
		FillDirection = if direction == "x"
			then Enum.FillDirection.Horizontal
			else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap),
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = valign
			or (if direction == "x" then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top),
	})
end

function Kit.pad(x: number, y: number?): UIPadding
	return Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, x),
		PaddingRight = UDim.new(0, x),
		PaddingTop = UDim.new(0, y or x),
		PaddingBottom = UDim.new(0, y or x),
	})
end

function Kit.square(): UIAspectRatioConstraint
	return Kit.new("UIAspectRatioConstraint", { AspectRatio = 1 })
end

-- Text sizes are Theme.Size. Heading and larger use the title font.
function Kit.text(text: string, size: number, props: Props?): TextLabel
	local all: Props = {
		Text = text,
		TextSize = size,
		FontFace = if size >= Theme.Size.Heading then Theme.Title else Theme.Medium,
		Size = UDim2.new(1, 0, 0, math.ceil(size * 1.3)),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Theme = { TextColor3 = "text" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	return Kit.new("TextLabel", all)
end

export type ButtonKind = "main" | "primary" | "brand" | "plain" | "soft" | "text"

local FACES: { [string]: { [string]: any } } = {
	main = { BackgroundColor3 = "accent", TextColor3 = "onAccent" },
	brand = { BackgroundColor3 = "brand", TextColor3 = "onBrand" },
	plain = { BackgroundColor3 = "card", TextColor3 = "text" },
	text = { TextColor3 = "quiet" },
}
FACES.primary = FACES.main
FACES.soft = FACES.plain

-- "main" (yellow, one per screen), "brand" (purple), "plain" (card coloured) and
-- "text" (words only). "primary" and "soft" are the old names of main and plain.
function Kit.button(text: string, kind: ButtonKind, onClick: () -> (), props: Props?): TextButton
	local all: Props = {
		Text = text,
		TextSize = if kind == "text" then Theme.Size.Body else Theme.Size.Heading,
		FontFace = Theme.Title,
		Size = UDim2.new(1, 0, 0, 52),
		Corner = Theme.Corner.button,
		Theme = FACES[kind],
	}
	if kind == "text" then
		all.BackgroundTransparency = 1
	end
	for key, value in props or {} do
		all[key] = value
	end
	local button = Kit.new("TextButton", all)
	Motion.press(button)
	if kind ~= "text" then
		Kit.outline(button)
		Kit.sink(button, Kit.lip(button))
	end
	button.Activated:Connect(onClick)
	return button
end

export type Progress = { frame: Frame, bar: Frame, set: (fraction: number, seconds: number?) -> () }

-- A track that fills from the left.
function Kit.progress(token: Theme.Token, props: Props?): Progress
	local all: Props = {
		Size = UDim2.new(1, 0, 0, 12),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	local frame = Kit.new("Frame", all)
	local bar = Kit.new("Frame", { Corner = 1, Theme = { BackgroundColor3 = token }, Parent = frame })
	local function set(fraction: number, seconds: number?)
		local size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		bar.Visible = fraction > 0
		if seconds then
			Motion.to(bar, seconds, { Size = size })
		else
			bar.Size = size
		end
	end
	set(0)
	return { frame = frame, bar = bar, set = set }
end

-- Round headshot. CPU players (userId 0) get a plain disc with "CPU".
function Kit.avatar(userId: number, size: number, props: Props?): Frame
	local all: Props = {
		Size = UDim2.fromOffset(size, size),
		Corner = 1,
		ClipsDescendants = true,
		Theme = { BackgroundColor3 = "well" },
	}
	for key, value in props or {} do
		all[key] = value
	end
	local frame = Kit.new("Frame", all)
	if userId <= 0 then
		Kit.text("CPU", math.floor(size * 0.3), {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			FontFace = Theme.Bold,
			Theme = { TextColor3 = "quiet" },
			Parent = frame,
		})
		return frame
	end
	local image = Kit.new("ImageLabel", { Size = UDim2.fromScale(1, 1), Corner = 1, Parent = frame })
	task.spawn(function()
		local ok, url = pcall(function()
			return Players:GetUserThumbnailAsync(
				userId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
		end)
		if ok and image.Parent then
			image.Image = url
		end
	end)
	return frame
end

return Kit
