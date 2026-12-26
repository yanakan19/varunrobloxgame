--!strict
-- What each player owns, and the paid reset. Ownership comes only from Roblox, asked
-- here: a confirmed pass is remembered in the profile, so Roblox being down never
-- takes it away, and nothing a client says is taken as proof.
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Matches = require(script.Parent.Matches)
local Net = require(script.Parent.Net)
local Profiles = require(script.Parent.Profiles)
local Records = require(script.Parent.Records)
local Rooms = require(script.Parent.Rooms)
local Catalog = require(ReplicatedStorage.Shared.Shop)
local Types = require(ReplicatedStorage.Shared.Types)

local TRIES = 3 -- asking about a pass as someone joins
-- After a purchase Roblox can go on saying no for a while.
local CONFIRM = { 0, 1, 2, 4, 8, 16, 30 }
local SAVE_WAIT = 30

local Shop = {}

local confirmed: { [number]: { [string]: boolean } } = {} -- this visit
local checking: { [string]: boolean } = {}
local resetting: { [number]: boolean } = {}

local function bought(userId: number): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local data = Profiles.data(userId)
	if data then
		for key, value in data.owned do
			out[key] = value or nil
		end
	end
	for key in confirmed[userId] or {} do
		out[key] = true
	end
	return out
end

function Shop.owns(userId: number, key: string): boolean
	return Catalog.covers(bought(userId), key)
end

-- What the client is told: everything that may be used, and what is switched on.
function Shop.view(userId: number): Types.ShopState
	local mine = bought(userId)
	local owned: { [string]: boolean } = {}
	for _, item in Catalog.items do
		if Catalog.covers(mine, item.key) then
			owned[item.key] = true
		end
	end
	local data = Profiles.data(userId)
	local backup = data and data.backup
	return {
		owned = owned,
		styles = if data then table.clone(data.styles) else {},
		undoUntil = if backup and os.time() < backup.expires then backup.expires else nil,
	}
end

local function push(userId: number, progress: boolean?)
	local state: any = Shop.view(userId)
	state.progress = progress
	Net.push(userId, "shop", state)
end

local function grant(userId: number, key: string)
	local mine = confirmed[userId] or {}
	confirmed[userId] = mine
	mine[key] = true
	local data = Profiles.data(userId)
	if data then
		data.owned[key] = true
		if key == "supporter" then
			Records.earn(data)
		end
	end
	push(userId)
end

-- Asks Roblox about one pass until it says yes, or the waits run out. An error is
-- not a no: nothing is ever taken away here.
local function check(userId: number, key: string, waits: { number }, untilYes: boolean): boolean
	local item = Catalog.item(key)
	-- A confirmation is never turned away by an ordinary ask that is under way.
	local token = `{userId}:{key}:{untilYes}`
	if not item or item.kind ~= "pass" or item.id <= 0 or checking[token] then
		return false
	end
	checking[token] = true
	local owns = false
	for _, seconds in waits do
		if seconds > 0 then
			task.wait(seconds)
		end
		if not Net.player(userId) then
			break
		end
		local ok, answer =
			pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, userId, item.id)
		if ok and answer == true then
			owns = true
			grant(userId, key)
		end
		if ok and (owns or not untilYes) then
			break
		end
	end
	checking[token] = nil
	return owns
end

-- Every pass not already known to be theirs.
local function refresh(userId: number)
	local waits = {}
	for try = 1, TRIES do
		waits[try] = if try == 1 then 0 else 2 ^ (try - 1)
	end
	local mine = bought(userId)
	for _, item in Catalog.items do
		if item.kind == "pass" and item.id > 0 and not mine[item.key] then
			task.spawn(check, userId, item.key, waits, false)
		end
	end
end

function Shop.join(userId: number)
	refresh(userId)
end

function Shop.forget(userId: number)
	confirmed[userId] = nil
end

-- The real data has arrived: put what was confirmed meanwhile into it.
function Shop.loaded(userId: number, data: Profiles.Data)
	for key in confirmed[userId] or {} do
		data.owned[key] = true
	end
	push(userId)
end

