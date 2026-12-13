"""Static cross-checks (no Godot needed): every res:// path exists, every node / animation name the
scripts look up exists inside the exported .glb files, GLB animation lengths match the gameplay constants,
every sound name used in code exists as a .wav, every preload resolves."""
import json, struct, re, os, sys, glob
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
os.chdir(ROOT)
errors = []

def glb(p):
    b = open(p, 'rb').read()
    l = struct.unpack('<I', b[12:16])[0]
    return json.loads(b[20:20 + l])

def anims(j):
    out = {}
    for a in j.get('animations', []):
        out[a['name']] = max(j['accessors'][s['input']]['max'][0] for s in a['samplers'])
    return out

ak, bot = glb("assets/models/ak47.glb"), glb("assets/models/bot.glb")
ak_nodes = {n['name'] for n in ak['nodes']}
bot_nodes = {n['name'] for n in bot['nodes']}
ak_anims, bot_anims = anims(ak), anims(bot)

# nodes the scripts look up
for n in ["ViewRoot", "Bolt", "Mag", "ArmR", "ArmL", "Muzzle", "EjectPort"]:
    if n not in ak_nodes: errors.append(f"ak47.glb missing node {n}")
for n in ["Body", "Hips", "Spine", "Head", "LegL", "KneeL", "LegR", "KneeR"]:
    if n not in bot_nodes: errors.append(f"bot.glb missing node {n}")
for a in ["idle", "draw", "fire", "reload", "inspect"]:
    if a not in ak_anims: errors.append(f"ak47.glb missing animation {a}")
for a in ["idle", "walk", "death"]:
    if a not in bot_anims: errors.append(f"bot.glb missing animation {a}")

for k in ("he", "smoke", "molotov"):
    gj = glb(f"assets/models/vm_{k}.glb")
    gn = {n['name'] for n in gj['nodes']}
    for n in ["ViewRoot", "Grenade", "ArmR", "ArmL", "Wick"]:
        if n not in gn: errors.append(f"vm_{k}.glb missing node {n}")
    if abs(anims(gj).get("throw", -1) - 0.95) > 0.006: errors.append(f"vm_{k}.glb throw clip should be 0.95s")

# timing parity with gameplay constants in weapon.gd
src = open("scripts/weapon.gd").read()
def const(name):
    return float(re.search(rf"const {name}\s*:?=\s*([0-9.]+)", src).group(1))
for anim, c in (("reload", "RELOAD_TIME"), ("draw", "DRAW_TIME"), ("fire", "CYCLE")):
    want, got = const(c), ak_anims.get(anim, -1)
    tol = 0.006
    print(f"  {anim:7s} clip {got:.4f}s  vs  {c} {want}")
    if abs(want - got) > tol: errors.append(f"{anim} clip {got:.4f}s != {c} {want}")

# res:// references
scripts = glob.glob("scripts/*.gd") + glob.glob("scenes/*.tscn") + ["project.godot"]
refs = set()
for f in scripts:
    for m in re.finditer(r'res://[A-Za-z0-9_./%-]+', open(f).read()):
        refs.add(m.group(0))
for r in sorted(refs):
    p = r[len("res://"):]
    if p == "assets/audio/%s.wav":
        continue            # resolved per sound name, checked separately below
    if "%s" in p:
        for k in ("smoke", "he", "molotov"):
            if not os.path.exists(p.replace("%s", k)): errors.append(f"missing {r} ({k})")
        continue
    if not os.path.exists(p): errors.append(f"missing {r}")

# sound names used in code
snd = set()
for f in glob.glob("scripts/*.gd"):
    for m in re.finditer(r'play(?:2d|3d)\(\s*"([a-z_]+)"', open(f).read()):
        snd.add(m.group(1))
for m in re.finditer(r'\[\s*[0-9.]+,\s*"([a-z_]+)"\s*\]', src): snd.add(m.group(1))
snd |= {"impact_concrete", "impact_metal", "impact_wood", "impact_flesh"}
have = {os.path.splitext(os.path.basename(p))[0] for p in glob.glob("assets/audio/*.wav")}
for s in sorted(snd - have): errors.append(f"sound '{s}' used but no wav")
print("  sounds used:", len(snd), " wavs:", len(have))

# every shader uniform set from script exists in shader
for shader, script, names in (("shaders/water.gdshader", "scripts/water.gd", ["ripples", "time_s"]),
                               ("shaders/smoke.gdshader", "scripts/smoke.gd", ["vol_origin", "vol_size", "noise_tex", "density_tex"])):
    sh = open(shader).read()
    for n in names:
        if not re.search(rf"uniform\s+\w+\s+{n}\b", sh): errors.append(f"{shader} lacks uniform {n}")
        if f'"{n}"' not in open(script).read(): errors.append(f"{script} never sets {n}")

# preload targets
for f in glob.glob("scripts/*.gd"):
    for m in re.finditer(r'preload\("(res://[^"]+)"\)', open(f).read()):
        if not os.path.exists(m.group(1)[6:]): errors.append(f"{f}: preload target missing {m.group(1)}")

# input actions used vs defined in util.setup_input
util = open("scripts/util.gd").read()
defined = set(re.findall(r'_(?:key|mouse)\("([a-z_]+)"', util))
used = set()
for f in glob.glob("scripts/*.gd"):
    used |= set(re.findall(r'is_action_(?:pressed|just_pressed|released)\("([a-z_]+)"', open(f).read()))
    used |= set(re.findall(r'get_axis\("([a-z_]+)",\s*"([a-z_]+)"', open(f).read()) and
                [x for t in re.findall(r'get_axis\("([a-z_]+)",\s*"([a-z_]+)"', open(f).read()) for x in t])
for a in sorted(used - defined): errors.append(f"input action '{a}' used but not defined")

print("ak47 anims:", {k: round(v, 3) for k, v in ak_anims.items()})
print("bot  anims:", {k: round(v, 3) for k, v in bot_anims.items()})
print("res:// refs checked:", len(refs))
if errors:
    print("\nPROBLEMS:"); [print(" -", e) for e in errors]; sys.exit(1)
print("\nall cross-checks passed")
