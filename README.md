# Counter-Strike: Godot  -  playable tribute demo

A playable vertical slice of the concept document: **Source-style movement, hitscan gunplay, Jolt prop physics,
volumetric voxel smoke, interactive water** - with every model and animation authored in **Blender** (procedurally, via `bpy`).
All art, audio and code are original (no Valve assets).

## Run it
1. Install **Godot 4.7 or newer** (Forward+ renderer, Jolt Physics). **Godot 4.4 and older will NOT work** - they are too old for this project; 4.5/4.6 are untested and unsupported.
2. Open this folder via *Import* -> `project.godot`. First open imports the `.glb` / `.wav` files (a few seconds).
3. Press **F5**. (The code also loads the `.glb`/`.wav` at runtime if an import pass hasn't happened yet.)

## Controls
| Key | Action |
|---|---|
| WASD / Space or mouse wheel / Ctrl or C / Shift | move / jump (wheel = classic bhop bind) / crouch / walk |
| LMB / R | fire (deterministic AK spray pattern) / reload |
| 1 / 2 / 3 / 7 / 8 | AK-47 / USP pistol / MP5 SMG / M3 pump shotgun / AWP sniper |
| RMB | AWP scope (two zoom levels; firing drops the scope) |
| 4 / 5 / 6 | HE grenade / smoke grenade / molotov |
| F | inspect the rifle |
| T | spray paint (drop `spray.png` in Godot's `user://` folder for your own) |
| E | use teleport pad (SURF ramps, smoke hall, back to spawn) |
| F3 / F4 / Tab / Esc | toggle autobhop / respawn / scoreboard / menu with live convar sliders |

## Things to try
* **Blood**: bullet hits spray mist and droplets, splatter the wall/floor behind the victim (decals stick to physics props and ragdolls) and corpses leave a growing pool. Toggle `blood` in the menu.
* **Performance**: the menu has `render_scale` (FSR upscaling), `shadows` and `show_fps`. Particles run at 30 fps, sounds are voice-capped, settled ragdolls freeze and decals are ring-buffered.
* **Weapons**: five guns with their own Blender models and animations. The pistol is semi-auto, the shotgun fires 9 pellets, and the AWP one-shots through thin walls. Level shadows now darken the viewmodel when you stand in shade, and fire / blasts light it warmly.
* **Molotov**: press 6. The bottle shatters on impact and the fire spreads across the floor as a flood fill (walls stop it, water refuses it), burns ~7 s and damages anything inside. A smoke grenade or an HE blast puts it out.
* **Explosions**: HE now has a fireball, shockwave ring, sparks, debris, smoke column, scorch mark and a screen flash up close.
* **Bunny-hop / strafe-jump**: `sv_airaccelerate 10` (CS:S default). Hold W, turn the mouse and press A/D in the air; watch the speedometer. Crank airaccelerate to 100+ for surf-server feel.
* **Surf**: step on the *SURF RAMPS* pad, press E, then strafe *into* the 50 degree ramp. Ramps steeper than ~45.6 degrees are not "ground", so velocity is clipped against the plane exactly like Source. Falling lands you in the pool.
* **Smoke**: *SMOKE HALL* pad (or walk east). Throw a smoke (5) down the roofed corridor: the voxel flood-fill pours along the hall. Shoot through it - bullets carve holes that slowly refill; an HE (4) blows a hole in it.
* **Havok-style physics**: HE the crate pyramid / barrel field, shoot barrels, push them, wade them through the pool (buoyancy + ripples). Crates splinter into debris, office windows shatter.
* **Wall-bangs**: wood, thin metal and glass are penetrable (see `PEN` in `scripts/util.gd`); concrete is not.
* **Mirrored viewmodel**: the AK's charging handle, carrier and ejection port are on the LEFT like the 2004 model; reload pulls the left-side handle. `cl_righthand 0` (menu) flips the whole viewmodel.
* `phys_pushscale` slider = the "over-the-top ragdoll physics" easter egg (props).

## What is where
```
blender/gen_textures.py   procedural PBR sets (albedo / normal / ORM)       -> assets/textures_src
blender/build_weapon.py   AK viewmodel: mirrored layout + idle/draw/fire/reload (60 fps, CS:S timings)
blender/build_bot.py      3rd-person bot + pivot rig, idle/walk/death clips
blender/build_props.py    barrel, crate, filing cabinet, grenades (UV'd + PBR)
blender/gen_audio.py      synthesised SFX
tools/verify_project.py   static cross-checks (names / animations / timings / res:// paths)
scripts/                  player (Source movement), weapon, bot, prop, glass, grenade, smoke (voxels), water, hud, menu, map, main
shaders/                  water.gdshader (ripples / refraction / foam), smoke.gdshader (FogVolume density grid)
```
Rebuild assets (needs `pip install bpy numpy pillow`):
```
python3 blender/gen_textures.py && python3 blender/build_weapon.py && python3 blender/build_bot.py && python3 blender/build_props.py && python3 blender/gen_audio.py
```

## Animation timing parity
Clip lengths are locked to the CS:S values and checked by `tools/verify_project.py`: AK draw 1.00 s, fire cycle 0.0995 s (600 rpm), reload 2.45 s.

## Honest scope notes (it is a demo, not the whole roadmap)
* Implemented from the concept doc: Phase 1 (movement sandbox, ladders, crouch-jump, speedometer), the AK-47 + HE/smoke arsenal, wall-bangs,
  dynamic crosshair, recoil split (70 % visible punch / 30 % hidden), Jolt props + breakables + audio-by-impulse, voxel smoke, interactive water, VGUI-style HUD/menu, waypoint bots, sprays.
* Simplified: water ripples are analytic shader rings (not a SubViewport height buffer), reflections are sky + SSR (no planar), bots are rigid-pivot rigs with patrol (no NavigationServer, no ragdoll), single-player only.
* Not in this demo: networking / lag compensation, buy menu, round loop & bomb, other weapons (M4A1 / UMP-45 reload hybrids), TrenchBroom/FuncGodot pipeline, AnimationTree 8-way blending / IK.
* The sandbox this was built in had no Godot binary, so the GDScript was parse-checked (gdtoolkit) and cross-checked against the exported assets, but **not run in the engine**. Expect to tweak a few values (viewmodel placement `weapon.gd -> _update_procedural`, smoke density, water colours) on first run.
