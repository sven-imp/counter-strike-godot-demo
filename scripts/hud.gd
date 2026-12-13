extends CanvasLayer
## VGUI-flavoured HUD: translucent dark-green panels, amber numerals, classic green dynamic crosshair,
## killfeed, radio text, hit markers, speedometer (to verify b-hop momentum), Tab scoreboard.

const Util = preload("res://scripts/util.gd")
const U := Util.U
const AMBER := Color(1.0, 0.69, 0.0)
const PANEL := Color(0.06, 0.11, 0.06, 0.55)
const EDGE := Color(0.55, 0.75, 0.45, 0.45)

var canvas: Control
var _feed: Array = []          # [text, seconds left]
var _radio: String = ""
var _radio_t: float = 0.0
var _say: String = ""
var _say_t: float = 0.0
var _big: String = ""
var _hit_t: float = 0.0
var _hit_head: bool = false
var _hit_kill: bool = false
var _hurt: float = 0.0
var _burn: float = 0.0
var _flash: float = 0.0
var _hint_t: float = 35.0
var _score: bool = false
var _peak_speed: float = 0.0


func _ready() -> void:
	layer = 5
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	canvas.draw.connect(_draw_hud)


func killfeed(t: String) -> void:
	_feed.append([t, 6.0])
	if _feed.size() > 5:
		_feed.pop_front()


func radio(t: String) -> void:
	_radio = t
	_radio_t = 2.5


func say(t: String) -> void:
	_say = t
	_say_t = 2.0


func big_message(t: String) -> void:
	_big = t


func clear_big() -> void:
	_big = ""


func hitmarker(head: bool, kill: bool) -> void:
	_hit_t = 0.22
	_hit_head = head
	_hit_kill = kill


func hurt(_from: Vector3) -> void:
	_hurt = 1.0


func burn() -> void:
	_burn = 1.0


func flash(strength: float) -> void:
	_flash = maxf(_flash, strength)


func _process(dt: float) -> void:
	_radio_t = maxf(0.0, _radio_t - dt)
	_say_t = maxf(0.0, _say_t - dt)
	_hit_t = maxf(0.0, _hit_t - dt)
	_hurt = maxf(0.0, _hurt - dt * 1.6)
	_burn = maxf(0.0, _burn - dt * 0.8)
	_flash = maxf(0.0, _flash - dt * 1.1)
	if not Util.paused:
		_hint_t = maxf(0.0, _hint_t - dt)
	for e in _feed:
		e[1] = float(e[1]) - dt
	while _feed.size() > 0 and float(_feed[0][1]) <= 0.0:
		_feed.pop_front()
	_score = Input.is_action_pressed("scoreboard")
	canvas.visible = true
	canvas.queue_redraw()


func _panel(r: Rect2) -> void:
	canvas.draw_rect(r, PANEL, true)
	canvas.draw_rect(r, EDGE, false, 1.0)


