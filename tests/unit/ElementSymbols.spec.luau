local Elements = require("../../src/shared/Games/ElementSymbols/Elements")
local Cpu = require("../../src/shared/Games/ElementSymbols/Cpu")
local Rules = require("../../src/shared/Games/ElementSymbols/Rules")
local t = require("./t")

local function pick(s, seat, right, now)
	local round = s.rounds[s.round]
	local choice = if right then round.answer else round.answer % 4 + 1
	local action = { round = s.round, choice = choice }
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

local NAMES = [[Hydrogen Helium Lithium Beryllium Boron Carbon Nitrogen Oxygen Fluorine Neon
Sodium Magnesium Aluminium Silicon Phosphorus Sulfur Chlorine Argon Potassium Calcium Scandium
Titanium Vanadium Chromium Manganese Iron Cobalt Nickel Copper Zinc Gallium Germanium Arsenic
Selenium Bromine Krypton Rubidium Strontium Yttrium Zirconium Niobium Molybdenum Technetium
Ruthenium Rhodium Palladium Silver Cadmium Indium Tin Antimony Tellurium Iodine Xenon Caesium
Barium Lanthanum Cerium Praseodymium Neodymium Promethium Samarium Europium Gadolinium Terbium
Dysprosium Holmium Erbium Thulium Ytterbium Lutetium Hafnium Tantalum Tungsten Rhenium Osmium
Iridium Platinum Gold Mercury Thallium Lead Bismuth Polonium Astatine Radon Francium Radium
Actinium Thorium Protactinium Uranium Neptunium Plutonium Americium Curium Berkelium Californium
Einsteinium Fermium Mendelevium Nobelium Lawrencium Rutherfordium Dubnium Seaborgium Bohrium
Hassium Meitnerium Darmstadtium Roentgenium Copernicium Nihonium Flerovium Moscovium Livermorium
Tennessine Oganesson]]
local SYMBOLS = [[H He Li Be B C N O F Ne Na Mg Al Si P S Cl Ar K Ca Sc Ti V Cr Mn Fe Co Ni Cu Zn
Ga Ge As Se Br Kr Rb Sr Y Zr Nb Mo Tc Ru Rh Pd Ag Cd In Sn Sb Te I Xe Cs Ba La Ce Pr Nd Pm Sm Eu
Gd Tb Dy Ho Er Tm Yb Lu Hf Ta W Re Os Ir Pt Au Hg Tl Pb Bi Po At Rn Fr Ra Ac Th Pa U Np Pu Am Cm
Bk Cf Es Fm Md No Lr Rf Db Sg Bh Hs Mt Ds Rg Cn Nh Fl Mc Lv Ts Og]]

local function words(text)
	local out = {}
	for word in string.gmatch(text, "%a+") do
		table.insert(out, word)
	end
	return out
end

