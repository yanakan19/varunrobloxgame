--!strict
-- Keyboard input for games. Roblox's own scripts claim some keys (I and O zoom the
-- camera), so games bind theirs above those rather than listening for leftovers.
-- Bound keys stay quiet while someone is typing in chat or a text box.
local ContextActionService = game:GetService("ContextActionService")

local Maid = require(script.Parent.Maid)

local Keys = {}

local bindings = 0

-- Keys.bind(maid, { Enum.KeyCode.Return }, function(key) end)
-- `released` is for keys that do something for as long as they are held.
function Keys.bind(
	maid: Maid.Maid,
	keys: { Enum.KeyCode },
	pressed: (Enum.KeyCode) -> (),
	released: ((Enum.KeyCode) -> ())?
)
	bindings += 1
	local name = "Keys" .. bindings
	ContextActionService:BindActionAtPriority(
		name,
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				pressed(input.KeyCode)
			elseif released and (state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel) then
				released(input.KeyCode)
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		table.unpack(keys)
	)
	maid:add(function()
		ContextActionService:UnbindAction(name)
	end)
end

-- A to Z, for word games.
function Keys.letters(): { Enum.KeyCode }
	local letters = {}
	for byte = string.byte("A"), string.byte("Z") do
		table.insert(letters, (Enum.KeyCode :: any)[string.char(byte)])
	end
	return letters
end

return Keys
