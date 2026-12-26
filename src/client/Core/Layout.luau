--!strict
-- How big the app is right now. Screens ask here instead of reading the camera.
local Layout = {}

Layout.COLUMN = 880
Layout.PAGE = 1600 -- menu pages on wide screens
Layout.WIDE = 760

local root: GuiObject? = nil

function Layout.start(frame: GuiObject)
	root = frame
end

function Layout.size(): Vector2
	local size = if root then root.AbsoluteSize else Vector2.zero
	return if size.X > 0 then size else Vector2.new(390, 786)
end

function Layout.wide(): boolean
	return Layout.size().X >= Layout.WIDE
end

-- Calls `fn` now and whenever the size changes. Returns the connection.
function Layout.watch(fn: () -> ()): RBXScriptConnection
	local connection = (root :: GuiObject):GetPropertyChangedSignal("AbsoluteSize"):Connect(fn)
	fn()
	return connection
end

return Layout
