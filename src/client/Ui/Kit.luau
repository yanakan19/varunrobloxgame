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

-- Text sizes: 13 caption, 16 body, 20 heading, 28 title, 44 display.
function Kit.text(text: string, size: number, props: Props?): TextLabel
	local all: Props = {
		Text = text,
		TextSize = size,
		FontFace = if size >= 20 then Theme.Bold else Theme.Medium,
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

-- kind: "primary" (one per screen), "soft", "plain" (text only).
function Kit.button(
	text: string,
	kind: "primary" | "soft" | "plain",
	onClick: () -> (),
	props: Props?
): TextButton
	local all: Props = {
		Text = text,
		TextSize = 17,
		FontFace = Theme.Bold,
		Size = UDim2.new(1, 0, 0, 52),
		Corner = 14,
		Theme = if kind == "primary"
			then { BackgroundColor3 = "ink", TextColor3 = "onInk" }
			elseif kind == "soft" then { BackgroundColor3 = "well", TextColor3 = "text" }
			else { TextColor3 = "quiet" },
	}
	if kind == "plain" then
		all.BackgroundTransparency = 1
	end
	for key, value in props or {} do
		all[key] = value
	end
	local button = Kit.new("TextButton", all)
	Motion.press(button)
	button.Activated:Connect(onClick)
	return button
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
