extends RefCounted
## The cubes you can play as.
## unlock_level = -1 means free; otherwise beat that level (0 = level 1) to unlock it.
## pattern is one of: square, face, diamond, stripes, ring, cross, flame, star, orbit, zigzag (drawn in cube_art.gd).

const SKINS := [
	{"name": "Classic", "body": Color(1, 0.78, 0.2), "detail": Color(0.2, 0.85, 1),
		"pattern": "square", "unlock_level": -1},
	{"name": "Mint", "body": Color(0.35, 0.9, 0.55), "detail": Color(0.08, 0.08, 0.12),
		"pattern": "face", "unlock_level": -1},
	{"name": "Berry", "body": Color(1, 0.4, 0.7), "detail": Color(1, 0.9, 0.95),
		"pattern": "diamond", "unlock_level": -1},
	{"name": "Ocean", "body": Color(0.25, 0.5, 1), "detail": Color(0.7, 0.95, 1),
		"pattern": "stripes", "unlock_level": -1},
	{"name": "Sunrise", "body": Color(1, 0.55, 0.2), "detail": Color(1, 0.95, 0.5),
		"pattern": "ring", "unlock_level": 0},
	{"name": "Neon", "body": Color(0.1, 0.12, 0.16), "detail": Color(0.2, 1, 0.6),
		"pattern": "cross", "unlock_level": 1},
	{"name": "Inferno", "body": Color(0.85, 0.1, 0.15), "detail": Color(1, 0.8, 0.2),
		"pattern": "flame", "unlock_level": 2},
	{"name": "Comet", "body": Color(0.45, 0.2, 0.85), "detail": Color(1, 0.9, 0.35),
		"pattern": "star", "unlock_level": 3},
	{"name": "Orbit", "body": Color(0.15, 0.35, 0.9), "detail": Color(1, 0.85, 0.2),
		"pattern": "orbit", "unlock_level": 4},
	{"name": "Tidal", "body": Color(0.05, 0.6, 0.7), "detail": Color(0.85, 1, 1),
		"pattern": "zigzag", "unlock_level": 5},
]
