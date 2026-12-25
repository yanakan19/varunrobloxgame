--!strict
-- Tiny test runner. Each spec runs on its own: `luau tests/unit/X.spec.luau`.
local Rng = require("../../src/shared/Rng")

local t = {}
local failed, passed = 0, 0

function t.test(name: string, fn: () -> ())
	local ok, err = xpcall(fn, function(e)
		return tostring(e) .. "\n" .. debug.traceback()
	end)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL  " .. name .. "\n" .. tostring(err))
	end
end

function t.ok(value: any, message: string?)
	if not value then
		error(message or "expected a truthy value", 2)
	end
end

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function show(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for k, v in value do
		table.insert(parts, tostring(k) .. "=" .. show(v))
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

function t.eq(actual: any, expected: any, message: string?)
	if not same(actual, expected) then
		error(`{message or "not equal"}: got {show(actual)}, expected {show(expected)}`, 2)
	end
end

-- Values no rules module may crash on or accept.
t.hostile = {
	false,
	0,
	-1,
	1.5,
	0 / 0,
	math.huge,
	-math.huge,
	"",
	"1",
	{},
	{ cell = "1" },
	{ cell = 0 / 0 },
	{ cell = math.huge },
	{ {} },
} :: { any }

function t.rejectsHostile(rules: any, state: any, seat: number)
	t.ok(rules.validate(state, seat, nil, 0) == false, "accepted nil")
	for _, value in t.hostile do
		t.ok(rules.validate(state, seat, value, 0) == false, "accepted " .. show(value))
	end
end

-- States and events must survive a RemoteEvent: string keys, or gapless arrays.
function t.serialisable(value: any, path: string?)
	local where = path or "value"
	local kind = type(value)
	if kind ~= "table" then
		t.ok(
			kind == "nil" or kind == "number" or kind == "string" or kind == "boolean",
			where .. " is a " .. kind
		)
		return
	end
	local strings, numbers = 0, 0
	for k, v in value do
		if type(k) == "string" then
			strings += 1
		else
			t.ok(type(k) == "number", where .. " has a " .. type(k) .. " key")
			numbers += 1
		end
		t.serialisable(v, where .. "." .. tostring(k))
	end
	t.ok(strings == 0 or numbers == 0, where .. " mixes string and number keys")
	t.ok(numbers == #value, where .. " has gaps")
end

-- Plays CPU against CPU to the end. Returns the result and match seconds.
function t.playout(
	rules: any,
	cpu: any,
	levels: { string },
	seed: number,
	maxSteps: number?,
	options: any,
	watch: ((any, number) -> ())?
): (any, number)
	local rng = Rng.new(seed)
	local state = rules.new(seed, 1 + seed % 2, options)
	local now = 0
	local wake = { 0, 0 }
	local queued: { any } = { false, false }
	for _ = 1, maxSteps or 20000 do
		local result = rules.result(state)
		if result then
			return result, now
		end
		local turn = rules.turn(state)
		for seat = 1, 2 do
			if (turn == 0 or turn == seat) and now >= wake[seat] then
				if queued[seat] and rules.validate(state, seat, queued[seat], now) then
					local events = rules.apply(state, seat, queued[seat], now)
					t.serialisable(events, "events")
					t.serialisable(rules.view(state, 1), "view")
					t.serialisable(rules.view(state, 2), "view")
				elseif queued[seat] and turn == seat then
					error("CPU chose an illegal move: " .. show(queued[seat]))
				end
				queued[seat] = false
				if not rules.result(state) and (turn == 0 or rules.turn(state) == seat) then
					local wait, action = cpu.next(state, seat, levels[seat], rng, now)
					queued[seat], wake[seat] = action or false, now + math.max(wait, 0.05)
				end
				break
			end
		end
		if watch then
			watch(state, now)
		end
		now += 0.1
		if not rules.result(state) then
			if rules.tick then
				rules.tick(state, now)
			end
			local limit = if rules.clock then rules.clock(state) else rules.duration
			if limit and now >= limit then
				rules.finish(state, now)
				-- The engine drops a match whose clock stands still after `finish`.
				if rules.clock and not rules.result(state) then
					t.ok(rules.clock(state) > limit, "the clock did not move on")
				end
			end
		end
	end
	error("match never finished")
end

function t.done()
	print(`{passed} passed, {failed} failed`)
	if failed > 0 then
		error("tests failed", 0)
	end
end

return t
