--!strict
-- The pieces on the play-*.png sheets (drawn by docs/art/icons/play.js). A sheet
-- with no asset id in Ui/Images is simply not used: the views draw frames then.
local Images = require(script.Parent.Parent.Ui.Images)
local Kit = require(script.Parent.Parent.Ui.Kit)

local Pictures = {}

type Piece = { sheet: string, x: number, y: number, w: number, h: number }

local function piece(sheet: string, x: number, y: number, w: number, h: number): Piece
	return { sheet = "play-" .. sheet, x = x, y = y, w = w, h = h }
end

local pieces: { [string]: Piece } = {
	poolTable = piece("pool", 0, 0, 540, 983),
	cue = piece("pool", 560, 470, 460, 18),
	poolShadow = piece("pool", 560, 500, 128, 128),

	cupTable = piece("cup", 0, 0, 600, 960),
	cupYou = piece("cup", 612, 0, 220, 244),
	cupOpp = piece("cup", 804, 260, 220, 244),
	lipYou = piece("cup", 612, 520, 220, 244),
	lipOpp = piece("cup", 804, 780, 220, 244),
	pong = piece("cup", 848, 4, 128, 128),
	cupShadow = piece("cup", 848, 140, 110, 110),
	ring = piece("cup", 610, 780, 180, 104),

	turf = piece("golf", 0, 0, 420, 588),
	rough = piece("golf", 428, 0, 300, 420),
	plankH = piece("golf", 0, 600, 1024, 40),
	moverH = piece("golf", 0, 648, 1024, 40),
	plankV = piece("golf", 736, 0, 40, 590),
	moverV = piece("golf", 784, 0, 40, 590),
	sand = piece("golf", 0, 700, 300, 240),
	water = piece("golf", 310, 700, 300, 240),
	chevron = piece("golf", 620, 700, 64, 64),
	bumper = piece("golf", 694, 700, 128, 128),
	hole = piece("golf", 832, 700, 128, 96),
	flag = piece("golf", 840, 4, 150, 240),
	ball = piece("golf", 620, 846, 96, 96),
	ballOpp = piece("golf", 724, 840, 96, 96),
	golfShadow = piece("golf", 832, 810, 128, 128),
	screw = piece("golf", 700, 946, 32, 32),

	goal = piece("goal", 0, 0, 990, 420),
	goalTurf = piece("goal", 0, 424, 440, 600),
	football = piece("goal", 460, 430, 128, 128),
	goalShadow = piece("goal", 460, 580, 128, 128),
	keeperYou = piece("goal", 600, 430, 180, 250),
	keeperOpp = piece("goal", 800, 430, 180, 250),
}
-- pieces Shuffleboard
pieces.archeryField = piece("archery", 0, 0, 560, 700) -- play-archery.js
pieces.archeryTarget = piece("archery", 572, 0, 440, 520)
pieces.archeryBow = piece("archery", 0, 712, 700, 200)
pieces.archeryArrow = piece("archery", 720, 540, 48, 400)
pieces.archeryYou = piece("archery", 800, 540, 100, 100)
pieces.archeryOpp = piece("archery", 912, 540, 100, 100)
pieces.iceSlab = piece("knockout", 0, 0, 640, 690) -- Knockout (play-knockout.js)
pieces.iceWater = piece("knockout", 0, 700, 320, 320)
pieces.puckYou = piece("knockout", 660, 0, 200, 200)
pieces.puckOpp = piece("knockout", 660, 210, 200, 200)
pieces.airTable = piece("airhockey", 0, 0, 600, 960) -- Air Hockey (play-airhockey.js)
pieces.airMalletYou = piece("airhockey", 620, 0, 200, 200)
pieces.airMalletOpp = piece("airhockey", 620, 220, 200, 200)
pieces.airPuck = piece("airhockey", 620, 440, 128, 128)
-- Block Tower: three wooden block fronts and the table (play-blocktower.js)
for n = 1, 3 do
	pieces["wood" .. n] = piece("blocktower", 0, (n - 1) * 160, 384, 144)
