extends RefCounted
## All level data lives here.
##
## A level is a list of "chunks" (small hand-made obstacle pieces) laid end to end.
## Each chunk is drawn as rows of text, top row first, bottom row just above the ground:
##   "."  empty
##   "#"  solid block you can land on (running into its side kills you)
##   "^"  spike pointing up (sits on the ground or on top of a block)
##   "v"  spike hanging down (from the block above it)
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
]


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
