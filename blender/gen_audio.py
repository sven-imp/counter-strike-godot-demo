"""Synthesised placeholder SFX (16-bit mono 44.1 kHz WAV). Original, no samples used."""
import numpy as np, wave, os
SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def t(d): return np.arange(int(SR * d)) / SR
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def env(x, a=0.001, d=0.1, p=3.0):
    n = len(x); tt = np.arange(n) / SR
    e = np.minimum(tt / max(a, 1e-4), 1.0) * np.exp(-tt / d * p)
    return x * e
def lp(x, fc):
    a = np.exp(-2 * np.pi * fc / SR); y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x):
        s = (1 - a) * v + a * s; y[i] = s
    return y
def hp(x, fc): return x - lp(x, fc)
def sine(f, d, fend=None):
    tt = t(d); f = np.linspace(f, fend if fend else f, len(tt))
    return np.sin(2 * np.pi * np.cumsum(f) / SR)
def norm(x, g=0.9): return x / max(np.abs(x).max(), 1e-6) * g
def save(name, x):
    x = np.clip(x, -1, 1)
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())

# rifle shot: crack + body thump + tail
d = 0.45
crack = env(hp(noise(d), 1500), 0.0005, 0.03, 4)
body = env(lp(noise(d), 900), 0.0005, 0.09, 3)
thump = env(sine(140, d, 45), 0.001, 0.08, 3)
tail = env(lp(noise(d), 300), 0.01, 0.18, 3) * 0.4
save("ak_shot", norm(crack * 0.8 + body * 0.9 + thump * 1.0 + tail))
save("dry_fire", norm(env(hp(noise(0.08), 2500), 0.0005, 0.01, 4) + env(sine(900, 0.08), 0.0005, 0.01, 4) * 0.5))
# reload parts
save("mag_out", norm(env(hp(noise(0.18), 700), 0.001, 0.025, 4) + env(sine(420, 0.18, 260), 0.001, 0.03, 4) * 0.6))
save("mag_in", norm(env(hp(noise(0.20), 500), 0.001, 0.03, 4) * 0.7 + env(sine(240, 0.20, 160), 0.001, 0.05, 4) + env(sine(1100, 0.20), 0.001, 0.015, 5) * 0.4))
save("bolt_pull", norm(env(hp(lp(noise(0.25), 5000), 600), 0.002, 0.07, 3) * 0.8 + env(sine(700, 0.25, 500), 0.001, 0.03, 5) * 0.5))
save("bolt_release", norm(env(hp(noise(0.2), 900), 0.0005, 0.02, 5) + env(sine(330, 0.2, 200), 0.0005, 0.04, 4) * 0.9))
save("draw", norm(env(hp(lp(noise(0.3), 4000), 500), 0.01, 0.08, 2) * 0.6 + env(sine(520, 0.3, 380), 0.004, 0.04, 4) * 0.5))
# impacts
save("impact_concrete", norm(env(hp(noise(0.14), 1200), 0.0005, 0.02, 4) + env(lp(noise(0.14), 800), 0.0005, 0.03, 4)))
save("impact_metal", norm(env(sine(1650, 0.5), 0.0005, 0.12, 3) * 0.5 + env(sine(2470, 0.5), 0.0005, 0.09, 3) * 0.35 + env(hp(noise(0.5), 3000), 0.0005, 0.01, 5)))
save("impact_wood", norm(env(lp(noise(0.2), 1400), 0.0005, 0.035, 4) + env(sine(210, 0.2, 130), 0.001, 0.05, 4) * 0.8))
save("impact_flesh", norm(env(lp(noise(0.2), 500), 0.001, 0.04, 4) + env(sine(110, 0.2, 60), 0.001, 0.06, 4)))
# glass: many random high ticks
g = np.zeros(int(SR * 0.9))
for i in range(80):
    s0 = int(abs(rng.normal(0, 0.12)) * SR)
    f = rng.uniform(2500, 7000); L = int(SR * rng.uniform(0.01, 0.06))
    tt = np.arange(L) / SR; g[s0:s0 + L] += np.sin(2 * np.pi * f * tt) * np.exp(-tt * 90) * rng.uniform(0.2, 1.0) if s0 + L < len(g) else 0
