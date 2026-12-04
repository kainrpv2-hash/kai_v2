"""Genere les textures (VTF + PNG) et les sons (WAV) du sceau de l'oiseau en cage.

    python3 make_assets.py

Sorties :
  ../gmod/addon/hyuga_seal/materials/hyuga_seal/*.vtf + *.vmt
  ../gmod/addon/hyuga_seal/sound/hyuga_seal/*.wav
  ../preview/assets.js  (les memes textures en PNG base64, pour la preview)

Le sceau est redessine d'apres la video de reference (1920x1080) : X vert aux
bras evases, deux volutes, deux traits effiles, contour noir.
"""
import base64
import io
import math
import os
import struct

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.join(HERE, "..", "gmod", "addon", "hyuga_seal")
MAT_DIR = os.path.join(ADDON, "materials", "hyuga_seal")
SND_DIR = os.path.join(ADDON, "sound", "hyuga_seal")
PREVIEW = os.path.join(HERE, "..", "preview")

rng = np.random.default_rng(1203)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------- le sceau

# Coordonnees de la video de reference (1920x1080), centre du X en (960, 540).
# La texture fait 2048x512 : x_tex = (x - 960) * 0.9 + 1024, y_tex = (y - 540) * 0.9 + 256
# (marge autour du dessin pour que le halo ne soit pas coupe)
SS = 2                      # sur-echantillonnage
TW, TH = 2048, 512
FILL = (104, 164, 89)       # vert du sceau mesure sur la video
OUTLINE = (22, 30, 20)


K = 0.9


def T(x, y):
    return (((x - 960) * K + 1024) * SS, ((y - 540) * K + 256) * SS)


def arm_polygon(angle_deg):
    """Un bras du X : barre qui s'affine puis s'evase en queue d'aronde a bords concaves."""
    a = math.radians(angle_deg)
    u = (math.cos(a), math.sin(a))
    n = (-u[1], u[0])
    L = 265.0

    def w(s):
        t = s / L
        base = 30 - 8 * smoothstep(0.0, 0.55, t)
        flare = 26 * max(0.0, (t - 0.55) / 0.45) ** 2.2
        return float(base + flare)

    left, right = [], []
    for k in range(41):
        s = L * k / 40
        c = (960 + u[0] * s, 540 + u[1] * s)
        left.append((c[0] + n[0] * w(s), c[1] + n[1] * w(s)))
        right.append((c[0] - n[0] * w(s), c[1] - n[1] * w(s)))
    # bout concave entre les deux pointes
    A, B = left[-1], right[-1]
    end = []
    for k in range(1, 20):
        t = k / 20
        bulge = 16 * math.sin(math.pi * t)
        end.append((A[0] + (B[0] - A[0]) * t - u[0] * bulge, A[1] + (B[1] - A[1]) * t - u[1] * bulge))
    pts = left + end + right[::-1]
    return [T(x, y) for x, y in pts]


def stroke(draw, path, widths):
    """Trace epais a largeur variable (succession de disques), pour le trait et la volute."""
    for i in range(len(path) - 1):
        (x0, y0), (x1, y1) = path[i], path[i + 1]
        w0, w1 = widths[i], widths[i + 1]
        steps = max(1, int(math.hypot(x1 - x0, y1 - y0) * 2))
        for k in range(steps + 1):
            t = k / steps
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            r = (w0 + (w1 - w0) * t) / 2
            X, Y = T(x, y)
            R = r * K * SS
            draw.ellipse((X - R, Y - R, X + R, Y + R), fill=255)


