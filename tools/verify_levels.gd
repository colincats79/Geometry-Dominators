extends SceneTree
## Autopilot that plays every level in the real game to prove each one can be beaten.
## It predicts the player's motion with a small copy of the physics.
##   Cube: whenever a jump (or an orb tap) is needed, it presses in the middle of the
##         safe window.
##   Ship and wave: every frame it picks hold / let go so that some way through the next
##         second or so still exists (with a little extra room around spikes).
## Your saved progress is not touched.
##
## Run from the project folder:
##   Godot_console.exe --headless --path . --fixed-fps 60 --script res://tools/verify_levels.gd

const Levels := preload("res://scripts/levels.gd")
const OrbScript := preload("res://scripts/orb.gd")
const PadScript := preload("res://scripts/pad.gd")
const DT := 1.0 / 60.0
const HORIZON := 150  # frames to look ahead as the cube (2.5 s)
const FLY_HORIZON := {1: 90, 2: 60}  # frames to look ahead as the ship / wave
const CHOICE_EVERY := {1: 4, 2: 2}  # ship / wave may change hold / let go this often
const FLY_SPIKE_MARGIN := 4.0  # planned ship and wave paths keep this far from spikes
const ORB_MARGIN := 3.0  # only count on touching an orb when well inside its reach
const CORNER_SAFETY := 3.0  # plans never rely on a hair-thin corner push-out
const WAVE_SAFETY := 2.0  # same idea for the wave's inner hitbox
const GROUND := Rect2(-100000, 0, 1000000, 800)

# State of the player used everywhere below:
#   [x, y, velocity_y, on_floor, mode, jump_held, gravity_dir, used_orbs_bitmask,
#    orb_buffer_armed, lane_top]

# player.gd, for its constants and physics helpers. Loaded once the game is running,
# because it uses the Game autoload (preloading it here fails to compile).
var P: GDScript
var lane_height: float

var main: Node = null
var player: CharacterBody2D = null
var level_index := 0
var level_frame := 0
var scheduled_frame := -1
var failures := 0
var finish_x := 0.0
var rect_cols := {}
var tri_cols := {}
var portal_list := []  # [Rect2, mode it gives, gravity it sets (0 = mode portal)]
var orb_list := []  # [center, kind]
var orb_nodes := []
var pad_list := []  # [Rect2, kind]; used pads are bits after the orbs' in the used mask
var pad_nodes := []
var slope_cols := {}  # slope tiles by column (from the level's Slopes node)
var memo := {}
var game: Node


func _initialize() -> void:
	game = root.get_node("Game")
	game.save_enabled = false
	P = load("res://scripts/player.gd")
	lane_height = P.SHIP_LANE_TILES * 64.0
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
		var orbs_used := orb_nodes.filter(func(o: Node) -> bool: return o.used).size()
		var pads_used := pad_nodes.filter(func(o: Node) -> bool: return o.used).size()
		print("Level %d %-12s %s  (x=%d, %.1fs%s%s)" % [level_index + 1, Levels.LEVELS[level_index].name,
			"PASS" if ok else "FAIL: " + ("timeout" if timed_out else title), player.position.x, level_frame / 60.0,
			", orbs used %d/%d" % [orbs_used, orb_nodes.size()] if orb_nodes.size() > 0 else "",
			", pads used %d/%d" % [pads_used, pad_nodes.size()] if pad_nodes.size() > 0 else ""])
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
	orb_list.clear()
	orb_nodes.clear()
	pad_list.clear()
	pad_nodes.clear()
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
	for node in main.get_node("Portals").get_children():
		if node.get_script() == OrbScript:
			orb_list.append([node.position, node.kind])
			orb_nodes.append(node)
		elif node.get_script() == PadScript:
			pad_list.append([Rect2(node.position, Vector2(PadScript.WIDTH, PadScript.HEIGHT)), node.kind])
			pad_nodes.append(node)
		else:
			var size := Vector2(node.WIDTH, node.height)
			portal_list.append([Rect2(node.position - size / 2.0, size), node.to_mode, node.sets_gravity])
	slope_cols = main.get_node("Slopes").cols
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
	var mask := 0
	for i in orb_nodes.size():
		if orb_nodes[i].used:
			mask |= 1 << i
	for i in pad_nodes.size():
		if pad_nodes[i].used:
			mask |= 1 << (orb_nodes.size() + i)
	var s := [player.position.x, player.position.y, player.velocity.y,
		player.is_on_floor() or player._on_slope,
		player.mode, Input.is_action_pressed("jump"), player.gravity_dir, mask, player._buffer_armed,
		player.lane_top]
	if player.mode == P.MODE_CUBE:
		_drive_cube(s)
	else:
		_drive_flyer(s)
## Ship or wave: keep doing what we're doing if that still has a way through, else switch.
func _drive_flyer(s: Array) -> void:
	scheduled_frame = -1
	var keep: bool = s[5]
	for choice in [keep, not keep]:
		if _survives(_step(s, choice), FLY_HORIZON[s[4]]):
			_set_jump(choice)
			return
	_set_jump(false)  # no way out found; let it crash so the failure is reported


