extends CharacterBody3D
## First-person controller with Source-engine movement (Quake lineage):
##   ground friction + accelerate, air-accelerate with the 30 u/s wish cap (air-strafing / bhop),
##   clip-velocity slide moves against plane normals (surfing), step-up, crouch + crouch-jump, ladders,
##   wading. Uses move_and_collide() manually instead of move_and_slide().
## All maths is done in Source units/seconds (U converts to metres) so the convars read like CS:S.

const Util = preload("res://scripts/util.gd")
const Weapon = preload("res://scripts/weapon.gd")
const U := Util.U

const STAND_H := 1.83            # 72 u hull
const EYE_STAND := 1.626         # 64 u
const EYE_DUCK := 1.17           # 46 u
const DUCK_H := STAND_H - (EYE_STAND - EYE_DUCK)
const RADIUS := 0.4064           # 16 u
const STEP_H := 0.457            # 18 u
const WALKABLE_Y := 0.7          # slopes steeper than ~45.6 deg are NOT ground (-> surfable)

signal died

var vel: Vector3 = Vector3.ZERO          # metres / second
var on_ground: bool = false
var ground_normal: Vector3 = Vector3.UP
var ducked: bool = false
var alive: bool = true
var health: float = 100.0
var yaw: float = 0.0                     # degrees
var pitch: float = 0.0
var punch: Vector2 = Vector2.ZERO        # view punch, degrees (x = pitch, y = yaw)
var punch_target: Vector2 = Vector2.ZERO # spray-pattern punch the view follows while firing
var look_delta: Vector2 = Vector2.ZERO   # consumed by weapon sway
var land_dip: float = 0.0                # consumed by weapon
var ladder_count: int = 0
var water_depth: float = 0.0
var shake: float = 0.0

var head: Node3D
var cam: Camera3D
var shape: CollisionShape3D
var capsule: CapsuleShape3D
var weapon

var _eye_y: float = EYE_STAND
var _jump_buffer: float = 0.0
var _step_dist: float = 0.0
var _ripple_t: float = 0.0
var _was_in_water: bool = false
var _prev_vy: float = 0.0
var _spawn_xf: Transform3D = Transform3D.IDENTITY
var _hurt_t: float = 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2
	floor_stop_on_slope = false
	capsule = CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = STAND_H
	shape = CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = STAND_H * 0.5
	add_child(shape)

	head = Node3D.new()
	head.position.y = EYE_STAND
	add_child(head)
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.near = 0.03
	cam.far = 400.0
	cam.cull_mask = 1 | 4 | 8 | 16        # everything except layer 2 (viewmodel only)
	head.add_child(cam)

	weapon = Weapon.new()
	weapon.name = "Weapon"
	add_child(weapon)
	weapon.setup(self, cam)
	Util.weapon = weapon
	_spawn_xf = global_transform


func set_spawn(xf: Transform3D) -> void:
	_spawn_xf = xf
	respawn()


func respawn() -> void:
	global_transform = Transform3D(Basis.IDENTITY, _spawn_xf.origin)
	yaw = rad_to_deg(_spawn_xf.basis.get_euler().y)
	pitch = 0.0
	punch = Vector2.ZERO
	punch_target = Vector2.ZERO
	vel = Vector3.ZERO
	health = 100.0
	alive = true
	ducked = false
	_set_hull(STAND_H)
	_eye_y = EYE_STAND
	rotation.y = deg_to_rad(yaw)
	head.rotation = Vector3.ZERO
	cam.rotation = Vector3.ZERO
	weapon.on_respawn()


func _unhandled_input(event: InputEvent) -> void:
	if Util.paused or not alive:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var s: float = float(Util.cv["sensitivity"])
		if weapon != null and weapon.scope_level > 0:
			s *= weapon.scope_fov() / float(Util.cv["fov"])
		yaw -= mm.relative.x * s
		pitch = clampf(pitch - mm.relative.y * s, -89.0, 89.0)
		look_delta += Vector2(mm.relative.x, mm.relative.y) * s
		rotation.y = deg_to_rad(yaw)
	if event.is_action_pressed("jump"):
		_jump_buffer = 0.12
	if event.is_action_pressed("toggle_bhop"):
		Util.cv["autobhop"] = not bool(Util.cv["autobhop"])
		if Util.hud != null:
			Util.hud.say("autobhop " + ("ON" if Util.cv["autobhop"] else "OFF"))


