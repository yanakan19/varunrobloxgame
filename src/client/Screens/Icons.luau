--!strict
-- One icon per game: the picture from Ui/Images once its sheet is uploaded, and
-- until then a small drawing made of frames so both themes get it for free.
local Images = require(script.Parent.Parent.Ui.Images)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)

local Icons = {}

type Draw = (root: Frame, s: number) -> ()

-- Everything is laid out on a 100 x 100 grid; `s` turns grid units into pixels.
local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	token: Theme.Token,
	round: number?,
	rotation: number?
): Frame
	return Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x / 100, y / 100),
		Size = UDim2.fromScale(w / 100, h / 100),
		Rotation = rotation or 0,
		Theme = { BackgroundColor3 = token },
		Parent = parent,
	}, if round then { Kit.new("UICorner", { CornerRadius = UDim.new(round, 0) }) } else nil)
end

local function dot(parent: Instance, x: number, y: number, d: number, token: Theme.Token): Frame
	return box(parent, x, y, d, d, token, 0.5)
end

local function ring(parent: Instance, x: number, y: number, d: number, token: Theme.Token, thick: number)
	local frame = box(parent, x, y, d, d, token, 0.5)
	frame.BackgroundTransparency = 1
	Kit.new("UIStroke", { Thickness = math.max(1, thick), Theme = { Color = token }, Parent = frame })
end

local function letter(
	parent: Instance,
	x: number,
	y: number,
	d: number,
	fill: Theme.Token,
	ink: Theme.Token,
	text: string,
	s: number
)
	local tile = box(parent, x, y, d, d, fill, 0.22)
	Kit.text(text, math.floor(d * s * 0.66), {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		FontFace = Theme.Bold,
		Theme = { TextColor3 = ink },
		Parent = tile,
	})
end

local drawings: { [string]: Draw } = {}

function drawings.FourInARow(root)
	box(root, 50, 52, 96, 80, "well", 0.14)
	local rows = {
		{ "", "", "", "" },
		{ "", "", "opp", "you" },
		{ "", "opp", "you", "opp" },
		{ "you", "you", "you", "you" },
	}
	for r, row in rows do
		for c, who in row do
			local x, y = 16 + (c - 1) * 22.7, 22 + (r - 1) * 20
			dot(root, x, y, 16.5, if who == "" then "card" else who :: any)
			if r == 4 then
				dot(root, x, y, 6, "onColor")
			end
		end
	end
end

function drawings.FiveInARow(root)
	box(root, 50, 50, 96, 96, "well", 0.14)
	for i = 0, 4 do
		box(root, 50, 14 + i * 18, 84, 1.5, "line")
		box(root, 14 + i * 18, 50, 1.5, 84, "line")
	end
	for i = 0, 4 do
		dot(root, 14 + i * 18, 86 - i * 18, 16, "you")
	end
	for _, at in { { 32, 32 }, { 50, 32 }, { 68, 68 }, { 50, 68 } } do
		dot(root, at[1], at[2], 16, "opp")
	end
end

function drawings.ColourConnect(root)
	box(root, 50, 50, 96, 96, "well", 0.14)
	box(root, 23, 50, 13, 66, "you", 0.5)
	box(root, 36.5, 76.5, 40, 13, "you", 0.5)
	box(root, 63.5, 23.5, 40, 13, "opp", 0.5)
	box(root, 50, 37, 13, 40, "opp", 0.5)
	box(root, 77, 63.5, 13, 40, "good", 0.5)
	dot(root, 23, 23, 22, "you")
	dot(root, 50, 77, 22, "you")
	dot(root, 77, 23, 22, "opp")
	dot(root, 50, 50, 22, "opp")
	dot(root, 77, 50, 20, "good")
	dot(root, 77, 77, 20, "good")
end

function drawings.Game2048(root, s)
	box(root, 50, 50, 96, 96, "well", 0.14)
	letter(root, 28, 28, 40, "card", "text", "2", s)
	letter(root, 72, 28, 40, "accent", "onAccent", "4", s)
	letter(root, 28, 72, 40, "opp", "onColor", "8", s)
	letter(root, 72, 72, 40, "you", "onColor", "16", s)
end

function drawings.StackUp(root)
	local rows = { { 50, 88 }, { 50, 88 }, { 46, 78 }, { 50, 66 }, { 47, 58 } }
	for i, row in rows do
		box(root, row[1], 96 - i * 14, row[2], 12, if i % 2 == 0 then "youSoft" else "you", 0.2)
	end
	box(root, 66, 12, 58, 12, "opp", 0.2)
