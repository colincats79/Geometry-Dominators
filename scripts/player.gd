extends CharacterBody2D
## The player. Runs right on its own and has three modes:
##   Cube: jump with Space / Up / W / left click. Holding jump keeps bouncing as you land.
##   Ship: hold jump to fly up, let go to fall. Touching floors and ceilings is fine.
##   Wave: hold to go up at 45 degrees, let go to go down at 45 degrees. Can slide
##         along floors and ceilings. Smaller hitbox.
## Portals in the level switch between them (see portal.gd).

signal died
## Sent when switching mode (the level draws the ship / wave lane from it).
signal mode_changed(new_mode: int, lane_top: float, lane_bottom: float)

const Skins := preload("res://scripts/skins.gd")

const MODE_CUBE := 0
const MODE_SHIP := 1
const MODE_WAVE := 2

const SPEED := 600.0
## How high the jump goes (pixels at the peak). Lower = flatter arc.
## Must stay above ~110 or 2-block-high platforms become unreachable.
const JUMP_HEIGHT := 135.0
## How far one jump travels on flat ground (pixels). Levels are designed around this.
const JUMP_DISTANCE := 343.0
## Gravity and jump speed are worked out from the two numbers above.
const AIR_TIME := JUMP_DISTANCE / SPEED
const JUMP_VELOCITY := -4.0 * JUMP_HEIGHT / AIR_TIME
const GRAVITY := 8.0 * JUMP_HEIGHT / (AIR_TIME * AIR_TIME)
## Hitboxes (like the red and green boxes you can show in other rhythm runners):
##   Outer box, HALF * 2 = 62 px (a touch smaller than the 64 px drawing): blocks push it
##   around and spikes kill it. Being 2 px smaller lets it fit through 1-block gaps.
##   Inner box: only this crashes into blocks. It's CORNER_FORGIVENESS smaller on each
##   side, so if you run into a block's side within that distance of its top or bottom
##   edge, you get pushed out (the short way) instead of crashing.
## The wave is small, so it has its own, smaller boxes.
const HALF := 31.0
const CORNER_FORGIVENESS := 20.0
const WAVE_HALF := 16.0
const WAVE_FORGIVENESS := 7.0
## The wave crashes into blocks and slopes only when this small box in its middle
## (half size) touches one, so its edges can clip them. Spikes still use WAVE_HALF.
const WAVE_INNER_HALF := 8.0
## Gap left between you and the block after a push-out, so you don't scrape it.
const PUSH_CLEARANCE := 0.5
## Slopes (45-degree half blocks, see resolve_slopes): when running down one, you stay
## stuck to it if it's within this many pixels below you.
const SLOPE_SNAP := 14.0

## Ship handling (px/s²): how hard it pushes up while you hold, and how hard it sinks
## when you let go. Lift is stronger than fall so the ship feels light.
const SHIP_LIFT := 2600.0
const SHIP_FALL := 1700.0
## Extra push while turning around (e.g. holding while still falling), so the ship
## starts climbing almost the moment you click instead of gliding flat first.
const SHIP_TURN_BOOST := 2.0
## Top speeds going up and going down (px/s). Equal, so the ship dives at the same
## angle it climbs.
const SHIP_MAX_RISE := 520.0
const SHIP_MAX_FALL := 520.0
## How fast extra speed (from a yellow orb) wears off once the ship is past its top speed.
const SHIP_OVERSPEED_DRAG := 1500.0
## Going through a ship or wave portal puts you in a "lane" this many tiles tall, with a
## roof and a floor you can slide along. It's centred on the portal (resting on the
## ground if the portal is low) and goes away when you turn back into a cube.
const SHIP_LANE_TILES := 9
## Fly off the top of the world (e.g. upside-down with nothing above you) and you crash.
const SKY_LIMIT := -2400.0

## Orbs: tap jump while touching one (the cube can also click in mid-air beforehand
## and hold; see _physics_process).
##   Yellow: the cube does a fresh full jump; the ship gets kicked upward; the wave
##           ignores it.
##   Blue: flips gravity (the cube falls up; the ship's and wave's controls flip too).
const ORB_YELLOW := "o"
const ORB_BLUE := "b"
const SHIP_ORB_BOOST := 760.0  # ship's speed (away from gravity) after a yellow orb
const BLUE_ORB_PUSH := 300.0  # cube's speed toward the new gravity after a blue orb
const SHIP_BLUE_PUSH := 200.0
## Yellow pad: this many times a normal jump's speed (about 40% higher, 18% farther).
const PAD_BOOST := 1.18
## Speed toward the new gravity when a gravity portal flips you.
const GRAVITY_PORTAL_PUSH := 150.0

