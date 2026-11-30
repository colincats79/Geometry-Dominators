extends Node2D
## Draws the ship lane's roof and floor from where you entered the ship to where you
## turned back into a cube. main.gd tells it when those happen.

const SHADE := Color(0, 0, 0, 0.35)
const BAND := 800.0  # how far the shading reaches outside the lane

var camera: Camera2D
var _segments := []  # [start_x, end_x (INF while flying), top, bottom, line colour]


## `color` is the colour of the portal that made the lane (pink ship, cyan wave).
func start(x: float, top: float, bottom: float, color: Color) -> void:
	_segments.append([x, INF, top, bottom, color.lightened(0.2)])


func stop(x: float) -> void:
	if not _segments.is_empty() and _segments[-1][1] == INF:
		_segments[-1][1] = x


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var left := camera.position.x - 700.0
	var right := camera.position.x + 700.0
	for seg in _segments:
		var a := maxf(seg[0], left)
		var b := minf(seg[1], right)
		if a >= b:
			continue
		var top: float = seg[2]
		var bottom: float = seg[3]
		var line: Color = seg[4]
		draw_rect(Rect2(a, top - BAND, b - a, BAND), SHADE)
		draw_rect(Rect2(a, top - 4, b - a, 4), line)
		if bottom < 0.0:  # a lane resting on the ground just uses the ground
			draw_rect(Rect2(a, bottom, b - a, minf(BAND, -bottom)), SHADE)
			draw_rect(Rect2(a, bottom, b - a, 4), line)
