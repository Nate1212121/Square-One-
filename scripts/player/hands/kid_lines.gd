class_name KidLines
# THE KIDS' WORD BANKS.
#
# A moment after you throw a kid, and when it hits something, sometimes it says a line in small
# text over its head (scripts/player/hands/kid_quip.gd shows it). Each list below is one kind
# of moment (the throw, or one kind of hit); the line is picked at random from that list.
#
#  - Put each line in quotes, with a comma after it.
#  - Keep lines short (a few words): the text is small and follows the kid.
#  - An empty list ( [] ) means the kids never say anything for that one.
#  - (2026-12-04: the user wrote these lines. Before that the lists were empty: the "line 1"
#    placeholders were showing in the game, and the jam wants the game's words to be yours.)

const LINES := {
	"thrown": ["WHY DAD?", "STOP", "PLEASE", "AHHH", "WHY ME?", "ABUSE", "SPARE ME"],   # just thrown: still in the air, a moment after Dad lets go
	"ground": ["OW", "oof", "MY HEAD", "ABUSE", "SPARE ME", "OUCHIE", "FU-"],    # landing on the floor after a throw
	"wall": ["OW", "oof", "MY HEAD", "ABUSE", "SPARE ME", "OUCHIE", "FU-"],      # bouncing off a wall, the ceiling or a shut door
	"guard": ["OW", "oof", "MY HEAD", "ABUSE", "SPARE ME", "OUCHIE", "FU-"],     # knocking out a guard
	"printer": ["OW", "oof", "MY HEAD", "ABUSE", "SPARE ME", "OUCHIE", "FU-"],   # bouncing off a printer
	"lever": ["OW", "oof", "MY HEAD", "ABUSE", "SPARE ME", "OUCHIE", "FU-"],     # flipping a lever
	"button": ["OW", "oof", "MY HEAD", "ABUSE", "SPARE ME", "OUCHIE", "FU-"],    # landing on a button (and holding it down)
	"curtain": ["OW", "oof", "MY HEAD", "ABUSE", "SPARE ME", "OUCHIE", "FU-"],   # bouncing off a plastic strip curtain
}

# How likely a kid is to say something when that happens: 0.0 = never, 1.0 = every time.
# 0.29 is about 1 hit in every 3.5; 0.6 is 6 throws in 10.
const CHANCE := {
	"thrown": 0.6,
	"ground": 0.29,
	"wall": 0.29,
	"guard": 0.29,
	"printer": 0.29,
	"lever": 0.29,
	"button": 0.29,
	"curtain": 0.29,
}

# One roll per throw (2026-12-04, the user: "i want the total amount to be 1/4 throws total for a
# specific throw"): a throw says something with THROW_CHANCE, and then exactly once: just after
# Dad lets go for RELEASE_SHARE of those throws, otherwise on the first thing the kid hits.
# (CHANCE above is only for a kid that wasn't thrown.)
const THROW_CHANCE := 0.25
const RELEASE_SHARE := 0.5

const THROWN_DELAY := 0.2 # seconds after Dad lets go before the "thrown" line (only if the kid hasn't hit anything yet)
const COOLDOWN := 1.5     # seconds: after a kid says something, nobody says anything for this long
const SHOW_TIME := 1.6    # seconds a line stays up
