extends RefCounted
## Weapon data table. One entry per gun; weapon.gd is fully data-driven from this.
## clip lengths in the Blender GLBs match "draw", "cycle" and "reload" (checked by tools/verify_project.py).
##   spread = [standing base, + at full run speed, + airborne]  (degrees)
##   zoom   = list of scope FOVs (RMB cycles through them), empty = no scope
const ORDER: Array = ["ak47", "pistol", "smg", "shotgun", "sniper"]

const DEFS: Dictionary = {
	"ak47": {
		"name": "AK-47", "model": "ak47", "action": "slot_1", "damage": 36.0, "cycle": 0.0995, "auto": true,
		"mag": 30, "reserve": 90, "reload": 2.45, "draw": 1.0, "range_mod": 0.98, "pellets": 1, "pellet_spread": 0.0,
		"speed": 221.0, "sound": "ak_shot", "spread": [0.12, 1.1, 1.9], "pen": 1.0, "impulse": 38.0, "kick": 0.35,
		"pattern": "ak", "offset": Vector3(0, 0, 0), "zoom": [],
		"events": [[0.52, "mag_out"], [1.28, "mag_in"], [2.10, "bolt_pull"], [2.22, "bolt_release"]],
	},
	"pistol": {
		"name": "USP", "model": "wp_pistol", "action": "slot_2", "damage": 33.0, "cycle": 0.15, "auto": false,
		"mag": 12, "reserve": 100, "reload": 2.2, "draw": 0.9, "range_mod": 0.79, "pellets": 1, "pellet_spread": 0.0,
		"speed": 250.0, "sound": "pistol_shot", "spread": [0.10, 0.9, 1.6], "pen": 0.8, "impulse": 22.0, "kick": 0.55,
		"pattern": "pistol", "offset": Vector3(-0.045, 0.02, 0.0), "zoom": [],
		"events": [[0.48, "mag_out"], [1.15, "mag_in"], [1.85, "bolt_release"]],
	},
	"smg": {
		"name": "MP5", "model": "wp_smg", "action": "slot_3", "damage": 26.0, "cycle": 0.0833, "auto": true,
		"mag": 30, "reserve": 120, "reload": 2.6, "draw": 1.0, "range_mod": 0.84, "pellets": 1, "pellet_spread": 0.0,
		"speed": 250.0, "sound": "smg_shot", "spread": [0.22, 1.3, 2.2], "pen": 0.7, "impulse": 24.0, "kick": 0.3,
		"pattern": "smg", "offset": Vector3(-0.02, 0.0, 0.0), "zoom": [],
		"events": [[0.55, "mag_out"], [1.36, "mag_in"], [2.23, "bolt_pull"], [2.36, "bolt_release"]],
	},
	"shotgun": {
		"name": "M3 Super 90", "model": "wp_shotgun", "action": "slot_4", "damage": 20.0, "cycle": 0.8833, "auto": false,
		"mag": 8, "reserve": 32, "reload": 2.4, "draw": 1.0, "range_mod": 0.7, "pellets": 9, "pellet_spread": 3.4,
		"speed": 230.0, "sound": "shotgun_shot", "spread": [0.0, 0.8, 1.5], "pen": 0.4, "impulse": 12.0, "kick": 3.6,
		"pattern": "single", "offset": Vector3(0, 0, 0), "zoom": [],
		"events": [[0.7, "shell_load"], [1.05, "shell_load"], [1.4, "shell_load"], [1.75, "shell_load"], [2.1, "shotgun_pump"]],
	},
	"sniper": {
		"name": "AWP", "model": "wp_sniper", "action": "slot_5", "damage": 115.0, "cycle": 1.45, "auto": false,
		"mag": 10, "reserve": 30, "reload": 3.7, "draw": 1.45, "range_mod": 0.99, "pellets": 1, "pellet_spread": 0.0,
		"speed": 210.0, "sound": "sniper_shot", "spread": [1.6, 2.2, 3.5], "pen": 1.6, "impulse": 90.0, "kick": 5.5,
		"pattern": "single", "offset": Vector3(-0.02, 0.0, 0.0), "zoom": [40.0, 10.0],
		"events": [[0.80, "mag_out"], [1.95, "mag_in"], [3.20, "bolt_cycle"]],
	},
}

# Cumulative recoil pattern per shot of a spray: Vector2(yaw deg +right, pitch deg +up).
const AK_PATTERN: Array = [
	Vector2(0.0, 0.0), Vector2(0.0, 0.6), Vector2(-0.1, 1.6), Vector2(-0.2, 2.9), Vector2(0.0, 4.4),
	Vector2(0.3, 5.9), Vector2(0.8, 7.3), Vector2(1.4, 8.5), Vector2(1.9, 9.4), Vector2(1.8, 10.1),
	Vector2(1.2, 10.6), Vector2(0.2, 11.0), Vector2(-1.0, 11.3), Vector2(-2.2, 11.5), Vector2(-3.0, 11.6),
	Vector2(-3.2, 11.7), Vector2(-2.6, 11.8), Vector2(-1.6, 11.8), Vector2(-0.2, 11.9), Vector2(1.2, 11.9),
	Vector2(2.4, 12.0), Vector2(3.2, 12.0), Vector2(3.4, 12.0), Vector2(2.8, 12.1), Vector2(1.8, 12.1),
	Vector2(0.4, 12.1), Vector2(-1.0, 12.2), Vector2(-2.1, 12.2), Vector2(-2.8, 12.2), Vector2(-3.0, 12.2),
]


static func pattern(kind: String) -> Array:
	match kind:
		"ak":
			return AK_PATTERN
		"pistol":
			var a: Array = []
			for i in 10:
				a.append(Vector2(sin(float(i) * 1.3) * 0.25 * minf(float(i), 3.0), minf(float(i) * 0.9, 5.0)))
			return a
		"smg":
			var a2: Array = []
			for i in 30:
				a2.append(Vector2(sin(float(i) * 0.75) * 0.25 * minf(float(i), 6.0), minf(float(i) * 0.55, 8.0)))
			return a2
	return [Vector2.ZERO]
