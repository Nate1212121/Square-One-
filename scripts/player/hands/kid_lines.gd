class_name KidLines
# THE KIDS' WORD BANKS. Fill these in!
#
# When you throw a kid and it hits something, sometimes it says a line in small text over
# its head (scripts/player/hands/kid_quip.gd shows it). Each list below is one
# kind of hit; the line is picked at random from that list.
#
#  - Put each line in quotes, with a comma after it.
#  - Keep lines short (a few words): the text is small and follows the kid.
#  - An empty list ( [] ) means the kids never say anything for that hit.
#  - The "line 1" / "line 2" entries are placeholders so you can see it working: replace them.

const LINES := {
	"ground": [      # landing on the floor after a throw
		"ground line 1",
		"ground line 2",
	],
	"wall": [        # bouncing off a wall, the ceiling or a shut door
		"wall line 1",
		"wall line 2",
	],
	"guard": [       # knocking out a guard
		"guard line 1",
		"guard line 2",
	],
	"printer": [     # bouncing off a printer
		"printer line 1",
		"printer line 2",
	],
	"lever": [       # flipping a lever
		"lever line 1",
		"lever line 2",
	],
	"button": [      # landing on a button (and holding it down)
		"button line 1",
		"button line 2",
	],
	"curtain": [     # bouncing off a plastic strip curtain
		"curtain line 1",
		"curtain line 2",
	],
}

# How likely a kid is to say something when it hits that thing: 0.0 = never, 1.0 = every time.
# 0.29 is about 1 hit in every 3.5.
const CHANCE := {
	"ground": 0.29,
	"wall": 0.29,
	"guard": 0.29,
	"printer": 0.29,
	"lever": 0.29,
	"button": 0.29,
	"curtain": 0.29,
}

const COOLDOWN := 1.5     # seconds: after a kid says something, nobody says anything for this long
const SHOW_TIME := 1.6    # seconds a line stays up
