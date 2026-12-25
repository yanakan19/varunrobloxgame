--!strict
-- The lists for Name Them All. Commas part the members, "|" parts a member's other
-- names; the first name is the one shown. Plurals, spaces and punctuation need no
-- entry of their own. Only closed or generous lists, with nothing disputed, no
-- brands, and nothing a child should not read.
local Categories = {}

export type Category = {
	name: string,
	names: { string }, -- the members, as shown
	keys: { [string]: number }, -- every accepted spelling, to its member
}

local SOURCE: { { string } } = {
	{
		"US states",
		[[Alabama, Alaska, Arizona, Arkansas, California, Colorado, Connecticut, Delaware, Florida,
		Georgia, Hawaii, Idaho, Illinois, Indiana, Iowa, Kansas, Kentucky, Louisiana, Maine, Maryland,
		Massachusetts, Michigan, Minnesota, Mississippi, Missouri, Montana, Nebraska, Nevada,
		New Hampshire, New Jersey, New Mexico, New York, North Carolina, North Dakota, Ohio, Oklahoma,
		Oregon, Pennsylvania, Rhode Island, South Carolina, South Dakota, Tennessee, Texas, Utah,
		Vermont, Virginia, Washington, West Virginia, Wisconsin, Wyoming]],
	},
	{
		"Countries in Africa",
		[[Algeria, Angola, Benin, Botswana, Burkina Faso, Burundi, Cape Verde|Cabo Verde, Cameroon,
		Central African Republic|CAR, Chad, Comoros,
		DR Congo|Democratic Republic of the Congo|DRC|Democratic Republic of Congo|Congo Kinshasa,
		Republic of the Congo|Congo|Republic of Congo|Congo Brazzaville, Djibouti, Egypt,
		Equatorial Guinea, Eritrea, Eswatini|Swaziland, Ethiopia, Gabon, Gambia|The Gambia, Ghana,
		Guinea, Guinea-Bissau, Ivory Coast|Cote d'Ivoire, Kenya, Lesotho, Liberia, Libya, Madagascar,
		Malawi, Mali, Mauritania, Mauritius, Morocco, Mozambique, Namibia, Niger, Nigeria, Rwanda,
		Sao Tome and Principe|Sao Tome, Senegal, Seychelles, Sierra Leone, Somalia, South Africa,
		South Sudan, Sudan, Tanzania, Togo, Tunisia, Uganda, Zambia, Zimbabwe]],
	},
	{
		"Countries in Europe",
		[[Albania, Andorra, Armenia, Austria, Azerbaijan, Belarus, Belgium,
		Bosnia and Herzegovina|Bosnia|Bosnia Herzegovina, Bulgaria, Croatia, Cyprus,
		Czechia|Czech Republic, Denmark, Estonia, Finland, France, Georgia, Germany, Greece, Hungary,
		Iceland, Ireland, Italy, Kazakhstan, Latvia, Liechtenstein, Lithuania, Luxembourg, Malta,
		Moldova, Monaco, Montenegro, Netherlands|Holland|The Netherlands, North Macedonia|Macedonia,
		Norway, Poland, Portugal, Romania, Russia, San Marino, Serbia, Slovakia, Slovenia, Spain,
		Sweden, Switzerland, Turkey|Turkiye, Ukraine,
		United Kingdom|UK|Great Britain|Britain|England|Scotland|Wales, Vatican City|Vatican]],
	},
	{
		"Countries in North America",
		[[United States|USA|US|America|United States of America, Canada, Mexico, Guatemala, Belize,
		El Salvador, Honduras, Nicaragua, Costa Rica, Panama, Cuba, Jamaica, Haiti,
		Dominican Republic, Bahamas|The Bahamas, Barbados, Trinidad and Tobago|Trinidad, Grenada,
		Dominica, Saint Lucia|St Lucia,
		Saint Vincent and the Grenadines|Saint Vincent|St Vincent|St Vincent and the Grenadines,
		Antigua and Barbuda|Antigua, Saint Kitts and Nevis|Saint Kitts|St Kitts|St Kitts and Nevis]],
	},
	{
		"Countries in South America",
		[[Argentina, Bolivia, Brazil, Chile, Colombia, Ecuador, Guyana, Paraguay, Peru, Suriname,
		Uruguay, Venezuela]],
	},
	{
		"Canadian provinces and territories",
		[[Ontario, Quebec, British Columbia|BC, Alberta, Manitoba, Saskatchewan, Nova Scotia,
		New Brunswick, Newfoundland and Labrador|Newfoundland, Prince Edward Island|PEI, Yukon,
		Northwest Territories, Nunavut]],
	},
	{
		"Planets",
		[[Mercury, Venus, Earth, Mars, Jupiter, Saturn, Uranus, Neptune]],
	},
	{
		"Star signs",
		[[Aries, Taurus, Gemini, Cancer, Leo, Virgo, Libra, Scorpio|Scorpius, Sagittarius,
		Capricorn|Capricornus, Aquarius, Pisces]],
	},
	{
		"Greek letters",
		[[Alpha, Beta, Gamma, Delta, Epsilon, Zeta, Eta, Theta, Iota, Kappa, Lambda, Mu, Nu, Xi,
		Omicron, Pi, Rho, Sigma, Tau, Upsilon, Phi, Chi, Psi, Omega]],
	},
	{
		"Chemical elements",
		[[Hydrogen, Helium, Lithium, Beryllium, Boron, Carbon, Nitrogen, Oxygen, Fluorine, Neon,
		Sodium, Magnesium, Aluminium|Aluminum, Silicon, Phosphorus, Sulfur|Sulphur, Chlorine, Argon,
		Potassium, Calcium, Scandium, Titanium, Vanadium, Chromium, Manganese, Iron, Cobalt, Nickel,
		Copper, Zinc, Gallium, Germanium, Arsenic, Selenium, Bromine, Krypton, Rubidium, Strontium,
		Yttrium, Zirconium, Niobium, Molybdenum, Technetium, Ruthenium, Rhodium, Palladium, Silver,
		Cadmium, Indium, Tin, Antimony, Tellurium, Iodine, Xenon, Caesium|Cesium, Barium, Lanthanum,
		Cerium, Praseodymium, Neodymium, Promethium, Samarium, Europium, Gadolinium, Terbium,
		Dysprosium, Holmium, Erbium, Thulium, Ytterbium, Lutetium, Hafnium, Tantalum,
		Tungsten|Wolfram, Rhenium, Osmium, Iridium, Platinum, Gold, Mercury, Thallium, Lead, Bismuth,
		Polonium, Astatine, Radon, Francium, Radium, Actinium, Thorium, Protactinium, Uranium,
		Neptunium, Plutonium, Americium, Curium, Berkelium, Californium, Einsteinium, Fermium,
		Mendelevium, Nobelium, Lawrencium, Rutherfordium, Dubnium, Seaborgium, Bohrium, Hassium,
		Meitnerium, Darmstadtium, Roentgenium, Copernicium, Nihonium, Flerovium, Moscovium,
		Livermorium, Tennessine, Oganesson]],
	},
	{
		"Farm animals",
		[[Cow|Cattle, Pig|Hog, Sheep, Chicken|Hen, Horse, Goat, Duck, Goose|Geese, Turkey,
		Donkey, Mule, Rooster|Cockerel, Bull, Ox|Oxen, Calf, Lamb, Ram, Ewe, Piglet, Chick, Foal,
		Pony, Llama, Alpaca, Rabbit, Dog|Sheepdog, Cat, Bee|Honeybee, Buffalo, Ostrich, Emu, Deer,
		Duckling, Gosling, Sow, Boar, Mare, Stallion, Heifer, Steer, Mouse|Mice, Quail, Yak, Camel,
		Fish, Reindeer, Peacock, Pigeon, Guinea Fowl]],
	},
	{
		"Fruits",
		[[Apple, Banana, Orange, Grape, Strawberry, Mango, Pineapple, Watermelon, Peach, Pear, Cherry,
		Lemon, Lime, Kiwi|Kiwifruit, Blueberry, Raspberry, Blackberry, Plum, Apricot, Melon,
		Cantaloupe, Honeydew, Grapefruit, Pomegranate, Papaya|Pawpaw, Coconut, Fig, Date, Guava,
		Lychee|Litchi, Passion Fruit, Dragon Fruit|Pitaya, Nectarine, Tangerine, Mandarin, Clementine,
		Satsuma, Cranberry, Gooseberry, Blackcurrant, Redcurrant, Currant, Mulberry, Elderberry,
		Boysenberry, Avocado, Tomato, Olive, Persimmon, Quince, Kumquat, Star Fruit|Carambola,
		Jackfruit, Durian, Plantain, Rhubarb, Rambutan, Tamarind, Soursop, Breadfruit, Pomelo,
		Mangosteen, Longan, Loquat, Acai, Damson, Prune, Raisin, Sultana, Ugli Fruit,
		Prickly Pear, Cloudberry, Bilberry, Huckleberry, Yuzu]],
	},
	{
		"Vegetables",
		[[Carrot, Potato, Tomato, Onion, Broccoli, Cabbage, Lettuce, Cucumber, Pea, Corn|Sweetcorn|Maize,
		Pepper|Bell Pepper|Capsicum, Spinach, Cauliflower, Celery, Garlic, Mushroom, Pumpkin,
		Sweet Potato, Yam, Bean|Green Bean, Beetroot|Beet, Radish, Turnip, Parsnip, Swede|Rutabaga,
		Leek, Kale, Asparagus, Courgette|Zucchini, Aubergine|Eggplant, Squash, Butternut Squash,
		Brussels Sprout|Sprout, Artichoke, Okra, Chard, Fennel, Rocket|Arugula,
		Spring Onion|Scallion|Green Onion, Shallot, Chilli|Chili|Chile, Ginger, Cassava, Pak Choi|Bok Choy,
		Watercress, Endive, Kohlrabi, Marrow, Avocado, Olive, Lentil, Chickpea, Broad Bean, Runner Bean,
		Kidney Bean, Mangetout|Snow Pea, Rhubarb, Horseradish, Celeriac, Chicory, Bamboo Shoot]],
	},
	{
		"Colours",
		[[Red, Orange, Yellow, Green, Blue, Purple, Pink, Brown, Black, White, Grey|Gray, Violet,
		Indigo, Turquoise, Cyan, Magenta, Maroon, Navy|Navy Blue, Teal, Lime|Lime Green, Gold, Silver,
		Bronze, Beige, Cream, Ivory, Tan, Khaki, Olive, Coral, Salmon, Peach, Crimson, Scarlet,
		Burgundy, Lavender, Lilac, Mauve, Plum, Amber, Aqua, Aquamarine, Azure, Charcoal, Emerald,
		Fuchsia, Jade, Mustard, Ochre, Ruby, Sapphire, Mint, Rose, Rust, Copper, Sky Blue,
		Royal Blue, Baby Blue, Vermilion, Cerise, Periwinkle, Taupe, Sepia, Mahogany, Apricot,
		Lemon, Chocolate, Pearl, Platinum]],
	},
	{
		"Sports",
		[[Football|Soccer, Basketball, Tennis, Baseball, Cricket, Golf, Rugby, Hockey|Field Hockey,
		Ice Hockey, American Football, Volleyball, Badminton, Table Tennis|Ping Pong, Swimming,
		Athletics|Track and Field, Running, Boxing, Cycling, Gymnastics, Skiing, Snowboarding,
		Surfing, Skateboarding, Ice Skating|Skating|Figure Skating, Netball, Softball, Handball,
		Water Polo, Squash, Bowling, Archery, Fencing, Judo, Karate, Taekwondo, Wrestling,
		Weightlifting, Rowing, Sailing, Canoeing, Kayaking, Diving, Horse Riding|Equestrian,
		Climbing|Rock Climbing, Triathlon, Marathon, Lacrosse, Curling, Darts, Snooker, Pool,
		Billiards, Dodgeball, Rounders, Frisbee|Ultimate Frisbee, Polo, Motor Racing|Motorsport,
		Formula One|Formula 1, Bobsleigh|Bobsled, Luge, Biathlon, Pole Vault, High Jump, Long Jump,
		Javelin, Shot Put, Discus, Hurdles, Kabaddi, Pickleball, Padel, Windsurfing, Cheerleading,
		Hiking, Fishing, Shooting, Kickboxing, Sumo]],
	},
	{
		"Musical instruments",
		[[Piano, Guitar, Violin, Drum|Drums|Drum Kit, Flute, Trumpet, Saxophone|Sax, Clarinet, Cello,
		Harp, Trombone, Tuba, Oboe, Bassoon, French Horn|Horn, Viola, Double Bass, Bass Guitar|Bass,
		Electric Guitar, Banjo, Ukulele, Mandolin, Harmonica|Mouth Organ, Accordion, Organ, Keyboard,
		Synthesizer|Synth|Synthesiser, Xylophone, Glockenspiel, Triangle, Tambourine, Maracas|Maraca,
		Cymbal, Recorder, Piccolo, Bagpipes|Bagpipe, Didgeridoo, Sitar, Lute, Lyre, Bongo, Conga,
		Timpani|Kettle Drum, Marimba, Vibraphone, Cornet, Bugle, Kazoo, Whistle, Pan Pipes|Panpipes,
		Harpsichord, Castanets|Castanet, Gong, Bell, Cowbell, Djembe, Tabla, Steel Drum, Snare Drum,
		Bass Drum, Fiddle, Zither, Ocarina, Melodica, Euphonium, Flugelhorn, Cor Anglais]],
	},
	{
		"Birds",
		[[Eagle, Owl, Parrot, Penguin, Robin, Pigeon, Dove, Crow, Raven, Sparrow, Swan, Duck,
		Goose|Geese, Chicken|Hen, Rooster, Turkey, Flamingo, Peacock, Ostrich, Emu, Kiwi, Hawk,
		Falcon, Vulture, Condor, Seagull|Gull, Pelican, Puffin, Toucan, Woodpecker, Hummingbird,
		Kingfisher, Canary, Budgie|Budgerigar, Cockatoo, Cockatiel, Macaw, Magpie, Jay|Blue Jay,
		Cardinal, Blackbird, Starling, Swallow, Swift, Finch, Goldfinch, Wren, Blue Tit, Thrush,
		Cuckoo, Heron, Stork, Crane, Ibis, Albatross, Cormorant, Kite, Buzzard, Osprey, Quail,
		Pheasant, Partridge, Grouse, Nightingale, Lark|Skylark, Oriole, Chickadee, Cassowary,
		Kookaburra, Lovebird, Hornbill, Roadrunner, Spoonbill, Sandpiper]],
	},
	{
		"Sea animals",
		[[Shark, Whale, Dolphin, Octopus|Octopi, Squid, Jellyfish, Crab, Lobster, Shrimp, Prawn,
		Starfish|Sea Star, Seahorse, Turtle|Sea Turtle, Seal, Sea Lion, Walrus, Orca|Killer Whale,
		Blue Whale, Great White Shark, Hammerhead|Hammerhead Shark, Stingray, Manta Ray|Ray, Eel,
		Clownfish, Swordfish, Tuna, Salmon, Cod, Fish, Pufferfish|Blowfish, Angelfish, Lionfish,
		Barracuda, Anglerfish, Oyster, Clam, Mussel, Scallop, Snail|Sea Snail, Coral, Sponge,
		Sea Urchin|Urchin, Sea Cucumber, Anemone|Sea Anemone, Cuttlefish, Nautilus, Narwhal,
		Beluga|Beluga Whale, Porpoise, Manatee, Dugong, Otter|Sea Otter, Penguin, Krill, Plankton,
		Sardine, Herring, Mackerel, Halibut, Flounder, Marlin, Sailfish, Barnacle, Crayfish, Piranha]],
	},
	{
		"Insects and bugs",
		[[Ant, Bee, Wasp, Fly, Butterfly, Moth, Beetle, Ladybird|Ladybug, Grasshopper, Cricket,
		Locust, Dragonfly, Damselfly, Mosquito, Flea, Louse|Lice, Tick, Spider, Scorpion, Centipede,
		Millipede, Caterpillar, Cockroach|Roach, Termite, Earwig, Aphid|Greenfly, Firefly|Glowworm,
		Bumblebee, Honeybee, Hornet, Gnat, Midge, Mantis|Praying Mantis, Stick Insect, Woodlouse,
		Snail, Slug, Worm|Earthworm, Weevil, Cicada, Lacewing, Stink Bug, Stag Beetle, Horsefly,
		Fruit Fly, Silkworm, Mite, Maggot, Tarantula, Daddy Long Legs, Silverfish]],
	},
	{
		"Trees",
		[[Oak, Pine, Maple, Birch, Willow, Palm, Apple, Cherry, Ash, Beech, Elm, Fir, Spruce, Cedar,
		Redwood, Sequoia, Yew, Holly, Sycamore, Chestnut, Horse Chestnut|Conker, Walnut, Hazel,
		Poplar, Aspen, Alder, Lime, Linden, Cypress, Juniper, Larch, Hawthorn, Rowan, Magnolia,
		Eucalyptus, Bamboo, Baobab, Banyan, Acacia, Mahogany, Teak, Ebony, Rosewood, Olive, Fig,
		Lemon, Orange, Pear, Plum, Peach, Mango, Coconut, Rubber, Cocoa|Cacao, Avocado, Monkey Puzzle,
		Hickory, Dogwood, Mulberry, Pecan, Almond, Bonsai, Hemlock, Sandalwood, Balsa, Plane,
		Weeping Willow]],
	},
	{
		"Flowers",
		[[Rose, Tulip, Daisy, Sunflower, Lily, Daffodil, Orchid, Poppy, Violet, Bluebell, Lavender,
		Carnation, Dandelion, Buttercup, Iris, Peony, Marigold, Pansy, Petunia, Hyacinth, Crocus,
		Snowdrop, Hibiscus, Jasmine, Lotus, Water Lily, Chrysanthemum, Dahlia, Geranium, Begonia,
		Azalea, Camellia, Magnolia, Lilac, Honeysuckle, Foxglove, Forget Me Not, Gardenia, Freesia,
		Gerbera, Zinnia, Aster, Primrose, Cornflower, Clover, Snapdragon, Sweet Pea, Gladiolus,
		Hydrangea, Rhododendron, Anemone, Amaryllis, Lupin|Lupine, Delphinium, Cosmos, Heather,
		Wisteria, Blossom, Cowslip, Thistle, Narcissus, Morning Glory, Lily of the Valley]],
	},
	{
		"Parts of the body",
		[[Head, Hair, Face, Eye, Ear, Nose, Mouth, Lip, Tooth|Teeth, Tongue, Chin, Cheek, Forehead,
		Eyebrow, Eyelash, Eyelid, Neck, Throat, Shoulder, Arm, Elbow, Wrist, Hand, Finger, Thumb,
		Nail|Fingernail, Knuckle, Palm, Chest, Back, Stomach|Tummy|Belly, Waist, Hip, Leg, Thigh,
		Knee, Shin, Calf, Ankle, Foot|Feet, Heel, Toe, Skin, Bone, Muscle, Brain, Heart, Lung, Liver,
		Kidney, Rib, Spine|Backbone, Skull, Jaw, Vein, Artery, Blood Vessel, Nerve, Joint, Tendon,
		Armpit, Belly Button|Navel, Forearm, Collarbone, Pelvis, Intestine, Nostril, Pupil, Gum]],
	},
	{
		"Clothes",
		[[Shirt, T-shirt|Tee|Tee Shirt, Trousers|Trouser|Pants, Jeans|Jean, Shorts|Short, Skirt,
		Dress, Jumper|Sweater|Pullover, Hoodie, Sweatshirt, Cardigan, Jacket, Coat, Raincoat,
		Blazer, Suit, Waistcoat|Vest, Tie, Bow Tie, Scarf, Glove, Mitten, Hat, Cap, Beanie, Helmet,
		Sock, Stocking, Tights, Shoe, Boot, Trainer|Sneaker, Sandal, Slipper, Flip Flop, Heel,
		Wellington|Welly, Belt, Blouse, Top, Tank Top, Polo Shirt, Leggings|Legging, Joggers|Jogger,
		Tracksuit, Pyjamas|Pajamas|Pyjama|Pajama, Dressing Gown|Robe, Swimsuit|Swimming Costume,
		Trunks|Swimming Trunks, Apron, Uniform, Gown, Kilt, Sari|Saree, Kimono, Poncho, Cape,
		Cloak, Overalls|Dungarees, Onesie, Underwear, Braces|Suspenders, Earmuffs, Anorak|Parka]],
	},
	{
		"Things in a kitchen",
		[[Fridge|Refrigerator, Freezer, Oven, Cooker|Stove|Hob, Microwave, Sink, Tap|Faucet, Kettle,
		Toaster, Blender, Mixer, Dishwasher, Washing Machine, Table, Chair, Stool, Cupboard|Cabinet,
		Drawer, Shelf, Worktop|Counter, Pantry, Bin|Trash Can, Pot, Pan|Frying Pan|Saucepan, Wok,
		Lid, Plate, Bowl, Cup, Mug, Glass, Jug|Pitcher, Teapot, Knife|Knives, Fork, Spoon, Teaspoon,
		Ladle, Spatula, Whisk, Tongs, Peeler, Grater, Colander, Sieve|Strainer, Chopping Board|Cutting Board,
		Rolling Pin, Measuring Cup, Scales|Scale, Tin Opener|Can Opener, Bottle Opener, Corer,
		Baking Tray, Oven Glove|Oven Mitt, Apron, Tea Towel|Dish Towel, Sponge, Napkin, Timer,
		Funnel, Masher, Juicer, Slow Cooker, Air Fryer, Coffee Maker|Coffee Machine, Chopsticks,
		Straw, Tray, Jar, Container, Foil, Cling Film, Cookbook, Salt, Pepper]],
	},
	{
		"Jobs",
		[[Teacher, Doctor, Nurse, Police Officer|Policeman|Policewoman|Police, Firefighter|Fireman,
		Chef, Cook, Farmer, Pilot, Dentist, Vet|Veterinarian, Lawyer, Judge, Engineer, Scientist,
		Artist, Painter, Singer, Dancer, Actor|Actress, Writer|Author, Journalist, Baker, Butcher,
		Builder, Plumber, Electrician, Carpenter, Mechanic, Driver, Bus Driver, Taxi Driver,
		Postman|Mail Carrier|Postwoman, Cleaner, Janitor|Caretaker, Waiter|Waitress, Cashier,
		Shopkeeper, Librarian, Accountant, Banker, Architect, Designer, Programmer|Coder|Developer,
		Astronaut, Soldier, Sailor, Captain, Fisherman, Gardener, Florist, Barber,
		Hairdresser|Hair Stylist, Photographer, Musician, Model, Athlete, Coach, Referee, Lifeguard,
		Paramedic, Surgeon, Pharmacist|Chemist, Optician, Midwife, Therapist, Psychologist,
		Professor, Tutor, Principal|Headteacher, Manager, Secretary, Receptionist, Politician,
		Mayor, President, Detective, Security Guard, Tailor, Blacksmith, Miner, Translator,
		Flight Attendant|Air Hostess, Zookeeper, Magician, Clown, Babysitter|Nanny, Scientist]],
	},
	{
		"Shapes",
		[[Circle, Square, Triangle, Rectangle, Oval, Pentagon, Hexagon, Heptagon, Octagon, Nonagon,
		Decagon, Diamond, Rhombus, Star, Heart, Crescent, Semicircle, Ellipse, Parallelogram,
		Trapezium|Trapezoid, Kite, Cube, Cuboid, Sphere, Cone, Cylinder, Pyramid, Prism, Torus,
		Cross, Arrow, Ring, Spiral, Polygon, Quadrilateral, Dodecahedron, Dodecagon, Tetrahedron,
		Octahedron, Icosahedron, Hemisphere, Sector, Line]],
	},
	{
		"Vehicles",
		[[Car, Bus, Truck, Lorry, Van, Train, Tram, Bicycle|Bike, Motorbike|Motorcycle, Scooter,
		Moped, Taxi|Cab, Ambulance, Fire Engine|Fire Truck, Police Car, Plane|Aeroplane|Airplane,
		Jet, Helicopter, Glider, Hot Air Balloon, Airship|Blimp, Rocket, Spaceship|Spacecraft,
		Space Shuttle, Boat, Ship, Yacht, Ferry, Canoe, Kayak, Raft, Submarine, Hovercraft, Jet Ski,
		Speedboat, Barge, Tractor, Digger|Excavator, Bulldozer, Crane, Forklift, Tank, Jeep,
		Limousine|Limo, Coach, Minibus, Caravan, Camper Van|Camper, Trailer, Cart, Carriage,
		Wagon, Sledge|Sled, Sleigh, Snowmobile, Unicycle, Tricycle, Skateboard, Rickshaw, Monorail,
		Underground|Subway|Metro, Cable Car, Quad Bike, Go Kart, Dumper Truck, Cement Mixer,
		Pickup|Pickup Truck, Segway, Gondola]],
	},
	{
		"Wild animals",
		[[Lion, Tiger, Elephant, Giraffe, Zebra, Monkey, Bear, Wolf, Fox, Deer, Leopard, Cheetah,
		Jaguar, Panther, Gorilla, Chimpanzee|Chimp, Orangutan, Baboon, Lemur, Hippo|Hippopotamus,
		Rhino|Rhinoceros, Crocodile, Alligator, Snake, Lizard, Kangaroo, Koala, Panda, Red Panda,
		Polar Bear, Camel, Moose, Elk, Reindeer, Bison, Buffalo, Antelope, Gazelle, Wildebeest|Gnu,
		Hyena, Jackal, Coyote, Dingo, Raccoon, Skunk, Squirrel, Rabbit, Hare, Hedgehog, Porcupine,
		Beaver, Otter, Badger, Mole, Mouse|Mice, Rat, Bat, Sloth, Anteater, Armadillo, Meerkat,
		Mongoose, Warthog, Boar, Lynx, Bobcat, Cougar|Puma|Mountain Lion, Ocelot, Frog, Toad,
		Tortoise, Chameleon, Iguana, Gecko, Python, Cobra, Weasel, Stoat, Ferret, Chipmunk,
		Platypus, Wombat, Wallaby, Possum|Opossum, Okapi, Tapir, Yak, Llama, Ibex, Gibbon]],
	},
}

