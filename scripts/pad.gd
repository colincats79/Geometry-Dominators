extends Node2D
## A jump pad: a small glowing bump that fires as soon as you touch it (no click needed).
## The player checks for touching pads itself each frame (exactly, with no signal delay).
##   Yellow ("j" on a floor, "J" on a ceiling): a jump a bit higher and farther than a
##       normal one; kicks the ship up; doesn't affect the wave.
##   Blue ("g" on a floor, "G" on a ceiling): flips gravity, in every mode.
## Each pad works once per attempt. Placed by main.gd.

const YELLOW := Color(1, 0.85, 0.2)
const BLUE := Color(0.3, 0.7, 1)
const WIDTH := 48.0
const HEIGHT := 14.0

## "j", "J", "g" or "G".
var kind := "j"
var used := false

var _time := 0.0
var _flash := 0.0


static func is_yellow_letter(letter: String) -> bool:
	return letter == "j" or letter == "J"


static func on_ceiling_letter(letter: String) -> bool:
	return letter == "J" or letter == "G"


## Where the pad's touch area is, for a pad in the 64 px square at top_left.
static func area_for(letter: String, top_left: Vector2) -> Rect2:
	var y := top_left.y if on_ceiling_letter(letter) else top_left.y + 64.0 - HEIGHT
	return Rect2(top_left.x + (64.0 - WIDTH) / 2.0, y, WIDTH, HEIGHT)


## Draws a pad in the 64 px square at top_left (also used by the level maker).
static func draw_pad(canvas: CanvasItem, letter: String, top_left: Vector2, alpha: float,
		glow := 0.0) -> void:
	var color := YELLOW if is_yellow_letter(letter) else BLUE
	var ceiling := on_ceiling_letter(letter)
	var base_y := top_left.y if ceiling else top_left.y + 64.0
	var dir := 1.0 if ceiling else -1.0  # which way the bump bulges
	var bump := PackedVector2Array()
	for i in 17:
		var u := i / 16.0
		bump.append(Vector2(top_left.x + 8.0 + u * 48.0, base_y + dir * sin(u * PI) * HEIGHT))
	canvas.draw_colored_polygon(bump, Color(color.darkened(0.4), alpha))
	var inner := PackedVector2Array()
	for i in 17:
		var u := i / 16.0
		inner.append(Vector2(top_left.x + 13.0 + u * 38.0, base_y + dir * sin(u * PI) * (HEIGHT - 4.0)))
	canvas.draw_colored_polygon(inner, Color(color.lightened(0.3 + 0.4 * glow), alpha))
	canvas.draw_line(Vector2(top_left.x + 4, base_y), Vector2(top_left.x + 60, base_y),
		Color(color, alpha), 4.0)


## The touch area in world space (this node sits at its top-left).
func rect() -> Rect2:
	return Rect2(position, Vector2(WIDTH, HEIGHT))


## Called by the player when it touches this pad and is affected by it.
func fire() -> void:
	used = true
	_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	# This node sits at the pad area's top-left; draw relative to its 64 px square.
	var square := Vector2(-(64.0 - WIDTH) / 2.0, 0.0 if on_ceiling_letter(kind) else HEIGHT - 64.0)
	var glow := maxf(_flash, 0.25 + 0.25 * sin(_time * 6.0))
	draw_pad(self, kind, square, 1.0 if not used else 0.5, glow)
