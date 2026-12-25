--!strict
-- The version history. It also opens by itself once after an update.
local Common = require(script.Parent.Common)
local Net = require(script.Parent.Parent.Core.Net)
local Store = require(script.Parent.Parent.Core.Store)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)

local Versions = require(game:GetService("ReplicatedStorage").Shared.Versions) :: any

local WhatsNew = {}

function WhatsNew.latest(): string
	return Versions[1].version
end

function WhatsNew.open()
	Common.popup("WhatsNewSheet", "What's New", function(content)
		for i, entry in Versions do
			local block = Kit.group({
				Name = "Version" .. entry.version,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = i,
				Parent = content,
			}, { Kit.stack("y", Theme.Gap.xs) })
			Common.lines(entry.title, Theme.Size.Heading, nil, { LayoutOrder = 1, Parent = block })
			Common.lines(`Version {entry.version} · {entry.date}`, Theme.Size.Label, "quiet", {
				LayoutOrder = 2,
				Parent = block,
			})
			for n, note in entry.notes do
				Common.lines("• " .. note, Theme.Size.Label, nil, { LayoutOrder = 2 + n, Parent = block })
			end
		end
	end)
end

local function seen()
	local settings: any = Store.get("settings")
	local updated = table.clone(settings)
	updated.whatsNew = WhatsNew.latest()
	Store.set("settings", updated)
	task.spawn(Net.call, "Settings", { whatsNew = updated.whatsNew })
end

-- Called once the app has loaded. `free` says Home is showing with nothing over it
-- and nothing going on; until it does, this waits.
function WhatsNew.start(free: () -> boolean)
	local settings: any = Store.get("settings")
	local profile: any = Store.get("profile")
	if not settings or not profile or settings.whatsNew == WhatsNew.latest() then
		return
	end
	-- Someone new has nothing to catch up on.
	if profile.xp == 0 and profile.played == 0 and #profile.history == 0 then
		seen()
		return
	end
	task.spawn(function()
		repeat
			task.wait(1)
		until free()
		-- They may have opened it from Settings while we waited.
		if (Store.get("settings") :: any).whatsNew ~= WhatsNew.latest() then
			WhatsNew.open()
			seen()
		end
	end)
end

return WhatsNew
