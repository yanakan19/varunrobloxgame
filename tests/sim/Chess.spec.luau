-- Mounts the chess view on its own and plays it with real taps and drags
-- against the real Rules, then once through the whole app.

local PHONE = { name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) }
local SMALL = { name = "small", viewport = Vector2.new(360, 640), area = Vector2.new(328, 400) }
local PC = { name = "pc", viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

-- How to Play opens on a first game; MatchFrame.spec covers it.
local function seenHowTo(c)
	c:run(function()
		local Store = c:require(c.ctx.playerScripts.Client.Core.Store)
		local settings = table.clone(Store.get("settings"))
		settings.howToSeen = setmetatable({}, {
			__index = function()
				return true
			end,
		})
		Store.set("settings", settings)
	end)
end

-- The home screen scrolls down, and its rows sideways.
local function reveal(world, card)
	local scroll = card.Parent
	while scroll do
		if scroll:IsA("ScrollingFrame") then
			local at = card.AbsolutePosition - scroll.AbsolutePosition
			local past = at + card.AbsoluteSize - scroll.AbsoluteSize
			scroll.CanvasPosition += Vector2.new(math.max(0, past.X + 8), math.max(0, past.Y + 80))
			world:advance(0.2)
		end
		scroll = scroll.Parent
	end
end

return function(t)
	local function stage(screen, seat, first, theme)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(3)

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.Chess.Rules)
		local Board = client:require(shared.Games.Chess.Board)
		local View = client:require(scripts.Games.ChessView)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, Board = Board, sent = {} }
		s.state = Rules.new(1, first)
		local queue, busy = {}, false

		local function copy(value)
			if type(value) ~= "table" then
				return value
			end
			local out = {}
			for k, v in value do
				out[k] = copy(v)
			end
			return out
		end
		local function pump()
			if busy then
				return
			end
			busy = true
			while queue[1] do
				local item = table.remove(queue, 1)
				if item.state.turn ~= seat then
					s.view.setTurn(false)
				end
				s.view.update(item.state, item.events)
				s.view.setTurn(item.state.turn == seat and not item.state.done)
			end
			busy = false
		end
		function s.push(events)
			table.insert(queue, { state = copy(Rules.view(s.state, seat)), events = copy(events) })
			globals.task.delay(0.1, pump)
		end
		local function action(text)
			return {
				from = Board.square(string.sub(text, 1, 2)),
				to = Board.square(string.sub(text, 3, 4)),
				promo = if #text > 4 then string.sub(text, 5) else nil,
			}
		end
		function s.act(who, move)
			t.ok(Rules.validate(s.state, who, move, 1), "view or test sent an illegal move")
			s.push(Rules.apply(s.state, who, move, 1))
		end
		-- The opponent's moves, or setting up a position before looking at it.
		function s.opp(text)
			s.act(3 - seat, action(text))
			world:advance(1.2)
		end
		function s.skip(moves)
			client:run(function()
				for _, text in string.split(moves, " ") do
					Rules.apply(s.state, s.state.turn, action(text), 1)
				end
			end)
			s.push({ { kind = "resync" } })
			world:advance(1.2)
		end

		client:run(function()
			client.player.PlayerGui:ClearAllChildren()
			Theme.set(theme)
			local gui = globals.Instance.new("ScreenGui")
			gui.Name = "Stage"
			local back = globals.Instance.new("Frame")
			back.Position = UDim2.fromOffset(0, -100)
			back.Size = UDim2.new(1, 0, 1, 200)
			back.BorderSizePixel = 0
			Theme.bind(back, { BackgroundColor3 = "bg" })
			back.Parent = gui
			local area = globals.Instance.new("Frame")
			area.Name = "Area"
			area.BackgroundTransparency = 1
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(screen.area.X, screen.area.Y)
			area.Parent = gui
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = seat,
				state = copy(Rules.view(s.state, seat)),
				act = function(move)
					table.insert(s.sent, move)
					if s.refuse then
						s.push({ { kind = "resync" } })
					else
						s.act(seat, move)
					end
				end,
				now = function()
					return world:now()
				end,
			})
			s.view.setTurn(s.state.turn == seat)
		end)
		world:advance(1)

		function s.square(name)
			return client:find(function(x)
				return x.Name == name and x.ClassName == "TextButton" and x:IsDescendantOf(s.area)
			end)
		end
		function s.tap(name)
			local button = s.square(name)
			t.ok(button, "no square " .. name)
			client:tap(button)
			world:advance(0.5)
		end
		function s.centre(name)
			local button = s.square(name)
			return button.AbsolutePosition + button.AbsoluteSize / 2
		end
		function s.count(name)
			return #client:findAll(function(x)
				return x.Name == name and x:IsDescendantOf(s.area)
			end)
		end
		function s.named(holder)
			local frame = client:find(function(x)
				return x.Name == holder and x:IsDescendantOf(s.area)
			end)
			local n = 0
			for _, child in frame:GetChildren() do
				n += if child.Name == "Piece" then 1 else 0
			end
			return n
		end
		function s.shot(name)
			client:shot(`chess-{screen.name}-{theme}-{name}`)
		end
		return s
	end

	t.test("tap to move, dots, deselect, and black sits at the bottom", function()
		local s = stage(PHONE, 1, 1, "light")
		s.shot("start")
		t.ok(s.square("a1").AbsoluteSize.X >= 44, "squares are big enough to tap")
		t.ok(s.centre("a1").Y > s.centre("a8").Y)
		t.eq(s.named("Pieces"), 32)
		s.tap("g1")
		t.eq(s.count("Target"), 2)
		s.shot("selected")
		s.tap("g5")
		t.eq(s.count("Target"), 0)
		s.tap("e2")
		s.tap("e2")
		t.eq(s.count("Target"), 0, "tapping again deselects")
		s.tap("e2")
		s.tap("e4")
		t.eq(#s.sent, 1)
		t.eq(s.state.board[s.Board.square("e4")], 1)

		local black = stage(PHONE, 2, 1, "dark")
		t.ok(black.centre("a8").Y > black.centre("a1").Y)
		black.shot("black-start")
	end)

	t.test("drag and drop, and a refused move snaps back", function()
		local s = stage(PHONE, 1, 1, "dark")
		s.client:drag({ s.centre("d2"), s.centre("d3"), s.centre("d4") }, 0.3)
		s.world:advance(0.5)
		t.eq(s.sent[1], { from = 12, to = 28 })
		s.opp("d7d5")
		s.client:drag({ s.centre("c1"), s.centre("c7") }, 0.3)
		s.world:advance(0.5)
		t.eq(#s.sent, 1, "no move to an illegal square")
		s.refuse = true
		s.tap("c2")
		s.tap("c4")
		s.world:advance(1)
		s.refuse = false
		s.tap("c2")
		t.eq(s.count("Target"), 2, "the pawn is back on c2")
	end)

	t.test("premove plays when the turn starts, and is cancelled by a tap", function()
		local s = stage(PHONE, 1, 1, "light")
		s.tap("e2")
		s.tap("e4")
		s.tap("g1")
		t.ok(s.count("Target") > 0, "premove targets")
		s.tap("f3")
		s.shot("premove")
		t.eq(#s.sent, 1)
		s.opp("e7e5")
		t.eq(#s.sent, 2)
		t.eq(s.state.board[s.Board.square("f3")], 2)

		s.tap("d2")
		s.tap("d4")
		s.tap("d2")
		s.opp("b8c6")
		t.eq(#s.sent, 2, "cancelled premove stays unplayed")

		s.tap("f1")
		s.tap("c4")
		-- An impossible premove is quietly dropped.
		s.tap("c4")
		s.tap("b5")
		s.tap("b5")
		s.tap("e1")
		s.tap("g1")
		s.opp("g8f6")
		t.eq(s.sent[4], { from = 5, to = 7 }, "castled from a premove")
		t.eq(s.state.board[s.Board.square("f1")], 4)
	end)

	t.test("captures fill the strips, en passant and castling animate", function()
		for _, screen in { PHONE, PC, SMALL } do
			for _, theme in { "light", "dark" } do
				local s = stage(screen, 1, 1, theme)
				s.skip(
					"e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4 c7c6 g1f3 c8g4 f1c4 e7e6 h2h3 g4f3 d1f3 g8f6 c1d2 a5c7"
				)
				s.tap("e1")
				s.shot("middle")
				s.tap("c1")
				t.eq(s.state.board[s.Board.square("d1")], 4)
				s.opp("f8b4")
				s.tap("c3")
				s.tap("b5")
				s.world:advance(0.5)
				t.eq(s.named("Taken") + s.named("Lost"), 4)
			end
		end
	end)

	t.test("capture in flight, promotion picker, and check", function()
		for _, theme in { "light", "dark" } do
			local s = stage(PHONE, 1, 1, theme)
			s.skip("e2e4 d7d5 e4d5 c7c6 d5c6 g8f6 c6b7 f6d5")
			s.tap("b7")
			s.tap("a8")
			t.eq(s.count("Promo_q"), 1)
			s.shot("promo")
			s.client:tap(s.client:find(function(x)
				return x.Name == "Promo_n"
			end))
			s.world:advance(0.12)
			s.shot("capture")
			s.world:advance(1)
			t.eq(s.state.board[s.Board.square("a8")], 2)
			s.opp("e7e5")
			s.tap("f1")
			s.tap("b5")
			t.ok(s.state.board[s.Board.square("b5")] == 3)
			s.world:advance(0.5)
			s.shot("check")
		end
	end)

	t.test("checkmate ends the game", function()
		for _, screen in { PHONE, PC } do
			for _, theme in { "light", "dark" } do
				local s = stage(screen, 1, 1, theme)
				s.skip("e2e4 e7e5 f1c4 b8c6 d1h5 g8f6")
				s.tap("h5")
				s.tap("f7")
				s.world:advance(1.5)
				t.eq(s.Rules.result(s.state), { winner = 1, reason = "checkmate" })
				s.shot("mate")
				s.tap("a2")
				t.eq(s.count("Target"), 0, "nothing to do after the end")
			end
		end
	end)

	t.test("plays in the app against the hard CPU", function()
		local world = t.World.new()
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = PHONE.viewport })
		world:advance(3)
		seenHowTo(a)
		local function find(name)
			return a:find({ Name = name, ClassName = "TextButton" })
				or a:find({ Text = name, ClassName = "TextButton" })
		end
		local card = find("Chess")
		if not card then
			for _, scroller in a:findAll({ ClassName = "ScrollingFrame" }) do
				scroller.CanvasPosition = Vector2.new(0, 2000)
			end
			world:advance(0.3)
			card = find("Chess")
		end
		reveal(world, card)
		a:tap(card)
		world:advance(1)
		a:tap(find("Hard"))
		world:advance(12)
		a:shot("chess-app-hard")
		local e2 = find("e2")
		t.ok(e2, "board is up")
		a:tap(e2)
		world:advance(0.5)
		a:tap(find("e4") or find("e5"))
		world:advance(8)
		a:shot("chess-app-hard-reply")
	end)
end
