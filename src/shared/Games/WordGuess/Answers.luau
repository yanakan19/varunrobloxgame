--!strict
-- Hidden words: hand-picked so a nine-year-old knows them. No plurals, no names.
local text = [[
about above acorn actor adult after again agent agree ahead alarm album alert alive allow alone
along among angel angry ankle apart apple apron arena argue arise armor arrow aside atlas attic
audio avoid awake award aware bacon badge bagel baker basic basin basis batch beach beard beast
began begin being below bench berry birth black blade blame blank blast blaze blend bless blind
blink block bloom board boast bonus boost booth bound brain brake brand brave bread break brick
bride brief bring brisk broad broke brook broom brown brush buddy build built bunch bunny burst
buyer cabin cable camel canal candy canoe cargo carol carry carve catch cause cedar chain chair
chalk champ chant charm chart chase cheap check cheek cheer chess chest chick chief child chill
chime chirp choir chose chunk cider civic claim clamp clash class clean clear clerk click cliff
climb cloak clock close cloth cloud clown coach coast cocoa color comet comic coral couch cough
could count court cover crack craft crane crash crate crawl crazy cream crest crisp cross crowd
crown crumb crush crust cubic curly curve cycle daily dairy daisy dance dandy debut delay delta
dense depth diary digit diner dirty ditch diver dizzy dodge doing donor donut doubt dough dozen
draft drain drama drank drawn dream dress dried drift drill drink drive drove dusty eager eagle
early earth easel eaten eight elbow elder elite empty enemy enjoy enter entry equal equip erase
error essay event every exact exist extra fable faint fairy faith false fancy fault favor feast
fence ferry fetch fever fiber field fiery fifth fifty fight final first fixed flake flame flash
flask fleet flesh flick fling flint float flock flood floor flour flown fluff fluid flute focus
foggy force forge forth forty forum found frame fresh fried front frost frown froze fruit fudge
fully funny furry fuzzy gamer gauge gecko genie ghost giant given giver glade glass gleam glide
globe gloom glory glove going goose grace grade grain grand grant grape graph grasp grass grate
great green greet grill grind groan groom group grove growl grown guard guess guest guide habit
hairy handy happy hasty hatch haven hazel heart heavy hedge hello hilly hippo hobby holly honey
honor horse hotel hound house hover human humid humor hurry husky icing ideal igloo image index
inner input issue ivory jazzy jelly jewel joint joker jolly judge juice juicy jumbo jumpy kayak
kebab kiosk kitty knack kneel knife knock known koala label labor ladle lance large laser later
laugh layer leafy learn lease least leave ledge legal lemon level light lilac limit linen llama
lobby local lodge logic loose lotus lover lower loyal lucky lunar lunch magic major maker mango
maple march marry marsh match maybe mayor meant medal media melon mercy merit merry messy metal
meter might minor minus mixed mixer model moist money month moose motor motto mound mount mouse
mouth movie muddy mummy mural music nanny nasty needy nerve never newly nicer niece night ninja
noble noise noisy north notch noted novel nudge nurse nutty oasis occur ocean offer often olive
omega onion opera orbit order organ other otter ounce outer owner paint panda panel panic paper
party pasta paste patch patio pause peace peach pearl pedal penny perch petal phase phone photo
piano piece pilot pinch pitch pizza place plaid plain plane plank plant plate plaza pluck plumb
plump plush poach point polar polka poppy porch pouch pound power prank press price pride prime
print prior prism prize probe proof proud prove prune pulse punch pupil puppy purse quack quail
quake quart queen query quest queue quick quiet quill quilt quite quote racer radar radio rainy
raise rally ranch range rapid ratio raven razor reach react ready refer reign relax relay renew
reply rhyme rider ridge rifle right rinse ripen risky rival river roast robin robot rocky rodeo
roost rough round route rover royal rugby ruler rumor rural rusty saber sadly saint salad salon
salsa salty sandy satin sauce sauna savor scale scalp scamp scarf scary scene scent scoop scoot
scope score scout scrap scrub sense serve setup seven shade shady shaft shake shaky shame shape
shard share shark sharp shave shawl sheep sheet shelf shell shift shine shiny shirt shock shone
shook shoot shore short shout shove shown shrub shrug siege sight silky silly since siren sixth
sixty skate skies skill skirt skull skunk slack slant slash slate sleek sleep sleet slept slice
slide slime slope sloth slump small smart smash smear smell smile smith smoke smoky snack snail
snake snare sneak sniff snore snout snowy solar solid solve sonic sorry sound south space spade
spare spark speak spear speck speed spell spend spent spice spicy spike spill spine spire split
spoil spoke spook spool spoon sport spout spray squad squat squid stack staff stage stain stair
stake stale stalk stall stamp stand stare start state steak steal steam steel steep steer stern
stick stiff still sting stink stock stole stomp stone stony stood stool stoop store stork storm
story stout stove strap straw stray stuck study stuff stump stung stunt style sugar suite sunny
super surge sushi swamp swarm swear sweat sweep sweet swell swept swift swing swirl swoop sword
table taken tally talon tamer tango taper taste tasty teach teddy teeth tempo tense tenth thank
their theme there these thick thief thigh thing think third thorn those three threw throw thumb
thump tiara tidal tiger tight timer timid tired title toast today token tooth topic torch total
touch tough towel tower trace track trade trail train trait trash treat trend trial tribe trick
tried troop trout truce truck truly trunk trust truth tulip tummy tuner tunic turbo tutor twang
tweed twice twine twirl twist ultra uncle under union unite unity until upper upset urban usage
usual vague valid value valve vapor vault venue verse video villa vinyl viola viper visit visor
vista vital vivid vocal voice voter vowel wacky wafer wagon waist waltz waste watch water waver
weary weave wedge weigh weird whack whale wharf wheat wheel where which whiff while whine whirl
whisk white whole whose widen wider width winch windy wiper wired witch witty woken woman world
worry worse worst worth would wreck wrist write wrong wrote yacht yeast yield young youth yummy
zebra zesty
]]

local answers: { string } = {}
for word in string.gmatch(text, "%a+") do
	table.insert(answers, word)
end

return answers
