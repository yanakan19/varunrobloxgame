--!nocheck
-- Entry point used by the generated bundle.
local D = require("./datatypes")
local W = require("./world")
require("./services")
require("./cloud")
require("./input")
require("./shot")
local J = require("./json")

local function matchesAny(s, filter)
	return filter == "" or s:find(filter, 1, true) ~= nil
end

return function(bundle)
	W.sources = bundle.sources
	W.shots = bundle.shots
	local passed, failed = 0, 0
	local started = os.clock()

	-- Spec code sees plain datatypes on the test thread, and the context's globals
	-- (game, workspace, task, Instance, ...) whenever it runs inside a context (ctx:run, callbacks).
	local specBase = setmetatable({ print = print, warn = print, os = os }, { __index = W.baseGlobals })
	local specEnv = setmetatable({}, {
		__index = function(_, k)
			if k ~= "print" and k ~= "warn" then
				local ctx = W.threadCtx[coroutine.running()]
				if ctx then
					local v = ctx.globals[k]
					if v ~= nil then
						return v
					end
				end
			end
			return specBase[k]
		end,
	})

	for _, spec in bundle.specs do
		local tests = {}
		local t = {}
		function t.test(name, fn)
			table.insert(tests, { name = name, fn = fn })
		end
		function t.ok(v, msg)
			if not v then
				error(msg or "expected a truthy value", 2)
			end
			return v
		end
		local function deepEq(a, b)
			if a == b then
				return true
			end
			if type(a) ~= "table" or type(b) ~= "table" or D.rbxtype(a) or D.rbxtype(b) then
				return false
			end
			for k, v in a do
				if not deepEq(v, b[k]) then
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
		local function show(v)
			if type(v) == "table" and not D.rbxtype(v) then
				local ok, s = pcall(J.encode, v)
				if ok then
					return s
				end
			end
			return type(v) == "string" and string.format("%q", v) or tostring(v)
		end
		function t.eq(a, b, msg)
			if not deepEq(a, b) then
				error(`{msg and msg .. ": " or ""}expected {show(b)}, got {show(a)}`, 2)
			end
		end
		function t.near(a, b, eps, msg)
			local d
			if type(a) == "number" then
				d = math.abs(a - b)
			else
				d = (a - b).Magnitude
			end
			if d > (eps or 1e-6) then
				error(
					`{msg and msg .. ": " or ""}expected {tostring(b)} +- {eps or 1e-6}, got {tostring(a)}`,
					2
				)
			end
		end
		function t.throws(fn, pattern)
			local ok, err = pcall(fn)
			if ok then
				error("expected an error", 2)
			end
			if pattern and not tostring(err):find(pattern, 1, true) then
				error(`error "{err}" does not contain "{pattern}"`, 2)
			end
			return err
		end
		t.World = { new = W.new }
		t.sources = bundle.sources -- for specs that check the source itself
		t.extra = bundle.extras

		local fn, err = loadstring(spec.source, "@" .. spec.path)
		local ok = fn ~= nil
		if ok then
			setfenv(fn, setmetatable({}, { __index = specEnv }))
			ok, err = xpcall(function()
				fn()(t)
			end, debug.traceback)
		end
		if not ok then
			failed += 1
			print(`FAIL {spec.path} (load)\n{err}`)
			continue
		end

		for _, test in tests do
			if not (matchesAny(spec.path, bundle.filter) or matchesAny(test.name, bundle.filter)) then
				continue
			end
			W.current = {}
			local t0 = os.clock()
			local good, e = xpcall(test.fn, function(m)
				return `{m}\n{debug.traceback()}`
			end)
			local errors = 0
			for _, world in W.current do
				if not world.expected then
					errors += #world.errors
				end
			end
			W.current = {}
			local secs = string.format("%.2fs", os.clock() - t0)
			if good and errors == 0 then
				passed += 1
				print(`PASS {spec.path} :: {test.name} ({secs})`)
			else
				failed += 1
				print(`FAIL {spec.path} :: {test.name} ({secs})`)
				if not good then
					print(e)
				end
				if errors > 0 then
					print(`  {errors} uncollected world error(s), printed above`)
				end
			end
		end
	end
	print(`\n{passed} passed, {failed} failed ({string.format("%.2fs", os.clock() - started)})`)
	print(`@@RESULT@@{passed}@@{failed}`)
end
