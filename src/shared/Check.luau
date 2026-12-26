--!strict
-- Guards for anything a client sends. All of them are safe on any value.
local Check = {}

function Check.int(value: unknown, low: number, high: number): boolean
	return type(value) == "number" and value == math.floor(value) and value >= low and value <= high
end

function Check.number(value: unknown, low: number, high: number): boolean
	return type(value) == "number" and value == value and value >= low and value <= high
end

function Check.text(value: unknown, maxLength: number): boolean
	return type(value) == "string" and #value <= maxLength
end

return Check
