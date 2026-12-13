extends Node3D
## Target bot: Blender-animated model (idle / walk / death), patrols waypoints, simple head / chest / legs hitboxes.

const Util = preload("res://scripts/util.gd")

const PIVOTS := ["Body", "Hips", "Spine", "Head", "LegL", "KneeL", "LegR", "KneeR"]

var model: Node3D
var anim: AnimationPlayer
var hp: float = 100.0
var alive: bool = true
var waypoints: Array = []
var bot_name: String = "Bot"
var speed: float = 2.6

var _wp: int = 0
var _pause: float = 0.0
var _spawn_pos: Vector3
var _spawn_yaw: float = 0.0
var _boxes: Array = []
var _rest: Dictionary = {}
var _cur: String = ""
var _look_t: float = 0.0


func setup(pos: Vector3, yaw_deg: float, wps: Array, nm: String) -> void:
	waypoints = wps
	bot_name = nm
	_spawn_pos = pos
	_spawn_yaw = deg_to_rad(yaw_deg)
	position = pos
	rotation.y = _spawn_yaw
	model = Util.load_model("res://assets/models/bot.glb")
	add_child(model)
	for n in PIVOTS:
		var nd := model.find_child(n, true, false) as Node3D
		if nd != null:
			_rest[nd] = nd.transform
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if aps.size() > 0:
		anim = aps[0] as AnimationPlayer
		for l in ["idle", "walk"]:
			if anim.has_animation(l):
				anim.get_animation(l).loop_mode = Animation.LOOP_LINEAR
		anim.animation_finished.connect(_on_anim_done)
	_make_hitbox("head", Vector3(0, 1.64, 0.0), Vector3(0.28, 0.30, 0.28))
	_make_hitbox("chest", Vector3(0, 1.28, 0.0), Vector3(0.50, 0.58, 0.32))
	_make_hitbox("legs", Vector3(0, 0.55, 0.0), Vector3(0.46, 1.10, 0.30))
	_play("idle" if waypoints.is_empty() else "walk")
	add_to_group("bots")


func _make_hitbox(zone: String, center: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 8
	sb.collision_mask = 0
	sb.set_meta("bot", self)
	sb.set_meta("zone", zone)
	sb.set_meta("surf", "flesh")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.position = center
	add_child(sb)
	_boxes.append(sb)


func _play(n: String) -> void:
	if anim == null or _cur == n or not anim.has_animation(n):
		return
	_cur = n
	anim.play(n, 0.2)


func _on_anim_done(n: StringName) -> void:
	pass


func _physics_process(dt: float) -> void:
	if Util.paused or not alive:
		return
	if waypoints.is_empty():
		_look_t -= dt
		if _look_t <= 0.0:
			_look_t = randf_range(2.0, 4.5)
			var tw := create_tween()
			tw.tween_property(self, "rotation:y", _spawn_yaw + deg_to_rad(randf_range(-55, 55)), 0.9)
		return
	if _pause > 0.0:
		_pause -= dt
		_play("idle")
		return
	var target: Vector3 = waypoints[_wp]
	var d := target - global_position
	d.y = 0.0
	if d.length() < 0.35:
		_wp = (_wp + 1) % waypoints.size()
		_pause = randf_range(0.6, 1.6)
		return
	var dir := d.normalized()
	global_position += dir * speed * dt
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-7.0 * dt))
	_play("walk")


func take_hit(dmg: float, pos: Vector3, dir: Vector3, zone: String = "chest") -> void:
	if not alive:
		return
	var mult := 1.0
	match zone:
		"head":
			mult = 4.0
		"legs":
			mult = 0.75
	hp -= dmg * mult
	var head := zone == "head"
	Util.hud.hitmarker(head, hp <= 0.0)
	if head:
		Util.play2d("headshot", -4.0)
	else:
		Util.play2d("hitmarker", -8.0)
	if hp <= 0.0:
		_die(head)


func take_damage(dmg: float, pos: Vector3, dir: Vector3) -> void:
	if not alive:
		return
	hp -= dmg
	Util.hud.hitmarker(false, hp <= 0.0)
	if hp <= 0.0:
		_die(false)


func _die(headshot: bool) -> void:
	alive = false
	Util.stats["kills"] += 1
	if headshot:
		Util.stats["headshots"] += 1
	Util.hud.killfeed("Player  [AK-47]%s  %s" % [" (HS)" if headshot else "", bot_name])
	for b in _boxes:
		(b as CollisionObject3D).collision_layer = 0
	_cur = ""
	_play("death")
	await get_tree().create_timer(5.0).timeout
	_respawn()


func _respawn() -> void:
	for nd in _rest.keys():
		(nd as Node3D).transform = _rest[nd]
	hp = 100.0
	alive = true
	position = _spawn_pos
	rotation.y = _spawn_yaw
	_wp = 0
	for b in _boxes:
		(b as CollisionObject3D).collision_layer = 8
	_cur = ""
	_play("idle" if waypoints.is_empty() else "walk")
