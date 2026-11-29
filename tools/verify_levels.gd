extends SceneTree
## Autopilot that plays every level in the real game to prove each one can be beaten.
## It predicts the player's motion with a small copy of the physics.
##   Cube: whenever a jump is needed, it jumps in the middle of the safe window.
##   Ship: every frame it picks hold / let go so that some way through the next
##         1.5 seconds still exists (with a little extra room around spikes).
## Your saved progress is not touched.
##
## Run from the project folder:
##   Godot_console.exe --headless --path . --fixed-fps 60 --script res://tools/verify_levels.gd

const Levels := preload("res://scripts/levels.gd")
const DT := 1.0 / 60.0
const HALF := 32.0
const HORIZON := 150  # frames to look ahead as the cube (2.5 s)
const SHIP_HORIZON := 90  # frames to look ahead as the ship (1.5 s)
const SHIP_CHOICE_EVERY := 4  # the planner may change hold / let go every this many frames
const SHIP_SPIKE_MARGIN := 4.0  # planned ship paths keep this far from spikes
const GROUND := Rect2(-100000, 0, 1000000, 800)

# Read from player.gd once the game is running (it uses the Game autoload).
var speed: float
var gravity: float
var jump_v: float
var corner: float
var ship_physics: GDScript  # player.gd, for its ship_velocity()
var mode_ship: int

var main: Node = null
var player: CharacterBody2D = null
var level_index := 0
var level_frame := 0
var scheduled_frame := -1
var failures := 0
var finish_x := 0.0
var rect_cols := {}
var tri_cols := {}
var portal_list := []  # [Rect2, to_ship]
var memo := {}
var game: Node


func _initialize() -> void:
	game = root.get_node("Game")
	game.save_enabled = false
	var player_script: GDScript = load("res://scripts/player.gd")
	speed = player_script.SPEED
	gravity = player_script.GRAVITY
	jump_v = player_script.JUMP_VELOCITY
	# A bit less forgiving than the game, so plans never rely on a hair-thin corner bump.
	corner = player_script.CORNER_FORGIVENESS - 3.0
	ship_physics = player_script
	mode_ship = player_script.MODE_SHIP
	_load_level(0)


func _load_level(i: int) -> void:
	level_index = i
	game.current_level = i
	game.attempt = 1
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child.call_deferred(main)
	player = null
	level_frame = 0
	scheduled_frame = -1


func _physics_process(_delta: float) -> bool:
	if main == null or not main.is_node_ready():
		return false
	if player == null:
		_collect_geometry()
	level_frame += 1

	var menu: CanvasLayer = main.get_node("GameOverMenu")
	var timed_out := level_frame > 60 * 90
	if menu.visible or timed_out:
		var title: String = menu.get_node("Center/Panel/Margin/VBox/Title").text
		var ok := menu.visible and title == "Level complete!"
		if not ok:
			failures += 1
		print("Level %d %-12s %s  (x=%d, %.1fs)" % [level_index + 1, Levels.LEVELS[level_index].name,
			"PASS" if ok else "FAIL: " + ("timeout" if timed_out else title), player.position.x, level_frame / 60.0])
		Input.action_release("jump")
		main.queue_free()
		main = null
		if level_index + 1 < Levels.LEVELS.size():
			_load_level(level_index + 1)
			return false
		print("ALL LEVELS BEATABLE" if failures == 0 else "%d LEVEL(S) FAILED" % failures)
		return true

	_drive()
	return false


func _collect_geometry() -> void:
	player = main.get_node("Player")
	rect_cols.clear()
	tri_cols.clear()
	portal_list.clear()
	for r: Rect2 in main.get_node("Blocks").rects:
		for c in range(floori(r.position.x / 64.0), floori((r.end.x - 0.01) / 64.0) + 1):
			rect_cols.get_or_add(c, []).append(r)
	for spike in main.get_node("Spikes").get_children():
		var poly: PackedVector2Array = spike.transform * spike.get_node("CollisionPolygon2D").polygon
		var min_x := INF
		var max_x := -INF
		for p in poly:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
		for c in range(floori(min_x / 64.0), floori(max_x / 64.0) + 1):
			tri_cols.get_or_add(c, []).append(poly)
	for portal in main.get_node("Portals").get_children():
		var size := Vector2(portal.WIDTH, portal.height)
		portal_list.append([Rect2(portal.position - size / 2.0, size), portal.to_ship])
	finish_x = main.get_node("Finish").position.x