## Can pressing jump right now do anything as the cube? (On the floor, or at an unused orb.)
func _can_act(s: Array) -> bool:
	return s[3] or _orb_at(s[0], s[1], s[7], s[4]) >= 0


func _drive_cube(s: Array) -> void:
	if not _can_act(s):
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
	var idle := s.duplicate()
	idle[5] = false  # we just released, so a press next frame counts as a fresh tap
	if not _survives(_step(idle, true), HORIZON):
		return  # pressing now would be fatal: wait

	# Pressing now works. How many more frames would it still work?
	var waiting := idle
	var window := 1
	while window < 40:
		waiting = _step(waiting, false)
		if waiting.is_empty() or not _can_act(waiting) or waiting[4] != P.MODE_CUBE:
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
		var flying: bool = st[4] != P.MODE_CUBE
		# The cube only has a choice on the floor or at an orb; ship / wave every few frames.
		var branch: bool = (f % CHOICE_EVERY[st[4]] == 0) if flying else _can_act(st)
		if branch:
			var key := [roundi(st[0]), roundi(st[1] / (3.0 if flying else 1.0)),
				roundi(st[2] / (40.0 if flying else 20.0)), st[4], st[6], st[7], st[8]]
			if memo.has(key):
				return false
			var first: bool = st[5] if flying else false
			if _search(_step(st, first), f - 1) or _search(_step(st, not first), f - 1):
				return true
			memo[key] = true
			return false
		st = _step(st, st[5] if flying else false)
		f -= 1
	return false


# --- Copy of the player's physics --------------------------------------------------