func _process(dt: float) -> void:
	var base_fov: float = float(Util.cv["fov"])
	cam.fov = base_fov
	if weapon != null and weapon.scope_level > 0:
		cam.fov = weapon.scope_fov()
	# view punch spring back + camera shake
	punch = punch.lerp(punch_target, 1.0 - exp(-14.0 * dt))
	punch_target = punch_target.lerp(Vector2.ZERO, 1.0 - exp(-1.2 * dt)) if weapon != null and weapon.shot_i == 0 else punch_target
	shake = maxf(0.0, shake - dt * 2.5)
	var sh := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake
	head.rotation.x = deg_to_rad(pitch + punch.x + sh.x)
	head.rotation.y = deg_to_rad(punch.y + sh.y)
	if not alive:
		_eye_y = lerpf(_eye_y, 0.35, 1.0 - exp(-4.0 * dt))
		cam.rotation.z = lerpf(cam.rotation.z, deg_to_rad(40.0), 1.0 - exp(-3.0 * dt))
	else:
		cam.rotation.z = lerpf(cam.rotation.z, 0.0, 1.0 - exp(-12.0 * dt))
		var target := EYE_DUCK if ducked else EYE_STAND
		_eye_y = lerpf(_eye_y, target, 1.0 - exp(-16.0 * dt))
	head.position.y = _eye_y


# ------------------------------------------------------------------ movement
func _physics_process(dt: float) -> void:
	if Util.paused or not alive:
		return
	_jump_buffer = maxf(0.0, _jump_buffer - dt)

	_update_water(dt)
	_update_duck()
	_check_ground()

	var fwd := Input.get_axis("move_back", "move_forward")
	var side := Input.get_axis("move_left", "move_right")
	var yaw_basis := Basis(Vector3.UP, deg_to_rad(yaw))
	var f := -yaw_basis.z
	var r := yaw_basis.x

	var maxspeed: float = _max_speed()
	var wishvel: Vector3 = (f * fwd + r * side) * maxspeed
	wishvel.y = 0.0
	var wishspeed: float = wishvel.length()
	var wishdir: Vector3 = wishvel / wishspeed if wishspeed > 0.001 else Vector3.ZERO
	if wishspeed > maxspeed:
		wishspeed = maxspeed

	var was_ground := on_ground
	var accel_g: float = float(Util.cv["sv_accelerate"])
	var accel_a: float = float(Util.cv["sv_airaccelerate"])
	var grav: float = float(Util.cv["sv_gravity"]) * U

	if ladder_count > 0:
		_ladder_move(fwd, dt)
	else:
		# jump (buffered; autobhop = hold space)
		var want_jump: bool = _jump_buffer > 0.0 or (bool(Util.cv["autobhop"]) and Input.is_action_pressed("jump"))
		if on_ground and want_jump:
			vel.y = float(Util.cv["sv_jumpspeed"]) * U
			on_ground = false
			_jump_buffer = 0.0
			Util.play2d("jump", -10.0, randf_range(0.95, 1.05))
		# half-step gravity (Source: StartGravity / FinishGravity)
		if not on_ground:
			vel.y -= grav * 0.5 * dt
		if on_ground:
			_friction(dt)
			_accelerate(wishdir, wishspeed, accel_g, dt)
			# keep velocity on the ground plane
			var d := vel.dot(ground_normal)
			if d < 0.0:
				vel -= ground_normal * d
		else:
			_air_accelerate(wishdir, wishspeed, accel_a, dt)

	var pre_vy := vel.y
	_slide_move(dt, was_ground)

	if ladder_count == 0 and not on_ground:
		vel.y -= grav * 0.5 * dt

	# stick to ground / steps going down (re-evaluate ground AFTER the move, otherwise on_ground is stale)
	if was_ground and ladder_count == 0:
		_check_ground()
	if was_ground and not on_ground and vel.y <= 1.0 and ladder_count == 0:
		var probe := move_and_collide(Vector3.DOWN * STEP_H, true)
		if probe != null and probe.get_normal().y >= WALKABLE_Y:
			move_and_collide(Vector3.DOWN * STEP_H)
			on_ground = true
			ground_normal = probe.get_normal()
			vel.y = minf(vel.y, 0.0)
	_post_move(dt, was_ground, pre_vy)


func _max_speed() -> float:
	var s: float = weapon.max_speed_u() if weapon != null else float(Util.cv["sv_maxspeed"])
	s = minf(s, float(Util.cv["sv_maxspeed"]))
	if ducked:
		s *= 0.34
	elif Input.is_action_pressed("walk"):
		s *= 0.52
	if water_depth > 0.3:
		s *= 0.72
	return s * U


