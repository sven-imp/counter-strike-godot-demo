extends Node3D
## CS2-style molotov fire. Ignites at the impact point and spreads over walkable floor as a flood fill of flame
## cells (blocked by walls, no climbing walls, none on water), burns ~7 s, hurts everything standing in it and
## is put out by smoke grenades (and by water). Each cell is a small particle bundle (flame tongues + embers
## + smoke); one flickering light sits over the middle of the blaze.

const Util = preload("res://scripts/util.gd")
const FX = preload("res://scripts/fx.gd")

const CELL := 0.62            # flame cell spacing (m)
const MAX_R := 3.3            # max spread radius (m)
const MAX_CELLS := 64
const LIFE := 7.0
const TICK := 0.5
const SPREAD_STEP := 0.09     # seconds per spread ring
const DMG_PLAYER := 8.0
const DMG_BOT := 11.0

var _cells: Array = []        # {pos, node, die, born}
var _frontier: Array = []
var _seen: Dictionary = {}
var _origin: Vector3
var _age: float = 0.0
var _spread_t: float = 0.0
var _tick_t: float = 0.0
var _snd_t: float = 0.0
var _light: OmniLight3D
var _scorched: bool = false
var _out: bool = false


func start(pos: Vector3) -> void:
	add_to_group("fire")
	var fires := get_tree().get_nodes_in_group("fire")
	if fires.size() > 3:                      # keep at most 3 blazes alive
		(fires[0] as Node).call("extinguish_sphere", (fires[0] as Node3D).global_position, 999.0)
	_origin = pos
	global_position = pos
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.18)
	_light.omni_range = 7.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	add_child(_light)
	_light.global_position = pos + Vector3.UP * 0.9
	FX.molotov_burst(pos)
	Util.play3d("fire_ignite", pos, 1.0, 1.0, 25.0)
	_add_cell(_floor_at(pos + Vector3.UP * 0.5, pos.y))


func _floor_at(p: Vector3, ref_y: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.4, p + Vector3.DOWN * 1.6, 1)
	var h := space.intersect_ray(q)
	if h.is_empty() or Vector3(h["normal"]).y < 0.7 or absf(float(h["position"].y) - ref_y) > 0.5:
		return Vector3.INF
	return h["position"]


func _in_water(p: Vector3) -> bool:
	for w in get_tree().get_nodes_in_group("water"):
		if w.contains_xz(p) and p.y < w.surface_y + 0.05:
			return true
	return false


func _key(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))


func _add_cell(p: Vector3) -> void:
	if p == Vector3.INF or _cells.size() >= MAX_CELLS or _in_water(p):
		return
	var k := _key(p)
	if _seen.has(k):
		return
	_seen[k] = true
	var n := Node3D.new()
	add_child(n)
	n.global_position = p
	var edge := clampf(Vector2(p.x - _origin.x, p.z - _origin.z).length() / MAX_R, 0.0, 1.0)
	# flame tongues
	var f := FX.sprites(FX.flame_tex(), true, 9, 0.85, randf_range(1.0, 1.35),
		FX.ramp([Color(1, 0.92, 0.6, 0.0), Color(1, 0.62, 0.18, 0.95), Color(0.85, 0.2, 0.04, 0.0)], [0.0, 0.25, 1.0]),
		0.5, 1.3, Vector3.UP, 14.0, Vector3(0, 1.6, 0), FX.curve([Vector2(0, 0.7), Vector2(0.3, 1.0), Vector2(1, 0.15)]))
	f.position = Vector3(0, 0.1, 0)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = CELL * 0.4
	n.add_child(f)
	# darker base glow so the floor looks lit by the fire
	var g := FX.sprites(FX.puff_tex(), true, 2, 0.9, 1.5,
		FX.ramp([Color(1, 0.4, 0.08, 0.0), Color(1, 0.35, 0.05, 0.35), Color(1, 0.3, 0.05, 0.0)], [0.0, 0.4, 1.0]),
		0.0, 0.05, Vector3.UP, 5.0, Vector3.ZERO)
	g.position = Vector3(0, 0.12, 0)
	n.add_child(g)
	# embers (every other cell) and smoke (every third)
	if _cells.size() % 2 == 0:
		var e := CPUParticles3D.new()
		e.amount = 3
		e.lifetime = 1.4
		e.direction = Vector3.UP
		e.spread = 30.0
		e.initial_velocity_min = 0.8
		e.initial_velocity_max = 2.2
		e.gravity = Vector3(0, 0.6, 0)
		e.color_ramp = FX.ramp([Color(1, 0.8, 0.3, 1), Color(1, 0.35, 0.05, 1), Color(0.3, 0.05, 0, 0)], [0.0, 0.5, 1.0])
		var sm := SphereMesh.new()
		sm.radius = 0.012
		sm.height = 0.024
		sm.radial_segments = 4
		sm.rings = 2
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.vertex_color_use_as_albedo = true
		sm.material = smat
		e.mesh = sm
		e.position = Vector3(0, 0.3, 0)
		n.add_child(e)
	if _cells.size() % 3 == 0:
		var s := FX.sprites(FX.puff_tex(), false, 5, 2.4, 1.3,
			FX.ramp([Color(0.05, 0.05, 0.05, 0.0), Color(0.1, 0.09, 0.08, 0.5), Color(0.25, 0.24, 0.23, 0.0)], [0.0, 0.25, 1.0]),
			0.4, 0.9, Vector3.UP, 15.0, Vector3(0, 0.9, 0), FX.curve([Vector2(0, 0.4), Vector2(1, 1.7)]))
		s.position = Vector3(0, 1.0, 0)
		n.add_child(s)
	var cell := {"pos": p, "node": n, "born": _age, "die": LIFE + randf_range(-0.6, 0.6) - edge * 1.8}
	_cells.append(cell)
	_frontier.append(cell)


