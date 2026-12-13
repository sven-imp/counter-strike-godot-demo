extends Node3D
## Target bot: Blender-animated model (idle / walk / death), patrols waypoints, simple head / chest / legs hitboxes.

const Util = preload("res://scripts/util.gd")
const Blood = preload("res://scripts/blood.gd")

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
var _vel: Vector3 = Vector3.ZERO
var _home: Array = []            # [mesh, original parent, original local transform]  (for ragdoll restore)
var _rag_nodes: Array = []

# ragdoll layout: body -> [pivot node, mesh nodes it carries, shape, centre (pivot-local), shape size, mass]
const RAG := {
	"pelvis": ["Hips", ["Pelvis"], "box", Vector3(0, -0.02, 0), Vector3(0.36, 0.20, 0.22), 12.0],
	"torso": ["Spine", ["Torso", "Vest", "Hands", "RifleMetal", "RifleWood", "Neck"], "box", Vector3(0, 0.24, 0), Vector3(0.42, 0.50, 0.26), 25.0],
	"head": ["Head", ["HeadMesh", "Cap", "Goggles"], "sphere", Vector3(0, 0.10, 0), Vector3(0.13, 0, 0), 5.0],
	"thighL": ["LegL", ["ThighL"], "capsule", Vector3(0, -0.21, -0.015), Vector3(0.085, 0.46, 0), 8.0],
	"thighR": ["LegR", ["ThighR"], "capsule", Vector3(0, -0.21, -0.015), Vector3(0.085, 0.46, 0), 8.0],
	"shinL": ["KneeL", ["ShinL", "BootL"], "capsule", Vector3(0, -0.24, 0), Vector3(0.065, 0.50, 0), 5.0],
	"shinR": ["KneeR", ["ShinR", "BootR"], "capsule", Vector3(0, -0.24, 0), Vector3(0.065, 0.50, 0), 5.0],
}
# ball joints: [body A, body B, pivot node that gives the joint position]
const RAG_JOINTS := [
	["pelvis", "torso", "Spine"], ["torso", "head", "Head"],
	["pelvis", "thighL", "LegL"], ["pelvis", "thighR", "LegR"],
	["thighL", "shinL", "KneeL"], ["thighR", "shinR", "KneeR"],
]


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
	for rname in RAG.keys():
		for mn in RAG[rname][1]:
			var mesh := model.find_child(String(mn), true, false) as Node3D
			if mesh != null:
				_home.append([mesh, mesh.get_parent(), mesh.transform])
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
		_vel = Vector3.ZERO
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
	_vel = dir * speed
	global_position += dir * speed * dt
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-7.0 * dt))
	_play("walk")


func take_hit(dmg: float, pos: Vector3, dir: Vector3, zone: String = "chest", cause: String = "AK-47") -> void:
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
		var push := float(Util.cv["phys_pushscale"])
		_cause = cause
		_die(head, pos, dir * (110.0 + dmg * mult * 1.5) * push, zone)


func take_damage(dmg: float, pos: Vector3, dir: Vector3, cause: String = "") -> void:
	if not alive:
		return
	hp -= dmg
	Util.hud.hitmarker(false, hp <= 0.0)
	if hp <= 0.0:
		var push := float(Util.cv["phys_pushscale"])
		_cause = cause if cause != "" else "HE Grenade"
		if dir == Vector3.ZERO:       # burned to death: just collapse
			_die(false, pos, Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)) * 15.0 * push, "chest")
		else:
			_die(false, pos, (dir * dmg * 5.0 + Vector3.UP * 140.0) * push, "chest")


var _cause: String = "AK-47"


