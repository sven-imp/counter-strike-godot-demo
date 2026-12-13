"""Procedural PBR texture sets (albedo / normal / ORM) written with numpy + PIL.
Output is authored here, then wired into Blender materials by build_models.py.
ORM packing follows glTF/Godot: R=occlusion, G=roughness, B=metallic."""
import numpy as np, os
from PIL import Image

S = 512
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures_src")
os.makedirs(OUT, exist_ok=True)

def fnoise(beta=2.0, seed=0, ax=1.0, ay=1.0):
    """Tileable fractal noise in 0..1. ax/ay stretch features along x / y (<1 = longer)."""
    rng = np.random.default_rng(seed)
    w = rng.standard_normal((S, S))
    F = np.fft.fft2(w)
    fy = np.fft.fftfreq(S)[:, None] / ay
    fx = np.fft.fftfreq(S)[None, :] / ax
    r = np.sqrt(fx**2 + fy**2); r[0, 0] = 1.0
    F *= 1.0 / (r ** (beta / 2.0))
    F[0, 0] = 0
    n = np.real(np.fft.ifft2(F))
    n -= n.min(); n /= max(n.max(), 1e-9)
    return n

def lerp(a, b, t):
    t = t[..., None]
    return np.array(a)[None, None, :] * (1 - t) + np.array(b)[None, None, :] * t

