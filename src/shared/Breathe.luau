--!strict
-- Call now and then inside long calculations. On a device it lets a frame be drawn;
-- in plain Luau (the unit tests) it does nothing.
return function()
	if type(task) == "table" and coroutine.isyieldable() then
		task.wait()
	end
end
