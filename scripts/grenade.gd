extends RigidBody3D
## Thrown HE / smoke grenade (Jolt rigid body that bounces off props and walls).

const Util = preload("res://scripts/util.gd")
const Smoke = preload("res://scripts/smoke.gd")
const FX = preload("res://scripts/fx.gd")
const Fire = preload("res://scripts/fire.gd")

var kind: String = "he"
var _age: float = 0.0
var _cool: float = 0.0
var _done: bool = false
var _splashed: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2
	mass = 0.4
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp = 0.1
	angular_damp = 0.8
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.38
	pm.friction = 0.7
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.055
	cs.shape = sh
	add_child(cs)
	add_child(Util.load_model("res://assets/models/grenade_%s.glb" % kind))
	body_entered.connect(_on_hit)


func launch(pos: Vector3, v: Vector3) -> void:
	global_position = pos
	linear_velocity = v
	angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))


func _on_hit(_b: Node) -> void:
	if kind == "molotov" and not _done and _age > 0.08:
		_shatter()
		return
	if _cool > 0.0 or linear_velocity.length() < 1.0:
		return
	_cool = 0.1
	Util.play3d("nade_bounce", global_position, -4.0, randf_range(0.95, 1.05), 8.0)


func _physics_process(dt: float) -> void:
	if _done:
		return
	_age += dt
	_cool = maxf(0.0, _cool - dt)
	if not _splashed:
		for w in get_tree().get_nodes_in_group("water"):
			if w.contains_xz(global_position) and global_position.y < w.surface_y:
				_splashed = true
				w.splash(global_position, 0.8)
				linear_velocity *= 0.4
	if kind == "he":
		if _age >= 1.6:
			_explode()
	elif kind == "molotov":
		if _age >= 2.6:
			_shatter()
	else:
		var still := linear_velocity.length() < 0.5
		if (_age > 1.1 and still) or _age > 2.4:
			_pop_smoke()


func _shatter() -> void:
	_done = true
	var pos := global_position
	Util.play3d("molotov_break", pos, 2.0, 1.0, 25.0)
	var f := Fire.new()
	Util.world.add_child(f)
	f.start(pos)
	for w in get_tree().get_nodes_in_group("water"):
		if w.contains_xz(pos) and pos.y < w.surface_y + 0.3:
			w.splash(pos, 1.0)
	queue_free()


func _pop_smoke() -> void:
	_done = true
	var pos := global_position
	for f in get_tree().get_nodes_in_group("fire"):
		f.extinguish_sphere(pos, 4.2)           # smoke puts fires out (CS2 behaviour)
	Util.play3d("smoke_pop", pos, 2.0, 1.0, 20.0)
	Util.burst(pos + Vector3.UP * 0.2, Vector3.UP, Color(0.75, 0.77, 0.8, 0.6), 18, 3.0, 1.2, 0.25, 0.2, 180.0, false)
	var s := Smoke.new()
	Util.world.add_child(s)
	s.start(pos)
	queue_free()


func _explode() -> void:
	_done = true
	var pos := global_position
	var radius := 7.0
	Util.play3d("explosion", pos, 5.0, 1.0, 40.0)
	FX.explosion(pos, radius)

	var space := get_world_3d().direct_space_state
	var scale_push: float = float(Util.cv["phys_pushscale"])
	# props: launch everything in range (barrels, crates, cabinets, debris)
	for p in get_tree().get_nodes_in_group("props"):
		var rb: RigidBody3D = p
		var d := rb.global_position - pos
		var dist := d.length()
		if dist > radius * 1.4:
			continue
		var f := 1.0 - dist / (radius * 1.4)
		var dir := (d / maxf(dist, 0.05) + Vector3.UP * 0.5).normalized()
		rb.apply_impulse(dir * rb.mass * 15.0 * f * scale_push)
		rb.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * rb.mass * 2.0 * f * scale_push)
		if p.has_method("take_damage"):
			p.take_damage(120.0 * f, pos, dir)
	for g in get_tree().get_nodes_in_group("glass"):
		if g.global_position.distance_to(pos) < radius:
			g.shatter(pos)
	for s in get_tree().get_nodes_in_group("smoke"):
		s.clear_sphere(pos, 4.5)
	for fr in get_tree().get_nodes_in_group("fire"):
		fr.extinguish_sphere(pos, 2.5)           # blast snuffs nearby flames
	for w in get_tree().get_nodes_in_group("water"):
		if w.contains_xz(pos) and pos.y < w.surface_y + 1.5:
			w.splash(pos, 2.0)
	# damage with line-of-sight check against the world
	for b in get_tree().get_nodes_in_group("bots"):
		if not b.alive:
			continue
		var tp: Vector3 = b.global_position + Vector3.UP * 1.1
		var dist2 := tp.distance_to(pos)
		if dist2 > radius:
			continue
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, tp, 1)
		if space.intersect_ray(q).is_empty():
			b.take_damage(105.0 * (1.0 - dist2 / radius), pos, (tp - pos).normalized(), "HE Grenade")
	var pl = Util.player
	if pl != null and pl.alive:
		var tp2: Vector3 = pl.global_position + Vector3.UP * 1.0
		var dist3 := tp2.distance_to(pos)
		if dist3 < radius * 1.3:
			var f2 := 1.0 - dist3 / (radius * 1.3)
			var dir2 := (tp2 - pos).normalized()
			pl.vel += dir2 * 9.0 * f2 * scale_push + Vector3.UP * 3.0 * f2
			pl.shake = maxf(pl.shake, 1.6 * f2)
			if Util.hud != null and dist3 < radius * 0.8:
				Util.hud.flash(1.0 * f2 + 0.2)
			var q2 := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, tp2, 1)
			if dist3 < radius and space.intersect_ray(q2).is_empty():
				pl.take_damage(70.0 * (1.0 - dist3 / radius), pos)
	queue_free()
