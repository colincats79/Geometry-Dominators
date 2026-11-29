extends CharacterBody2D
## The player. Runs right on its own and has two modes:
##   Cube: jump with Space / Up / W / left click. Holding jump keeps bouncing as you land.
##   Ship: hold jump to fly up, let go to fall. Touching floors and ceilings is fine.
## Portals in the level switch between the two (see portal.gd).

signal died
## Sent when switching between cube and ship (the level draws the ship lane from it).
signal mode_changed(new_mode: int, lane_top: float, lane_bottom: float)

const Skins := preload("res://scripts/skins.gd")

const MODE_CUBE := 0
const MODE_SHIP := 1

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
const HALF := 31.0
const CORNER_FORGIVENESS := 20.0
## Gap left between you and the block after a push-out, so you don't scrape it.
const PUSH_CLEARANCE := 0.5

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
## Going through a ship portal puts you in a "lane" this many tiles tall, with a roof
## and a floor you can slide along. It's centred on the portal (resting on the ground
## if the portal is low) and goes away when you turn back into a cube.
const SHIP_LANE_TILES := 9
## Fly off the top of the world (e.g. upside-down with nothing above you) and you crash.
const SKY_LIMIT := -2400.0

## Orbs: tap jump while touching one (the cube can also click in mid-air beforehand
## and hold; see _physics_process).
##   Yellow: the cube does a fresh full jump; the ship gets kicked upward.
##   Blue: flips gravity (the cube falls up, the ship's controls flip too).
const ORB_YELLOW := "o"
const ORB_BLUE := "b"
const SHIP_ORB_BOOST := 760.0  # ship's speed (away from gravity) after a yellow orb
const BLUE_ORB_PUSH := 300.0  # cube's speed toward the new gravity after a blue orb
const SHIP_BLUE_PUSH := 200.0

## How many physics frames the trail behind the player lasts.
const TRAIL_LENGTH := 14
## Where the ship's trail comes out (its exhaust), relative to the ship's center.
const SHIP_EXHAUST := Vector2(-38, 11)

var mode := MODE_CUBE
## The ship lane's roof and floor (world y), set by the last ship portal.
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

@onready var visual: Node2D = $Visual
@onready var explosion: CPUParticles2D = $Explosion


func _ready() -> void:
	visual.skin = Game.selected_skin
	explosion.color = Skins.SKINS[Game.selected_skin].body
	# Spin exactly half a turn per jump: air time = 2 * |v| / g.
	_spin_speed = PI / (2.0 * -JUMP_VELOCITY / GRAVITY)
	_make_trail()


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
	while _trail.get_point_count() > TRAIL_LENGTH:
		_trail.remove_point(0)


## Roof and floor (top y, bottom y) of the ship lane made by a portal centred at portal_y.
## Also used by the level maker and tools/verify_levels.gd.
static func lane_for_portal(portal_y: float) -> Vector2:
	var height := SHIP_LANE_TILES * 64.0
	var bottom := minf(0.0, roundf((portal_y + height / 2.0) / 64.0) * 64.0)
	return Vector2(bottom - height, bottom)


## Switch between cube and ship (called by portals, with the portal's centre height).
func set_mode(new_mode: int, portal_y := 0.0) -> void:
	if new_mode == mode or is_dead:
		return
	mode = new_mode
	if mode == MODE_SHIP:
		var lane := lane_for_portal(portal_y)
		lane_top = lane.x
		lane_bottom = lane.y
	mode_changed.emit(mode, lane_top, lane_bottom)
	_trail.clear_points()  # start fresh from the new shape's exhaust / center
	visual.ship = mode == MODE_SHIP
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
	else:
		velocity.y += GRAVITY * gravity_dir * delta
	# A fresh tap while touching an orb uses the orb instead of a normal jump.
	# The cube can also "buffer" an orb: click in mid-air and keep holding, and the next
	# orb you touch fires straight away. Only a click made in the air counts (holding on
	# from a ground jump doesn't), and each buffer is used up by one orb.
	# (The ship holds to fly, so it always needs a fresh tap.)
	if mode == MODE_CUBE:
		_buffer_armed = (_buffer_armed or (tapped and not is_on_floor())) and holding and not is_on_floor()
	else:
		_buffer_armed = false
	var used_orb := (tapped or _buffer_armed) and _use_orb()
	if used_orb:
		_buffer_armed = false
	if mode == MODE_CUBE and not used_orb and is_on_floor() and holding:
		velocity.y = JUMP_VELOCITY * gravity_dir

	move_and_slide()

	if mode == MODE_SHIP:
		# The ship lane's roof and floor: slide along them like a block.
		if position.y < lane_top + HALF:
			position.y = lane_top + HALF
			velocity.y = maxf(velocity.y, 0.0)
		elif position.y > lane_bottom - HALF:
			position.y = lane_bottom - HALF
			velocity.y = minf(velocity.y, 0.0)
	if position.y < SKY_LIMIT:
		die()
		return

	if mode == MODE_SHIP:
		# Nose follows the direction of travel.
		var tilt := atan2(velocity.y, SPEED) * 0.8
		visual.rotation = lerp_angle(visual.rotation, tilt, 0.35)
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
	_update_trail()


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
		orb.use()
		if orb.kind == ORB_YELLOW:
			if mode == MODE_SHIP:
				velocity.y = -SHIP_ORB_BOOST * gravity_dir
			else:
				velocity.y = JUMP_VELOCITY * gravity_dir
		else:
			set_gravity(-gravity_dir)
			velocity.y = (SHIP_BLUE_PUSH if mode == MODE_SHIP else BLUE_ORB_PUSH) * gravity_dir
		return true
	return false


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
		var up := position.y + HALF - r.position.y  # how far up to clear its top
		var down := r.end.y - (position.y - HALF)  # how far down to clear its bottom
		if up <= CORNER_FORGIVENESS:
			shifts.append(-(up + PUSH_CLEARANCE))
		if down <= CORNER_FORGIVENESS:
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
