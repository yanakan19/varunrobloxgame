--!strict
-- Lets a view that draws one game play a best-of match: each new round gets a
-- fresh mount, with the clock counted from the start of that round.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

return function<T>(view: T): T
	local base: any = view
	local out: any = table.clone(base)

	-- Anything after `ctx` is the view's own (Cup Pong's way of throwing).
	function out.mount(ctx: Types.ViewContext, extra: any): Types.GameView
		if not ctx.state.series then
			return base.mount(ctx, extra)
		end
		local mine: boolean? = nil
		local function mount(state: any): Types.GameView
			local at: number = state.series.at
			return base.mount(
				(
						{
							parent = ctx.parent,
							seat = ctx.seat,
							state = state,
							act = ctx.act,
							colourBlind = ctx.colourBlind,
							opponent = (ctx :: any).opponent,
							styles = ctx.styles,
							typing = (ctx :: any).typing,
							now = function()
								return ctx.now() - at
							end,
						} :: any
					) :: Types.ViewContext,
				extra
			)
		end
		local round: number = ctx.state.series.round
		local inner = mount(ctx.state)
		return {
			update = function(state: any, events: { Types.Event })
				if state.series.round == round then
					inner.update(state, events)
					return
				end
				round = state.series.round
				inner.destroy()
				inner = mount(state)
				if mine ~= nil then
					inner.setTurn(mine)
				end
			end,
			setTurn = function(value: boolean)
				mine = value
				inner.setTurn(value)
			end,
			destroy = function()
				inner.destroy()
			end,
		}
	end

	return out :: any
end
