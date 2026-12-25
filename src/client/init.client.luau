--!strict
-- Builds the one ScreenGui and starts the app. There are no characters, so
-- StarterGui never copies anything: everything is made here.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local App = require(script.Core.App)
local Layout = require(script.Core.Layout)
local Kit = require(script.Ui.Kit)

local gui = Instance.new("ScreenGui")
gui.Name = "Minigames"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 5
pcall(function()
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ClipToDeviceSafeArea = false -- so the background reaches under notches
end)

-- Oversized, so no sliver of the empty 3D world shows around the edges.
Kit.new("Frame", {
	Name = "Background",
	Position = UDim2.fromOffset(-200, -200),
	Size = UDim2.new(1, 400, 1, 400),
	Theme = { BackgroundColor3 = "bg" },
	Parent = gui,
})

-- Not clipped: the shade behind a sheet covers the strip beside Roblox's buttons too.
local root = Kit.group({ Name = "Root", Parent = gui })
local overlay = Kit.group({ Name = "Overlay", ZIndex = 40, Parent = gui })

-- Keep clear of Roblox's own buttons at the top.
local function inset()
	local height = 0
	pcall(function()
		height = GuiService.TopbarInset.Height
	end)
	if height <= 0 then
		local top = GuiService:GetGuiInset()
		height = top.Y
	end
	root.Position = UDim2.fromOffset(0, height)
	root.Size = UDim2.new(1, 0, 1, -height)
	overlay.Position, overlay.Size = root.Position, root.Size
end
inset()
pcall(function()
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(inset)
end)

gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
Layout.start(root)

for _, kind in { "Health", "Backpack", "EmotesMenu", "PlayerList" } do
	pcall(function()
		StarterGui:SetCoreGuiEnabled((Enum.CoreGuiType :: any)[kind], false)
	end)
end
-- Chat stays on the top bar, but closed so it does not cover the app.
task.spawn(function()
	for _ = 1, 5 do
		if pcall(StarterGui.SetCore, StarterGui, "ChatActive", false) then
			break
		end
		task.wait(1)
	end
end)
pcall(function()
	(RunService :: any):Set3dRenderingEnabled(false)
end)

App.start(root, overlay)
