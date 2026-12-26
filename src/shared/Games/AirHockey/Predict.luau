--!strict
-- What one screen believes is on the table right now: the server's settled puck,
-- stepped forward with its own mallet (known at once) and the other's last points.
local Physics = require("./Physics")

local Predict = {}
Predict.__index = Predict

-- Without news the screen moves its own starting point along, so a long quiet
-- spell costs no more than a short one.
local KEEP = 1

export type Predict = typeof(setmetatable(
	{} :: {
		seat: number,
		base: Physics.Puck,
		keys: { { Physics.Key } },
	},
	Predict
))

local function copyKeys(list: { any }): { Physics.Key }
	local out: { Physics.Key } = {}
	for i, key in list do
		out[i] = { t = key.t, x = key.x, y = key.y }
	end
	return out
end

function Predict.new(seat: number, view: any): Predict
	return setmetatable({
		seat = seat,
		base = Physics.copy(view.base),
		keys = { copyKeys(view.keys[1]), copyKeys(view.keys[2]) },
	}, Predict)
end

-- A newer word from the server. Own points are kept: they are ahead of it.
function Predict.adopt(self: Predict, view: any)
	self.base = Physics.copy(view.base)
	self.keys[3 - self.seat] = copyKeys(view.keys[3 - self.seat])
end

-- A point of our own that has been sent to the server.
function Predict.sent(self: Predict, t: number, x: number, y: number)
	table.insert(self.keys[self.seat], { t = t, x = x, y = y })
end

-- The puck at time `t`, with our mallet at `live` (not yet sent) if given.
function Predict.head(self: Predict, t: number, live: Physics.Key?): Physics.Puck
	Physics.run(self.base, self.keys, t - KEEP)
	Physics.prune(self.keys[self.seat], self.base.n / Physics.HZ)
	local own = self.keys[self.seat]
	local added = live ~= nil and live.t > own[#own].t
	if added then
		table.insert(own, live :: Physics.Key)
	end
	local head = Physics.copy(self.base)
	Physics.run(head, self.keys, t)
	if added then
		table.remove(own)
	end
	return head
end

return Predict