local function plain(text: string): string
	return (string.gsub(string.lower(text), "[^a-z]", ""))
end
Categories.plain = plain

-- The plural spellings of one accepted name.
local function plurals(key: string): { string }
	local out = { key .. "s", key .. "es" }
	if string.match(key, "[^aeiou]y$") then
		table.insert(out, string.sub(key, 1, -2) .. "ies")
	elseif string.match(key, "fe?$") then
		table.insert(out, (string.gsub(key, "fe?$", "ves")))
	elseif string.match(key, "man$") then
		table.insert(out, string.sub(key, 1, -4) .. "men")
	end
	return out
end

local function build(source: { string }): Category
	local names: { string } = {}
	local keys: { [string]: number } = {}
	local spellings: { { string } } = {}
	local seen: { [string]: boolean } = {}
	for entry in string.gmatch(source[2], "[^,]+") do
		local parts = {}
		for part in string.gmatch(entry, "[^|]+") do
			table.insert(parts, (string.match(part, "^%s*(.-)%s*$")) :: string)
		end
		if not seen[parts[1]] then
			seen[parts[1]] = true
			table.insert(names, parts[1])
			table.insert(spellings, parts)
		end
	end
	-- A name as written beats another's plural.
	for member, parts in spellings do
		for _, part in parts do
			local key = plain(part)
			keys[key] = keys[key] or member
		end
	end
	for member, parts in spellings do
		for _, part in parts do
			-- Very short names have no plural worth forgiving ("US" is not "u").
			for _, key in plurals(plain(part)) do
				keys[key] = keys[key] or member
			end
		end
	end
	return { name = source[1], names = names, keys = keys }
