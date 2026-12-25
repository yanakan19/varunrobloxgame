--!strict
-- One computer player, whatever the level: it draws to 16 and stops on 17. It lets
-- the player act first, unless they are still thinking with little time left.
local Rules = require("./Rules")

local Cpu = {}

local STOP_ON = 17

function Cpu.next(state: Rules.State, seat: number, _level: string, rng: any, now: number): (number, any?)
	if state.done or state.phase ~= "play" or state.stopped[seat] then
		return 0.2, nil
	end
	if not state.stopped[3 - seat] and now - state.phaseAt < Rules.PLAY - Rules.AFTER then
		return 0.25, nil
	end
	local draw = Rules.total(state.hands[seat]) < STOP_ON
	return rng:range(0.5, 0.8), { round = state.round, move = if draw then "draw" else "stop" }
end

return Cpu
