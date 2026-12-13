extends StaticBody3D
## Shatterable window pane. Bullets / grenades / the player's body can't pass until it breaks.

const Util = preload("res://scripts/util.gd")

var size: Vector3 = Vector3(2.0, 1.4, 0.04)
var broken: bool = false
static var _glass_mat: StandardMaterial3D


func setup(s: Vector3) -> void:
	size = s
	collision_layer = 1
	collision_mask = 0
	set_meta("surf", "glass")
	add_to_group("glass")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat()
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func _mat() -> StandardMaterial3D:
	if _glass_mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.65, 0.85, 0.95, 0.22)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.04
		m.metallic = 0.0
		m.metallic_specular = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass_mat = m
	return _glass_mat


func take_hit(_dmg: float, pos: Vector3, _dir: Vector3) -> void:
	shatter(pos)


func shatter(pos: Vector3) -> void:
	if broken:
		return
	broken = true
	Util.play3d("glass_break", global_position, 2.0, randf_range(0.95, 1.05), 16.0)
	var cols := 6
	var rows := 5
	var xf := global_transform
	for ix in cols:
		for iy in rows:
			var local := Vector3((ix + 0.5) / cols * size.x - size.x * 0.5, (iy + 0.5) / rows * size.y - size.y * 0.5, 0.0)
			var shard := RigidBody3D.new()
			shard.collision_layer = 2
			shard.collision_mask = 1
			shard.mass = 0.3
			var sz := Vector3(size.x / cols * randf_range(0.7, 1.0), size.y / rows * randf_range(0.7, 1.0), 0.02)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = sz
			cs.shape = bs
			shard.add_child(cs)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = sz
			bm.material = _mat()
			mi.mesh = bm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shard.add_child(mi)
			Util.world.add_child(shard)
			shard.global_position = xf * local
			shard.global_basis = xf.basis
			var away := (shard.global_position - pos)
			away = away.normalized() if away.length() > 0.01 else xf.basis.z
			shard.linear_velocity = away * randf_range(0.5, 2.0) + xf.basis.z * randf_range(-1.0, 1.0) + Vector3.UP * randf_range(0.0, 1.0)
			shard.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
			var tw := shard.create_tween()
			tw.tween_interval(3.0 + randf() * 2.0)
			tw.tween_property(mi, "scale", Vector3.ZERO, 0.5)
			tw.tween_callback(shard.queue_free)
	queue_free()