t.test("all 118 elements, in order, with unique symbols and names", function()
	local names, symbols = words(NAMES), words(SYMBOLS)
	t.eq(#Elements.list, 118)
	t.eq(#names, 118)
	t.eq(#symbols, 118)
	local seen = {}
	for i, element in Elements.list do
		t.eq(element.name, names[i])
		t.eq(element.symbol, symbols[i])
		t.eq(element.number, i)
		t.ok(not seen[element.name] and not seen[element.symbol], "duplicate " .. element.name)
		seen[element.name], seen[element.symbol] = true, true
		t.ok(element.tier == 1 or element.tier == 2 or element.tier == 3, element.name)
	end
end)

t.test("well known first, no repeats, four different choices, both ways round", function()
	local reversed, asked = 0, 0
	for seed = 1, 600 do
		local options = { rounds = ({ 5, 10, 15 })[seed % 3 + 1] }
		local s = Rules.new(seed, 1, options)
		t.eq(#s.rounds, options.rounds)
		t.ok(not s.rounds[1].reversed, "starts the other way round")
		local seen, last = {}, 1
		for _, round in s.rounds do
			local answer = Elements.bySymbol[round.id]
			t.ok(not seen[round.id], "asked twice")
			seen[round.id] = true
			t.ok(answer.tier >= last, "easier element later")
			last = answer.tier
			t.eq(#round.choices, 4)
			t.eq(round.choices[round.answer], round.id)
			local symbols = {}
			for _, symbol in round.choices do
				t.ok(Elements.bySymbol[symbol] and not symbols[symbol], "bad choices")
				symbols[symbol] = true
			end
			asked += 1
			reversed += if round.reversed then 1 else 0
		end
	end
	t.ok(reversed / asked > 0.15 and reversed / asked < 0.4, "reversed " .. reversed / asked)
end)

t.test("the view sends one side and four of the other, the answer only at the reveal", function()
	for _, reversed in { false, true } do
		local s = Rules.new(4, 1)
		local round = s.rounds[1]
		round.reversed = reversed
		local element = Elements.bySymbol[round.id]
		pick(s, 2, true, 1)
		local view = Rules.view(s, 1)
		t.eq(view.reveal, nil)
		t.eq(view.answer, nil)
		t.eq(view.id, nil)
		t.eq(view.rounds, 10)
		t.eq(view.score, { 0, 0 })
		t.eq(view.question, if reversed then element.name else element.symbol)
		t.eq(view.choices[round.answer], if reversed then element.symbol else element.name)
		t.eq(view.opponentPicked, true)
		t.serialisable(view)
		pick(s, 1, false, 2)
		t.eq(Rules.view(s, 1).reveal.answer, round.answer)
		t.eq(Rules.view(s, 2).score, { 0, 145 })
	end
end)

t.test("rejects hostile and stale input", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { 0, 5, 1.5, 0 / 0, math.huge, "1" } do
		t.ok(not Rules.validate(s, 1, { round = 1, choice = bad }, 1), "accepted " .. tostring(bad))
	end
	t.ok(not Rules.validate(s, 1, { round = 2, choice = 1 }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 1 }, 9), "too late")
end)

t.test("practice keeps a best", function()
	local s = Rules.new(4, 1, { solo = true })
	local now = 0
	for _ = 1, 10 do
		now += 0.3
		pick(s, 1, true, now)
		now += 1.6
		Rules.tick(s, now)
	end
	t.eq(Rules.result(s).winner, 1)
	t.eq(Rules.best(s, 1), s.score[1])
end)

t.test("CPU wins about a quarter, a half and three quarters", function()
	-- A sensible person: knows the everyday ones, less the further on; 2 to 5 s.
	local person = {}
	function person.next(state, seat, rng, now)
		if state.done or state.phase ~= "ask" or state.picks[seat] ~= 0 then
			return 0.2, nil
		end
		local round = state.rounds[state.round]
		local accuracy = ({ 0.93, 0.72, 0.48 })[Elements.bySymbol[round.id].tier]
		local choice = if rng:chance(accuracy) then round.answer else round.answer % 4 + 1
		local wait = rng:range(2, 5) - (now - state.phaseAt)
		return math.max(0.1, wait), { round = state.round, choice = choice }
	end
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local both = {
			next = function(state, seat, who, rng, now)
				if who == "person" then
					return person.next(state, seat, rng, now)
				end
				return Cpu.next(state, seat, who, rng, now)
			end,
		}
		local wins = 0
		for seed = 1, 1000 do
			local result = t.playout(Rules, both, { level, "person" }, seed)
			wins += if result.winner == 1 then 1 elseif result.winner == 0 then 0.5 else 0
		end
		rates[level] = wins / 1000
		print(`    CPU {level}: {math.floor(rates[level] * 100 + 0.5)}%`)
	end
	t.ok(rates.easy > 0.17 and rates.easy < 0.33, "easy " .. rates.easy)
	t.ok(rates.medium > 0.4 and rates.medium < 0.6, "medium " .. rates.medium)
	t.ok(rates.hard > 0.67 and rates.hard < 0.83, "hard " .. rates.hard)
end)

t.done()
