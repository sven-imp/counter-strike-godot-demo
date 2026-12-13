extends Node3D
## Entry point: builds the environment, level, player, HUD and menu; handles pause + teleport pads.

const Util = preload("res://scripts/util.gd")
const Player = preload("res://scripts/player.gd")
const Hud = preload("res://scripts/hud.gd")
const Menu = preload("res://scripts/menu.gd")
const Map = preload("res://scripts/map.gd")

var player
var hud
var menu
var map
var _first: bool = true


func _version_guard() -> void:
	var v := Engine.get_version_info()
	if int(v["major"]) * 10000 + int(v["minor"]) * 100 < 40700:
		var msg := "This demo needs Godot 4.7 or newer (running %s). Godot 4.4 and older are too old and will not work correctly." % String(v["string"])
		push_error(msg)
		OS.alert(msg, "Godot version too old")


func _ready() -> void:
	_version_guard()
	Util.setup_input()
	Util.world = self
	Util.paused = true
	_build_environment()

	hud = Hud.new()
	add_child(hud)
	Util.hud = hud

	player = Player.new()
	player.name = "Player"
	add_child(player)
	Util.player = player

	map = Map.new()
	map.build(self, player)
	player.set_spawn(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 40.0)))

	menu = Menu.new()
	add_child(menu)
	menu.play_pressed.connect(_resume)
	_set_paused(true)


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.48, 0.72)
	sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.82)
	sky_mat.ground_horizon_color = Color(0.62, 0.60, 0.55)
	sky_mat.ground_bottom_color = Color(0.30, 0.28, 0.25)
	sky_mat.sun_angle_max = 25.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = true
	env.ssr_enabled = true
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.88      # slightly desaturated, 2004-style palette
	env.adjustment_contrast = 1.06
	env.volumetric_fog_enabled = true     # needed by the smoke FogVolumes
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_albedo = Color(1, 1, 1)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	Util.sun = sun

	var rp := ReflectionProbe.new()          # PBR metal / water pick up the sky + level
	rp.size = Vector3(110, 24, 110)
	rp.position = Vector3(0, 8, 0)
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(rp)


func _set_paused(p: bool) -> void:
	Util.paused = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED
	if p:
		menu.show_menu(_first)
	else:
		menu.hide_menu()


func _resume() -> void:
	_first = false
	_set_paused(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_set_paused(not Util.paused)
		return
	if Util.paused:
		return
	if event.is_action_pressed("respawn"):
		player.respawn()
		hud.clear_big()
	if event.is_action_pressed("use"):
		for p in map.pads:
			if player.global_position.distance_to(p["pos"]) < 1.8:
				_teleport(p)
				break


func _teleport(p: Dictionary) -> void:
	player.global_position = p["dest"]
	player.yaw = float(p["yaw"])
	player.rotation.y = deg_to_rad(player.yaw)
	player.pitch = 0.0
	player.vel = p["vel"]
	Util.play2d("ui_click", -4.0)


func _process(_dt: float) -> void:
	# quality settings from the menu: 3D render scale (FSR upscaling below 1.0) and sun shadows
	var vp := get_viewport()
	var sc: float = clampf(float(Util.cv["render_scale"]), 0.5, 1.0)
	if absf(vp.scaling_3d_scale - sc) > 0.001:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if sc < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = sc
	if Util.sun != null:
		Util.sun.shadow_enabled = bool(Util.cv["shadows"])
	if Util.paused or not player.alive:
		return
	for p in map.pads:
		if player.global_position.distance_to(p["pos"]) < 1.8:
			hud.say("Press E  -  " + String(p["label"]).replace("  [E]", ""))
			break