def normal_from_height(h, strength=3.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * S / 64.0
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * S / 64.0   # increases downward in image
    n = np.stack([-gx * strength, gy * strength, np.ones_like(h)], -1)   # OpenGL (+Y up) convention
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5

def save(name, albedo, height, rough, metal, ao=None, nstrength=3.0):
    if ao is None: ao = np.ones_like(height)
    def u8(a): return (np.clip(a, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(u8(albedo), "RGB").save(f"{OUT}/{name}_albedo.png")
    Image.fromarray(u8(normal_from_height(height, nstrength)), "RGB").save(f"{OUT}/{name}_normal.png")
    orm = np.stack([ao, rough, metal], -1)
    Image.fromarray(u8(orm), "RGB").save(f"{OUT}/{name}_orm.png")

yy, xx = np.mgrid[0:S, 0:S] / S

# --- gunmetal: brushed, slightly worn, anisotropic streaks along x -----------------
streak = fnoise(2.2, 1, ax=0.04, ay=1.0)
fine = fnoise(1.0, 2)
wear = fnoise(3.0, 3)
scr = (fnoise(0.2, 4, ax=0.02, ay=0.02) > 0.985).astype(float)   # sparse scratches
base = lerp((0.075, 0.08, 0.09), (0.17, 0.175, 0.185), streak * 0.7 + fine * 0.3)
base = base + scr[..., None] * 0.12
edge_wear = np.clip((wear - 0.62) * 4, 0, 1)
base = base + edge_wear[..., None] * (np.array([0.22, 0.22, 0.23]) - base)
rough = 0.34 + 0.22 * streak + 0.25 * edge_wear
metal = np.full((S, S), 0.93) - 0.1 * edge_wear
save("metal", base, streak * 0.5 + fine * 0.15 + scr * 0.3, rough, metal, ao=1 - 0.25 * (fine > 0.8), nstrength=1.5)

# --- wood: grain with warped rings -------------------------------------------------
warp = fnoise(2.5, 11, ax=0.5, ay=0.08)
fine_w = fnoise(1.3, 12, ax=0.8, ay=0.05)
v = 0.5 + 0.5 * np.sin((yy * 14 + warp * 5.5) * 2 * np.pi)
base = lerp((0.17, 0.085, 0.04), (0.40, 0.23, 0.11), v * 0.6 + fine_w * 0.4)
base *= (0.85 + 0.3 * fnoise(3, 13))[..., None]
save("wood", base, v * 0.4 + fine_w * 0.6, 0.62 + 0.2 * fine_w, np.zeros((S, S)), nstrength=2.0)

# --- crate: planks, gaps, nails, dirt ----------------------------------------------
plank_id = np.floor(yy * 4)
plank_v = (yy * 4) % 1.0
gap = ((plank_v < 0.035) | (plank_v > 0.965)).astype(float)
shift = (np.sin(plank_id * 12.9898) * 43758.5453) % 1.0
g = fnoise(2.4, 21, ax=0.5, ay=0.06)
fine_c = fnoise(1.2, 22, ax=0.7, ay=0.05)
v = 0.5 + 0.5 * np.sin(((yy * 4) * 9 + g * 4 + shift * 6) * 2 * np.pi)
base = lerp((0.30, 0.19, 0.09), (0.58, 0.41, 0.21), v * 0.5 + fine_c * 0.5)
base *= (0.8 + 0.4 * shift)[..., None]
dirt = fnoise(3.2, 23)
base *= (1 - 0.35 * np.clip(dirt - 0.5, 0, 1) * 2)[..., None]
base = base * (1 - gap[..., None]) + gap[..., None] * np.array([0.03, 0.02, 0.012])
nails = np.zeros((S, S))
for py in (0.12, 0.38, 0.62, 0.88):
    for px in (0.08, 0.92):
        nails += (((xx - px) ** 2 + (yy - py) ** 2) < 0.0004)
base = base * (1 - nails[..., None]) + nails[..., None] * np.array([0.30, 0.30, 0.31])
h = v * 0.3 + fine_c * 0.3 - gap * 0.8 + nails * 0.3
save("crate", base, h, 0.7 + 0.2 * fine_c, nails * 0.9, ao=1 - gap * 0.6, nstrength=2.5)

# --- barrel: blue enamel, rust blooms, chipped bare steel --------------------------
n1 = fnoise(2.8, 31); n2 = fnoise(1.6, 32); n3 = fnoise(3.5, 33, ax=0.4, ay=1.6)
rust = np.clip((n1 - 0.55) * 5, 0, 1) * np.clip(n3 + 0.2, 0, 1)
chip = np.clip((n2 - 0.80) * 12, 0, 1)
paint = lerp((0.06, 0.16, 0.30), (0.10, 0.22, 0.38), n2)
rust_c = lerp((0.30, 0.10, 0.04), (0.48, 0.20, 0.07), n2)
steel = np.array([0.45, 0.45, 0.47])
base = paint * (1 - rust[..., None]) + rust_c * rust[..., None]
base = base * (1 - chip[..., None]) + steel[None, None] * chip[..., None]
rough = 0.45 * (1 - rust) + 0.9 * rust
rough = rough * (1 - chip) + 0.3 * chip
metal = 0.0 * (1 - rust) + 0.15 * rust
metal = metal * (1 - chip) + 1.0 * chip
save("barrel", base, n2 * 0.4 + rust * 0.6 - chip * 0.3, rough, metal, ao=1 - 0.4 * rust, nstrength=2.0)

# --- cloth / camo for sleeves and bot uniforms -------------------------------------
c1 = fnoise(2.6, 41); c2 = fnoise(2.6, 42)
weave = 0.5 + 0.25 * np.sin(xx * 220) * np.sin(yy * 220)
camo = np.where(c1[..., None] > 0.55, np.array([0.14, 0.17, 0.10]),
        np.where(c2[..., None] > 0.5, np.array([0.21, 0.23, 0.15]), np.array([0.10, 0.12, 0.09])))
camo = camo * (0.8 + 0.4 * weave)[..., None]
save("cloth", camo, weave * 0.5 + c1 * 0.2, 0.9 * np.ones((S, S)), np.zeros((S, S)), nstrength=1.0)

# --- concrete for map greybox (used at runtime, tiled) -----------------------------
a = fnoise(2.4, 51); b = fnoise(1.0, 52); c = fnoise(3.6, 53)
base = lerp((0.30, 0.29, 0.27), (0.52, 0.50, 0.46), a * 0.6 + b * 0.4) * (0.9 + 0.2 * c)[..., None]
save("concrete", base, a * 0.5 + b * 0.5, 0.85 + 0.1 * b, np.zeros((S, S)), nstrength=2.0)


# --- parkerized receiver steel: stippled matte phosphate finish with worn spots ------
st = fnoise(0.4, 61)                       # fine stipple
pa = fnoise(2.6, 62); pb = fnoise(1.4, 63)
wearp = np.clip((pa - 0.66) * 6, 0, 1) * np.clip(pb + 0.1, 0, 1)
base = lerp((0.085, 0.092, 0.085), (0.165, 0.175, 0.155), st * 0.6 + pa * 0.4)
base = base + wearp[..., None] * (np.array([0.36, 0.36, 0.37]) - base)
scr = (fnoise(0.2, 64, ax=0.03, ay=0.03) > 0.988).astype(float)
base = base + scr[..., None] * 0.10
save("park", base, st * 0.6 + pa * 0.2 - wearp * 0.3, 0.62 + 0.15 * st - 0.3 * wearp, 0.78 + 0.22 * wearp,
     ao=1 - 0.2 * (pb > 0.85), nstrength=1.4)

# --- blued barrel / gas tube: deep blue-black, glossy, fine longitudinal scratches ----
bs = fnoise(2.4, 71, ax=0.03, ay=1.0)
bw = fnoise(3.0, 72)
wearb = np.clip((bw - 0.74) * 7, 0, 1)
base = lerp((0.012, 0.018, 0.030), (0.040, 0.050, 0.075), bs)
base = base + wearb[..., None] * (np.array([0.30, 0.30, 0.31]) - base)
save("blued", base, bs * 0.25, 0.20 + 0.14 * bs + 0.2 * wearb, 0.96 * np.ones((S, S)), nstrength=0.8)

# --- leather glove: dark pebbled grain with stitched seams ---------------------------
g1 = fnoise(0.3, 81); g2 = fnoise(1.2, 82)
grain = g1 * 0.7 + g2 * 0.3
seam = ((np.abs(((xx * 6) % 1.0) - 0.5) < 0.012)).astype(float) * ((yy * 90) % 1.0 > 0.45)
base = lerp((0.030, 0.028, 0.027), (0.070, 0.065, 0.060), grain) + seam[..., None] * 0.05
save("glove", base, grain * 0.6 + seam * 0.3, 0.58 + 0.2 * grain, np.zeros((S, S)), nstrength=2.8)

print("textures written to", os.path.abspath(OUT), sorted(os.listdir(OUT)))