func _spread() -> void:
	var next: Array = []
	var space := get_world_3d().direct_space_state
	for c in _frontier:
		var p: Vector3 = c["pos"]
		for i in 8:
			if randf() < 0.18:
				continue
			var a := TAU * float(i) / 8.0 + randf_range(-0.2, 0.2)
			var np := p + Vector3(cos(a), 0, sin(a)) * CELL * (1.0 if i % 2 == 0 else 1.2)
			if Vector2(np.x - _origin.x, np.z - _origin.z).length() > MAX_R * randf_range(0.8, 1.0):
				continue
			if _seen.has(_key(np)):
				continue
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.35, np + Vector3.UP * 0.35, 1)
			if not space.intersect_ray(q).is_empty():
				continue                                  # walls stop the fire
			var fp := _floor_at(np, p.y)
			if fp == Vector3.INF:
				continue
			var before := _cells.size()
			_add_cell(fp)
			if _cells.size() > before:
				next.append(_cells[_cells.size() - 1])
	_frontier = next


func extinguish_sphere(p: Vector3, r: float) -> void:
	var kept: Array = []
	for c in _cells:
		if (c["pos"] as Vector3).distance_to(p) < r:
			_kill_cell(c)
		else:
			kept.append(c)
	_cells = kept
	_frontier = _frontier.filter(func(c): return _cells.has(c))
	if _cells.is_empty():
		_finish()


func _kill_cell(c: Dictionary) -> void:
	var n: Node3D = c["node"]
	if not is_instance_valid(n):
		return
	for ch in n.get_children():
		if ch is CPUParticles3D:
			(ch as CPUParticles3D).emitting = false
	get_tree().create_timer(2.8).timeout.connect(n.queue_free)


func _finish() -> void:
	if _out:
		return
	_out = true
	if _light != null:
		var tw := _light.create_tween()
		tw.tween_property(_light, "light_energy", 0.0, 0.4)
	get_tree().create_timer(3.2).timeout.connect(queue_free)


func _physics_process(dt: float) -> void:
	if _out:
		return
	_age += dt
	_spread_t += dt
	while _spread_t >= SPREAD_STEP and not _frontier.is_empty():
		_spread_t -= SPREAD_STEP
		_spread()
	if _spread_t > SPREAD_STEP:
		_spread_t = 0.0
	# cells burn out, outer ones first
	var kept: Array = []
	for c in _cells:
		if _age >= float(c["die"]):
			_kill_cell(c)
		else:
			kept.append(c)
	_cells = kept
	if _cells.is_empty():
		_finish()
		return
	# damage
	_tick_t += dt
	if _tick_t >= TICK:
		_tick_t = 0.0
		_hurt()
	# crackle
	_snd_t -= dt
	if _snd_t <= 0.0:
		_snd_t = randf_range(0.25, 0.5)
		var c2: Dictionary = _cells[randi() % _cells.size()]
		Util.play3d("fire_crackle", c2["pos"], -6.0, randf_range(0.75, 1.25), 7.0)
	# scorch once the blaze has spread
	if not _scorched and _age > 1.4:
		_scorched = true
		var ext := 0.0
		for c in _cells:
			ext = maxf(ext, Vector2(c["pos"].x - _origin.x, c["pos"].z - _origin.z).length())
		Util.decal(_origin + Vector3.UP * 0.01, Vector3.UP, (ext + 0.6) * 2.0, Util.hole_tex(), 50.0, true)


func _process(_dt: float) -> void:
	if _light == null or _out or _cells.is_empty():
		return
	var cen := Vector3.ZERO
	for c in _cells:
		cen += c["pos"]
	cen /= float(_cells.size())
	_light.global_position = cen + Vector3.UP * 1.0
	var fade := clampf((LIFE - _age) / 1.5, 0.0, 1.0)
	var grow := clampf(float(_cells.size()) / 30.0, 0.0, 1.0)
	_light.light_energy = (2.8 + sin(_age * 17.0) * 0.5 + sin(_age * 31.0) * 0.35) * grow * fade


func _near_fire(p: Vector3) -> Vector3:
	for c in _cells:
		var cp: Vector3 = c["pos"]
		if Vector2(cp.x - p.x, cp.z - p.z).length() < 0.8 and p.y > cp.y - 0.3 and p.y < cp.y + 1.6:
			return cp
	return Vector3.INF


func _hurt() -> void:
	for b in get_tree().get_nodes_in_group("bots"):
		if not b.alive:
			continue
		var cp := _near_fire((b as Node3D).global_position)
		if cp != Vector3.INF:
			b.take_damage(DMG_BOT, cp, Vector3.ZERO, "Molotov")
	var pl = Util.player
	if pl != null and pl.alive:
		var cp2 := _near_fire(pl.global_position)
		if cp2 != Vector3.INF:
			pl.take_damage(DMG_PLAYER, cp2)
			if Util.hud != null:
				Util.hud.burn()