func _friction(dt: float) -> void:
	var h := Vector3(vel.x, 0.0, vel.z)
	var speed := h.length()
	if speed < 0.05:
		vel.x = 0.0
		vel.z = 0.0
		return
	var stop := float(Util.cv["sv_stopspeed"]) * U
	var control := maxf(speed, stop)
	var drop := control * float(Util.cv["sv_friction"]) * dt
	var ns := maxf(speed - drop, 0.0)
	var k := ns / speed
	vel.x *= k
	vel.z *= k


func _accelerate(wishdir: Vector3, wishspeed: float, accel: float, dt: float) -> void:
	if wishspeed <= 0.0:
		return
	var current := vel.dot(wishdir)
	var addspeed := wishspeed - current
	if addspeed <= 0.0:
		return
	var accelspeed := minf(accel * dt * wishspeed, addspeed)
	vel += wishdir * accelspeed


func _air_accelerate(wishdir: Vector3, wishspeed: float, accel: float, dt: float) -> void:
	if wishspeed <= 0.0:
		return
	var wishspd := minf(wishspeed, 30.0 * U)           # <- the famous 30 u/s cap that makes strafe-jumping work
	var current := vel.dot(wishdir)
	var addspeed := wishspd - current
	if addspeed <= 0.0:
		return
	var accelspeed := minf(accel * wishspeed * dt, addspeed)   # uses the UNCAPPED wishspeed, like Source
	vel += wishdir * accelspeed


func _ladder_move(fwd: float, dt: float) -> void:
	on_ground = false
	var climb := 200.0 * U
	vel.x = lerpf(vel.x, 0.0, 1.0 - exp(-12.0 * dt))
	vel.z = lerpf(vel.z, 0.0, 1.0 - exp(-12.0 * dt))
	vel.y = fwd * climb
	_step_dist += absf(vel.y) * dt
	if _step_dist > 0.9:
		_step_dist = 0.0
		Util.play2d("ladder", -8.0)
	if _jump_buffer > 0.0:         # jump off the ladder backwards
		_jump_buffer = 0.0
		var back := Basis(Vector3.UP, deg_to_rad(yaw)).z
		vel = back * 4.0 + Vector3.UP * 3.0


## Source-style TryPlayerMove: up to 4 bumps, clipping velocity against every plane hit.
func _slide_move(dt: float, was_ground: bool) -> void:
	var remaining := vel * dt
	var first_n := Vector3.ZERO
	for bump in 4:
		if remaining.length() < 0.00005:
			break
		var col := move_and_collide(remaining)
		if col == null:
			remaining = Vector3.ZERO
			break
		var n := col.get_normal()
		var collider := col.get_collider()
		if collider is RigidBody3D:
			_push_body(collider as RigidBody3D, col, n)
		remaining = col.get_remainder()
		# step up small ledges / stairs
		if (was_ground or on_ground) and n.y < WALKABLE_Y and n.y > -0.25 and not (collider is RigidBody3D and (collider as RigidBody3D).mass > 120.0):
			if _try_step(remaining):
				remaining = Vector3.ZERO
				break
		if bump == 0:
			first_n = n
			vel -= n * minf(vel.dot(n), 0.0)             # ClipVelocity, overbounce 1.0
			remaining -= n * minf(remaining.dot(n), 0.0)
		else:
			if n.dot(first_n) < 0.99:
				# two planes: slide along the crease
				var crease := first_n.cross(n)
				if crease.length() > 0.0001:
					var dir := crease.normalized()
					vel = dir * vel.dot(dir)
					remaining = dir * remaining.dot(dir)
				else:
					vel = Vector3.ZERO
					remaining = Vector3.ZERO
			else:
				vel -= n * minf(vel.dot(n), 0.0)
				remaining -= n * minf(remaining.dot(n), 0.0)


func _try_step(motion: Vector3) -> bool:
	var h := Vector3(motion.x, 0.0, motion.z)
	if h.length() < 0.002:
		return false
	var start := global_transform
	var up_col := move_and_collide(Vector3.UP * STEP_H)
	var up_amt := STEP_H
	if up_col != null:
		up_amt = up_col.get_travel().length()
	if up_amt < 0.02:
		global_transform = start
		return false
	move_and_collide(h)
	var moved := global_transform.origin - start.origin
	moved.y = 0.0
	if moved.length() < h.length() * 0.25:
		global_transform = start
		return false
	var down_col := move_and_collide(Vector3.DOWN * (up_amt + 0.02))
	if down_col != null and down_col.get_normal().y >= WALKABLE_Y and global_transform.origin.y > start.origin.y + 0.01:
		on_ground = true
		ground_normal = down_col.get_normal()
		return true
	global_transform = start
	return false