local function purchased(player: Player, passId: number, wasPurchased: boolean)
	local item = Catalog.byId("pass", passId)
	if not wasPurchased or not item then
		return
	end
	local userId = player.UserId
	if bought(userId)[item.key] or checking[`{userId}:{item.key}:true`] then
		return
	end
	if check(userId, item.key, CONFIRM, true) then
		Net.toast(userId, `{item.name} is yours. Thank you!`)
	else
		Net.toast(userId, "Roblox hasn't confirmed that yet. It will be here when you rejoin.")
	end
end

local function saved(userId: number, purchaseId: string): boolean
	return Profiles.saved(userId, function(data: any)
		return data.purchases ~= nil and data.purchases[purchaseId] ~= nil
	end, SAVE_WAIT)
end

local function announce(userId: number)
	Rooms.refresh(userId)
	push(userId, true)
end

-- The paid reset. Granted only once the reset is saved. The purchase's id goes into
-- the profile with it, so being asked again never resets twice.
local function reset(userId: number, purchaseId: string): boolean
	local data = Profiles.data(userId)
	if not data or not Profiles.loaded(userId) then
		return false
	end
	if data.purchases[purchaseId] then
		return saved(userId, purchaseId)
	end
	local previous = data.backup
	if Matches.busy(userId) or not Records.reset(userId) then
		return false
	end
	data.purchases[purchaseId] = os.time()
	if saved(userId, purchaseId) then
		announce(userId)
		Net.toast(userId, "Your progress has been reset. Undo is in Settings for 7 days.")
		return true
	end
	-- Not saved, so nothing changes. If it cannot be put back (a match has started),
	-- the id stays, and the next ask only has to see it saved.
	if Records.restore(userId) then
		data.purchases[purchaseId] = nil
		data.backup = previous
	end
	announce(userId)
	Net.toast(userId, "The reset couldn't be saved. Roblox has been told it was not delivered.")
	return false
end

local function receipt(info: any): Enum.ProductPurchaseDecision
	local userId: number = info.PlayerId
	local item = Catalog.byId("product", info.ProductId)
	if not item or item.key ~= "reset" or resetting[userId] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	resetting[userId] = true
	local ran, done = pcall(reset, userId, tostring(info.PurchaseId))
	resetting[userId] = nil
	if not ran then
		warn(`[Shop] reset failed: {done}`)
	end
	return if ran and done
		then Enum.ProductPurchaseDecision.PurchaseGranted
		else Enum.ProductPurchaseDecision.NotProcessedYet
end

local function use(player: Player, payload: any): (any, string?)
	local userId = player.UserId
	local item = Catalog.item(payload.item)
	local on: any = payload.on
	local section = item and item.section
	if
		not item
		or (section ~= "theme" and section ~= "style" and section ~= "effect")
		or type(on) ~= "boolean"
	then
		return nil, "Bad request"
	end
	local data = Profiles.data(userId)
	if not data then
		return nil, "Still joining. Try again."
	end
	if not Shop.owns(userId, item.key) then
		return nil, "You don't own that yet"
	end
	if item.section == "theme" then
		Profiles.changeSettings(userId, { theme = if on then item.key else "light" })
	else
		data.styles[item.key] = if on then true else nil
		Rooms.refresh(userId)
	end
	local reply: any = Shop.view(userId)
	reply.theme = data.settings.theme
	return reply
end

function Shop.init()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(purchased)
	MarketplaceService.ProcessReceipt = receipt
	Net.handle("ShopUse", use)
	-- Opening the Shop asks again about anything Roblox could not answer before.
	Net.handle("ShopRefresh", function(player)
		refresh(player.UserId)
		return Shop.view(player.UserId)
	end)
	Net.handle("UndoReset", function(player)
		local userId = player.UserId
		if Matches.busy(userId) or resetting[userId] then
			return nil, "Finish your game first"
		end
		if not Records.restore(userId) then
			return nil, "There is nothing to undo"
		end
		announce(userId)
		return Shop.view(userId)
	end)
	Rooms.mayReact = function(userId: number, index: number)
		return index <= #Catalog.MESSAGES or Shop.owns(userId, "messages")
	end
end

return Shop
