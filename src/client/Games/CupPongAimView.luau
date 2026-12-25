--!strict
-- Cup Pong thrown the other way: aim, then stop the power bar.
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local View = require(script.Parent.CupPongView)

return {
	mount = function(ctx: Types.ViewContext): Types.GameView
		return View.mount(ctx, "aim")
	end,
}