## How many physics frames the trail behind the player lasts (the wave's is longer).
const TRAIL_LENGTH := 14
const WAVE_TRAIL_LENGTH := 40
## Where the ship's trail comes out (its exhaust), relative to the ship's center.
const SHIP_EXHAUST := Vector2(-38, 11)

var mode := MODE_CUBE
## The ship / wave lane's roof and floor (world y), set by the last ship or wave portal.
var lane_top := -SHIP_LANE_TILES * 64.0
var lane_bottom := 0.0
## 1 = normal gravity (falls down), -1 = flipped by a blue orb (falls up).
var gravity_dir := 1.0
var is_dead := false
var _active := true
var _spin_speed := 0.0
var _trail: Line2D
var _orbs: Array[Node] = []  # orbs we're touching right now
var _was_holding := false
var _buffer_armed := false  # cube clicked in mid-air and is still holding
var _half := HALF
var _forgiveness := CORNER_FORGIVENESS
var _on_slope := false
## A pad or gravity portal just launched / flipped us: don't count as on the floor this
## frame (or holding jump would replace the launch with a normal jump).
var _launched := false
## Slope tiles and block rectangles in the level, by column (set by main.gd).
var slope_cols := {}
var block_cols := {}
## Pads and gravity portals in the level (set by main.gd); we check for touching them
## ourselves each frame so they act at exactly the right moment.
var pads: Array = []
var gravity_portals: Array = []

@onready var visual: Node2D = $Visual
@onready var explosion: CPUParticles2D = $Explosion
@onready var hitbox: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	hitbox.shape = hitbox.shape.duplicate()  # we resize it for the wave
	collision_mask = 1 | 2  # the ground and blocks
	visual.skin = Game.selected_skin
	explosion.color = Skins.SKINS[Game.selected_skin].body
	# Spin exactly half a turn per jump: air time = 2 * |v| / g.
	_spin_speed = PI / (2.0 * -JUMP_VELOCITY / GRAVITY)
	_make_trail()


## Half the outer hitbox size, and the push-out distance, for a mode.
## (Also used by tools/verify_levels.gd.)
static func half_for(m: int) -> float:
	return WAVE_HALF if m == MODE_WAVE else HALF


static func forgiveness_for(m: int) -> float:
	return WAVE_FORGIVENESS if m == MODE_WAVE else CORNER_FORGIVENESS


func _make_trail() -> void:
	var skin: Dictionary = Skins.SKINS[Game.selected_skin]
	_trail = Line2D.new()
	_trail.top_level = true  # points are in world space, so the trail stays behind
	_trail.z_index = -1  # drawn under the player
	_trail.width = 22.0
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	# Thin and see-through at the old end, full width at the player.
	var taper := Curve.new()
	taper.add_point(Vector2(0, 0.15))
	taper.add_point(Vector2(1, 1))
	_trail.width_curve = taper
	var fade := Gradient.new()
	fade.set_color(0, Color(skin.detail, 0.0))
	fade.set_color(1, Color(skin.body.lightened(0.25), 0.8))
	_trail.gradient = fade
	add_child(_trail)


func _update_trail() -> void:
	var source := global_position
	if mode == MODE_SHIP:
		source += Vector2(SHIP_EXHAUST.x, SHIP_EXHAUST.y * gravity_dir).rotated(visual.rotation)
	_trail.add_point(source)
	var length := WAVE_TRAIL_LENGTH if mode == MODE_WAVE else TRAIL_LENGTH
	while _trail.get_point_count() > length:
		_trail.remove_point(0)


## Roof and floor (top y, bottom y) of the lane made by a portal centred at portal_y.
## Also used by the level maker and tools/verify_levels.gd.
static func lane_for_portal(portal_y: float) -> Vector2:
	var height := SHIP_LANE_TILES * 64.0
	var bottom := minf(0.0, roundf((portal_y + height / 2.0) / 64.0) * 64.0)
	return Vector2(bottom - height, bottom)