func _text(p: Vector2, t: String, size: int, col: Color, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var f := ThemeDB.fallback_font
	canvas.draw_string(f, p + Vector2(1, 1), t, align, width, size, Color(0, 0, 0, 0.7))
	canvas.draw_string(f, p, t, align, width, size, col)


func _draw_hud() -> void:
	var sz := canvas.size
	var pl = Util.player
	var wp = Util.weapon
	if pl == null or wp == null:
		return
	var cx := sz.x * 0.5
	var cy := sz.y * 0.5

	# burning: flickering orange edges; explosion flash: white-out
	if _burn > 0.0:
		var fl := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.03)
		var edge := Color(1.0, 0.42, 0.05, _burn * 0.22 * fl)
		canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(sz.x, sz.y * 0.12)), edge, true)
		canvas.draw_rect(Rect2(Vector2(0, sz.y * 0.88), Vector2(sz.x, sz.y * 0.12)), edge, true)
		canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.3, 0.0, _burn * 0.08 * fl), true)
	if _flash > 0.0:
		canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.93, 0.8, clampf(_flash, 0.0, 1.0) * 0.8), true)

	# hurt vignette
	if _hurt > 0.0:
		canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.75, 0.0, 0.0, _hurt * 0.28), true)

	if pl.alive and wp.scope_level > 0:
		# sniper scope: black mask with a circular view, fine crosshair
		var rr := sz.y * 0.46
		var far := Vector2(sz.x, sz.y).length() * 0.5 + 10.0
		canvas.draw_arc(Vector2(cx, cy), (rr + far) * 0.5, 0.0, TAU, 128, Color.BLACK, far - rr)
		canvas.draw_line(Vector2(cx - rr, cy), Vector2(cx + rr, cy), Color(0, 0, 0, 0.9), 1.5)
		canvas.draw_line(Vector2(cx, cy - rr), Vector2(cx, cy + rr), Color(0, 0, 0, 0.9), 1.5)
		canvas.draw_circle(Vector2(cx, cy), 2.0, Color(1, 0.1, 0.05, 0.9))
	elif pl.alive:
		# dynamic crosshair: gap widens with weapon inaccuracy (movement, air, spray)
		var ppd := sz.y / 62.0
		var gap: float = 4.0 + float(wp.spread_deg) * ppd * 0.8
		var ln := 9.0
		var col := Color(0.1, 1.0, 0.15, 0.95)
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var a: Vector2 = Vector2(cx, cy) + d * gap
			var b: Vector2 = a + d * ln
			canvas.draw_line(a, b, Color(0, 0, 0, 0.8), 4.0)
			canvas.draw_line(a, b, col, 2.0)
		# hit marker
		if _hit_t > 0.0:
			var hc := Color(1, 0.15, 0.1) if (_hit_head or _hit_kill) else Color(1, 1, 1)
			for d2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				canvas.draw_line(Vector2(cx, cy) + d2 * 7.0, Vector2(cx, cy) + d2 * 15.0, hc, 2.5)

	# ---- bottom-left: health + speedometer
	var hp := int(ceil(pl.health))
	var hcol := AMBER if hp > 25 else Color(1.0, 0.25, 0.1)
	_panel(Rect2(24, sz.y - 84, 200, 60))
	_text(Vector2(36, sz.y - 62), "HEALTH", 13, Color(1.0, 0.69, 0.0, 0.75))
	_text(Vector2(36, sz.y - 30), str(hp), 38, hcol)
	_text(Vector2(130, sz.y - 30), "$800", 20, AMBER)
	var hs := Vector2(pl.vel.x, pl.vel.z).length() / U
	_peak_speed = maxf(hs, _peak_speed - 40.0 * get_process_delta_time())
	_panel(Rect2(24, sz.y - 136, 200, 44))
	_text(Vector2(36, sz.y - 112), "SPEED %d u/s" % int(round(hs)), 18, AMBER)
	var frac := clampf(hs / 700.0, 0.0, 1.0)
	canvas.draw_rect(Rect2(36, sz.y - 104, 176, 5), Color(0, 0, 0, 0.5), true)
	canvas.draw_rect(Rect2(36, sz.y - 104, 176.0 * frac, 5), AMBER if hs < 450.0 else Color(1.0, 0.4, 0.1), true)
	var tag := ""
	if Util.cv["autobhop"]:
		tag += "AUTOBHOP "
	if pl.water_depth > 0.3:
		tag += "WADING "
	if not pl.on_ground and pl.ladder_count == 0:
		tag += "AIR "
	_text(Vector2(36, sz.y - 94 + 50), tag, 11, Color(0.7, 1.0, 0.6, 0.9))

	if bool(Util.cv["show_fps"]):
		_text(Vector2(10, 18), "%d fps" % int(Engine.get_frames_per_second()), 13, Color(0.7, 1.0, 0.7, 0.9))

	# ---- bottom-right: ammo + grenades
	_panel(Rect2(sz.x - 250, sz.y - 84, 226, 60))
	_text(Vector2(sz.x - 238, sz.y - 62), String(wp.d["name"]), 13, Color(1.0, 0.69, 0.0, 0.75))
	_text(Vector2(sz.x - 238, sz.y - 30), str(wp.ammo), 38, AMBER if wp.ammo > 8 else Color(1.0, 0.3, 0.1))
	_text(Vector2(sz.x - 150, sz.y - 30), "/ %d" % wp.reserve, 22, Color(1.0, 0.69, 0.0, 0.8))
	_text(Vector2(sz.x - 250, sz.y - 94), "HE %d  SMOKE %d  FIRE %d" % [wp.nades["he"], wp.nades["smoke"], wp.nades["molotov"]], 15, Color(0.75, 0.95, 0.65))

	# ---- weapon slots
	var slots := [["1", "ak47", "AK-47"], ["2", "pistol", "USP"], ["3", "smg", "MP5"], ["7", "shotgun", "M3"], ["8", "sniper", "AWP"]]
	for i in slots.size():
		var on: bool = String(slots[i][1]) == String(wp.cur)
		_text(Vector2(sz.x - 250 + i * 46, sz.y - 108), "%s %s" % [slots[i][0], slots[i][2]], 10,
			Color(1.0, 0.8, 0.2, 0.95) if on else Color(0.8, 0.85, 0.75, 0.5))

	# ---- killfeed (top right)
	var y := 28.0
	for e in _feed:
		var t: String = e[0]
		var w := ThemeDB.fallback_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 20.0
		canvas.draw_rect(Rect2(sz.x - w - 20, y - 18, w, 24), Color(0, 0, 0, 0.55), true)
		canvas.draw_rect(Rect2(sz.x - w - 20, y - 18, w, 24), Color(0.8, 0.25, 0.15, 0.8), false, 1.0)
		_text(Vector2(sz.x - w - 10, y), t, 16, Color(1, 0.95, 0.85))
		y += 28.0

	# ---- radio (top left)
	if _radio_t > 0.0:
		_text(Vector2(28, 40), "(RADIO) Player: %s" % _radio, 18, Color(0.55, 1.0, 0.55, clampf(_radio_t, 0.0, 1.0)))

	# ---- transient message
	if _say_t > 0.0:
		_text(Vector2(0, sz.y * 0.62), _say, 22, Color(1, 1, 1, clampf(_say_t, 0.0, 1.0)), sz.x, HORIZONTAL_ALIGNMENT_CENTER)
	if _big != "":
		_text(Vector2(0, sz.y * 0.4), _big, 34, Color(1.0, 0.35, 0.2), sz.x, HORIZONTAL_ALIGNMENT_CENTER)

	# ---- control hints on first launch
	if _hint_t > 0.0:
		var a := clampf(_hint_t / 4.0, 0.0, 1.0)
		_text(Vector2(0, sz.y - 150 + 100), "WASD move  |  Space / mouse wheel jump  |  Ctrl crouch  |  LMB fire  |  RMB scope  |  1/2/3/7/8 weapons  |  R reload  |  4 HE  |  5 smoke  |  6 molotov  |  F inspect  |  T spray  |  E use pad  |  F3 autobhop  |  Esc menu",
			14, Color(0.9, 1.0, 0.85, 0.85 * a), sz.x, HORIZONTAL_ALIGNMENT_CENTER)

	# ---- scoreboard (Tab)
	if _score:
		var r := Rect2(sz.x * 0.5 - 300, sz.y * 0.5 - 130, 600, 260)
		_panel(r)
		_text(Vector2(r.position.x, r.position.y + 34), "COUNTER-STRIKE: GODOT  -  fy_playground (demo)", 20, AMBER, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		canvas.draw_line(r.position + Vector2(20, 50), r.position + Vector2(r.size.x - 20, 50), EDGE, 1.0)
		_text(r.position + Vector2(30, 78), "NAME", 14, Color(0.8, 0.9, 0.7))
		_text(r.position + Vector2(300, 78), "KILLS", 14, Color(0.8, 0.9, 0.7))
		_text(r.position + Vector2(380, 78), "DEATHS", 14, Color(0.8, 0.9, 0.7))
		_text(r.position + Vector2(480, 78), "HS", 14, Color(0.8, 0.9, 0.7))
		_text(r.position + Vector2(30, 108), "Player", 18, Color(0.6, 0.85, 1.0))
		_text(r.position + Vector2(300, 108), str(Util.stats["kills"]), 18, AMBER)
		_text(r.position + Vector2(380, 108), str(Util.stats["deaths"]), 18, AMBER)
		_text(r.position + Vector2(480, 108), str(Util.stats["headshots"]), 18, AMBER)
		var alive := 0
		var total := 0
		for b in get_tree().get_nodes_in_group("bots"):
			total += 1
			if b.alive:
				alive += 1
		_text(r.position + Vector2(30, 150), "Bots alive: %d / %d" % [alive, total], 16, Color(1.0, 0.6, 0.5))
		_text(r.position + Vector2(30, 190), "Peak speed %d u/s   (Tab to hold)" % int(_peak_speed), 14, Color(0.8, 0.9, 0.7, 0.8))
