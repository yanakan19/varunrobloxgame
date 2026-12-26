--!strict
-- "Alex invited you": accept, decline, or it leaves when the invite runs out.
local Common = require(script.Parent.Common)
local Games = require(script.Parent.Parent.Core.Games)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local Banner = {}

Banner.LIFE = 120 -- how long an invite lives
Banner.HEIGHT = 140 -- kept clear at the top while it shows

export type Banner = { id: string, close: () -> () }

function Banner.show(
	layer: Instance,
	invite: Types.Invite,
	life: number,
	onReply: (accept: boolean) -> ()
): Banner
	local panel = Kit.new("Frame", {
		Name = "InviteBanner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -160),
		Size = UDim2.new(1, -24, 0, 132),
		Corner = 20,
		Theme = { BackgroundColor3 = "card" },
		Parent = layer,
	}, {
		Kit.new("UISizeConstraint", { MaxSize = Vector2.new(420, math.huge) }),
		Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "edge" } }),
	})
	Kit.avatar(invite.from.userId, 44, { Position = UDim2.fromOffset(14, 14), Parent = panel })
	Kit.text(invite.from.name, 20, {
		Position = UDim2.fromOffset(70, 14),
		Size = UDim2.new(1, -84, 0, 24),
		Parent = panel,
	})
	Kit.text(
		if invite.lobby
			then "Invited you to their lobby"
			else "Invited you to play " .. Games.name(invite.gameId),
		14,
		{
			Position = UDim2.fromOffset(70, 40),
			Size = UDim2.new(1, -84, 0, 18),
			Theme = { TextColor3 = "quiet" },
			Parent = panel,
		}
	)

	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		panel.Interactable = false
		Motion.to(panel, 0.2, { Position = UDim2.new(0.5, 0, 0, -170) })
		task.delay(0.22, panel.Destroy, panel)
	end
	local function reply(accept: boolean)
		if not closed then
			close()
			onReply(accept)
		end
	end
	Common.button("Decline", "soft", function()
		reply(false)
	end, {
		Position = UDim2.fromOffset(14, 72),
		Size = UDim2.new(0.5, -19, 0, 46),
		Parent = panel,
	})
	Common.button("Accept", "primary", function()
		reply(true)
	end, {
		Position = UDim2.new(0.5, 5, 0, 72),
		Size = UDim2.new(0.5, -19, 0, 46),
		Parent = panel,
	})

	Motion.to(panel, 0.3, { Position = UDim2.new(0.5, 0, 0, 8) })
	Sound.play("turn")
	task.delay(life, close)
	return { id = invite.id, close = close }
end

return Banner
