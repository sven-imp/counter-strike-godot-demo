extends RigidBody3D
## Havok-style physics prop (Jolt RigidBody3D): barrel / crate / filing cabinet.
## Surface-specific impact sounds scaled by collision strength, bullet impulses, breakable crates.

const Util = preload("res://scripts/util.gd")

var kind: String = "barrel"
var health: float = 9999.0
var half_height: float = 0.44

var _last_vel: Vector3 = Vector3.ZERO
var _cool: float = 0.0
var _spawn_xf: Transform3D
var _spawn_set: bool = false


func setup(k: String) -> void:
	kind = k
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	var pm := PhysicsMaterial.new()
	var shp: Shape3D
	var model_path := ""
	match kind:
		"barrel":
			mass = 28.0
			pm.friction = 0.7
			pm.bounce = 0.08
			var c := CylinderShape3D.new()
			c.radius = 0.29
			c.height = 0.88
			shp = c
			model_path = "res://assets/models/barrel.glb"
			half_height = 0.44
			set_meta("surf", "metal")
			linear_damp = 0.15
			angular_damp = 0.5
		"crate":
			mass = 18.0
			pm.friction = 0.8
			pm.bounce = 0.05
			var b := BoxShape3D.new()
			b.size = Vector3(0.8, 0.8, 0.8)
			shp = b
			model_path = "res://assets/models/crate.glb"
			half_height = 0.4
			health = 70.0
			set_meta("surf", "wood")
			linear_damp = 0.2
			angular_damp = 0.6
		_:
			mass = 45.0
			pm.friction = 0.6
			pm.bounce = 0.04
			var b2 := BoxShape3D.new()
			b2.size = Vector3(0.46, 1.30, 0.62)
			shp = b2
			model_path = "res://assets/models/cabinet.glb"
			half_height = 0.65
			set_meta("surf", "metal")
			linear_damp = 0.2
			angular_damp = 0.7
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	cs.shape = shp
	add_child(cs)
	add_child(Util.load_model(model_path))
	add_to_group("props")
	body_entered.connect(_on_hit)


func _physics_process(dt: float) -> void:
	if not _spawn_set:
		_spawn_set = true
		_spawn_xf = global_transform
	_cool = maxf(0.0, _cool - dt)
	_last_vel = linear_velocity
	if global_position.y < -30.0:        # fell out of the world
		linear_velocity = Vector3.ZERO
		global_position = _spawn_xf.origin + Vector3.UP * 2.0


func _on_hit(_body: Node) -> void:
	if _cool > 0.0:
		return
	var dv := (_last_vel - linear_velocity).length()
	if dv < 1.2:
		return
	_cool = 0.12
	var vol := clampf(-18.0 + dv * 2.2, -18.0, 2.0)
	var snd := "crate_hit" if kind == "crate" else "barrel_hit"
	Util.play3d(snd, global_position, vol, randf_range(0.9, 1.1) * (1.1 if kind == "cabinet" else 1.0), 9.0)


func take_hit(dmg: float, pos: Vector3, dir: Vector3) -> void:
	if kind != "crate":
		return
	health -= dmg
	if health <= 0.0:
		break_apart(dir * 4.0)


func take_damage(dmg: float, pos: Vector3, dir: Vector3) -> void:
	take_hit(dmg, pos, dir)


func break_apart(kick: Vector3) -> void:
	Util.play3d("wood_break", global_position, 0.0, randf_range(0.9, 1.1), 14.0)
	var wood := Util.mat(Color(0.50, 0.34, 0.18), 0.75)
	for i in 9:
		var chunk := RigidBody3D.new()
		chunk.collision_layer = 2
		chunk.collision_mask = 1
		chunk.mass = 1.2
		var sz := Vector3(randf_range(0.08, 0.5), randf_range(0.04, 0.09), randf_range(0.06, 0.16))
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		chunk.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		bm.material = wood
		mi.mesh = bm
		chunk.add_child(mi)
		Util.world.add_child(chunk)
		chunk.global_position = global_position + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		chunk.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		chunk.linear_velocity = kick + Vector3(randf_range(-2, 2), randf_range(1, 4), randf_range(-2, 2))
		chunk.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
		var tw := chunk.create_tween()
		tw.tween_interval(5.0 + randf() * 2.0)
		tw.tween_property(mi, "scale", Vector3.ZERO, 0.6)
		tw.tween_callback(chunk.queue_free)
	Util.burst(global_position, Vector3.UP, Color(0.6, 0.5, 0.38, 0.7), 14, 2.5, 0.9, 0.06, -1.0, 180.0, false)
	queue_free()
