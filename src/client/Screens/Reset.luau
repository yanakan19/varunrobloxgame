--!strict
-- The paid reset, in Settings: what goes and what stays, type RESET, then Roblox's
-- own payment box. The server resets only when Roblox says it was paid.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Common = require(script.Parent.Common)
local Prices = require(script.Parent.Prices)
local Sheets = require(script.Parent.Sheets)
local Net = require(script.Parent.Parent.Core.Net)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Shop = require(game:GetService("ReplicatedStorage").Shared.Shop)

local Reset = {}

local function ask(app: any, item: Shop.Item)
	Common.popup("Reset", "Reset progress?", function(content, sheet)
		local function words(text: string, size: number, token: Theme.Token, order: number)
			Common.lines(text, size, token, { LayoutOrder = order, Parent = content })
		end
		words("This goes", Theme.Size.Body, "opp", 1)
		words(
			"Level, XP, records, bests, match history, earned flairs and leaderboard places",
			Theme.Size.Label,
			"text",
			2
		)
		words("This stays", Theme.Size.Body, "good", 3)
		words("Everything you bought, favourites and settings", Theme.Size.Label, "text", 4)
		words("A copy is kept for 7 days, so you can undo once, free.", Theme.Size.Label, "quiet", 5)
		words("Type RESET to carry on", Theme.Size.Label, "quiet", 6)
		local field = Kit.new("TextBox", {
			Name = "Word",
			Size = UDim2.new(1, -2 * Theme.Outline, 0, 52),
			LayoutOrder = 7,
			Corner = Theme.Corner.button,
			Text = "",
			PlaceholderText = "RESET",
			ClearTextOnFocus = false,
			TextSize = Theme.Size.Heading,
			FontFace = Theme.Title,
			Theme = { BackgroundColor3 = "well", TextColor3 = "text", PlaceholderColor3 = "quiet" },
			Parent = content,
		})
		Kit.outline(field)
		local function typed(): boolean
			return string.upper((string.gsub(field.Text, "%s", ""))) == "RESET"
		end
		local pay: TextButton
		local price = Prices.text(item)
		pay = Common.button(if price then `Reset for {price}` else "Reset", "plain", function()
			if not typed() then
				return
			end
			sheet.close()
			local ok = pcall(function()
				MarketplaceService:PromptProductPurchase(Players.LocalPlayer, item.id)
			end)
			if not ok then
				app.toast("Roblox cannot open the purchase right now.")
			end
		end, { Name = "Pay", LayoutOrder = 8, Parent = content })
		local function enable()
			pay.Interactable = typed()
			Theme.bind(pay, { TextColor3 = if typed() then "opp" else "quiet" })
		end
		sheet.maid:add(field:GetPropertyChangedSignal("Text"):Connect(enable))
		enable()
		Common.button("Keep my progress", "main", sheet.close, {
			Name = "Keep",
			LayoutOrder = 9,
			Parent = content,
		})
	end)
end

local function undo(app: any)
	Sheets.confirm(
		"Undo the reset?",
		"Your old progress comes back and anything since the reset is replaced. You can do this once.",
		"Undo Reset",
		"Not Now",
		function()
			task.spawn(function()
				local reply = Net.call("UndoReset", {})
				if reply.ok then
					app.toast("Your progress is back.")
				else
					app.toast(reply.err or "That did not work. Try again.")
				end
			end)
		end
	)
end

-- Adds the rows there are to `parent`: none until the reset is on sale.
function Reset.rows(parent: Instance, app: any, order: number)
	local item = Shop.item("reset") :: Shop.Item
	local shop: any = Store.get("shop")
	local untilTime: number? = shop and shop.undoUntil
	if untilTime and untilTime > os.time() then
		local days = math.max(1, math.ceil((untilTime - os.time()) / 86400))
		Common.button(`Undo Reset ({days} {if days == 1 then "day" else "days"} left)`, "plain", function()
			undo(app)
		end, { Name = "UndoReset", LayoutOrder = order, TextSize = Theme.Size.Body, Parent = parent })
	end
	if item.id > 0 then
		local price = Prices.text(item)
		local label = if price then `Reset All Progress · {price}` else "Reset All Progress"
		local button = Common.button(label, "plain", function()
			ask(app, item)
		end, { Name = "ResetAll", LayoutOrder = order + 1, TextSize = Theme.Size.Body, Parent = parent })
		Theme.bind(button, { TextColor3 = "opp" })
	end
end

return Reset
