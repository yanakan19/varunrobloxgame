--!strict
-- The computer player. It reads only what is on screen: the puck and the mallets,
-- a moment late as eyes are, and moves no faster than its level allows.
local Physics = require("./Physics")

local Cpu = {}

export type Skill = {
	every: number, -- seconds between moves
	late: number, -- how old the puck it sees is
	speed: number, -- mallet, units a second
	miss: number, -- how far off it aims and guesses
}

Cpu.skills = {
	easy = { every = 0.11, late = 0.18, speed = 0.97, miss = 0.35 },
	medium = { every = 0.09, late = 0.14, speed = 1.3, miss = 0.25 },
	hard = { every = 0.083, late = 0.12, speed = 1.5, miss = 0.21 },
} :: { [string]: Skill }

-- One guess per touch of the puck, so it commits to it and does not dither.
local guesses: { [any]: { [number]: { hits: number, off: number, aim: number } } } = setmetatable(
	{},
	{ __mode = "k" }
) :: any

local function guess(state: any, seat: number, hits: number, rng: any, miss: number)
	local mine = guesses[state]
	if not mine then
		mine = {}
		guesses[state] = mine
	end
	local g = mine[seat]
	if not g or g.hits ~= hits then
		-- a shot for one side of the goal or the other
		local corner = if rng:chance(0.5) then 0.18 else -0.18
		g = { hits = hits, off = rng:range(-miss, miss), aim = corner + rng:range(-miss, miss) }
		mine[seat] = g
	end
	return g
end

-- Where the puck will cross the line y = `line`, side walls counted.
local function crossing(x: number, y: number, vx: number, vy: number, line: number): number
	local at = x + vx * (line - y) / vy
	local low, high = Physics.PUCK, Physics.WIDTH - Physics.PUCK
	for _ = 1, 4 do
		if at < low then
			at = 2 * low - at
		elseif at > high then
			at = 2 * high - at
		end
	end
	return at
end

function Cpu.play(state: any, seat: number, skill: Skill, rng: any, now: number): (number, any?)
	if state.over then
		return 0.3, nil
	end
	local puck = Physics.copy(state.base)
	Physics.run(puck, state.keys, now - skill.late)
	local own = state.keys[seat]
	local last = own[#own]
	-- Work in "my half is the low one".
	local long = Physics.LENGTH
	local flip = seat == 2
	local px, py = puck.x, if flip then long - puck.y else puck.y
	local vx, vy = puck.vx, if flip then -puck.vy else puck.vy
	local mx, my = last.x, if flip then long - last.y else last.y
	-- The eye makes up part of the lag by following the movement.
	px, py = px + vx * skill.late * 0.5, py + vy * skill.late * 0.5
	local g = guess(state, seat, puck.hits, rng, skill.miss)
	local tx, ty = 0.5, 0.2
	local reach = Physics.PUCK + Physics.MALLET
	if puck.goalAt < 0 then
		if py < long / 2 and vy > -0.7 then
			-- Behind the puck first, then through it towards the far goal.
			local gx, gy = 0.5 + g.aim - px, long - py
			local d = math.sqrt(gx * gx + gy * gy)
			local ux, uy = gx / d, gy / d
			local bx, by = px - ux * (reach + 0.03), py - uy * (reach + 0.03)
			local ex, ey = mx - bx, my - by
			if my < py - 0.04 and ex * ex + ey * ey < 0.02 then
				tx, ty = px + ux * 0.12 + g.off * 0.4, py + uy * 0.12
			elseif my > py - 0.02 and math.abs(mx - px) < reach + 0.02 then
				-- in front of it: go round, or it goes into our own goal
				tx, ty = px + (if px > 0.5 then -1 else 1) * (reach + 0.05), py - reach
			else
				tx, ty = bx, by
			end
		elseif vy < -0.05 then
			ty = 0.2
			tx = crossing(px, py, vx, vy, ty) + g.off
		else
			tx, ty = 0.5 + (px - 0.5) * 0.5 + g.off * 0.5, 0.25
		end
	end
	local dx, dy = tx - mx, ty - my
	local far = math.sqrt(dx * dx + dy * dy)
	local most = skill.speed * skill.every
	if far < 0.005 then
		return skill.every, nil
	end
	if far > most then
		tx, ty = mx + dx * most / far, my + dy * most / far
	end
	local x, y = Physics.clamp(seat, tx, if flip then long - ty else ty)
	return skill.every, { x = x, y = y }
end

function Cpu.next(state: any, seat: number, level: string, rng: any, now: number): (number, any?)
	return Cpu.play(state, seat, Cpu.skills[level] or Cpu.skills.medium, rng, now)
end

return Cpu
