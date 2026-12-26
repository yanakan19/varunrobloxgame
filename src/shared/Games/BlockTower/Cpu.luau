--!strict
-- Picks a safe block, pulls it more or less steadily and times its drop more or
-- less well. It reads only what both players see.
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Rules = require("./Rules")

local Cpu = {}

type Skill = {
	pick: number, -- chooses among this many of the cheapest blocks
	quick: number, -- shortest eighth of a pull
	slow: number, -- longest
	spread: number, -- typical timing error of a drop, in seconds
}

local SKILL: { [string]: Skill } = {
	easy = { pick = 30, quick = 0.035, slow = 0.175, spread = 0.24 },
	medium = { pick = 14, quick = 0.095, slow = 0.2, spread = 0.095 },
	hard = { pick = 2, quick = 0.14, slow = 0.2, spread = 0.035 },
}

function Cpu.next(state: Rules.State, seat: number, level: Types.Level, rng: any, now: number): (number, any?)
	if state.fallen ~= 0 or state.turn ~= seat then
		return 0.5, nil
	end
	local skill = SKILL[level]
	if state.phase == "pull" then
		local options: { { layer: number, slot: number, cost: number } } = {}
		for layer = 1, #state.layers - 2 do
			for slot = 1, 3 do
				if state.layers[layer][slot] then
					local cost, falls = Rules.cost(state.layers, layer, slot)
					if not falls then
						table.insert(options, { layer = layer, slot = slot, cost = cost + rng:float() * 0.1 })
					end
				end
			end
		end
		local layer, slot = Rules.safest(state.layers)
		if #options > 0 then
			table.sort(options, function(a: { cost: number }, b: { cost: number })
				return a.cost < b.cost
			end)
			local choice = options[math.floor(rng:float() * math.min(skill.pick, #options)) + 1]
			layer, slot = choice.layer, choice.slot
		end
		local steps, total = {}, 0
		for i = 1, Rules.STEPS do
			steps[i] = rng:range(skill.quick, skill.slow)
			total += steps[i]
		end
		-- think, then the time the pull takes
		return rng:range(0.9, 1.4) + total, { kind = "pull", layer = layer, slot = slot, steps = steps }
	end
	-- A pass of its place that leaves a moment to watch, counted from when the
	-- block set off, so that asking again later aims at the same one.
	local speed = Rules.speed(state.moves)
	local at = state.from + Rules.REACH / speed
	while at < state.from + 1 do
		at += 2 * Rules.REACH / speed
	end
	-- three uniforms added make a fair bell curve with a standard deviation of a half
	local bell = rng:float() + rng:float() + rng:float() - 1.5
	at = math.max(at + bell * 2 * skill.spread, state.from + 0.3)
	while at < now - 0.5 do
		at += 2 * Rules.REACH / speed -- too late for that one
	end
	return math.max(0, at - now), { kind = "drop", at = at }
end

return Rounds.cpu(Cpu)