save("glass_break", norm(g + env(hp(noise(0.9), 2000), 0.0005, 0.12, 3) * 0.6))
# props heavy hits
save("barrel_hit", norm(env(sine(95, 0.5, 70), 0.001, 0.12, 3) + env(sine(260, 0.5, 200), 0.001, 0.08, 3) * 0.5 + env(hp(noise(0.5), 1800), 0.0005, 0.01, 4) * 0.6))
save("crate_hit", norm(env(lp(noise(0.3), 900), 0.001, 0.05, 3) + env(sine(150, 0.3, 90), 0.001, 0.07, 3)))
save("wood_break", norm(env(lp(noise(0.5), 1500), 0.001, 0.09, 3) + sum(env(sine(rng.uniform(300, 900), 0.5), 0.0005, 0.02, 6) * rng.uniform(0.3, 0.8) for _ in range(5))))
# movement
save("step", norm(env(lp(noise(0.12), 700), 0.002, 0.03, 4)))
save("jump", norm(env(lp(noise(0.12), 500), 0.002, 0.04, 3) * 0.8))
save("land", norm(env(lp(noise(0.2), 500), 0.001, 0.05, 3) + env(sine(90, 0.2, 55), 0.001, 0.05, 3)))
save("ladder", norm(env(sine(1400, 0.12), 0.0005, 0.012, 5) * 0.5 + env(hp(noise(0.12), 2000), 0.0005, 0.01, 5)))
save("splash", norm(env(hp(lp(noise(0.7), 3500), 400), 0.01, 0.15, 2.5)))
save("wade", norm(env(hp(lp(noise(0.4), 2500), 300), 0.01, 0.09, 2.5) * 0.7))
# grenades
save("nade_bounce", norm(env(sine(1900, 0.25), 0.0005, 0.04, 4) * 0.4 + env(hp(noise(0.25), 1500), 0.0005, 0.015, 5) + env(sine(260, 0.25, 180), 0.001, 0.05, 4) * 0.5))
save("smoke_pop", norm(env(lp(noise(0.9), 2500), 0.003, 0.18, 2.5) + env(sine(120, 0.9, 60), 0.001, 0.1, 3) * 0.6 + env(hp(noise(0.9), 3000), 0.02, 0.4, 1.5) * 0.4))
e = env(lp(noise(1.8), 600), 0.002, 0.45, 2.5) + env(sine(55, 1.8, 28), 0.001, 0.35, 2.5) * 1.2 + env(hp(noise(1.8), 1500), 0.0005, 0.05, 4) * 0.5
save("explosion", norm(e))
# UI
save("hitmarker", norm(env(sine(1700, 0.08), 0.0005, 0.02, 4) * 0.7 + env(sine(2300, 0.08), 0.0005, 0.015, 4) * 0.4))
save("headshot", norm(env(sine(2600, 0.25), 0.0005, 0.05, 3) * 0.6 + env(sine(3900, 0.25), 0.0005, 0.03, 3) * 0.3 + env(hp(noise(0.25), 3000), 0.0005, 0.008, 5) * 0.5))
save("ui_click", norm(env(sine(800, 0.05, 1200), 0.0005, 0.01, 4)))
save("radio", norm(env(sine(1000, 0.35), 0.002, 0.2, 1.5) * (np.sign(np.sin(2 * np.pi * 14 * t(0.35))) * 0.3 + 0.7) * 0.5 + env(hp(noise(0.35), 1500), 0.002, 0.2, 1.5) * 0.15))
print(sorted(os.listdir(OUT)))