## Switch mode (called by portals, with the portal's centre height).
func set_mode(new_mode: int, portal_y := 0.0) -> void:
	if new_mode == mode or is_dead:
		return
	mode = new_mode
	if mode != MODE_CUBE:
		var lane := lane_for_portal(portal_y)
		lane_top = lane.x
		lane_bottom = lane.y
	_half = half_for(mode)
	_forgiveness = forgiveness_for(mode)
	(hitbox.shape as RectangleShape2D).size = Vector2.ONE * _half * 2.0
	# The wave isn't pushed by blocks (layer 2), only by the ground (layer 1): blocks
	# crash it through its inner hitbox instead.
	collision_mask = 1 if mode == MODE_WAVE else 1 | 2
	mode_changed.emit(mode, lane_top, lane_bottom)
	_trail.clear_points()  # start fresh from the new shape's exhaust / center
	_trail.width = 12.0 if mode == MODE_WAVE else 22.0
	visual.form = mode
	visual.rotation = 0.0
	if mode == MODE_SHIP:
		velocity.y *= 0.5  # soften a jump that's still going when you enter


func _physics_process(delta: float) -> void:
	if not _active:
		return

	velocity.x = SPEED
	var holding := Input.is_action_pressed("jump")
	# A fresh press: either Godot saw it this frame, or it's down now and wasn't last frame.
	var tapped := Input.is_action_just_pressed("jump") or (holding and not _was_holding)
	_was_holding = holding
	if mode == MODE_SHIP:
		velocity.y = ship_velocity(velocity.y, holding, delta, gravity_dir)
	elif mode == MODE_WAVE:
		velocity.y = wave_velocity(holding, gravity_dir)
	else:
		velocity.y += GRAVITY * gravity_dir * delta
	# A fresh tap while touching an orb uses the orb instead of a normal jump.
	# The cube can also "buffer" an orb: click in mid-air and keep holding, and the next
	# orb you touch fires straight away. Only a click made in the air counts (holding on
	# from a ground jump doesn't), and each buffer is used up by one orb.
	# (The ship and wave hold to fly, so they always need a fresh tap.)
	var grounded := (is_on_floor() or _on_slope) and not _launched
	_launched = false
	if mode == MODE_CUBE:
		_buffer_armed = (_buffer_armed or (tapped and not grounded)) and holding and not grounded
	else:
		_buffer_armed = false
	var used_orb := (tapped or _buffer_armed) and _use_orb()
	if used_orb:
		_buffer_armed = false
	if mode == MODE_CUBE and not used_orb and grounded and holding:
		velocity.y = JUMP_VELOCITY * gravity_dir

	var before := position
	var vy_before := velocity.y
	if mode != MODE_WAVE and grounded:
		# Already on the ground or a slope: move along any slope we're about to be on,
		# so the corners of the blocks under a ramp don't snag us.
		velocity.y = slope_move(position, velocity.y, delta, _half, gravity_dir,
			slopes_near(slope_cols, position.x + SPEED * delta, _half), _forgiveness) / delta
	move_and_slide()
	if mode != MODE_WAVE and grounded:
		velocity.y = vy_before  # the slope only steered this one move...
		if is_on_floor() and vy_before * gravity_dir > 0.0:
			velocity.y = 0.0  # ...but standing on a block still stops a fall

	var slopes := slopes_near(slope_cols, position.x, _half)
	if mode == MODE_WAVE:
		# The wave crashes when its inner hitbox touches a block or slope (the ground and
		# its lane are fine).
		if wave_hits_block(position.x, position.y, WAVE_INNER_HALF, block_cols) \
				or wave_hits_slope(position.x, position.y, WAVE_INNER_HALF, slopes):
			die()
			return
	else:
		var r := resolve_slopes(position.x, position.y, before.x, before.y, velocity.y, _half,
			gravity_dir, slopes, grounded, _forgiveness)
		if r[3]:
			die()  # ran into the flat side of a slope
			return
		position.y = r[0]
		velocity.y = r[1]
		_on_slope = r[2]

	if mode != MODE_CUBE:
		# The lane's roof and floor: slide along them like a block.
		if position.y < lane_top + _half:
			position.y = lane_top + _half
			velocity.y = maxf(velocity.y, 0.0)
		elif position.y > lane_bottom - _half:
			position.y = lane_bottom - _half
			velocity.y = minf(velocity.y, 0.0)
	if position.y < SKY_LIMIT:
		die()
		return

	if mode == MODE_SHIP:
		# Nose follows the direction of travel.
		var tilt := atan2(velocity.y, SPEED) * 0.8
		visual.rotation = lerp_angle(visual.rotation, tilt, 0.35)
	elif mode == MODE_WAVE:
		# Point exactly where it's going: 45 degrees up or down, flat when sliding.
		visual.rotation = lerp_angle(visual.rotation, atan2(velocity.y, SPEED), 0.6)
	elif _on_slope:
		# Lean with the slope.
		var lean := atan2(position.y - before.y, position.x - before.x)
		visual.rotation = lerp_angle(visual.rotation, lean, 0.5)
	elif is_on_floor():
		# Settle onto the nearest flat side.
		var target := snappedf(visual.rotation, PI / 2.0)
		visual.rotation = lerp_angle(visual.rotation, target, 0.5)
	else:
		visual.rotation = wrapf(visual.rotation + _spin_speed * gravity_dir * delta, -PI, PI)

	# Running face-first into something solid kills you, unless you only clipped a corner.
	if is_on_wall() and not _try_corner_save():
		die()
		return
	_touch_pads_and_portals()
	_update_trail()