end

function drawings.TicTacToe(root, s)
	for _, at in { 35, 65 } do
		box(root, at, 50, 4, 88, "line", 0.5)
		box(root, 50, at, 88, 4, "line", 0.5)
	end
	for _, p in { { 20, 20 }, { 50, 50 }, { 80, 80 } } do
		box(root, p[1], p[2], 24, 6.5, "you", 0.5, 45)
		box(root, p[1], p[2], 24, 6.5, "you", 0.5, -45)
	end
	ring(root, 80, 20, 15, "opp", 5.5 * s)
	ring(root, 20, 50, 15, "opp", 5.5 * s)
end

function drawings.UltimateTicTacToe(root)
	box(root, 50, 50, 96, 96, "well", 0.14)
	for r = 0, 2 do
		for c = 0, 2 do
			local x, y = 20 + c * 30, 20 + r * 30
			box(root, x, y, 27, 27, "card", 0.16)
			if r == c then
				box(root, x, y, 22, 6, "you", 0.5, 45)
				box(root, x, y, 22, 6, "you", 0.5, -45)
			elseif r + c == 2 then
				dot(root, x, y, 19, "opp")
				dot(root, x, y, 9, "card")
			else
				for _, at in { -4.5, 4.5 } do
					box(root, x + at, y, 1.5, 22, "line")
					box(root, x, y + at, 22, 1.5, "line")
				end
			end
		end
	end
end

function drawings.DotsAndBoxes(root)
	box(root, 33, 33, 29, 29, "youSoft")
	box(root, 67, 67, 29, 29, "oppSoft")
	-- across (column, row) and down (column, row)
	local across: { { any } } =
		{ { 1, 1, "you" }, { 1, 2, "you" }, { 2, 2, "opp" }, { 2, 3, "opp" }, { 2, 1, "opp" } }
	local down: { { any } } =
		{ { 1, 1, "you" }, { 2, 1, "you" }, { 2, 2, "opp" }, { 3, 2, "opp" }, { 1, 2, "you" } }
	for _, line in across do
		box(root, -1 + line[1] * 34, -18 + line[2] * 34, 34, 6, line[3] :: any)
	end
	for _, line in down do
		box(root, -18 + line[1] * 34, -1 + line[2] * 34, 6, 34, line[3] :: any)
	end
	for r = 0, 2 do
		for c = 0, 2 do
			dot(root, 16 + c * 34, 16 + r * 34, 11, "text")
		end
	end
end

function drawings.WordGuess(root, s)
	local rows = {
		{ "well", "near", "well" },
		{ "near", "good", "well" },
		{ "good", "good", "good" },
	}
	local word = { "W", "I", "N" }
	for r, row in rows do
		for c, fill in row do
			local x, y = 18 + (c - 1) * 32, 18 + (r - 1) * 32
			if r == 3 then
				letter(root, x, y, 29, fill :: any, "onColor", word[c], s)
			else
				box(root, x, y, 29, 29, fill :: any, 0.22)
			end
		end
	end
end

function drawings.WordHunt(root, s)
	local letters = { "C", "A", "S", "O", "T", "E", "R", "N", "P" }
	local path = { [1] = true, [2] = true, [5] = true }
	-- The swipe: C across to A, then down to T.
	box(root, 34, 18, 32, 9, "you", 0.5)
	box(root, 50, 34, 9, 32, "you", 0.5)
	for i, char in letters do
		local c, r = (i - 1) % 3, (i - 1) // 3
		letter(
			root,
			18 + c * 32,
			18 + r * 32,
			27,
			if path[i] then "you" else "well",
			if path[i] then "onColor" else "text",
			char,
			s
		)
	end
end

function drawings.MathBattle(root)
	box(root, 27, 30, 44, 44, "you", 0.26)
	box(root, 73, 30, 44, 44, "opp", 0.26)
	box(root, 27, 30, 24, 7, "onColor", 0.5)
	box(root, 27, 30, 7, 24, "onColor", 0.5)
	box(root, 73, 30, 26, 7, "onColor", 0.5, 45)
	box(root, 73, 30, 26, 7, "onColor", 0.5, -45)
	-- the tug of war
	box(root, 50, 75, 92, 15, "oppSoft", 0.5)
	box(root, 33, 75, 58, 15, "you", 0.5)
	box(root, 62, 75, 7, 30, "text", 0.5)
