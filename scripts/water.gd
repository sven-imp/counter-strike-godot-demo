extends Node3D
## Interactive water pool: shader ripples (players, props, bullets, grenades), splashes, prop buoyancy.

const Util = preload("res://scripts/util.gd")

var rect: Rect2 = Rect2()          # x / z extent
var surface_y: float = -0.3
var floor_y: float = -1.2

var _mat: ShaderMaterial
var _area: Area3D
var _ripples: PackedVector4Array = PackedVector4Array()
var _rip_i: int = 0
var _t: float = 0.0


func setup(r: Rect2, sy: float, fy: float) -> void:
	rect = r
	surface_y = sy
	floor_y = fy
	add_to_group("water")
	var pm := PlaneMesh.new()
	pm.size = r.size
	pm.subdivide_width = 96
	pm.subdivide_depth = 128
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(r.get_center().x, sy, r.get_center().y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/water.gdshader")
	mi.material_override = _mat
	add_child(mi)
	_ripples.resize(16)
	for i in 16:
		_ripples[i] = Vector4(0.0, 0.0, -100.0, 0.0)
	_mat.set_shader_parameter("ripples", _ripples)

	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(r.size.x, sy - fy + 0.6, r.size.y)
	cs.shape = bs
	_area.add_child(cs)
	_area.position = Vector3(r.get_center().x, (sy + fy) * 0.5 + 0.3, r.get_center().y)
	add_child(_area)
	_area.body_entered.connect(_on_body_entered)


func contains_xz(p: Vector3) -> bool:
	return rect.has_point(Vector2(p.x, p.z))


func add_ripple(pos: Vector3, amp: float) -> void:
	_ripples[_rip_i] = Vector4(pos.x, pos.z, _t, amp)
	_rip_i = (_rip_i + 1) % 16


func splash(pos: Vector3, size: float = 1.0) -> void:
	add_ripple(pos, size)
	var sp := Vector3(pos.x, surface_y, pos.z)
	Util.play3d("splash", sp, -3.0 + size * 2.0, randf_range(0.9, 1.15), 10.0)
	Util.burst(sp, Vector3.UP, Color(0.85, 0.95, 1.0, 0.85), int(14.0 * size) + 4, 3.5 * size, 0.75, 0.03, -9.8, 35.0)


func bullet_segment(a: Vector3, b: Vector3) -> void:
	if (a.y - surface_y) * (b.y - surface_y) >= 0.0:
		return
	var t := (surface_y - a.y) / (b.y - a.y)
	var p := a.lerp(b, t)
	if contains_xz(p):
		splash(p, 0.45)


func _on_body_entered(b: Node) -> void:
	if b is RigidBody3D and b.is_in_group("props"):
		var sp := (b as RigidBody3D).linear_velocity.length()
		splash(b.global_position, clampf(sp / 5.0 + 0.4, 0.4, 1.8))


func _process(dt: float) -> void:
	_t += dt
	_mat.set_shader_parameter("time_s", _t)
	_mat.set_shader_parameter("ripples", _ripples)


func _physics_process(dt: float) -> void:
	for b in _area.get_overlapping_bodies():
		if b is RigidBody3D and b.is_in_group("props"):
			var rb := b as RigidBody3D
			var hh: float = b.half_height
			var sub := clampf((surface_y - (rb.global_position.y - hh)) / (2.0 * hh), 0.0, 1.0)
			rb.apply_central_force(Vector3.UP * rb.mass * 20.32 * 1.55 * sub)
			rb.linear_velocity *= 1.0 - minf(2.5 * dt * sub, 0.5)
			rb.angular_velocity *= 1.0 - minf(1.5 * dt * sub, 0.5)
			var rt: float = float(rb.get_meta("rip_t", 0.0)) - dt
			if rt <= 0.0 and rb.linear_velocity.length() > 0.5 and sub > 0.1 and sub < 1.0:
				rt = 0.35
				add_ripple(rb.global_position, clampf(rb.linear_velocity.length() / 4.0, 0.25, 0.8))
			rb.set_meta("rip_t", rt)