## Gravity portals and pads we're touching now take effect for the next move.
func _touch_pads_and_portals() -> void:
	var box := Rect2(position - Vector2.ONE * _half, Vector2.ONE * _half * 2.0)
	for portal in gravity_portals:
		if box.intersects(portal.rect()):
			set_gravity_portal(float(portal.sets_gravity))
	for pad in pads:
		if not pad.used and box.intersects(pad.rect()) and hit_pad(pad):
			pad.fire()


## The ship's new vertical speed after one frame (also used by tools/verify_levels.gd).
## `g` is the gravity direction: with flipped gravity, holding pushes the ship down.
static func ship_velocity(vy: float, holding: bool, delta: float, g := 1.0) -> float:
	var v := vy * g  # worked out as if gravity were normal, then flipped back
	var accel := -SHIP_LIFT if holding else SHIP_FALL
	if (holding and v > 0.0) or (not holding and v < 0.0):
		accel *= SHIP_TURN_BOOST
	var nv := v + accel * delta
	# Past top speed (e.g. after a yellow orb) the extra speed wears off instead of
	# being cut instantly; otherwise this is a plain speed limit.
	if nv < -SHIP_MAX_RISE:
		nv = minf(-SHIP_MAX_RISE, maxf(nv, v + SHIP_OVERSPEED_DRAG * delta))
	elif nv > SHIP_MAX_FALL:
		nv = maxf(SHIP_MAX_FALL, minf(nv, v - SHIP_OVERSPEED_DRAG * delta))
	return nv * g


## The wave's vertical speed: as fast as it moves forward, so exactly 45 degrees.
## Holding goes up (down when gravity is flipped), letting go goes the other way.
static func wave_velocity(holding: bool, g := 1.0) -> float:
	return (-SPEED if holding else SPEED) * g


## Does a box (centred at x, y, half size `half`) overlap any block? `cols` holds block
## rectangles by column. (Also used by tools/verify_levels.gd.)
static func wave_hits_block(x: float, y: float, half: float, cols: Dictionary) -> bool:
	var box := Rect2(x - half, y - half, half * 2.0, half * 2.0)
	for c in range(floori((x - half) / 64.0), floori((x + half) / 64.0) + 1):
		for r: Rect2 in cols.get(c, []):
			if box.intersects(r):
				return true
	return false


# --- Slopes --------------------------------------------------------------------------
# A slope is a block cut in half along its diagonal. Tiles are [left x, top y, letter]:
#   "/"  solid in the bottom right: a ramp going up (to the right)
#   "\"  solid in the bottom left:  a ramp going down
#   "7"  solid in the top right     (an upside-down "\")
#   "F"  solid in the top left      (an upside-down "/")
# They're not physics bodies: the player (and tools/verify_levels.gd) handle them here,
# so you run along them at full speed instead of being slowed down.

## The triangle a slope tile fills.
static func slope_polygon(t: Array) -> PackedVector2Array:
	var x0: float = t[0]
	var yt: float = t[1]
	var x1 := x0 + 64.0
	var yb := yt + 64.0
	match t[2]:
		"/":
			return PackedVector2Array([Vector2(x0, yb), Vector2(x1, yt), Vector2(x1, yb)])
		"\\":
			return PackedVector2Array([Vector2(x0, yt), Vector2(x1, yb), Vector2(x0, yb)])
		"7":
			return PackedVector2Array([Vector2(x0, yt), Vector2(x1, yt), Vector2(x1, yb)])
		_:
			return PackedVector2Array([Vector2(x0, yt), Vector2(x1, yt), Vector2(x0, yb)])


