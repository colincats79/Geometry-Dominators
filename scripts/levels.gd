extends RefCounted
## All level data lives here.
##
## A level is a list of "chunks" (small hand-made obstacle pieces) laid end to end.
## Each chunk is drawn as rows of text, top row first, bottom row just above the ground:
##   "."  empty
##   "#"  solid block you can land on (running into its side kills you)
##   "^"  spike pointing up (sits on the ground or on top of a block)
##   "v"  spike hanging down (from the block above it); ">" and "<" point right and left
##   "/" "\"  slopes you can run up / down ("7" and "F" are the upside-down ones);
##        the wave crashes on slopes and blocks
##   "o"  yellow orb (tap in mid-air to jump again)
##   "b"  blue orb (tap to flip gravity; needs something to land on above you!)
##   "j"  yellow jump pad (on the floor; "J" on a ceiling): fires on touch, a bigger jump
##   "g"  blue jump pad (on the floor; "G" on a ceiling): flips gravity on touch
##   "S"  ship portal, "W" wave portal, "C" cube portal.
##   "U"  yellow gravity portal: upside down; "N" blue gravity portal: back to normal. Stack the letter in a column to make the gate
##        taller; one stacked column = one gate.
## A ship or wave portal makes a lane 9 tiles tall (roof and floor) around itself, so ship
## sections don't need a ceiling, though they can have one. The camera follows the cube
## up and down, so chunks can be tall.
## Every row of a chunk must be the same length. One character = one 64 px tile.
## At 600 px/s the cube covers about 9.4 tiles per second.

const TILE := 64
## Where the first chunk starts. The cube starts at x = 200, so this is the run-up.
const START_X := 800.0
const RUN_SPEED := 600.0