# --- Deciding what to press ------------------------------------------------------

func _set_jump(on: bool) -> void:
	if on:
		Input.action_press("jump")
	else:
		Input.action_release("jump")


func _drive() -> void:
	if player.is_dead:
		_set_jump(false)
		return
	var s := [player.position.x, player.position.y, player.velocity.y, player.is_on_floor(),
		player.mode, Input.is_action_pressed("jump")]
	if player.mode == mode_ship:
		_drive_ship(s)
	else:
		_drive_cube(s)


func _drive_ship(s: Array) -> void:
	scheduled_frame = -1
	var keep: bool = s[5]
	for choice in [keep, not keep]:
		if _survives(_step(s, choice), SHIP_HORIZON):
			_set_jump(choice)
			return
	_set_jump(false)  # no way out found; let it crash so the failure is reported


func _drive_cube(s: Array) -> void:
	if not s[3]:
		_set_jump(false)
		return
	if scheduled_frame >= 0:
		if level_frame >= scheduled_frame:
			scheduled_frame = -1
			_set_jump(true)
		else:
			_set_jump(false)
		return

	_set_jump(false)
	if not _survives(_step(s, true), HORIZON):
		return  # jumping now would be fatal: keep running

	# Jumping now works. How many more frames would it still work?
	var waiting := s
	var window := 1
	while window < 40:
		waiting = _step(waiting, false)
		if waiting.is_empty() or not waiting[3] or waiting[4] == mode_ship:
			break
		if not _survives(_step(waiting, true), HORIZON):
			break
		window += 1
	# Could we skip this window entirely and still live? (Look the full horizon ahead
	# from there, or a path that dies just past a shorter horizon would look safe.)
	if not waiting.is_empty() and _survives(waiting, HORIZON):
		return
	var delay := window / 2
	if delay == 0:
		_set_jump(true)
	else:
		scheduled_frame = level_frame + delay


## Is there any way to press jump from state `s` that stays alive for `frames` frames?
func _survives(s: Array, frames: int) -> bool:
	memo.clear()
	return _search(s, frames)


func _search(s: Array, frames: int) -> bool:
	var st := s
	var f := frames
	while true:
		if st.is_empty():
			return false
		if f <= 0 or st[0] >= finish_x:
			return true
		var ship: bool = st[4] == mode_ship
		# The cube only has a choice when it's on the floor; the ship every few frames.
		var branch: bool = (f % SHIP_CHOICE_EVERY == 0) if ship else st[3]
		if branch:
			var key: Vector4i
			if ship:
				key = Vector4i(roundi(st[0]), roundi(st[1] / 3.0), roundi(st[2] / 40.0), 1)
			else:
				key = Vector4i(roundi(st[0]), roundi(st[1]), 0, 0)
			if memo.has(key):
				return false
			var first: bool = st[5] if ship else false
			if _search(_step(st, first), f - 1) or _search(_step(st, not first), f - 1):
				return true
			memo[key] = true
			return false
		st = _step(st, st[5] if ship else false)
		f -= 1
	return false


# --- Copy of the player's physics --------------------------------------------------

