--!strict
-- Plays the other side's aiming back, before their shot is drawn (shared/Watch).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Motion = require(script.Parent.Parent.Ui.Motion)
local Watch = require(ReplicatedStorage.Shared.Watch)
local Types = require(ReplicatedStorage.Shared.Types)

local BEAT = 0.15 -- the last look, before the shot goes

local Replay = {}

-- Calls `draw` with each sample while `current` holds. Yields. False when there was
-- nothing to show, movement is turned down, or it was abandoned.
function Replay.play(
	gameId: string,
	events: { Types.Event },
	current: () -> boolean,
	draw: (sample: { number }) -> ()
): boolean
	if Motion.reduced() then
		return false
	end
	for _, event in events do
		if event.kind ~= "watch" then
			continue
		end
		local data: { number } = event.data
		local length = Watch.seconds(gameId, data)
		if length <= 0 then
			return false
		end
		local began = os.clock()
		while current() do
			local time = math.min(os.clock() - began, length)
			draw(Watch.read(gameId, data, time))
			if time >= length then
				task.wait(BEAT)
				return current()
			end
			task.wait()
		end
		return false
	end
	return false
end

return Replay