func _push_body(rb: RigidBody3D, col: KinematicCollision3D, n: Vector3) -> void:
	var push_dir := -n
	push_dir.y = 0.0
	if push_dir.length() < 0.01:
		return
	push_dir = push_dir.normalized()
	var speed_along := maxf(vel.dot(push_dir), 0.0)
	rb.apply_impulse(push_dir * (speed_along * 11.0 + 1.0) * float(Util.cv["phys_pushscale"]), col.get_position() - rb.global_position)


func _check_ground() -> void:
	ground_normal = Vector3.UP
	if vel.y > 140.0 * U or ladder_count > 0:       # launching up a ramp / jumping: not grounded
		on_ground = false
		return
	var col := KinematicCollision3D.new()
	on_ground = false
	if test_move(global_transform, Vector3.DOWN * 0.07, col, 0.001, true, 6):
		for i in col.get_collision_count():
			var n := col.get_normal(i)
			if n.y >= WALKABLE_Y:
				on_ground = true
				ground_normal = n
				break


func _post_move(dt: float, was_ground: bool, pre_vy: float) -> void:
	_check_ground()
	if on_ground and not was_ground:
		var fall_u := -pre_vy / U
		if fall_u > 200.0:
			Util.play2d("land", clampf((fall_u - 700.0) / 150.0, -9.0, 0.0), randf_range(0.95, 1.05))
			land_dip = clampf(fall_u / 900.0, 0.2, 1.0)
		if fall_u > 580.0 and water_depth < 0.5:    # Source fall damage
			take_damage((fall_u - 580.0) * 100.0 / (1024.0 - 580.0), global_position)
		vel.y = 0.0
	_prev_vy = vel.y
	# footsteps
	var hs := Vector2(vel.x, vel.z).length()
	if on_ground and hs > 135.0 * U and not ducked and not Input.is_action_pressed("walk") and ladder_count == 0:
		_step_dist += hs * dt
		if _step_dist > 2.05:
			_step_dist = 0.0
			Util.play2d("wade" if water_depth > 0.15 else "step", -9.0, randf_range(0.9, 1.1))
	# void safety
	if global_position.y < -40.0:
		take_damage(1000.0, global_position)


# ------------------------------------------------------------------ crouch
func _set_hull(h: float) -> void:
	capsule.height = h
	shape.position.y = h * 0.5


func _update_duck() -> void:
	var want := Input.is_action_pressed("crouch")
	var diff := STAND_H - DUCK_H
	if want and not ducked:
		ducked = true
		_set_hull(DUCK_H)
		if not on_ground:                       # crouch-jump: feet are pulled up, head stays
			global_position.y += diff
			_eye_y -= diff
	elif not want and ducked:
		if on_ground:
			_set_hull(STAND_H)
			if test_move(global_transform, Vector3.UP * 0.02, null, 0.001, true):
				_set_hull(DUCK_H)               # no headroom
			else:
				ducked = false
		else:
			if not test_move(global_transform, Vector3.DOWN * diff):
				global_position.y -= diff
				_eye_y += diff
				_set_hull(STAND_H)
				ducked = false


# ------------------------------------------------------------------ water / ladder hooks
func _update_water(dt: float) -> void:
	var depth := 0.0
	var pool: Node = null
	for w in get_tree().get_nodes_in_group("water"):
		if w.contains_xz(global_position):
			depth = maxf(depth, w.surface_y - global_position.y)
			pool = w
	water_depth = depth
	var in_water := depth > 0.1
	if in_water and not _was_in_water and pool != null:
		pool.splash(global_position, clampf(absf(vel.y) / 6.0 + 0.5, 0.5, 2.0))
	_was_in_water = in_water
	if in_water and pool != null:
		_ripple_t -= dt
		var hs := Vector2(vel.x, vel.z).length()
		if hs > 0.8 and _ripple_t <= 0.0:
			_ripple_t = 0.16
			pool.add_ripple(global_position, clampf(hs / 5.0, 0.3, 1.0))


func enter_ladder(body: Node) -> void:
	if body == self:
		ladder_count += 1


func exit_ladder(body: Node) -> void:
	if body == self:
		ladder_count = maxi(0, ladder_count - 1)


# ------------------------------------------------------------------ health
func take_damage(amount: float, from_pos: Vector3) -> void:
	if not alive:
		return
	health -= amount
	_hurt_t = 0.3
	if Util.hud != null:
		Util.hud.hurt(from_pos)
	if health <= 0.0:
		health = 0.0
		alive = false
		Util.stats["deaths"] += 1
		Util.hud.big_message("YOU DIED  -  press F4 to respawn")
		Util.play2d("impact_flesh", 0.0, 0.8)
		died.emit()


func punch_view(p: Vector2) -> void:
	punch += p