## One physics frame. State is [x, y, velocity_y, on_floor, mode, jump_held];
## returns [] if the player dies.
func _step(s: Array, jump: bool) -> Array:
	var x: float = s[0]
	var y: float = s[1]
	var mode: int = s[4]
	var ship := mode == mode_ship
	var vy: float
	if ship:
		vy = ship_physics.ship_velocity(s[2], jump, DT)
	else:
		vy = s[2] + gravity * DT
		if s[3] and jump:
			vy = jump_v
	var dx := speed * DT
	var dy := vy * DT
	var on_floor := false

	for _i in 3:
		if dx == 0.0 and dy == 0.0:
			break
		var best_t := 2.0
		var best_hit := 0  # 1 wall, 2 floor, 3 ceiling
		var best_rect := Rect2()
		var cands: Array = _rects_near(x - HALF - 2.0, x + dx + HALF + 2.0)
		cands.append(GROUND)
		for r: Rect2 in cands:
			var l := r.position.x - HALF
			var rr := r.end.x + HALF
			var top := r.position.y - HALF
			var bot := r.end.y + HALF
			var tx0: float
			var tx1: float
			if dx > 0.0:
				tx0 = (l - x) / dx
				tx1 = (rr - x) / dx
			elif x > l and x < rr:
				tx0 = -INF
				tx1 = INF
			else:
				continue
			var ty0: float
			var ty1: float
			if dy > 0.0:
				ty0 = (top - y) / dy
				ty1 = (bot - y) / dy
			elif dy < 0.0:
				ty0 = (bot - y) / dy
				ty1 = (top - y) / dy
			elif y > top and y < bot:
				ty0 = -INF
				ty1 = INF
			else:
				continue
			var t_in := maxf(tx0, ty0)
			var t_out := minf(tx1, ty1)
			if t_in >= t_out or t_in < -0.0001 or t_in > 1.0 or t_in >= best_t:
				continue
			best_t = t_in
			best_rect = r
			if tx0 > ty0:
				best_hit = 1
			else:
				best_hit = 2 if dy > 0.0 else 3
		if best_hit == 0:
			x += dx
			y += dy
			break
		x += dx * best_t
		y += dy * best_t
		if best_hit == 1:
			# The game slides along the wall for the rest of the frame, then checks
			# whether only a corner was clipped.
			var slid_y := y + dy * (1.0 - best_t)
			var up_y := best_rect.position.y - HALF
			var down_y := best_rect.end.y + HALF
			if slid_y + HALF - best_rect.position.y <= corner and _box_free(x + 4.0, up_y):
				x += 4.0
				y = up_y
			elif ship and best_rect.end.y - (slid_y - HALF) <= corner and _box_free(x + 4.0, down_y):
				x += 4.0
				y = down_y
			else:
				return []  # ran into the side of a block
			vy = 0.0
			on_floor = false
			break
		if best_hit == 2:
			on_floor = true
		vy = 0.0
		dx *= 1.0 - best_t
		dy = 0.0

	var m := SHIP_SPIKE_MARGIN if ship else 0.0
	var h := HALF + m
	var box := PackedVector2Array([
		Vector2(x - h, y - h), Vector2(x + h, y - h),
		Vector2(x + h, y + h), Vector2(x - h, y + h)])
	for c in range(floori((x - h) / 64.0), floori((x + h) / 64.0) + 1):
		for tri: PackedVector2Array in tri_cols.get(c, []):
			if not Geometry2D.intersect_polygons(box, tri).is_empty():
				return []

	# Portals switch the mode from the next frame on.
	var body := Rect2(x - HALF, y - HALF, HALF * 2.0, HALF * 2.0)
	for p in portal_list:
		if body.intersects(p[0]):
			var new_mode: int = mode_ship if p[1] else 0
			if new_mode != mode and new_mode == mode_ship:
				vy *= 0.5
			mode = new_mode
	return [x, y, vy, on_floor, mode, jump]


## True if the player's box centred here doesn't overlap any block (touching is fine).
func _box_free(x: float, y: float) -> bool:
	var box := Rect2(x - HALF + 0.5, y - HALF + 0.5, HALF * 2.0 - 1.0, HALF * 2.0 - 1.0)
	for r: Rect2 in _rects_near(x - HALF, x + HALF):
		if box.intersects(r):
			return false
	return not box.intersects(GROUND)


func _rects_near(x0: float, x1: float) -> Array:
	var out := []
	for c in range(floori(x0 / 64.0), floori(x1 / 64.0) + 1):
		out.append_array(rect_cols.get(c, []))
	return out