## One physics frame with jump held (`jump`) or not. Returns [] if the player dies.
func _step(s: Array, jump: bool) -> Array:
	var x: float = s[0]
	var y: float = s[1]
	var mode: int = s[4]
	var g: float = s[6]
	var mask: int = s[7]
	var ship: bool = mode == P.MODE_SHIP
	var wave: bool = mode == P.MODE_WAVE
	var half: float = P.half_for(mode)
	var corner: float = P.forgiveness_for(mode) - CORNER_SAFETY
	var vy: float
	if ship:
		vy = P.ship_velocity(s[2], jump, DT, g)
	elif wave:
		vy = P.wave_velocity(jump, g)
	else:
		vy = s[2] + P.GRAVITY * g * DT

	# Orbs touched at the current position (the game learns about overlaps one frame late).
	# A fresh press, or (cube only) a buffer: clicked in mid-air and still holding.
	var used_orb := false
	var tapped: bool = jump and not s[5]
	var armed := false
	if mode == P.MODE_CUBE:
		armed = (s[8] or (tapped and not s[3])) and jump and not s[3]
	if tapped or armed:
		var i := _orb_at(x, y, mask, mode)
		if i >= 0:
			used_orb = true
			armed = false
			mask |= 1 << i
			if orb_list[i][1] == "o":
				vy = -P.SHIP_ORB_BOOST * g if ship else P.JUMP_VELOCITY * g
			else:
				g = -g
				if wave:
					vy = P.wave_velocity(true, g)
				else:
					vy = (P.SHIP_BLUE_PUSH if ship else P.BLUE_ORB_PUSH) * g
	if mode == P.MODE_CUBE and not used_orb and s[3] and jump:
		vy = P.JUMP_VELOCITY * g

	var dx: float = P.SPEED * DT
	var dy := vy * DT
	if not wave and s[3]:
		# On the ground or a slope: follow any slope we're about to be on (as the game does).
		dy = P.slope_move(Vector2(x, y), vy, DT, half, g, P.slopes_near(slope_cols, x + dx, half), corner)
	var on_floor := false

	for _i in 3:
		if dx == 0.0 and dy == 0.0:
			break
		var best_t := 2.0
		var best_hit := 0  # 1 wall, 2 landed going down, 3 hit going up
		var best_rect := Rect2()
		# Blocks don't push the wave (only the ground does); its inner hitbox is checked below.
		var cands: Array = [] if wave else _rects_near(x - half - 2.0, x + dx + half + 2.0)
		cands.append(GROUND)
		for r: Rect2 in cands:
			var l := r.position.x - half
			var rr := r.end.x + half
			var top := r.position.y - half
			var bot := r.end.y + half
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
			# whether only the outer hitbox clipped the block: if so it pushes out above
			# or below by exactly enough (the shorter way first), else it's a crash.
			var slid_y := y + dy * (1.0 - best_t)
			var up_amt := slid_y + half - best_rect.position.y
			var down_amt := best_rect.end.y - (slid_y - half)
			var options := []
			if up_amt <= corner:
				options.append([up_amt, best_rect.position.y - half - P.PUSH_CLEARANCE])
			if down_amt <= corner:
				options.append([down_amt, best_rect.end.y + half + P.PUSH_CLEARANCE])
			options.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			var saved := false
			for opt in options:
				if _box_free(x + 4.0, opt[1], half):
					# Speed is kept if the push goes the way we're moving, else stopped.
					if vy * (opt[1] - slid_y) <= 0.0:
						vy = 0.0
					x += 4.0
					y = opt[1]
					saved = true
					break
			if not saved:
				return []  # ran into the side of a block
			on_floor = false
			break
		on_floor = (best_hit == 2) == (g > 0.0)
		vy = 0.0
		dx *= 1.0 - best_t
		dy = 0.0

	# Slopes (the same code the game uses).
	var slopes: Array = P.slopes_near(slope_cols, x, half)
	if wave:
		# Crashes when its small inner hitbox touches a block or slope (a little bigger
		# here, so plans never rely on a hair-thin miss).
		var inner: float = P.WAVE_INNER_HALF + WAVE_SAFETY
		if P.wave_hits_block(x, y, inner, rect_cols) or P.wave_hits_slope(x, y, inner, slopes):
			return []
	elif not slopes.is_empty():
		var sr: Array = P.resolve_slopes(x, y, s[0], s[1], vy, half, g, slopes, s[3], corner)
		if sr[3]:
			return []
		y = sr[0]
		vy = sr[1]
		on_floor = on_floor or sr[2]

	var lane_top: float = s[9]
	if mode != P.MODE_CUBE:
		if y < lane_top + half:
			y = lane_top + half
			vy = maxf(vy, 0.0)
		elif y > lane_top + lane_height - half:
			y = lane_top + lane_height - half
			vy = minf(vy, 0.0)
	if y < P.SKY_LIMIT:
		return []

	var m: float = FLY_SPIKE_MARGIN if mode != P.MODE_CUBE else 0.0
	var h := half + m
	var box := PackedVector2Array([
		Vector2(x - h, y - h), Vector2(x + h, y - h),
		Vector2(x + h, y + h), Vector2(x - h, y + h)])
	for c in range(floori((x - h) / 64.0), floori((x + h) / 64.0) + 1):
		for tri: PackedVector2Array in tri_cols.get(c, []):
			if not Geometry2D.intersect_polygons(box, tri).is_empty():
				return []

	# Portals and pads take effect from the next frame on (as in the game, where their
	# touch signals arrive before the player's next move).
	var body := Rect2(x - half, y - half, half * 2.0, half * 2.0)
	for p in portal_list:
		if not body.intersects(p[0]):
			continue
		var grav: int = p[2]
		if grav != 0:
			# Gravity portal: does nothing if gravity already points that way.
			if g != grav:
				g = grav
				if mode != P.MODE_WAVE:
					vy = P.GRAVITY_PORTAL_PUSH * g
				on_floor = false
			continue
		var new_mode: int = p[1]
		if new_mode != mode:
			if new_mode == P.MODE_SHIP:
				vy *= 0.5
			if new_mode != P.MODE_CUBE:
				lane_top = P.lane_for_portal(p[0].get_center().y).x
		mode = new_mode
	for i in pad_list.size():
		var bit := 1 << (orb_list.size() + i)
		if mask & bit or not body.intersects(pad_list[i][0]):
			continue
		var kind: String = pad_list[i][1]
		if PadScript.is_yellow_letter(kind):
			if mode == P.MODE_WAVE:
				continue  # the wave ignores yellow pads
			vy = (-P.SHIP_ORB_BOOST if mode == P.MODE_SHIP else P.JUMP_VELOCITY * P.PAD_BOOST) * g
		else:
			g = -g
			if mode != P.MODE_WAVE:
				vy = (P.SHIP_BLUE_PUSH if mode == P.MODE_SHIP else P.BLUE_ORB_PUSH) * g
		mask |= bit
		on_floor = false  # just launched: no normal jump this frame
	return [x, y, vy, on_floor, mode, jump, g, mask, armed, lane_top]


## Index of an unused orb the player (centred at x, y, in `mode`) can use, or -1.
## The wave ignores yellow orbs.
func _orb_at(x: float, y: float, mask: int, mode: int) -> int:
	var reach := OrbScript.RADIUS - ORB_MARGIN
	var half: float = P.half_for(mode)
	for i in orb_list.size():
		if mask & (1 << i):
			continue
		if mode == P.MODE_WAVE and orb_list[i][1] == "o":
			continue
		var c: Vector2 = orb_list[i][0]
		var nearest := Vector2(clampf(c.x, x - half, x + half), clampf(c.y, y - half, y + half))
		if nearest.distance_squared_to(c) < reach * reach:
			return i
	return -1


## True if a player box (half size `half`) centred here doesn't overlap any block.
func _box_free(x: float, y: float, half: float) -> bool:
	var box := Rect2(x - half + 0.5, y - half + 0.5, half * 2.0 - 1.0, half * 2.0 - 1.0)
	for r: Rect2 in _rects_near(x - half, x + half):
		if box.intersects(r):
			return false
	return not box.intersects(GROUND)


func _rects_near(x0: float, x1: float) -> Array:
	var out := []
	for c in range(floori(x0 / 64.0), floori(x1 / 64.0) + 1):
		out.append_array(rect_cols.get(c, []))
	return out