end

function drawings.Flags(root)
	box(root, 15, 53, 7, 88, "text", 0.5)
	dot(root, 15, 9, 13, "near")
	for i, token in { "you", "well", "opp" } do
		box(root, 30 + (i - 1) * 24.5, 36, 25, 50, token :: any)
	end
	dot(root, 54.5, 36, 15, "near")
	-- four choices, one right
	for i = 0, 3 do
		box(root, 36 + (i % 2) * 37, 74 + (i // 2) * 17, 33, 12, if i == 1 then "good" else "line", 0.4)
	end
end

function drawings.CupPong(root)
	local function cup(x: number, y: number, token: Theme.Token)
		box(root, x, y + 8, 21, 20, token, 0.2)
		box(root, x, y - 2, 27, 8, token, 0.5)
		box(root, x, y - 2, 19, 3.5, "card", 0.5)
	end
	cup(22, 45, "opp")
	cup(50, 45, "opp")
	cup(78, 45, "opp")
	cup(36, 67, "you")
	cup(64, 67, "you")
	cup(50, 86, "you")
	-- the throw
	for _, p in { { 8, 34, 4 }, { 18, 20, 5 }, { 31, 11, 6 } } do
		dot(root, p[1], p[2], p[3], "line")
	end
	dot(root, 50, 13, 18, "text")
end

drawings.CupPongAim = function(root, s)
	drawings.CupPong(root, s)
end

local function ball(
	root: Instance,
	x: number,
	y: number,
	d: number,
	token: Theme.Token,
	stripe: boolean?,
	s: number
)
	dot(root, x, y, d, token)
	if stripe then
		box(root, x, y, d * 0.92, d * 0.34, "onColor", 0.5)
	end
	ring(root, x, y, d, "card", 1.5 * s)
end

function drawings.Pool(root, s)
	-- the rack, then the cue striking the white ball
	ball(root, 33, 19, 21, "you", false, s)
	ball(root, 54, 19, 21, "opp", true, s)
	ball(root, 75, 19, 21, "you", true, s)
	ball(root, 43.5, 37, 21, "text", false, s)
	ball(root, 64.5, 37, 21, "opp", false, s)
	ball(root, 54, 55, 21, "you", true, s)
	dot(root, 43.5, 37, 7, "card")
	dot(root, 39, 70, 17, "card")
	ring(root, 39, 70, 17, "line", 2 * s)
	box(root, 21, 85, 40, 7, "near", 0.5, -40)
	box(root, 9, 95, 13, 9, "text", 0.4, -40)
end

function drawings.MiniGolf(root)
	box(root, 50, 80, 94, 26, "well", 0.5)
	box(root, 66, 79, 26, 9, "text", 0.5)
	box(root, 66, 46, 5, 68, "text", 0.5)
	box(root, 81, 22, 28, 20, "opp", 0.16)
	dot(root, 25, 74, 20, "you")
	for _, p in { { 36, 64, 4 }, { 46, 62, 4 }, { 55, 68, 4 } } do
		dot(root, p[1], p[2], p[3], "quiet")
	end
end

function drawings.PenaltyShootout(root, s)
	-- the goal, its net, and the ball on the way in
	for _, x in { 30, 50, 70 } do
		box(root, x, 40, 2, 46, "line")
	end
	box(root, 50, 40, 78, 2, "line")
	box(root, 50, 15, 86, 7, "text", 0.4)
	box(root, 10, 40, 7, 52, "text", 0.4)
	box(root, 90, 40, 7, 52, "text", 0.4)
	box(root, 63, 36, 14, 24, "opp", 0.4, 20)
	box(root, 80, 39, 14, 24, "opp", 0.4, 20)
	dot(root, 36, 76, 30, "card")
	ring(root, 36, 76, 30, "text", 2 * s)
	dot(root, 36, 76, 11, "text")
end

function drawings.MapPin(root, s)
	-- a map, a few lands, and a pin in them
	box(root, 50, 56, 94, 68, "well", 0.14)
	box(root, 27, 43, 30, 22, "good", 0.4)
	box(root, 36, 68, 14, 26, "good", 0.5)
	box(root, 68, 46, 36, 24, "good", 0.4)
	box(root, 76, 72, 18, 12, "good", 0.5)
	box(root, 58, 45, 6, 30, "text", 0.5)
	dot(root, 58, 27, 30, "opp")
	ring(root, 58, 27, 30, "text", 2 * s)
	dot(root, 58, 27, 10, "card")
end

function drawings.CountryShapes(root, s)
	-- an outline in blocks, a question, and four names to choose from
	box(root, 36, 24, 46, 20, "you", 0.3)
	box(root, 46, 42, 24, 30, "you", 0.3)
	box(root, 57, 55, 30, 16, "you", 0.4)
	box(root, 67, 65, 12, 14, "you", 0.3)
	box(root, 17, 45, 11, 20, "you", 0.4)
	dot(root, 80, 22, 30, "near")
	Kit.text("?", math.floor(24 * s), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.8, 0.22),
		Size = UDim2.fromScale(0.3, 0.3),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		FontFace = Theme.Bold,
		Theme = { TextColor3 = "onColor" },
		Parent = root,
	})
	for i = 0, 3 do
		box(root, 31 + (i % 2) * 38, 80 + (i // 2) * 14, 34, 11, if i == 1 then "good" else "line", 0.4)
	end
end

function drawings.HigherLower(root, s)
	-- a known number, a hidden one, and the two ways
	for i, y in { 29, 71 } do
		box(root, if i == 1 then 40 else 60, y, 52, 34, if i == 1 then "card" else "near", 0.25)
		Kit.text(if i == 1 then "42" else "?", math.floor(22 * s), {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(if i == 1 then 0.4 else 0.6, y / 100),
			Size = UDim2.fromScale(0.5, 0.34),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			FontFace = Theme.Bold,
			Theme = { TextColor3 = if i == 1 then "text" else "onColor" },
			Parent = root,
		})
	end
	-- up and down arrows
	for _, a in { { 82, 29, -1, "you" }, { 18, 71, 1, "opp" } } do
		local x, y, way, token = a[1] :: number, a[2] :: number, a[3] :: number, a[4] :: Theme.Token
		box(root, x, y, 7, 30, token, 0.5)
		box(root, x - 6, y + way * 10, 7, 20, token, 0.5, way * 45)
		box(root, x + 6, y + way * 10, 7, 20, token, 0.5, -way * 45)
	end
end

function drawings.Capitals(root)
	-- a domed hall with its columns and a flag
	box(root, 50, 87, 86, 10, "text", 0.2)
	for _, x in { 24, 41, 59, 76 } do
		box(root, x, 71, 8, 22, "quiet", 0.2)
	end
	-- the roof beam covers the foot of the dome
	box(root, 50, 44, 46, 30, "you", 0.5)
	box(root, 50, 57, 72, 8, "text", 0.2)
	box(root, 50, 19, 4, 20, "text", 0.3)
	box(root, 61, 14, 20, 11, "opp", 0.15)
end

function drawings.NameThemAll(root)
	-- a list being ticked off
	box(root, 50, 50, 68, 84, "card", 0.14)
	for i, token in { "good", "good", "near" } :: { Theme.Token } do
		local y = 8 + i * 21
		dot(root, 30, y, 13, token)
		box(
			root,
			if i == 3 then 50 else 58,
			y,
			if i == 3 then 18 else 34,
			8,
			if i == 3 then "line" else "you",
			0.5
		)
	end
end

function drawings.OddOneOut(root)
	-- three of a kind and one that is not
	for i, at in { { 29, 29 }, { 71, 29 }, { 29, 71 }, { 71, 71 } } do
		box(root, at[1], at[2], 38, 38, if i == 4 then "near" else "card", 0.2)
		if i < 4 then
			dot(root, at[1], at[2], 22, "you")
		end
	end
	box(root, 71, 71, 18, 18, "opp", 0.15, 45)
end

function drawings.Sudoku(root)
	-- a small grid with one square being filled
	box(root, 50, 50, 84, 84, "card", 0.1)
	box(root, 50, 50, 26, 26, "accent")
	for _, at in { 36, 64 } do
		box(root, at, 50, 3, 80, "line")
		box(root, 50, at, 80, 3, "line")
	end
	for _, spot in { { 22, 22 }, { 78, 22 }, { 22, 78 }, { 50, 22 }, { 78, 78 } } do
		dot(root, spot[1], spot[2], 12, "text")
	end
	dot(root, 50, 50, 12, "you")
end

function drawings.ElementSymbols(root)
	-- one tile of the periodic table
	box(root, 50, 50, 76, 84, "card", 0.14)
	box(root, 50, 16, 76, 10, "you", 0.5)
	Kit.text("Au", math.floor(34 * root.Size.X.Offset / 100), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromScale(0.7, 0.5),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		FontFace = Theme.Bold,
		Theme = { TextColor3 = "text" },
		Parent = root,
	})
end

function drawings.Bowling(root)
	-- three pins and a ball
	for _, at in { { 24, 40 }, { 76, 40 }, { 50, 34 } } do
		local x, y = at[1], at[2]
		box(root, x, y + 12, 24, 36, "card", 0.5)
		box(root, x, y - 10, 10, 22, "card", 0.5)
		dot(root, x, y - 20, 16, "card")
		box(root, x, y - 4, 13, 4, "opp", 0.2)
	end
	dot(root, 50, 72, 48, "you")
	for _, at in { { 43, 65 }, { 56, 65 }, { 50, 75 } } do
		dot(root, at[1], at[2], 7, "text")
	end
end

function drawings.Backwords(root)
	-- the answer on top, two rows of colours under it
	box(root, 50, 22, 30, 28, "card", 0.2)
	box(root, 50, 22, 12, 12, "you", 0.2)
	for r, row in { { "good", "line", "near" }, { "near", "good", "line" } } :: { { Theme.Token } } do
		for c, token in row do
			box(root, 24 + (c - 1) * 26, 32 + r * 22, 22, 18, token, 0.2)
		end
	end
end

function drawings.Darts(root, s)
	-- the board's rings, and a dart in the middle
	dot(root, 50, 50, 88, "text")
	dot(root, 50, 50, 72, "opp")
	dot(root, 50, 50, 60, "card")
	dot(root, 50, 50, 40, "good")
	dot(root, 50, 50, 28, "card")
	dot(root, 50, 50, 14, "opp")
	box(root, 64, 36, 38, 6, "text", 1, -45)
	box(root, 78, 22, 18, 18, "you", 0.2)
	ring(root, 50, 50, 88, "quiet", 2 * s)
end

function drawings.TankDuel(root, s)
	-- two tanks on their hills and a shell on its way over
	dot(root, 22, 90, 46, "good")
	dot(root, 78, 90, 46, "good")
	for side, x in { 22, 78 } do
		local token: Theme.Token = if side == 1 then "you" else "opp"
		box(root, x + (if side == 1 then 10 else -10), 52, 20, 6, "text", 0.5, if side == 1 then -40 else 40)
		box(root, x, 58, 18, 16, token, if side == 1 then 0.5 else 0.15)
		box(root, x, 66, 30, 12, token, 0.4)
		ring(root, x, 66, 8, "text", s)
	end
	for _, at in { { 37, 34 }, { 46, 26 }, { 56, 24 } } do
		dot(root, at[1], at[2], 5, "quiet")
	end
	dot(root, 67, 28, 13, "text")
end

function drawings.Shuffleboard(root, s)
	-- the board's squares and diagonals with a puck of each side
	box(root, 50, 50, 84, 84, "you", 0.1)
	for _, size in { 84, 44 } do
		for side = -1, 1, 2 do
			box(root, 50 + side * size / 2, 50, 3, size, "card", 0)
			box(root, 50, 50 + side * size / 2, size, 3, "card", 0)
		end
	end
	box(root, 50, 50, 116, 3, "card", 0, 45)
	box(root, 50, 50, 116, 3, "card", 0, -45)
	dot(root, 34, 68, 26, "you")
	ring(root, 34, 68, 26, "card", 2 * s)
	dot(root, 68, 32, 26, "opp")
	ring(root, 68, 32, 26, "card", 2 * s)
end

function drawings.ColourSort(root)
	-- three bolts, their nuts half sorted
	local bolts = { { "you", "you", "you" }, { "opp", "good", "opp" }, { "good", "good" } }
	for i, stack in bolts :: { { Theme.Token } } do
		local x = 22 + (i - 1) * 28
		box(root, x, 52, 6, 72, "line", 0.5)
		box(root, x, 89, 26, 8, "quiet", 0.3)
		for slot, token in stack do
			box(root, x, 86 - slot * 15, 24, 14, token, 0.25)
		end
	end
end

function drawings.MemoryMatch(root, s)
	-- two cards turned up with the same mark, two still face down
	for i, x in { 29, 71, 29, 71 } do
		local up = i == 1 or i == 4
		local y = if i <= 2 then 29 else 71
		box(root, x, y, 36, 36, if up then "card" else "brand", 0.2)
		if up then
			dot(root, x, y, 20, "good")
		else
			box(root, x, y, 12, 12, "onBrand", 0.1, 45)
		end
		local edge = box(root, x, y, 36, 36, "text", 0.2)
		edge.BackgroundTransparency = 1
		Kit.new("UIStroke", { Thickness = math.max(1, 2 * s), Theme = { Color = "edge" }, Parent = edge })
	end
end

function drawings.Checkers(root, s)
	-- a corner of the board: their piece about to be jumped, and yours
	for row = 0, 2 do
		for column = 0, 2 do
			local token: Theme.Token = if (row + column) % 2 == 0 then "quiet" else "well"
			box(root, 20 + column * 30, 20 + row * 30, 30, 30, token, 0.12)
		end
	end
	dot(root, 25, 75, 38, "you")
	ring(root, 25, 75, 19, "onColor", 2.5 * s)
	dot(root, 50, 50, 38, "opp")
	box(root, 50, 50, 14, 14, "onColor", 0.12, 45)
	dot(root, 75, 25, 26, "you")
end

function drawings.Reversi(root)
	for i, token in { "card", "text", "text", "card" } do
		dot(root, if i % 2 == 1 then 30 else 70, if i <= 2 then 30 else 70, 34, token)
	end
end

function drawings.Archery(root, s)
	-- the target, and an arrow in the gold
	dot(root, 50, 50, 88, "card")
	dot(root, 50, 50, 70, "text")
	dot(root, 50, 50, 52, "you")
	dot(root, 50, 50, 34, "opp")
	dot(root, 50, 50, 16, "accent")
	box(root, 67, 34, 40, 6, "text", 1, -42)
	box(root, 81, 21, 18, 16, "you", 0.2, -42)
	ring(root, 50, 50, 88, "quiet", 2 * s)
end

-- A smiling face with a question beside it.
function drawings.EmojiRiddles(root, s)
	dot(root, 42, 58, 72, "accent")
	dot(root, 30, 49, 10, "onAccent")
	dot(root, 54, 49, 10, "onAccent")
	box(root, 33, 70, 18, 7, "onAccent", 0.5, 25)
	box(root, 51, 70, 18, 7, "onAccent", 0.5, -25)
	box(root, 42, 74, 12, 7, "onAccent", 0.5)
	letter(root, 76, 30, 40, "you", "onColor", "?", s)
end

function drawings.MysteryAnimal(root, s)
	-- a paw print: whose is it?
	dot(root, 50, 66, 40, "you")
	for _, at in { { 20, 48 }, { 36, 24 }, { 64, 24 }, { 80, 48 } } do
		dot(root, at[1], at[2], 19, "you")
	end
	ring(root, 50, 66, 16, "card", 2 * s)
end

function drawings.WordBits(root, s)
	-- a piece lying across and a piece standing up
	letter(root, 22, 30, 32, "you", "onColor", "C", s)
	letter(root, 55, 30, 32, "you", "onColor", "A", s)
	letter(root, 74, 62, 32, "opp", "onColor", "T", s)
	letter(root, 74, 95 - 16, 32, "opp", "onColor", "O", s)
end

function drawings.WordCross(root)
	-- a little crossword, and the wheel of letters it is filled from
	for _, at in { { 20, 20 }, { 35, 20 }, { 50, 20 }, { 65, 20 }, { 35, 35 }, { 35, 50 } } do
		box(root, at[1], at[2], 13, 13, "card", 0.2)
	end
	dot(root, 68, 68, 48, "well")
	for _, at in { { 68, 56 }, { 58, 75 }, { 78, 75 } } do
		dot(root, at[1], at[2], 14, "you")
	end
end

function drawings.WordRescue(root, s)
	-- two balloons on strings over three letter tiles, one still hidden
	for i, at in { { 32, 30, "you" }, { 68, 24, "opp" } } do
		local x, y = at[1] :: number, at[2] :: number
		box(root, x, y + 30, 3, 22, "quiet", nil, if i == 1 then -12 else 12)
		box(root, x, y, 30, 38, at[3] :: Theme.Token, 0.5)
		dot(root, x - 6, y - 9, 7, "onColor")
	end
	letter(root, 19, 80, 28, "card", "text", "C", s)
	letter(root, 50, 80, 28, "card", "text", "A", s)
	letter(root, 81, 80, 28, "well", "quiet", "?", s)
end

function drawings.Minesweeper(root, s)
	box(root, 50, 50, 96, 96, "well", 0.14)
	for r = 0, 2 do
		for c = 0, 2 do
			box(
				root,
				20 + c * 30,
				20 + r * 30,
				27,
				27,
				if r == 2 or (r == 1 and c == 2) then "card" else "brand",
				0.18
			)
		end
	end
	letter(root, 20, 80, 24, "card", "you", "1", s)
	letter(root, 50, 80, 24, "card", "good", "2", s)
	-- a flag, and a mine as a plain round marker
	box(root, 47, 50, 3, 18, "onBrand")
	box(root, 54, 45, 13, 10, "accent", 0.15)
	dot(root, 80, 80, 17, "ink")
end

function drawings.Knockout(root, s)
	-- a slab of ice, two pucks and one going over the edge
	box(root, 50, 56, 82, 72, "you", 0.1)
	box(root, 50, 49, 82, 68, "card", 0.1)
	dot(root, 30, 64, 24, "you")
	ring(root, 30, 64, 24, "text", 2 * s)
	box(root, 52, 48, 22, 5, "you", 0.5, -40)
	dot(root, 73, 30, 24, "opp")
	ring(root, 73, 30, 24, "text", 2 * s)
	box(root, 73, 30, 8, 8, "card", 0, 45)
end

function drawings.AirHockey(root)
	box(root, 50, 50, 66, 92, "card", 0.14)
	box(root, 50, 50, 66, 3, "opp")
	box(root, 50, 8, 32, 8, "opp", 0.4)
	box(root, 50, 92, 32, 8, "you", 0.4)
	dot(root, 40, 72, 28, "you")
	dot(root, 40, 72, 10, "onColor")
	dot(root, 61, 28, 26, "opp")
	box(root, 61, 28, 9, 9, "onColor", 0.15)
	dot(root, 58, 52, 14, "ink")
end

function drawings.ReactionDuel(root, s)
	-- the green lamp, and a bolt for speed
	dot(root, 46, 54, 72, "good")
	ring(root, 46, 54, 72, "text", 2 * s)
	box(root, 76, 24, 9, 30, "near", 0.1, 35)
	box(root, 72, 40, 22, 8, "near", 0.1, -10)
	box(root, 68, 56, 9, 30, "near", 0.1, 35)
end

function drawings.Mancala(root)
	box(root, 50, 50, 96, 96, "well", 0.14)
	for _, x in { 27, 50, 73 } do
		box(root, x, 24, 19, 27, "oppSoft", 0.45)
		box(root, x, 76, 19, 27, "youSoft", 0.45)
		dot(root, x, 24, 10, "opp")
		dot(root, x, 70, 10, "you")
		dot(root, x, 82, 10, "you")
	end
	box(root, 29, 50, 38, 16, "card", 0.5)
	box(root, 71, 50, 38, 16, "card", 0.5)
	dot(root, 66, 50, 10, "good")
	dot(root, 77, 50, 10, "near")
end

function drawings.BlockTower(root)
	-- three layers of blocks, one pulled out and one going back on top
	for row, slots in { { -1, 0, 1 }, { -1, 1 }, { -1, 0, 1 } } do
		for _, slot in slots do
			box(
				root,
				50 + slot * 24,
				90 - (row - 1) * 18,
				22,
				16,
				if (row + slot) % 2 == 0 then "near" else "accent",
				0.2
			)
		end
	end
	box(root, 56, 24, 22, 16, "you", 0.2, -12)
end

function drawings.Filler(root)
	local rows: { { Theme.Token } } = {
		{ "near", "good", "well", "opp" },
		{ "good", "well", "near", "opp" },
		{ "you", "near", "opp", "opp" },
		{ "you", "you", "good", "near" },
	}
	for r, row in rows do
		for c, token in row do
			local x, y = 17 + (c - 1) * 22, 17 + (r - 1) * 22
			box(root, x, y, 20.5, 20.5, token, 0.16)
			-- each side's ground is marked by shape too
			if (r == 4 and c == 1) or (r == 1 and c == 4) then
				dot(root, x, y, 7, "onColor")
			end
		end
	end
end

function drawings.SeaBattle(root, s)
	box(root, 50, 50, 94, 94, "well", 0.14)
	for _, at in { 34, 66 } do
		box(root, at, 50, 2, 86, "line")
		box(root, 50, at, 86, 2, "line")
	end
	box(root, 34, 66, 58, 20, "you", 0.5)
	for _, x in { 16, 34, 52 } do
		dot(root, x, 66, 6, "onColor")
	end
	-- a hit, and a miss
	box(root, 66, 30, 28, 8, "opp", 0.5, 45)
	box(root, 66, 30, 28, 8, "opp", 0.5, -45)
	ring(root, 25, 28, 13, "quiet", 3 * s)
end

function drawings.Chess(root)
	-- a king and a pawn
	box(root, 36, 13, 7, 20, "you", 0.3)
	box(root, 36, 12, 19, 7, "you", 0.3)
	dot(root, 36, 33, 30, "you")
	box(root, 36, 56, 22, 36, "you", 0.25)
	box(root, 36, 76, 36, 11, "you", 0.4)
	box(root, 36, 88, 48, 11, "you", 0.35)
	dot(root, 76, 49, 23, "opp")
	box(root, 76, 62, 26, 7, "opp", 0.5)
	box(root, 76, 74, 14, 20, "opp", 0.2)
	box(root, 76, 88, 36, 11, "opp", 0.35)
end

function drawings.Anagrams(root, s)
	-- loose letters above, a word coming together below
	letter(root, 19, 24, 27, "well", "text", "T", s)
	letter(root, 50, 16, 27, "well", "text", "E", s)
	letter(root, 81, 27, 27, "well", "text", "N", s)
	for i, char in { "A", "R", "T" } do
		letter(root, 19 + (i - 1) * 31, 63, 29, "you", "onColor", char, s)
		box(root, 19 + (i - 1) * 31, 87, 27, 6, "line", 0.5)
	end
end

function drawings.TwentyOne(root, s)
	-- two plain number cards
	local function card(x: number, y: number, turn: number, token: Theme.Token, value: string)
		local face = box(root, x, y, 46, 68, token, 0.14, turn)
		Kit.new("UIStroke", { Thickness = math.max(1, 3 * s), Theme = { Color = "card" }, Parent = face })
		Kit.text(value, math.floor(30 * s), {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			FontFace = Theme.Bold,
			Theme = { TextColor3 = "onColor" },
			Parent = face,
		})
	end
	card(30, 46, -10, "opp", "10")
	card(72, 55, 9, "you", "9")
end

local function fallback(root: Frame)
	box(root, 36, 40, 44, 44, "you", 0.25, -10)
	box(root, 64, 60, 44, 44, "opp", 0.5)
	dot(root, 50, 50, 14, "card")
end

-- A square drawing `size` pixels across.
function Icons.draw(gameId: string, size: number, props: Kit.Props?): GuiObject
	local all: Kit.Props = { Name = "Icon", Size = UDim2.fromOffset(size, size) }
	for key, value in props or {} do
		all[key] = value
	end
	local picture, offset, cell = Images.icon(if gameId == "CupPongAim" then "CupPong" else gameId)
	if picture then
		all.Image, all.ImageRectOffset, all.ImageRectSize = picture, offset, cell
		return Kit.new("ImageLabel", all)
	end
	local root = Kit.group(all)
	local drawing = drawings[gameId]
	if drawing then
		drawing(root, size / 100)
	else
		fallback(root)
	end
	return root
end

-- A plain interface icon (Ui/Images "ui:<name>") tinted with `token`. Nil while its
-- sheet has no asset id: draw it yourself then.
function Icons.ui(name: string, size: number, token: Theme.Token, props: Kit.Props?): ImageLabel?
	local picture, offset, cell = Images.icon("ui:" .. name)
	if not picture then
		return nil
	end
	local all: Kit.Props = {
		Name = "Glyph",
		Size = UDim2.fromOffset(size, size),
		Image = picture,
		ImageRectOffset = offset,
		ImageRectSize = cell,
		Theme = { ImageColor3 = token },
	}
	for key, value in props or {} do
		all[key] = value
	end
	return Kit.new("ImageLabel", all)
end

-- The same in the middle of `parent`. False while there is no picture.
function Icons.centre(parent: Instance, name: string, size: number, token: Theme.Token): boolean
	return Icons.ui(name, size, token, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = parent,
	}) ~= nil
end

return Icons
