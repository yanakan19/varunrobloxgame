--!strict
-- Short interface sounds. They ship inside the Roblox client, so nothing to upload.
local SoundService = game:GetService("SoundService")

export type Cue = "tap" | "place" | "good" | "bad" | "turn" | "win" | "lose"

local CUES: { [Cue]: { id: string, volume: number, speed: number } } = {
	tap = { id = "rbxasset://sounds/clickfast.wav", volume = 0.25, speed = 1 },
	place = { id = "rbxasset://sounds/snap.mp3", volume = 0.3, speed = 1.1 },
	good = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.3, speed = 1.2 },
	bad = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.25, speed = 0.6 },
	turn = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.2, speed = 0.9 },
	win = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.45, speed = 1.5 },
	lose = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.35, speed = 0.45 },
}

local Sound = { enabled = true }
local made: { [Cue]: Sound } = {}

function Sound.play(cue: Cue)
	if not Sound.enabled then
		return
	end
	local sound = made[cue]
	if not sound then
		local info = CUES[cue]
		sound = Instance.new("Sound")
		sound.Name = cue
		sound.SoundId = info.id
		sound.Volume = info.volume
		sound.PlaybackSpeed = info.speed
		sound.Parent = SoundService
		made[cue] = sound
	end
	sound:Play()
end

return Sound
