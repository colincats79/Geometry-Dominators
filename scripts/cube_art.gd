extends Node2D
## Draws a 64x64 cube (centered on this node) in one of the skins from skins.gd,
## or (by `form`) a little ship with the cube riding in it, or a wave dart.
## Used for the player and for the previews in the cube picker.

const Skins := preload("res://scripts/skins.gd")
const DARK := Color(0.08, 0.08, 0.12)

var skin := 0:
	set(value):
		skin = value
		queue_redraw()
## Draws the cube dimmed (for cubes you haven't unlocked yet).
var locked := false:
	set(value):
		locked = value
		queue_redraw()
## What to draw: 0 = cube, 1 = ship, 2 = wave (same numbers as player.gd's modes).
var form := 0:
	set(value):
		form = value
		queue_redraw()


func _draw() -> void:
	var s: Dictionary = Skins.SKINS[skin]
	var body: Color = s.body
	var detail: Color = s.detail
	if locked:
		body = body.darkened(0.75)
		detail = detail.darkened(0.75)

	if form == 1:
		_draw_ship(s.pattern, body, detail)
		return
	if form == 2:
		_draw_wave(body, detail)
		return

	_draw_cube(s.pattern, body, detail)
	if locked:
		# Simple padlock.
		draw_rect(Rect2(-12, -2, 24, 18), Color(0.85, 0.85, 0.9))
		draw_arc(Vector2(0, -4), 8, PI, TAU, 12, Color(0.85, 0.85, 0.9), 4.0)


## A small arrowhead dart pointing right (the node rotates it to 45 degrees).
func _draw_wave(body: Color, detail: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(24, 0), Vector2(-18, -19), Vector2(-9, 0), Vector2(-18, 19)]), DARK)
	draw_colored_polygon(PackedVector2Array([
		Vector2(17, 0), Vector2(-13, -13), Vector2(-5, 0), Vector2(-13, 13)]), body)
	draw_colored_polygon(PackedVector2Array([
		Vector2(8, 0), Vector2(-4, -5), Vector2(-1, 0), Vector2(-4, 5)]), detail)


func _draw_ship(pattern: String, body: Color, detail: Color) -> void:
	# The cube sits in the cockpit, drawn small.
	draw_set_transform(Vector2(-2, -15), 0.0, Vector2(0.5, 0.5))
	_draw_cube(pattern, body, detail)
	draw_set_transform(Vector2.ZERO)

	# Exhaust flame at the back.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-30, 4), Vector2(-42, 11), Vector2(-30, 18)]), Color(1, 0.6, 0.15))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-30, 8), Vector2(-36, 11), Vector2(-30, 14)]), Color(1, 0.95, 0.6))

	# Hull: dark outline, then the body colour, then a stripe.
	var hull := PackedVector2Array([
		Vector2(-32, -2), Vector2(18, -2), Vector2(32, 10), Vector2(22, 26), Vector2(-30, 26)])
	var inner := PackedVector2Array([
		Vector2(-28, 2), Vector2(16, 2), Vector2(27, 11), Vector2(19, 22), Vector2(-26, 22)])
	draw_colored_polygon(hull, DARK)
	draw_colored_polygon(inner, body)
	draw_rect(Rect2(-26, 10, 46, 5), detail)
	# Tail fin.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-32, -2), Vector2(-26, -14), Vector2(-18, -14), Vector2(-20, -2)]), DARK)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-29, -3), Vector2(-24, -11), Vector2(-21, -11), Vector2(-23, -3)]), detail)


func _draw_cube(pattern: String, body: Color, detail: Color) -> void:
	draw_rect(Rect2(-32, -32, 64, 64), DARK)
	draw_rect(Rect2(-28, -28, 56, 56), body)

	match pattern:
		"square":
			draw_rect(Rect2(-16, -16, 32, 32), DARK)
			draw_rect(Rect2(-12, -12, 24, 24), detail)
		"face":
			draw_rect(Rect2(-16, -14, 9, 12), detail)
			draw_rect(Rect2(7, -14, 9, 12), detail)
			draw_rect(Rect2(-14, 8, 28, 6), detail)
		"diamond":
			draw_colored_polygon(_diamond(20), DARK)
			draw_colored_polygon(_diamond(14), detail)
		"stripes":
			for y in [-18, -4, 10]:
				draw_rect(Rect2(-28, y, 56, 8), detail)
		"ring":
			draw_circle(Vector2.ZERO, 18, DARK)
			draw_circle(Vector2.ZERO, 14, detail)
			draw_circle(Vector2.ZERO, 6, body)
		"cross":
			draw_rect(Rect2(-24, -24, 48, 48), detail, false, 3.0)
			draw_line(Vector2(-14, -14), Vector2(14, 14), detail, 7.0)
			draw_line(Vector2(14, -14), Vector2(-14, 14), detail, 7.0)
		"flame":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-18, 20), Vector2(-20, 0), Vector2(-10, 6), Vector2(-8, -20),
				Vector2(1, -4), Vector2(9, -18), Vector2(20, 2), Vector2(18, 20)]), detail)
			draw_rect(Rect2(-10, 6, 6, 8), DARK)
			draw_rect(Rect2(4, 6, 6, 8), DARK)
		"star":
			draw_colored_polygon(_star(22, 9), DARK)
			draw_colored_polygon(_star(16, 6.5), detail)
		"zigzag":
			# Two wave trails zig-zagging across.
			for y in [-9.0, 11.0]:
				var zig := PackedVector2Array([Vector2(-26, y + 7), Vector2(-13, y - 7),
					Vector2(0, y + 7), Vector2(13, y - 7), Vector2(26, y + 7)])
				draw_polyline(zig, DARK, 10.0)
				draw_polyline(zig, detail, 5.0)
		"orbit":
			# A glowing orb with a little moon circling it.
			draw_arc(Vector2.ZERO, 17, 0, TAU, 32, DARK, 9.0)
			draw_arc(Vector2.ZERO, 17, 0, TAU, 32, detail, 5.0)
			draw_circle(Vector2.ZERO, 8, detail.lightened(0.4))
			draw_circle(Vector2(15, -15), 7, DARK)
			draw_circle(Vector2(15, -15), 4.5, detail)


func _diamond(r: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)])


func _star(outer: float, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 10:
		var r := outer if i % 2 == 0 else inner
		var a := -PI / 2.0 + i * PI / 5.0
		points.append(Vector2(cos(a), sin(a)) * r)
	return points