## Slope tiles that a player box at x (half size `half`) could touch.
static func slopes_near(cols: Dictionary, x: float, half: float) -> Array:
	var out := []
	for c in range(floori((x - half) / 64.0), floori((x + half) / 64.0) + 1):
		for t in cols.get(c, []):
			if not out.has(t):
				out.append(t)
	return out


## Height of a slope's sloped edge at x (clamped to the tile).
static func _slope_surface(t: Array, x: float) -> float:
	var u := clampf(x - t[0], 0.0, 64.0)
	var yt: float = t[1]
	match t[2]:
		"/", "F":
			return yt + 64.0 - u
		_:
			return yt + u


## Pushes the player (box centred at x, y; at px, py last frame) out of slopes.
## Floor slopes ("/", "\") can be run up and down; ceiling slopes ("7", "F") can be run
## along upside down. Their flat sides act like a block's. Returns
## [new y, new vertical speed, standing on a slope, crashed into one's side].
static func resolve_slopes(x: float, y: float, px: float, py: float, vy: float, half: float,
		g: float, tiles: Array, was_grounded: bool, forgiveness: float) -> Array:
	var on_slope := false
	for t in tiles:
		var x0: float = t[0]
		var yt: float = t[1]
		var yb := yt + 64.0
		if x + half <= x0 or x - half >= x0 + 64.0:
			continue
		var k: String = t[2]
		# The sloped edge is highest (floor) / lowest (ceiling) at the box's right side for
		# "/" and "7", and at its left side for "\" and "F".
		var right := k == "/" or k == "7"
		var surf := _slope_surface(t, x + half if right else x - half)
		var psurf := _slope_surface(t, px + half if right else px - half)
		var push := 0  # -1 pushed up, 1 pushed down
		if k == "/" or k == "\\":
			if y + half > surf and y - half < yb:
				if py + half <= psurf + forgiveness:
					y = surf - half  # on top of it (or running up it)
					push = -1
				elif py - half >= yb - 1.0:
					y = yb + half  # hit its flat bottom from below
					push = 1
				else:
					return [y, vy, false, true]  # ran into its flat side
			elif was_grounded and g > 0.0 and vy >= 0.0 and y - half < yb \
					and surf - (y + half) <= SLOPE_SNAP:
				y = surf - half  # running down it: stay stuck to it
				push = -1
		else:
			if y - half < surf and y + half > yt:
				if py - half >= psurf - forgiveness:
					y = surf + half  # under it (or running along it upside down)
					push = 1
				elif py + half <= yt + 1.0:
					y = yt - half  # landed on its flat top
					push = -1
				else:
					return [y, vy, false, true]
			elif was_grounded and g < 0.0 and vy <= 0.0 and y + half > yt \
					and (y - half) - surf <= SLOPE_SNAP:
				y = surf + half
				push = 1
		if push != 0:
			if vy * push < 0.0:
				vy = 0.0  # pushed against the way we were going: stop
			if push == -int(signf(g)):
				on_slope = true  # pushed away from gravity: we're standing on it
	return [y, vy, on_slope, false]


## How far to move up or down this frame when starting on the ground or a slope, so we
## follow any slope we're about to be on. (Also used by tools/verify_levels.gd.)
static func slope_move(pos: Vector2, vy: float, delta: float, half: float, g: float,
		tiles: Array, forgiveness: float) -> float:
	var dy := vy * delta
	if tiles.is_empty():
		return dy
	var r := resolve_slopes(pos.x + SPEED * delta, pos.y + dy, pos.x, pos.y, vy, half, g, tiles,
		true, forgiveness)
	if r[3]:
		return dy  # we'd hit its side: let the normal move find that
	return r[0] - pos.y


## Does a wave box overlap any of these slope tiles?
static func wave_hits_slope(x: float, y: float, half: float, tiles: Array) -> bool:
	var box := PackedVector2Array([Vector2(x - half, y - half), Vector2(x + half, y - half),
		Vector2(x + half, y + half), Vector2(x - half, y + half)])
	for t in tiles:
		if not Geometry2D.intersect_polygons(box, slope_polygon(t)).is_empty():
			return true
	return false


## Called by orbs as the player starts / stops touching them.
func touch_orb(orb: Node, touching: bool) -> void:
	if touching:
		_orbs.append(orb)
	else:
		_orbs.erase(orb)


