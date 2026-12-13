extends CanvasLayer
## VGUI-inspired start / pause menu with live convar sliders.

const Util = preload("res://scripts/util.gd")

signal play_pressed

var root: Control
var _title: Label
var _play: Button

const TEXT := Color(0.86, 0.92, 0.80)
const AMBER := Color(1.0, 0.69, 0.0)


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.17, 0.12, 0.96)
	sb.border_color = Color(0.47, 0.56, 0.40)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)

	_title = _label("COUNTER-STRIKE: GODOT", 30, AMBER)
	col.add_child(_title)
	col.add_child(_label("fan-made tribute demo  -  Godot 4.7 / Jolt  -  models & animations authored in Blender", 13, Color(0.7, 0.8, 0.65)))
	col.add_child(HSeparator.new())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	col.add_child(row)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 3)
	row.add_child(left)
	left.add_child(_label("CONTROLS", 15, AMBER))
	for l in ["WASD  move            Shift  walk", "Space / Mouse wheel  jump (bunny-hop!)", "Ctrl / C  crouch (crouch-jump too)",
			"LMB  fire (spray pattern)    R  reload", "4  HE grenade     5  smoke grenade", "T  spray paint    E  use teleport pad",
			"F3  toggle autobhop     F4  respawn", "Tab  scoreboard     Esc  menu", "",
			"TRY:", " - strafe-jump: hold W + mouse-turn + A/D in air", " - surf: E on the SURF pad, strafe INTO the ramp",
			" - throw smoke down the east hall, shoot through it", " - HE the barrel pile / crate pyramid", " - wade through the pool, shoot the water"]:
		left.add_child(_label(l, 13, TEXT))

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 4)
	row.add_child(right)
	right.add_child(_label("CONVARS", 15, AMBER))
	_slider(right, "sv_airaccelerate", 0.0, 200.0, 1.0)
	_slider(right, "sv_accelerate", 1.0, 20.0, 0.5)
	_slider(right, "sv_friction", 0.0, 8.0, 0.1)
	_slider(right, "sv_gravity", 200.0, 1200.0, 10.0)
	_slider(right, "phys_pushscale", 0.0, 6.0, 0.1)
	_slider(right, "sensitivity", 0.01, 0.30, 0.005)
	_slider(right, "fov", 70.0, 120.0, 1.0)
	_slider(right, "viewmodel_fov", 30.0, 70.0, 1.0)
	_slider(right, "volume", 0.0, 1.0, 0.05)
	_check(right, "autobhop")
	_check(right, "cl_righthand")
	_check(right, "cl_bob")
	_check(right, "cl_sway")
	_check(right, "ragdoll")
	_check(right, "blood")
	_check(right, "shadows")
	_check(right, "show_fps")
	_slider(right, "render_scale", 0.5, 1.0, 0.05)

	col.add_child(HSeparator.new())
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	col.add_child(btns)
	_play = Button.new()
	_play.text = "  PLAY  "
	_play.pressed.connect(func():
		Util.play2d("ui_click", -6.0)
		play_pressed.emit())
	btns.add_child(_play)
	var quit := Button.new()
	quit.text = "  Quit  "
	quit.pressed.connect(func(): get_tree().quit())
	btns.add_child(quit)


func _label(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


func _slider(parent: Node, key: String, lo: float, hi: float, step: float) -> void:
	var h := HBoxContainer.new()
	var name_l := _label(key, 13, TEXT)
	name_l.custom_minimum_size.x = 140
	h.add_child(name_l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Util.cv[key])
	s.custom_minimum_size = Vector2(170, 16)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var v := _label(str(snapped(s.value, 0.001)), 13, AMBER)
	v.custom_minimum_size.x = 52
	h.add_child(v)
	s.value_changed.connect(func(x: float):
		Util.cv[key] = x
		v.text = str(snapped(x, 0.001)))
	parent.add_child(h)


func _check(parent: Node, key: String) -> void:
	var c := CheckBox.new()
	c.text = key
	c.button_pressed = bool(Util.cv[key])
	c.add_theme_color_override("font_color", TEXT)
	c.toggled.connect(func(on: bool): Util.cv[key] = on)
	parent.add_child(c)


func show_menu(first: bool) -> void:
	root.visible = true
	_play.text = "  PLAY  " if first else "  RESUME  "


func hide_menu() -> void:
	root.visible = false