def catmull(points, n=12):
    out = []
    for i in range(len(points) - 1):
        p0 = points[max(0, i - 1)]
        p1, p2 = points[i], points[i + 1]
        p3 = points[min(len(points) - 1, i + 2)]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (p2[j] - p0[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (3 * p1[j] - p0[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(points[-1])
    return out


def side_strokes(draw, mirror):
    """Trait effile + volute d'un cote (mirror=True : cote droit)."""
    def m(p):
        return (1920 - p[0], p[1]) if mirror else p
    # trait : bord haut a y=584, il s'epaissit de 3 a 27 px vers le centre
    xs = np.linspace(106, 640, 60)
    path = [m((x, 584 + (3 + (x - 106) / 534 * 24) / 2)) for x in xs]
    widths = [3 + (x - 106) / 534 * 24 for x in xs]
    stroke(draw, path, widths)
    # volute : le trait part a droite, monte et revient vers l'exterieur, finit en bouton
    ctrl = [(630, 597.5), (690, 596), (728, 582), (740, 556), (726, 532), (698, 523), (671, 530), (657, 546), (661, 560)]
    curl = catmull(ctrl, 14)
    cw = list(np.linspace(26, 15, len(curl)))
    stroke(draw, [m(p) for p in curl], cw)
    X, Y = T(*m((662, 559)))
    R = 11 * K * SS
    draw.ellipse((X - R, Y - R, X + R, Y + R), fill=255)


def seal_mask():
    img = Image.new("L", (TW * SS, TH * SS), 0)
    d = ImageDraw.Draw(img)
    for ang in (45, 135, 225, 315):
        d.polygon(arm_polygon(ang), fill=255)
    side_strokes(d, False)
    side_strokes(d, True)
    return img


def tex_seal():
    """RGBA : remplissage vert + contour noir, comme dans la video."""
    mask = seal_mask()
    outline = mask.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(1))
    fill = mask.filter(ImageFilter.GaussianBlur(0.8))
    o = np.asarray(outline, dtype=np.float64) / 255
    f = np.asarray(fill, dtype=np.float64) / 255
    h, w = f.shape
    # leger modele : le vert s'eclaircit vers le haut de chaque forme (relief subtil)
    yy = np.linspace(0, 1, h)[:, None]
    shade = 1.06 - 0.12 * yy
    rgb = np.zeros((h, w, 3))
    for c in range(3):
        rgb[..., c] = OUTLINE[c] * (1 - f) + np.clip(FILL[c] * shade, 0, 255) * f
    rgba = np.dstack([rgb, np.maximum(o, f) * 255]).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA").resize((TW, TH), Image.LANCZOS)
    return np.asarray(im)


def tex_seal_glow():
    """Halo vert clair autour du sceau (additif), plus large que le dessin."""
    mask = seal_mask().resize((TW, TH), Image.LANCZOS)
    g1 = np.asarray(mask.filter(ImageFilter.GaussianBlur(10)), dtype=np.float64) / 255
    g2 = np.asarray(mask.filter(ImageFilter.GaussianBlur(28)), dtype=np.float64) / 255
    a = np.clip(g1 * 1.4 + g2 * 1.1, 0, 1)
    rgb = np.zeros(a.shape + (3,))
    rgb[..., 0] = 190
    rgb[..., 1] = 255
    rgb[..., 2] = 160
    # en additif, l'intensite est portee par la couleur
    rgba = np.dstack([rgb * a[..., None], a * 255]).astype(np.uint8)
    return rgba


# --------------------------------------------------------------------------- l'aura

def fbm(h, w, beta=2.2, seed=0):
    r = np.random.default_rng(seed)
    white = r.standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    spec = np.fft.fft2(white) / f ** (beta / 2.0)
    spec[0, 0] = 0
    n = np.real(np.fft.ifft2(spec))
    n -= n.min()
    return n / n.max()


def white_rgba(alpha):
    a8 = (np.clip(alpha, 0, 1) * 255 + 0.5).astype(np.uint8)
    rgba = np.empty(a8.shape + (4,), np.uint8)
    rgba[..., 0:3] = a8[..., None]      # additif : la couleur porte l'intensite
    rgba[..., 3] = a8
    return rgba


def tex_flame():
    """Langue de flamme de chakra (verticale, pointe en haut), additive."""
    W, H = 128, 256
    y, x = np.mgrid[0:H, 0:W]
    u = (x + 0.5) / W * 2 - 1
    v = 1 - (y + 0.5) / H                      # 0 en bas, 1 en haut
    n = fbm(H, W, 3.0, 5)
    width = 0.75 * (1 - v) ** 0.8 * (0.35 + 0.65 * smoothstep(0.0, 0.25, v))
    sway = 0.25 * (n - 0.5) * v
    d = np.abs(u - sway) / np.maximum(width, 1e-3)
    a = 1 - smoothstep(0.35, 1.0, d)
    a *= smoothstep(0.0, 0.12, v) * (1 - smoothstep(0.75, 1.0, v))
    a *= 0.65 + 0.35 * n
    core = (1 - smoothstep(0.0, 0.5, d)) * (1 - smoothstep(0.1, 0.6, v))
    return white_rgba(np.clip(a * 0.85 + core * 0.4, 0, 1))


def tex_glow():
    S = 128
    y, x = np.mgrid[0:S, 0:S]
    r = np.hypot((x + 0.5) / S * 2 - 1, (y + 0.5) / S * 2 - 1)
    return white_rgba(np.exp(-(r / 0.38) ** 2) * (1 - smoothstep(0.85, 1.0, r)))


def tex_spark():
    S = 32
    y, x = np.mgrid[0:S, 0:S]
    r = np.hypot((x + 0.5) / S * 2 - 1, (y + 0.5) / S * 2 - 1)
    return white_rgba(np.clip(np.exp(-(r / 0.22) ** 2) + 0.35 * np.exp(-(r / 0.6) ** 2), 0, 1) * (1 - smoothstep(0.9, 1, r)))


def tex_ring():
    S = 256
    y, x = np.mgrid[0:S, 0:S]
    r = np.hypot((x + 0.5) / S * 2 - 1, (y + 0.5) / S * 2 - 1)
    a = np.exp(-((r - 0.72) / 0.09) ** 2) * 0.9 + np.exp(-(r / 0.55) ** 2) * 0.35
    return white_rgba(a * (1 - smoothstep(0.92, 1.0, r)))


def tex_bolt():
    """Profil d'un eclair (faisceau) : coeur fin tres lumineux, halo doux."""
    W, H = 32, 64
    x = (np.arange(W) + 0.5) / W * 2 - 1
    a = np.clip(np.exp(-(x / 0.12) ** 2) + 0.45 * np.exp(-(x / 0.45) ** 2), 0, 1)
    a = a * (1 - smoothstep(0.85, 1.0, np.abs(x)))
    return white_rgba(np.repeat(a[None, :], H, axis=0))


# --------------------------------------------------------------------------- VTF 7.2 (BGRA8888)

def write_vtf(path, rgba, clamp=True):
    h, w = rgba.shape[:2]
    flags = 0x2000 | 0x0200 | (0x000C if clamp else 0)      # EIGHTBITALPHA | NOLOD | CLAMPS+T
    mips = [Image.fromarray(rgba, "RGBA")]
    while mips[-1].size != (1, 1):
        ww, hh = mips[-1].size
        mips.append(mips[-1].resize((max(1, ww // 2), max(1, hh // 2)), Image.BOX))
    hdr = bytearray(80)
    struct.pack_into("<4s2II", hdr, 0, b"VTF\0", 7, 2, 80)
    struct.pack_into("<HHIHH", hdr, 16, w, h, flags, 1, 0)
    struct.pack_into("<3f", hdr, 32, 0.5, 0.6, 0.5)
    struct.pack_into("<fIBIBBH", hdr, 48, 1.0, 12, len(mips), 0xFFFFFFFF, 0, 0, 1)
    body = bytearray()
    for m in reversed(mips):
        px = np.asarray(m, dtype=np.uint8)
        body += px[..., [2, 1, 0, 3]].tobytes()
    with open(path, "wb") as f:
        f.write(bytes(hdr) + bytes(body))


VMT_ALPHA = """"UnlitGeneric"
{{
	"$basetexture" "hyuga_seal/{name}"
	"$translucent" "1"
	"$vertexcolor" "1"
	"$vertexalpha" "1"
	"$nocull" "1"
}}
"""
VMT_ADD = """"UnlitGeneric"
{{
	"$basetexture" "hyuga_seal/{name}"
	"$additive" "1"
	"$vertexcolor" "1"
	"$vertexalpha" "1"
	"$nocull" "1"
}}
"""

TEXTURES = {
    # nom : (fonction, additif)
    "seal": (tex_seal, False),
    "seal_glow": (tex_seal_glow, True),
    "flame": (tex_flame, True),
    "glow": (tex_glow, True),
    "spark": (tex_spark, True),
    "ring": (tex_ring, True),
    "bolt": (tex_bolt, True),
}


def png_b64(rgba):
    buf = io.BytesIO()
    Image.fromarray(rgba, "RGBA").save(buf, "PNG", optimize=True)
    return base64.b64encode(buf.getvalue()).decode()


# --------------------------------------------------------------------------- sons

SR = 44100


def env(n, a, d, curve=2.0):
    e = np.ones(n)
    na = max(1, int(a * SR))
    e[:na] = np.linspace(0, 1, na) ** 1.5
    nd = max(1, int(d * SR))
    e[-nd:] *= np.linspace(1, 0, nd) ** curve
    return e


def bandpass(x, lo, hi):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= (1.0 / np.sqrt(1 + (lo / np.maximum(f, 1)) ** 4)) * (1.0 / np.sqrt(1 + (f / hi) ** 4))
    return np.fft.irfft(X, len(x))


def norm(x, peak=0.85):
    return x / (np.abs(x).max() + 1e-9) * peak


def reverb(x, decay=1.2, mix=0.3):
    n = int(decay * SR)
    ir = rng.standard_normal(n) * np.exp(-np.linspace(0, 7, n))
    ir = bandpass(ir, 200, 6000)
    m = len(x) + n
    wet = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)   # convolution rapide
    out = np.concatenate([x, np.zeros(n)])
    return out * (1 - mix) + norm(wet, np.abs(x).max()) * mix


def snd_rise():
    """Le chakra monte : souffle qui enfle, grave, et une nappe cristalline."""
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    whoosh = bandpass(rng.standard_normal(n), 300, 3500) * (t / t[-1]) ** 2
    sub = np.sin(2 * np.pi * (40 + 25 * t / t[-1]) * t) * 0.9
    shimmer = sum(np.sin(2 * np.pi * f * t + p) for f, p in [(1320, 0), (1568, 1), (1976, 2)]) * 0.05 * (t / t[-1]) ** 3
    return norm(reverb((whoosh * 0.5 + sub + shimmer) * env(n, 0.3, 0.25)), 0.85)


def snd_aura_loop():
    """Boucle : bourdonnement du chakra + flamme qui ondule. 3 s, raccord sans clic."""
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    hum = np.sin(2 * np.pi * 55 * t) + 0.5 * np.sin(2 * np.pi * 110 * t) + 0.25 * np.sin(2 * np.pi * 165.5 * t)
    fire = bandpass(rng.standard_normal(n), 400, 2500) * (0.6 + 0.4 * np.sin(2 * np.pi * 1.0 * t) * np.sin(2 * np.pi * 2.333 * t))
    x = norm(hum) * 0.55 + norm(fire) * 0.35
    k = int(0.25 * SR)
    fade = np.linspace(0, 1, k)
    x[:k] = x[:k] * fade + x[-k:] * (1 - fade)
    return norm(x[:-k], 0.6)


def snd_crackle():
    """Grésillement electrique : salves de claquements tres courts."""
    n = int(0.7 * SR)
    x = np.zeros(n)
    for _ in range(26):
        p = int(rng.uniform(0, n - 2000))
        m = int(rng.uniform(150, 900))
        burst = rng.standard_normal(m) * np.exp(-np.linspace(0, 6, m))
        x[p:p + m] += burst * rng.uniform(0.3, 1.0)
    x = bandpass(x, 1500, 9000) + 0.3 * bandpass(x, 200, 1200)
    return norm(x * env(n, 0.005, 0.2), 0.7)


def snd_seal():
    """Le sceau se grave : brulure qui grésille et note qui monte."""
    n = int(2.8 * SR)
    t = np.arange(n) / SR
    sizzle = bandpass(rng.standard_normal(n), 2500, 9000) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t))
    tone_f = 220 * (2 ** (t / t[-1]))
    tone = np.sin(2 * np.pi * np.cumsum(tone_f) / SR) * 0.4 + np.sin(2 * np.pi * np.cumsum(tone_f * 1.5) / SR) * 0.2
    x = sizzle * 0.35 + tone * env(n, 0.4, 0.3)
    return norm(reverb(x * env(n, 0.05, 0.3), 1.5, 0.35), 0.8)


def snd_flash():
    """Le sceau se referme : impact grave et resonance claire."""
    n = int(2.6 * SR)
    t = np.arange(n) / SR
    boom = np.sin(2 * np.pi * (70 - 35 * np.clip(t, 0, 1)) * t) * np.exp(-t / 0.35)
    hit = bandpass(rng.standard_normal(n), 200, 5000) * np.exp(-t / 0.05)
    bell = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, a, d in [(880, .4, 1.2), (1318, .25, .9), (1760, .15, .7)])
    return norm(reverb(boom + hit * 0.6 + bell, 1.8, 0.35), 0.9)


def snd_fade():
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    x = bandpass(rng.standard_normal(n), 300, 3000) * np.exp(-t / 0.5) * (1 - np.exp(-t / 0.05))
    x += np.sin(2 * np.pi * 55 * t) * np.exp(-t / 0.6) * 0.6
    return norm(reverb(x, 1.2, 0.3), 0.6)


SOUNDS = {
    "rise": snd_rise,
    "aura_loop": snd_aura_loop,
    "crackle": snd_crackle,
    "seal": snd_seal,
    "flash": snd_flash,
    "fade": snd_fade,
}


def write_wav(path, x, loop=False):
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    chunks = [b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, SR, SR * 2, 2, 16),
              b"data" + struct.pack("<I", len(data)) + data]
    if loop:
        # point de repere (cue) : le moteur Source boucle les .wav qui en ont un
        cue = struct.pack("<I", 1) + struct.pack("<II4sIII", 1, 0, b"data", 0, 0, 0)
        chunks.append(b"cue " + struct.pack("<I", len(cue)) + cue)
    body = b"WAVE" + b"".join(chunks)
    with open(path, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", len(body)) + body)


def main():
    os.makedirs(MAT_DIR, exist_ok=True)
    os.makedirs(SND_DIR, exist_ok=True)
    js = ["// Genere par tools/make_assets.py : memes textures que l'addon.", "window.HY_TEX = {"]
    for name, (fn, additive) in TEXTURES.items():
        rgba = fn()
        write_vtf(os.path.join(MAT_DIR, name + ".vtf"), rgba)
        with open(os.path.join(MAT_DIR, name + ".vmt"), "w", newline="\n") as f:
            f.write((VMT_ADD if additive else VMT_ALPHA).format(name=name))
        js.append('  %s: "data:image/png;base64,%s",' % (name, png_b64(rgba)))
        print("texture", name, rgba.shape)
    js.append("};")
    with open(os.path.join(PREVIEW, "assets.js"), "w", newline="\n") as f:
        f.write("\n".join(js) + "\n")
    for name, fn in SOUNDS.items():
        x = fn()
        write_wav(os.path.join(SND_DIR, name + ".wav"), x, loop=name.endswith("_loop"))
        print("son", name, "%.2fs" % (len(x) / SR))


if __name__ == "__main__":
    main()