## Uses the first unused orb we're touching. Returns true if one was used.
func _use_orb() -> bool:
	for orb in _orbs:
		if orb.used:
			continue
		if orb.kind == ORB_YELLOW and mode == MODE_WAVE:
			continue  # the wave isn't affected by yellow orbs
		orb.use()
		if orb.kind == ORB_YELLOW:
			if mode == MODE_SHIP:
				velocity.y = -SHIP_ORB_BOOST * gravity_dir
			else:
				velocity.y = JUMP_VELOCITY * gravity_dir
		else:
			set_gravity(-gravity_dir)
			if mode == MODE_WAVE:
				velocity.y = wave_velocity(true, gravity_dir)  # still holding: turn at once
			else:
				velocity.y = (SHIP_BLUE_PUSH if mode == MODE_SHIP else BLUE_ORB_PUSH) * gravity_dir
		return true
	return false


## Called by a pad as soon as we touch it. Returns false if it doesn't affect us
## (a yellow pad and the wave), so the pad stays unused.
func hit_pad(pad: Node) -> bool:
	if is_dead:
		return false
	if pad.is_yellow_letter(pad.kind):
		if mode == MODE_WAVE:
			return false
		velocity.y = (-SHIP_ORB_BOOST if mode == MODE_SHIP else JUMP_VELOCITY * PAD_BOOST) * gravity_dir
	else:
		set_gravity(-gravity_dir)
		if mode != MODE_WAVE:
			velocity.y = (SHIP_BLUE_PUSH if mode == MODE_SHIP else BLUE_ORB_PUSH) * gravity_dir
	_launched = true
	return true


## Called by a gravity portal: 1 = make gravity normal, -1 = turn it upside down.
## Does nothing if gravity already points that way.
func set_gravity_portal(dir: float) -> void:
	if is_dead or dir == gravity_dir:
		return
	set_gravity(dir)
	if mode != MODE_WAVE:
		velocity.y = GRAVITY_PORTAL_PUSH * dir
	_launched = true


func set_gravity(dir: float) -> void:
	gravity_dir = dir
	up_direction = Vector2(0, -dir)  # so "on the floor" means the ceiling when flipped
	visual.scale.y = dir


## We ran into the side of a block. If only the outer box clipped it (the inner box is
## clear), push out above or below it by exactly as much as needed, the shorter way
## first. Returns false if it's a real crash.
func _try_corner_save() -> bool:
	var shifts: Array[float] = []
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if absf(hit.get_normal().x) < 0.7:
			continue  # a floor or ceiling, not a wall
		var r := _shape_rect(hit)
		if r.size == Vector2.ZERO:
			continue
		var up := position.y + _half - r.position.y  # how far up to clear its top
		var down := r.end.y - (position.y - _half)  # how far down to clear its bottom
		if up <= _forgiveness:
			shifts.append(-(up + PUSH_CLEARANCE))
		if down <= _forgiveness:
			shifts.append(down + PUSH_CLEARANCE)
	shifts.sort_custom(func(a: float, b: float) -> bool: return absf(a) < absf(b))
	for dy in shifts:
		if _push_out(dy):
			return true
	return false


func _push_out(dy: float) -> bool:
	var t := global_transform
	if test_move(t, Vector2(0, dy)):
		return false  # no room that way
	if test_move(t.translated(Vector2(0, dy)), Vector2(4, 0)):
		return false  # still blocked after moving (another block is in the way)
	global_position += Vector2(4, dy)
	# Pushed the way we were already going (e.g. up while still rising from a jump):
	# keep going, so the cube doesn't stick to the block. Pushed against our motion
	# (e.g. down while rising, a bonk): stop.
	if velocity.y * dy <= 0.0:
		velocity.y = 0.0
	return true


## The rectangle (world space) of the block shape a collision hit.
func _shape_rect(hit: KinematicCollision2D) -> Rect2:
	var body := hit.get_collider() as CollisionObject2D
	if body == null:
		return Rect2()
	var owner_id := body.shape_find_owner(hit.get_collider_shape_index())
	var node := body.shape_owner_get_owner(owner_id) as CollisionShape2D
	if node == null or not node.shape is RectangleShape2D:
		return Rect2()
	var size: Vector2 = (node.shape as RectangleShape2D).size
	return Rect2(node.global_position - size / 2.0, size)


func die() -> void:
	if is_dead:
		return
	is_dead = true
	_active = false
	velocity = Vector2.ZERO
	visual.hide()
	_trail.hide()
	explosion.emitting = true
	print("Player crashed at x=%d" % position.x)
	died.emit()


## Stop moving without dying (used at the finish line).
func stop() -> void:
	_active = false
	velocity = Vector2.ZERO