const CHUNKS := {
	"run": [
		"......",
	],
	"spike": [
		"....^.....",
	],
	"spike2": [
		"....^^......",
	],
	"spike3": [
		"....^^^.......",
	],
	"spike_pair": [
		"....^.....^......",
	],
	"box": [
		"....####......",
	],
	"box_wide": [
		"....########......",
	],
	"box_spike": [
		"....#####^^^.......",
	],
	"box_tall": [
		"....##.......",
		"....##.......",
	],
	"box_top_spike": [
		"........^........",
		"....#########....",
	],
	"double_box": [
		".........##......",
		"....#######......",
	],
	"hop_chain": [
		"....###^^###^^###......",
	],
	"pyramid": [
		"........####..........",
		"....############......",
	],
	"stairs": [
		"............#####.......",
		"........#########.......",
		"....#############.......",
	],
	"bridge": [
		"....####....####....####......",
		"....^^^^^^^^^^^^^^^^^^^^......",
	],
	"bridge_hard": [
		"....###.....###.....###.....###......",
		"....^^^^^^^^^^^^^^^^^^^^^^^^^^^......",
	],
	"climb": [
		"..............####......",
		".........####...........",
		"....####................",
		"....^^^^^^^^^^^^^^^^....",
	],
	"ceiling": [
		"....######..........",
		"....vvvvvv..........",
		"....................",
	],
	"ceiling_spike": [
		"....######............",
		"....vvvvvv............",
		"..............^^......",
	],

	# --- Orbs ------------------------------------------------------------------------
	# Too wide to jump: hit the yellow orb on the way down to jump again.
	"orb_pit": [
		"........o.........",
		"....^^^^^^^^......",
	],
	# Wall too tall to jump: tap the orb near the top of your jump.
	"orb_tower": [
		".....o..######....",
		"........######....",
		"........######....",
	],
	# Blue orb flips you onto the ceiling, jump the hanging spikes, blue orb flips you back.
	"flip_run": [
		"....####################################....",
		"...................vv..........v............",
		".....................................b......",
		"......b.....................................",
		".........^^^^^^^.......^^^^^^...............",
	],

	# --- Pads and gravity portals -------------------------------------------------------
	# A yellow pad launches you over a pit too wide to jump.
	"pad_jump": [
		"....j^^^^^.......",
	],
	# Blue pad flips you onto the ceiling; jump the hanging spikes; a blue pad on the
	# ceiling flips you back down.
	"pad_flip": [
		"....##############################..",
		"............vv...........G..........",
		"....................................",
		"....................................",
		".....g...^^^^^^^^^^^^^^.............",
	],
	# Yellow portal: upside down. A second yellow one does nothing (already flipped).
	# Blue portal: back to normal.
	"grav_portals": [
		"...########################.",
		"............U.......N.......",
		"...U........U.......N.......",
		"...U........U.......N.......",
		"...U....^^^^^^^^^^..........",
	],
	# Ship flipped by a yellow portal (holding now pushes down), then set right by a blue one.
	"ship_grav": [
		"##############################",
		"..................#...........",
		"..................#......N....",
		"...U..............#......N....",
		"...U......^.......v......N....",
		"...U......#..............N....",
		"...U......#..............N....",
		"..........#...................",
	],
	# Wave flipped by a full-height yellow portal, then set right by a blue one.
	"wave_grav": [
		"....U..........#....N...",
		"....U..........#....N...",
		"....U..........#....N...",
		"....U..........#....N...",
		"....U...^......v....N...",
		"....U...#...........N...",
		"....U...#...........N...",
		"....U...#...........N...",
		"....U...#...........N...",
	],

	# --- Ship sections -------------------------------------------------------------
	# All 8 rows tall: the top row is the ceiling, the rest is open air to fly in.
	"ship_enter": [
		"..##########",
		"............",
		"............",
		"............",
		"............",
		"..S.........",
		"..S.........",
		"..S.........",
	],
	"ship_flat": [
		"##########",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"ship_low_wall": [
		"##############",
		"..............",
		"..............",
		"..............",
		"......^.......",
		"......#.......",
		"......#.......",
		"......#.......",
	],
	"ship_high_wall": [
		"##############",
		"......#.......",
		"......#.......",
		"......#.......",
		"......v.......",
		"..............",
		"..............",
		"..............",
	],
	"ship_zigzag": [
		"####################",
		"..............#.....",
		"..............#.....",
		"..............v.....",
		"......^.............",
		"......#.............",
		"......#.............",
		"......#.............",
	],
	"ship_tunnel": [
		"######################",
		"......########........",
		"......########........",
		"......................",
		"......................",
		"......................",
		"......########........",
		"......########........",
	],
	"ship_spike_floor": [
		"####################",
		"vvvvvvvvvvvvvvvvvvvv",
		"....................",
		"....................",
		"....................",
		"....................",
		"....................",
		"^^^^^^^^^^^^^^^^^^^^",
	],
	"ship_wave": [
		"##########################",
		"..........#####...........",
		"..........#####...........",
		"..........vvvvv...........",
		"..........................",
		"..........................",
		"..........................",
		"^^^^^^^^^^^^^^^^^^^^^^^^^^",
	],
	"ship_slalom": [
		"##############################",
		"...........#.............#....",
		"...........#.............#....",
		"....^......#......^......#....",
		"....#......v......#......v....",
		"....#.............#...........",
		"....#.............#...........",
		"....#.............#...........",
	],
	# Yellow orb kicks the ship up over a tall wall.
	"ship_yellow": [
		"##################",
		"..................",
		"..................",
		"............^.....",
		"............#.....",
		"............#.....",
		"....o.......#.....",
		"............#.....",
	],
	# Blue orb flips the ship (holding now pushes it down), second one flips it back.
	"ship_flip": [
		"##################################",
		".....................#............",
		".....................#............",
		".....................v............",
		"....b...........................b.",
		"...........^......................",
		"...........#......................",
		"...........#......................",
	],
	# --- Wave sections ----------------------------------------------------------------
	# 9 rows tall: the wave portal's lane runs from the ground to the top row.
	"wave_enter": [
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"..W.........",
		"..W.........",
		"..W.........",
	],
	# Over a floor pillar, then under a ceiling pillar.
	"wave_zig": [
		"...........#....",
		"...........#....",
		"...........#....",
		"...........#....",
		"....^......v....",
		"....#...........",
		"....#...........",
		"....#...........",
		"....#...........",
	],
	# The same, much closer together and taller.
	"wave_zig_tight": [
		"......#...",
		"......#...",
		"......#...",
		"..^...v...",
		"..#.......",
		"..#.......",
		"..#.......",
		"..#.......",
		"..#.......",
	],
	# A tunnel with a spike on its floor and one hanging from its roof.
	"wave_tunnel": [
		"....############....",
		"....############....",
		"....############....",
		".............v......",
		"....................",
		".........^..........",
		"....############....",
		"....############....",
		"....############....",
	],
	# Spikes along the floor and the roof: no sliding allowed.
	"wave_spikes": [
		"..vvvvvvvvvvvvvvvv..",
		"....................",
		"....................",
		"....................",
		"....................",
		"....................",
		"....................",
		"....................",
		"..^^^^^^^^^^^^^^^^..",
	],
	# Blue orb flips the wave (holding now goes down), second one flips it back.
	"wave_blue": [
		"...............#........",
		"...............#........",
		"...............#........",
		"...............#........",
		"....b....^.....v....b...",
		".........#..............",
		".........#..............",
		".........#..............",
		".........#..............",
	],
	"wave_exit": [
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
	],
	"ship_exit": [
		"######......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
		"....C.......",
	],
}

const LEVELS := [
	{
		"name": "Sunrise Run",
		"difficulty": "Easy",
		"music": "res://audio/level_1.wav",
		"sky": Color(0.16, 0.12, 0.38),
		"ground": Color(0.09, 0.07, 0.24),
		"block": Color(0.35, 0.55, 1.0),
		"chunks": [
			"run", "spike", "spike", "box", "spike2", "spike_pair", "box_wide", "spike2",
			"box_spike", "spike", "pyramid", "spike3", "box", "spike_pair", "hop_chain",
			"spike2", "stairs", "spike", "box_wide", "spike3", "run",
		],
	},
	{
		"name": "Neon Climb",
		"difficulty": "Medium",
		"music": "res://audio/level_2.wav",
		"sky": Color(0.05, 0.22, 0.24),
		"ground": Color(0.02, 0.1, 0.12),
		"block": Color(0.2, 0.95, 0.6),
		"chunks": [
			"run", "spike2", "box_tall", "spike_pair", "bridge", "spike3", "stairs",
			"box_top_spike", "ceiling", "spike2", "double_box", "climb", "spike_pair",
			"hop_chain", "box_spike", "bridge", "ceiling", "spike3", "pyramid", "box_tall", "run",
		],
	},
	{
		"name": "Spike Storm",
		"difficulty": "Hard",
		"music": "res://audio/level_3.wav",
		"sky": Color(0.32, 0.06, 0.12),
		"ground": Color(0.14, 0.02, 0.05),
		"block": Color(1.0, 0.45, 0.3),
		"chunks": [
			"run", "spike3", "bridge_hard", "ceiling_spike", "climb", "spike3", "hop_chain",
			"box_top_spike", "ceiling_spike", "stairs", "bridge_hard", "spike_pair", "box_spike",
			"climb", "ceiling_spike", "double_box", "spike3", "bridge_hard", "run",
		],
	},
	{
		"name": "Sky Rider",
		"difficulty": "Medium",
		"music": "res://audio/level_4.wav",
		"sky": Color(0.06, 0.1, 0.3),
		"ground": Color(0.03, 0.04, 0.16),
		"block": Color(0.75, 0.45, 1.0),
		"chunks": [
			"run", "spike", "box", "spike2", "pyramid", "spike_pair", "box_spike",
			"ship_enter", "ship_flat", "ship_low_wall", "ship_high_wall", "ship_zigzag",
			"ship_tunnel", "ship_spike_floor", "ship_wave", "ship_slalom", "ship_exit",
			"run", "spike3", "stairs", "spike2", "hop_chain", "box_wide", "run",
		],
	},
	{
		"name": "Orb Odyssey",
		"difficulty": "Hard",
		"music": "res://audio/level_5.wav",
		"sky": Color(0.2, 0.07, 0.3),
		"ground": Color(0.09, 0.03, 0.15),
		"block": Color(0.3, 0.75, 1.0),
		"chunks": [
			"run", "orb_pit", "spike2", "orb_tower", "spike", "orb_pit", "box", "flip_run",
			"spike_pair", "ship_enter", "ship_flat", "ship_yellow", "ship_flip", "ship_zigzag",
			"ship_exit", "run", "orb_pit", "spike3", "run",
		],
	},
	{
		"name": "Wave Rush",
		"difficulty": "Hard",
		"music": "res://audio/level_6.wav",
		"sky": Color(0.03, 0.18, 0.28),
		"ground": Color(0.01, 0.08, 0.13),
		"block": Color(0.25, 0.9, 1.0),
		"chunks": [
			"run", "spike", "box", "spike2", "pyramid",
			"wave_enter", "wave_zig", "wave_zig_tight", "wave_tunnel", "wave_zig", "wave_spikes",
			"wave_zig_tight", "wave_blue", "wave_tunnel", "wave_zig_tight", "wave_exit",
			"run", "spike3", "box_spike", "hop_chain", "spike_pair", "run",
		],
	},
	{
		"name": "Flip Side",
		"difficulty": "Hard",
		"music": "res://audio/level_7.wav",
		"sky": Color(0.24, 0.1, 0.2),
		"ground": Color(0.11, 0.04, 0.1),
		"block": Color(1.0, 0.8, 0.3),
		"chunks": [
			"run", "spike", "pad_jump", "spike2", "pad_flip", "box", "grav_portals", "spike_pair",
			"ship_enter", "ship_flat", "ship_grav", "ship_exit",
			"run", "wave_enter", "wave_zig", "wave_grav", "wave_exit",
			"run", "pad_jump", "spike3", "run",
		],
	},
]


## Look of the level you build in the level maker.
const CUSTOM_LEVEL := {
	"name": "My Level",
	"difficulty": "Custom",
	"music": "res://audio/level_4.wav",
	"sky": Color(0.12, 0.1, 0.3),
	"ground": Color(0.06, 0.05, 0.18),
	"block": Color(1.0, 0.7, 0.25),
}


## The level's rows (top row first), all the same width, chunks joined left to right.
static func build_rows(level_index: int) -> PackedStringArray:
	var names: Array = LEVELS[level_index].chunks
	var height := 1
	for chunk_name in names:
		height = maxi(height, CHUNKS[chunk_name].size())

	var rows := PackedStringArray()
	rows.resize(height)
	for chunk_name in names:
		var chunk: Array = CHUNKS[chunk_name]
		var width: int = chunk[0].length()
		for line in chunk:
			if line.length() != width:
				push_error("Chunk '%s' has rows of different lengths" % chunk_name)
		var pad := height - chunk.size()
		for r in height:
			rows[r] += chunk[r - pad] if r >= pad else ".".repeat(width)
	return rows


## X position of the finish line.
static func end_x(level_index: int) -> float:
	return START_X + build_rows(level_index)[0].length() * TILE


## Roughly how long the level takes to play, in seconds.
static func length_seconds(level_index: int) -> float:
	return (end_x(level_index) - 200.0) / RUN_SPEED