func _die(headshot: bool, hit_pos: Vector3, force: Vector3, zone: String) -> void:
	alive = false
	Util.stats["kills"] += 1
	if headshot:
		Util.stats["headshots"] += 1
	Util.hud.killfeed("Player  [%s]%s  %s" % [_cause, " (HS)" if headshot else "", bot_name])
	for b in _boxes:
		(b as CollisionObject3D).collision_layer = 0
	_cur = ""
	Blood.pool(global_position, headshot)
	if bool(Util.cv["ragdoll"]) and _spawn_ragdoll(force, zone):
		pass
	else:
		_play("death")
	await get_tree().create_timer(3.5).timeout
	for rb in _rag_nodes:                      # corpses that have settled stop costing physics time
		if is_instance_valid(rb) and rb is RigidBody3D and (rb as RigidBody3D).linear_velocity.length() < 1.0:
			(rb as RigidBody3D).freeze = true
	await get_tree().create_timer(2.5).timeout
	_respawn()


## Jolt ragdoll: the animated pose is frozen into 7 RigidBody3Ds joined by ball joints; the Blender meshes are
## re-parented onto the bodies (and put back on respawn), so the same model is used alive and dead.
func _spawn_ragdoll(force: Vector3, zone: String) -> bool:
	var bodies: Dictionary = {}
	for rname in RAG.keys():
		var def: Array = RAG[rname]
		var pivot := model.find_child(String(def[0]), true, false) as Node3D
		if pivot == null:
			_clear_ragdoll()
			return false
		var rb := RigidBody3D.new()
		rb.collision_layer = 8                     # shootable corpse: shots push it and splash blood
		rb.collision_mask = 1 | 2
		rb.mass = float(def[5])
		rb.linear_damp = 0.25
		rb.angular_damp = 2.5
		rb.continuous_cd = true
		var pm := PhysicsMaterial.new()
		pm.friction = 0.9
		pm.bounce = 0.0
		rb.physics_material_override = pm
		rb.set_meta("bot", self)
		rb.set_meta("zone", "head" if rname == "head" else "chest")
		rb.set_meta("surf", "flesh")
		var cs := CollisionShape3D.new()
		var sz: Vector3 = def[4]
		match String(def[2]):
			"box":
				var b := BoxShape3D.new()
				b.size = sz
				cs.shape = b
			"sphere":
				var s := SphereShape3D.new()
				s.radius = sz.x
				cs.shape = s
			_:
				var c := CapsuleShape3D.new()
				c.radius = sz.x
				c.height = sz.y
				cs.shape = c
		cs.position = def[3]
		rb.add_child(cs)
		Util.world.add_child(rb)
		rb.global_transform = pivot.global_transform
		rb.linear_velocity = _vel
		bodies[rname] = rb
		_rag_nodes.append(rb)
	for h in _home:
		var mesh: Node3D = h[0]
		for rname in RAG.keys():
			if (RAG[rname][1] as Array).has(String(mesh.name)):
				mesh.reparent(bodies[rname], true)
	for j in RAG_JOINTS:
		var pivot := model.find_child(String(j[2]), true, false) as Node3D
		var pj := PinJoint3D.new()
		Util.world.add_child(pj)
		pj.global_position = pivot.global_position
		pj.node_a = pj.get_path_to(bodies[j[0]])
		pj.node_b = pj.get_path_to(bodies[j[1]])
		_rag_nodes.append(pj)
	# impulses: whole body gets mass-proportional shove, the struck part gets extra (head shots snap the head back)
	var extra := "head" if zone == "head" else ("thighL" if zone == "legs" else "torso")
	for rname in bodies.keys():
		var rb2: RigidBody3D = bodies[rname]
		rb2.apply_impulse(force * (rb2.mass / 25.0))
	(bodies[extra] as RigidBody3D).apply_impulse(force * 0.8)
	(bodies["torso"] as RigidBody3D).apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 12.0)
	return true


func _clear_ragdoll() -> void:
	for h in _home:
		var mesh: Node3D = h[0]
		if is_instance_valid(mesh) and mesh.get_parent() != h[1]:
			mesh.reparent(h[1], false)
		mesh.transform = h[2]
	for n in _rag_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_rag_nodes.clear()


func _respawn() -> void:
	_clear_ragdoll()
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