end
pieces.towerTable = piece("blocktower", 0, 480, 1024, 96)
pieces.worldMap = piece("map", 0, 0, 1024, 512) -- Map Pin's world (map.js)
pieces.laneArt = piece("bowling", 0, 0, 600, 960)
pieces.pin = piece("bowling", 620, 0, 120, 270)
pieces.pinDown = piece("bowling", 620, 290, 264, 120)
pieces.bowlingBall = piece("bowling", 620, 430, 200, 200)
pieces.dartBoard = piece("darts", 0, 0, 800, 800)
pieces.dartYou = piece("darts", 812, 0, 200, 200)
pieces.dartOpp = piece("darts", 812, 204, 200, 200)
pieces.heldYou = piece("darts", 812, 408, 100, 300)
pieces.tankSky = piece("tanks", 624, 0, 400, 400) -- Tank Duel (play-tanks.js)
pieces.tankMoon = piece("tanks", 930, 420, 90, 90)
pieces.tankCloud = piece("tanks", 624, 510, 300, 130)
-- obstacles, 10 field units wide and 34 tall, cut off at the bottom to their height
pieces.tankTower = piece("tanks", 0, 0, 200, 680)
pieces.tankMill = piece("tanks", 208, 0, 200, 680)
pieces.tankRocks = piece("tanks", 416, 0, 200, 680)
pieces.tankYou = piece("tanks", 0, 690, 240, 160)
pieces.tankOpp = piece("tanks", 250, 690, 240, 160)
pieces.tankBarrel = piece("tanks", 500, 690, 224, 48)
pieces.tankShell = piece("tanks", 740, 690, 64, 64)
pieces.tankPuff = piece("tanks", 820, 690, 160, 160)
-- Sea Battle: boats bow to the right at 120 px a square, yours then theirs, and the marks.
for n, side in { "You", "Opp" } do
	local y = (n - 1) * 384
	local function boat(name: string, x: number, row: number, squares: number)
		pieces["sea" .. name .. side] = piece("sea", x, y + row * 128, squares * 120, 120)
	end
	boat("CarrierWhole", 0, 0, 4)
	boat("CarrierSunk", 488, 0, 4)
	boat("DestroyerWhole", 0, 1, 3)
	boat("DestroyerSunk", 368, 1, 3)
	boat("PatrolWhole", 736, 1, 2)
	boat("SubmarineWhole", 0, 2, 3)
	boat("SubmarineSunk", 368, 2, 3)
	boat("PatrolSunk", 736, 2, 2)
end
pieces.seaHit = piece("sea", 0, 776, 160, 160)
pieces.seaMiss = piece("sea", 168, 776, 160, 160)
pieces.seaSmoke = piece("sea", 336, 776, 160, 160)
pieces.seaWaves = piece("sea", 760, 768, 256, 256)
-- pool balls 0 (the cue ball) to 15, four to a row
for n = 0, 15 do
	pieces["ball" .. n] = piece("pool", 564 + (n % 4) * 112, 4 + (n // 4) * 112, 104, 104)
end

function Pictures.has(sheet: string): boolean
	return ((Images.sheets :: { [string]: string })[sheet] or "") ~= ""
end

-- Shows a piece on `label`. `across` and `down` keep only that share of it,
-- counted from its top left.
function Pictures.show(label: ImageLabel, name: string, across: number?, down: number?)
	local at = pieces[name]
	label.Image = (Images.sheets :: { [string]: string })[at.sheet]
	label.ImageRectOffset = Vector2.new(at.x, at.y)
	label.ImageRectSize = Vector2.new(at.w * (across or 1), at.h * (down or 1))
end

-- A piece as an ImageLabel filling its parent unless `props` say otherwise.
function Pictures.new(name: string, props: { [string]: any }): ImageLabel
	props.BackgroundTransparency = 1
	props.Size = props.Size or UDim2.fromScale(1, 1)
	local parent = props.Parent
	props.Parent = nil
	local label = Kit.new("ImageLabel", props) :: ImageLabel
	Pictures.show(label, name)
	label.Parent = parent
	return label
end

return Pictures
