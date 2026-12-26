--!strict
-- Talking to other servers: memory stores, messaging and retries. All of it can
-- fail or be unavailable (Studio, outages), so nothing here ever errors.
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")

local Cloud = {}

Cloud.jobId = if game.JobId ~= "" then game.JobId else "studio-" .. HttpService:GenerateGUID(false)
Cloud.private = game.PrivateServerId ~= ""

local SHARED_TOPIC = "mg"
local listeners: { [string]: (message: any) -> () } = {}

function Cloud.try(what: string, fn: () -> ...any): (boolean, any)
	local results = table.pack(pcall(fn))
	if not results[1] then
		warn(`[Cloud] {what}: {results[2]}`)
	end
	return results[1], results[2]
end

-- Waits 1, 2, 4... seconds between attempts.
function Cloud.retry(what: string, attempts: number, fn: () -> ...any): (boolean, any)
	for attempt = 1, attempts do
		local ok, result = Cloud.try(what, fn)
		if ok then
			return true, result
		end
		if attempt < attempts then
			task.wait(2 ^ (attempt - 1))
		end
	end
	return false, nil
end

local function topic(jobId: string): string
	return "mg-" .. jobId
end

local function publish(name: string, message: any)
	task.spawn(function()
		Cloud.retry("publish " .. tostring(message.t), 3, function()
			MessagingService:PublishAsync(name, message)
			return nil
		end)
	end)
end

-- To one server.
function Cloud.send(jobId: string, message: any)
	publish(topic(jobId), message)
end

-- To every server.
function Cloud.broadcast(message: any)
	message.from = Cloud.jobId
	publish(SHARED_TOPIC, message)
end

function Cloud.on(kind: string, listener: (message: any) -> ())
	listeners[kind] = listener
end

local function receive(envelope: any)
	local message = envelope.Data
	if type(message) == "table" and listeners[message.t] and message.from ~= Cloud.jobId then
		Cloud.try("message " .. message.t, function()
			listeners[message.t](message)
		end)
	end
end

function Cloud.start()
	for _, name in { SHARED_TOPIC, topic(Cloud.jobId) } do
		task.spawn(function()
			Cloud.retry("subscribe " .. name, 5, function()
				return MessagingService:SubscribeAsync(name, receive)
			end)
		end)
	end
end

return Cloud