end

Categories.count = #SOURCE

local built: { [number]: Category } = {}
function Categories.get(index: number): Category
	local category = built[index]
	if not category then
		category = build(SOURCE[index])
		built[index] = category
	end
	return category
end

-- One letter wrong, missing, extra, or two swapped.
local function close(a: string, b: string): boolean
	if #a > #b then
		a, b = b, a
	end
	if #b - #a > 1 then
		return false
	end
	local at = 1
	while at <= #a and string.byte(a, at) == string.byte(b, at) do
		at += 1
	end
	if #a < #b then
		return string.sub(a, at) == string.sub(b, at + 1)
	end
	return string.sub(a, at + 1) == string.sub(b, at + 1)
		or (
			string.sub(a, at, at) == string.sub(b, at + 1, at + 1)
			and string.sub(a, at + 1, at + 1) == string.sub(b, at, at)
			and string.sub(a, at + 2) == string.sub(b, at + 2)
		)
end

-- The member `text` names, or nil. A slip in a longer name is forgiven when only
-- one member is that near and the first letter is right.
function Categories.find(category: Category, text: string): number?
	local typed = plain(text)
	local exact = category.keys[typed]
	if exact or #typed < 6 then
		return exact
	end
	local found: number? = nil
	for key, member in category.keys do
		if #key >= 6 and string.byte(key) == string.byte(typed) and close(typed, key) then
			if found and found ~= member then
				return nil
			end
			found = member
		end
	end
	return found
end

return Categories