# --- molotov / fire ------------------------------------------------------------------------------
def crackles(d, n, lo=1200, g=1.0):
    x = np.zeros(int(SR * d))
    for _ in range(n):
        i = rng.integers(0, len(x) - int(SR * 0.03))
        c = env(hp(noise(0.03), lo), 0.0003, 0.006, 4) * rng.uniform(0.3, 1.0)
        x[i:i + len(c)] += c
    return x * g
save("fire_crackle", norm(crackles(0.7, 16) + env(hp(lp(noise(0.7), 2500), 300), 0.05, 0.3, 1.5) * 0.25))
save("fire_ignite", norm(env(lp(noise(1.4), 1200), 0.08, 0.5, 1.4) * 0.9 + env(sine(70, 1.4, 38), 0.02, 0.5, 2.0) * 0.7 + crackles(1.4, 18, 1500, 0.4)))
save("molotov_break", norm(env(hp(noise(0.7), 2200), 0.0005, 0.10, 3) * 0.7
                           + sum(env(sine(rng.uniform(2500, 6500), 0.7), 0.0005, 0.06, 5) * rng.uniform(0.15, 0.4) for _ in range(8))
                           + env(lp(noise(0.7), 900), 0.03, 0.25, 1.8) * 0.5))
save("pin_pull", norm(env(sine(2200, 0.12, 1500), 0.0005, 0.012, 5) * 0.5 + env(hp(noise(0.12), 2500), 0.0005, 0.01, 5) + env(sine(420, 0.12, 300), 0.001, 0.03, 4) * 0.4))
save("explosion_debris", norm(sum(env(hp(noise(0.9), 1800), 0.0005, 0.02, 5) * 0 for _ in range(1)) + crackles(0.9, 26, 1800, 1.0) * 0.8 + env(lp(noise(0.9), 600), 0.05, 0.3, 2) * 0.35))

# --- additional weapons ---------------------------------------------------------------------------
def shot(d, crack_hp, body_lp, thump_f, thump_to, tail_g, crack_d=0.03, body_d=0.09):
    return norm(env(hp(noise(d), crack_hp), 0.0005, crack_d, 4) * 0.8 + env(lp(noise(d), body_lp), 0.0005, body_d, 3) * 0.9
                + env(sine(thump_f, d, thump_to), 0.001, 0.08, 3) + env(lp(noise(d), 300), 0.01, 0.18, 3) * tail_g)
save("pistol_shot", shot(0.35, 2200, 1400, 220, 90, 0.25, 0.02, 0.05))
save("smg_shot", shot(0.30, 2000, 1200, 180, 70, 0.25, 0.02, 0.06))
save("shotgun_shot", shot(0.8, 900, 700, 80, 35, 0.8, 0.05, 0.16))
save("sniper_shot", shot(1.1, 1200, 500, 70, 30, 1.0, 0.04, 0.2))
save("shotgun_pump", norm(env(hp(noise(0.28), 700), 0.002, 0.05, 3) * 0.7 + env(sine(260, 0.28, 140), 0.001, 0.05, 4) + env(sine(1500, 0.28), 0.0005, 0.01, 5) * 0.3))
save("shell_load", norm(env(hp(noise(0.12), 1200), 0.001, 0.02, 4) * 0.6 + env(sine(900, 0.12, 600), 0.001, 0.02, 4) * 0.6))
save("bolt_cycle", norm(env(hp(noise(0.35), 600), 0.002, 0.05, 3) * 0.7 + env(sine(480, 0.35, 300), 0.002, 0.06, 4) * 0.8 + env(sine(1800, 0.35), 0.0005, 0.01, 5) * 0.3))
save("zoom", norm(env(hp(lp(noise(0.12), 4000), 800), 0.005, 0.05, 2) * 0.5 + env(sine(1200, 0.12, 1700), 0.003, 0.04, 3) * 0.4))
save("swap", norm(env(hp(lp(noise(0.25), 3500), 400), 0.01, 0.08, 2) * 0.6 + env(sine(300, 0.25, 220), 0.002, 0.05, 4) * 0.5))
