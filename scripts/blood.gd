extends RefCounted
## Blood: entry puff + exit spray, droplets, splatters on whatever is behind / below the victim (decals stick to
## physics bodies), and a slowly spreading pool under corpses. Toggle with the `blood` convar.

const Util = preload("res://scripts/util.gd")
const FX = preload("res://scripts/fx.gd")

static var _splats: Array = []
static var _pool: Texture2D
static var _drop_mesh: SphereMesh
static var _drop_mat: StandardMaterial3D
static var _mist_ramp: Gradient


static func _splat_tex(i: int) -> Texture2D:
	while _splats.size() <= i:
		var n := 64
		var rng := RandomNumberGenerator.new()
		rng.seed = 9000 + _splats.size() * 77
		var blobs: Array = []
		var count := 7 + rng.randi() % 4
		for k in count:
			var a := rng.randf() * TAU
			var r := (rng.randf() ** 1.4) * 0.62
			blobs.append([Vector2(cos(a), sin(a)) * r, rng.randf_range(0.05, 0.16) * (1.0 - r * 0.6)])
		blobs.append([Vector2.ZERO, 0.2])
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2((float(x) + 0.5) / n, (float(y) + 0.5) / n) * 2.0 - Vector2.ONE
				var f := 0.0
				for b in blobs:
					var dd := p.distance_to(b[0] as Vector2)
					f += clampf(1.0 - dd / float(b[1]), 0.0, 1.0)
				var a2 := clampf((f - 0.15) * 5.0, 0.0, 1.0)
				img.set_pixel(x, y, Color(0.32, 0.015, 0.015, a2 * 0.92))
		_splats.append(ImageTexture.create_from_image(img))
	return _splats[i]


static func _pool_tex() -> Texture2D:
	if _pool == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2((float(x) + 0.5) / n, (float(y) + 0.5) / n) * 2.0 - Vector2.ONE
				var ang := atan2(p.y, p.x)
				var r := p.length() * (1.0 + 0.16 * sin(ang * 5.0) + 0.10 * sin(ang * 9.0 + 1.0))
				var a := clampf((0.92 - r) * 6.0, 0.0, 1.0)
				img.set_pixel(x, y, Color(0.24, 0.01, 0.01, a * 0.88))
		_pool = ImageTexture.create_from_image(img)
	return _pool


static func _droplets(pos: Vector3, dir: Vector3, amount: int, speed: float, spread: float) -> void:
	if _drop_mesh == null:
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = 0.014
		_drop_mesh.height = 0.028
		_drop_mesh.radial_segments = 5
		_drop_mesh.rings = 3
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.albedo_color = Color(0.38, 0.01, 0.01)
		_drop_mat.roughness = 0.2
		_drop_mesh.material = _drop_mat
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.9
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	p.mesh = _drop_mesh
	p.fixed_fps = 30
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Util.world.add_child(p)
	p.global_position = pos
	p.emitting = true
	Util.world.get_tree().create_timer(1.4).timeout.connect(p.queue_free)


static func _mist(pos: Vector3, dir: Vector3, amount: int, size: float, speed: float) -> void:
	if _mist_ramp == null:
		_mist_ramp = FX.ramp([Color(0.5, 0.02, 0.02, 0.0), Color(0.45, 0.02, 0.02, 0.55), Color(0.3, 0.01, 0.01, 0.0)], [0.0, 0.2, 1.0])
	var m := FX.sprites(FX.puff_tex(), false, amount, 0.55, size, _mist_ramp, speed * 0.4, speed, dir, 35.0,
		Vector3(0, -2.5, 0), FX.curve([Vector2(0, 0.3), Vector2(1, 1.3)]))
	m.one_shot = true
	m.explosiveness = 1.0
	Util.world.add_child(m)
	m.global_position = pos
	m.emitting = true
	Util.world.get_tree().create_timer(1.1).timeout.connect(m.queue_free)


static func _stick(pos: Vector3, n: Vector3, size: float, collider: Object, life: float = 28.0) -> void:
	var parent: Node3D = collider as Node3D if collider is RigidBody3D else null
	Util.decal(pos, n, size, _splat_tex(randi() % 3), life, true, parent, "blood")


## A bullet hit a body: mist, droplets, and splatters behind (exit) and below the victim.
static func hit(pos: Vector3, dir: Vector3, dmg: float, headshot: bool, victim: Object = null) -> void:
	if Util.world == null or not bool(Util.cv["blood"]):
		return
	var k := clampf(dmg / 40.0, 0.5, 2.4) * (1.5 if headshot else 1.0)
	_mist(pos, -dir, int(4.0 * k) + 2, 0.22 * k, 1.6)                        # small puff back toward the shooter
	_mist(pos, dir, int(6.0 * k) + 3, 0.30 * k, 2.6)                         # larger exit spray
	_droplets(pos, dir, int(10.0 * k) + 4, 4.5 + 2.0 * k, 38.0)
	var space: PhysicsDirectSpaceState3D = Util.world.get_world_3d().direct_space_state
	# exit splatter on the wall / prop behind
	var q := PhysicsRayQueryParameters3D.create(pos + dir * 0.3, pos + dir * (2.6 + k), 1 | 2)
	var h := space.intersect_ray(q)
	if not h.is_empty():
		_stick(h["position"], h["normal"], randf_range(0.35, 0.7) * k, h["collider"])
	# drops on the floor below
	var q2 := PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * 3.0, 1 | 2)
	var h2 := space.intersect_ray(q2)
	if not h2.is_empty():
		for i in int(1.0 + k):
			var off := Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35)) + Vector3(dir.x, 0, dir.z).normalized() * 0.3
			_stick(h2["position"] + off, h2["normal"], randf_range(0.18, 0.4) * k, h2["collider"])
	# a splat on the victim's own surroundings: stains the corpse/prop if it was hit hard
	if headshot and victim is Node3D and victim is RigidBody3D:
		_stick(pos, -dir, 0.25, victim, 20.0)


## Slowly growing pool under a corpse.
static func pool(pos: Vector3, big: bool = false) -> void:
	if Util.world == null or not bool(Util.cv["blood"]):
		return
	var space: PhysicsDirectSpaceState3D = Util.world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 2.5, 1)
	var h := space.intersect_ray(q)
	if h.is_empty() or Vector3(h["normal"]).y < 0.6:
		return
	var tree := Util.world.get_tree()
	await tree.create_timer(0.5).timeout
	if Util.world == null:
		return
	var mi := Util.decal(h["position"], h["normal"], 0.2, _pool_tex(), 40.0, true, null, "blood")
	if mi == null:
		return
	var target := (1.5 if big else 1.15) * randf_range(0.85, 1.15)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(target / 0.2, target / 0.2, 1.0), 7.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
