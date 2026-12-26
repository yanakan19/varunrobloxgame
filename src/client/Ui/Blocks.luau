--!strict
-- Flat-shaded boxes seen at an angle: a ViewportFrame with anchored Parts and a
-- far, narrow camera, which looks isometric. For games built out of blocks.
local Kit = require(script.Parent.Kit)

local Blocks = {}

local FOV = 8
-- towards the camera: turned 45 degrees, looking 32 degrees down
local ELEVATION = math.rad(32)
local AWAY = Vector3.new(
	math.cos(ELEVATION) * math.sqrt(0.5),
	math.sin(ELEVATION),
	math.cos(ELEVATION) * math.sqrt(0.5)
)

-- A see-through viewport filling `parent`, lit so that the top of a box is
-- brightest, its front-left side softer and its front-right side darkest.
function Blocks.scene(parent: GuiObject, zIndex: number): (ViewportFrame, Camera)
	local frame = Kit.new("ViewportFrame", {
		Name = "Scene",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex,
		Ambient = Color3.fromRGB(138, 138, 148),
		LightColor = Color3.fromRGB(150, 146, 140),
		LightDirection = Vector3.new(-0.2, -1, -0.65),
		Parent = parent,
	}) :: ViewportFrame
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = frame
	frame.CurrentCamera = camera
	return frame, camera
end

-- Look at `target` so that `span` studs fit from the top of the frame to the bottom.
function Blocks.aim(camera: Camera, target: Vector3, span: number)
	local distance = span / 2 / math.tan(math.rad(FOV / 2))
	camera.CFrame = CFrame.lookAt(target + AWAY * distance, target)
end

function Blocks.box(parent: Instance): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent
	return part
end

-- A generated colour, on purpose: the slow drift of hue up a tower is how you
-- read its height. `step` counts blocks; saturation stays low so it sits calmly
-- on both themes.
function Blocks.hue(step: number, start: number, dark: boolean): Color3
	return Color3.fromHSV((start + step * 0.022) % 1, if dark then 0.5 else 0.46, if dark then 0.82 else 0.9)
end

return Blocks
