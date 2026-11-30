#!/usr/bin/env python3
"""ECO - procedural art generator ("cronopunk noir").

Regenerates every PNG under assets/ deterministically (fixed seeds).
Usage (from repo root):  python3 tools/art/generate_art.py [name ...]
Optional names restrict the run to some groups: sprites props tiles ui
ciudad leo eco sala nucleo final_vida final_tarde.

Only Python 3 stdlib + Pillow + numpy.  Shapes are rasterised at 4x and
downsampled with LANCZOS (box filter for tiles so they stay seamless).
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "assets"
SS = 4  # supersampling factor for every shape


# --------------------------------------------------------------------------
# colour
# --------------------------------------------------------------------------
def hx(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


C = {k: hx(v) for k, v in dict(
    ink0="#07070d", ink1="#0d0f1a", ink2="#151a2b",
    amber="#ffb347", amber2="#e08a1e", amber3="#7a4a12", brass="#c9a45c",
    cyan="#5ce1ff", scarf="#ff5a36", oxblood="#3a1420", ward="#8fb89a",
    coat="#1b1d2a", cream="#e9dcbc", hot="#ffe2a8",
).items()}


def col(c):
    return hx(c) if isinstance(c, str) else np.asarray(c, np.float32)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------
# image ops
# --------------------------------------------------------------------------
def blur(a, s, wrap=False):
    """Gaussian blur (FFT). Zero padding unless wrap (for seamless tiles)."""
    if s <= 0:
        return a
    if a.ndim == 3:
        return np.stack([blur(a[..., i], s, wrap) for i in range(a.shape[2])], -1)
    p = 0 if wrap else int(min(3 * s + 2, max(a.shape)))
    b = np.pad(a, p) if p else a
    H, W = b.shape
    fy = np.fft.fftfreq(H)[:, None]
    fx = np.fft.rfftfreq(W)[None, :]
    g = np.exp(-2 * np.pi ** 2 * s * s * (fx ** 2 + fy ** 2))
    r = np.fft.irfft2(np.fft.rfft2(b) * g, s=b.shape)
    if p:
        r = r[p:p + a.shape[0], p:p + a.shape[1]]
    return r.astype(np.float32)


def shift(a, dx, dy):
    out = np.zeros_like(a)
    h, w = a.shape[:2]
    xs0, xs1 = max(0, -dx), min(w, w - dx)
    ys0, ys1 = max(0, -dy), min(h, h - dy)
    out[ys0 + dy:ys1 + dy, xs0 + dx:xs1 + dx] = a[ys0:ys1, xs0:xs1]
    return out


def rim(m, dx, dy):
    """Edge of mask m on the side facing (-dx,-dy) direction of light."""
    return np.clip(m - shift(m, dx, dy), 0, 1)


def fbm(w, h, cell, seed, octaves=4, wrap=False, persist=0.5):
    rng = np.random.default_rng(seed)
    tot = np.zeros((h, w), np.float32)
    amp, norm, c = 1.0, 0.0, float(cell)
    for _ in range(octaves):
        c = max(c, 1.0)
        if wrap:
            gw, gh = max(1, round(w / c)), max(1, round(h / c))
            g = rng.random((gh, gw)).astype(np.float32)
            im = Image.fromarray(np.tile(g, (3, 3)), "F").resize((w * 3, h * 3), Image.BICUBIC)
            lay = np.asarray(im)[h:2 * h, w:2 * w]
        else:
            gw, gh = int(w / c) + 3, int(h / c) + 3
            g = rng.random((gh, gw)).astype(np.float32)
            im = Image.fromarray(g, "F").resize((int(gw * c), int(gh * c)), Image.BICUBIC)
            lay = np.asarray(im)[:h, :w]
        tot += amp * lay
        norm += amp
        amp *= persist
        c /= 2
    return tot / norm


def norm01(a):
    return (a - a.min()) / (a.max() - a.min() + 1e-9)


def vgrad(w, h, stops, y0=0, y1=None):
    y1 = h if y1 is None else y1
    t = (np.arange(h, dtype=np.float32) - y0) / float(y1 - y0)
    ts = [s[0] for s in stops]
    cs = np.array([col(s[1]) for s in stops])
    out = np.stack([np.interp(t, ts, cs[:, i]) for i in range(3)], -1).astype(np.float32)
    return np.broadcast_to(out[:, None, :], (h, w, 3)).copy()


def ramp(t, stops):
    ts = [s[0] for s in stops]
    cs = np.array([col(s[1]) for s in stops])
    return np.stack([np.interp(t, ts, cs[:, i]) for i in range(3)], -1).astype(np.float32)


def grid(w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    return xx + 0.5, yy + 0.5


def rdist(w, h, cx, cy, rx, ry=None):
    xx, yy = grid(w, h)
    ry = rx if ry is None else ry
    return np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)


# --------------------------------------------------------------------------
# geometry
# --------------------------------------------------------------------------
def ellipse_pts(cx, cy, rx, ry, rot=0.0, n=72, t0=0.0, t1=2 * math.pi):
    pts = []
    cr, sr = math.cos(rot), math.sin(rot)
    for i in range(n + 1 if t1 - t0 < 2 * math.pi - 1e-6 else n):
        t = t0 + (t1 - t0) * i / n
        x, y = rx * math.cos(t), ry * math.sin(t)
        pts.append((cx + x * cr - y * sr, cy + x * sr + y * cr))
    return pts


def ribbon_poly(pts, widths):
    p = np.array(pts, np.float64)
    n = len(p)
    wd = np.full(n, widths, np.float64) if np.isscalar(widths) else np.asarray(widths, np.float64)
    d = np.gradient(p, axis=0)
    d /= np.linalg.norm(d, axis=1)[:, None] + 1e-9
    nr = np.stack([-d[:, 1], d[:, 0]], 1)
    a = p + nr * wd[:, None] / 2
    b = p - nr * wd[:, None] / 2
    return [tuple(q) for q in np.vstack([a, b[::-1]])]


def bezier(p0, p1, p2, p3, n=60):
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append((u ** 3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t ** 3 * p3[0],
                    u ** 3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t ** 3 * p3[1]))
    return out


def T(ox, oy, H, flip=False):
    """unit figure coords (u right, v up, feet at 0) -> image coords."""
    def f(pts):
        return [(ox + (-u if flip else u) * H, oy - v * H) for u, v in pts]
    return f


# --------------------------------------------------------------------------
# Mask (supersampled drawing) and Layer (premultiplied float RGBA)
# --------------------------------------------------------------------------
class Mask:
    def __init__(self, w, h, ss=SS):
        self.w, self.h, self.ss = w, h, ss
        self.im = Image.new("L", (w * ss, h * ss), 0)
        self.d = ImageDraw.Draw(self.im)

    def P(self, pts):
        s = self.ss
        return [(x * s, y * s) for x, y in pts]

    def poly(self, pts, v=255):
        if len(pts) >= 3:
            self.d.polygon(self.P(pts), fill=int(v))
        return self

    def ellipse(self, cx, cy, rx, ry=None, v=255, rot=0.0):
        ry = rx if ry is None else ry
        if rot:
            return self.poly(ellipse_pts(cx, cy, rx, ry, rot, 96), v)
        s = self.ss
        self.d.ellipse([(cx - rx) * s, (cy - ry) * s, (cx + rx) * s, (cy + ry) * s], fill=int(v))
        return self

    def ring(self, cx, cy, r, width, v=255, ry=None):
        s = self.ss
        ry = r if ry is None else ry
        self.d.ellipse([(cx - r) * s, (cy - ry) * s, (cx + r) * s, (cy + ry) * s],
                       outline=int(v), width=max(1, int(round(width * s))))
        return self

    def rect(self, x0, y0, x1, y1, v=255, r=0):
        s = self.ss
        box = [min(x0, x1) * s, min(y0, y1) * s, max(x0, x1) * s, max(y0, y1) * s]
        if r:
            self.d.rounded_rectangle(box, radius=r * s, fill=int(v))
        else:
            self.d.rectangle(box, fill=int(v))
        return self

    def line(self, pts, width, v=255, caps=True):
        s = self.ss
        self.d.line(self.P(pts), fill=int(v), width=max(1, int(round(width * s))), joint="curve")
        if caps and width * s > 2:
            for p in (pts[0], pts[-1]):
                self.ellipse(p[0], p[1], width / 2, v=v)
        return self

    def ribbon(self, pts, widths, v=255):
        return self.poly(ribbon_poly(pts, widths), v)

    def arr(self):
        im = self.im.resize((self.w, self.h), Image.LANCZOS)
        return np.asarray(im, np.float32) / 255.0

    def arr_box(self):
        a = np.asarray(self.im, np.float32) / 255.0
        s = self.ss
        return a.reshape(self.h, s, self.w, s).mean(axis=(1, 3))


class Layer:
    def __init__(self, w, h, bg=None):
        self.w, self.h = w, h
        self.a = np.zeros((h, w, 4), np.float32)
        self.opaque = bg is not None
        if bg is not None:
            self.a[..., :3] = bg
            self.a[..., 3] = 1

    def over(self, m, c, k=1.0):
        m = np.clip(m * k, 0, 1)[..., None]
        c = col(c) if isinstance(c, str) else c
        self.a[..., :3] = c * m + self.a[..., :3] * (1 - m)
        self.a[..., 3:] = m + self.a[..., 3:] * (1 - m)

    def add(self, m, c, k=1.0):
        """additive light; on transparent layers falls back to 'over'."""
        c = col(c) if isinstance(c, str) else c
        if self.opaque:
            self.a[..., :3] += (m * k)[..., None] * c
        else:
            self.over(np.clip(m * k, 0, 1), c)

    def glow(self, m, c, sigma, k=1.0):
        self.add(blur(m, sigma), c, k)

    def mul(self, m, k):
        """darken by factor (1-k*m) - premultiplied, keeps alpha."""
        f = (1 - np.clip(m * k, 0, 1))[..., None]
        self.a[..., :3] *= f

    def grain(self, amt, seed):
        rng = np.random.default_rng(seed)
        n = rng.normal(0, amt, (self.h, self.w, 1)).astype(np.float32)
        self.a[..., :3] += n * self.a[..., 3:]
        self.a[..., :3] = np.maximum(self.a[..., :3], 0)

    def tonemap(self):
        rgb = self.a[..., :3]
        al = np.maximum(self.a[..., 3:], 1e-5)
        st = rgb / al
        # soft shoulder above 0.85 so additive glows bloom instead of clipping
        over = np.maximum(st - 0.85, 0)
        st = np.minimum(st, 0.85) + 0.15 * (1 - np.exp(-over / 0.15))
        self.a[..., :3] = st * al

    def image(self):
        a = self.a
        al = np.clip(a[..., 3:], 0, 1)
        rgb = np.where(al > 1e-5, a[..., :3] / np.maximum(al, 1e-5), 0)
        rgb = np.clip(rgb, 0, 1)
        if self.opaque:
            return Image.fromarray((rgb * 255 + 0.5).astype(np.uint8), "RGB")
        out = np.concatenate([rgb, al], -1)
        return Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA")

    def save(self, rel):
        path = ASSETS / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        self.tonemap()
        self.image().save(path, optimize=True)
        print("  wrote", rel)


def M(w, h):
    return Mask(w, h)


# ==========================================================================
# CHARACTER SPRITES (top-down, facing +X)
# ==========================================================================
def topdown_shade(w, h, cx, cy, r, k=0.35):
    xx, yy = grid(w, h)
    s = ((cx - xx) * 0.55 + (cy - yy) * 0.85) / r
    return (1 + k * np.clip(s, -1, 1))[..., None]


def drop_shadow(L, m, sig, k=0.6, dx=1.5, dy=2.0):
    L.over(blur(shift(m, int(round(dx)), int(round(dy))), sig), C["ink0"], k)


def sprite_vera():
    W = 64
    L = Layer(W, W)
    cx, cy = 32.0, 32.0
    coat = hx("#1b1d2a")
    shade = topdown_shade(W, W, cx, cy, 14)
    body = M(W, W).ellipse(cx - 1.5, cy, 9.5, 13.5).arr()
    arms = M(W, W)
    arms.ellipse(cx + 4.5, cy - 12.0, 5.5, 3.3, rot=math.radians(-18))
    arms.ellipse(cx + 6.5, cy + 11.5, 6.0, 3.3, rot=math.radians(24))
    am = arms.arr()
    drop_shadow(L, np.maximum(body, am), 2.0, 0.7)
    L.over(am, coat * 0.8 * shade)
    L.over(rim(am, 1, 1), hx("#4a5272"), 0.8)
    # coat with a back seam and cloth folds
    L.over(body, coat * shade)
    folds = M(W, W)
    for a in (-0.55, -0.2, 0.2, 0.55):
        folds.line([(cx - 3, cy + a * 6), (cx - 10.5, cy + a * 20)], 0.7)
    L.over(folds.arr() * body, C["ink0"], 0.45)
    L.over(rim(body, 1, 1), hx("#5a6488"), 0.9)
    L.over(rim(body, -1, -1), hx("#2a2f45"), 0.5)
    # hood
    hood_m = M(W, W).ellipse(cx + 2.5, cy, 7.6, 7.2).arr()
    L.over(blur(hood_m, 1.2), C["ink0"], 0.6)
    L.over(hood_m, hx("#202335") * topdown_shade(W, W, cx + 2, cy, 7, 0.45))
    seam = M(W, W).line([(cx - 4.5, cy), (cx + 6, cy)], 0.6).arr()
    L.over(seam * hood_m, hx("#3b4060"), 0.7)
    opening = M(W, W).ellipse(cx + 9.2, cy, 3.4, 5.0).arr() * hood_m
    L.over(opening, C["ink0"], 0.85)
    L.over(rim(hood_m, 1, 1), hx("#6a74a0"), 0.9)
    # scarf knot (tail is drawn by code)
    knot = M(W, W)
    knot.ellipse(cx + 8.8, cy + 3.8, 2.6, 2.2)
    knot.ellipse(cx + 7.0, cy + 5.6, 2.0, 1.6, rot=0.6)
    km = knot.arr()
    L.over(blur(km, 0.8), C["ink0"], 0.5)
    L.over(km, C["scarf"] * topdown_shade(W, W, cx + 8, cy + 4, 3, 0.5))
    L.over(rim(km, 1, 1), hx("#ffb08f"), 0.8)
    # eco watch on right wrist
    wx, wy = cx + 11.8, cy + 14.2
    band = M(W, W).ellipse(wx, wy, 1.9, 1.9).arr()
    L.over(band, C["brass"] * 0.9)
    face = M(W, W).ellipse(wx, wy, 1.2, 1.2).arr()
    L.glow(face, C["cyan"], 2.6, 1.6)
    L.over(face, C["cyan"] * 1.2)
    L.save("sprites/vera.png")


def clock_disc(L, W, cx, cy, r, ticks=True, face_col="#e9dcbc"):
    case = M(W, W).ellipse(cx, cy, r).arr()
    L.over(blur(case, r * 0.15), C["ink0"], 0.7)
    rd = rdist(W, W, cx - r * 0.25, cy - r * 0.3, r)
    L.over(case, ramp(np.clip(rd / 1.6, 0, 1), [(0, "#f3d898"), (0.5, "#c9a45c"), (1, "#5a3a10")]))
    face = M(W, W).ellipse(cx, cy, r * 0.82).arr()
    rf = rdist(W, W, cx - r * 0.2, cy - r * 0.2, r)
    L.over(face, ramp(np.clip(rf, 0, 1), [(0, "#f5ecd6"), (0.7, face_col), (1, "#a8946a")]))
    L.over(rim(face, -1, -1), C["ink0"], 0.35)
    if ticks:
        tk = M(W, W)
        for i in range(12):
            a = i * math.pi / 6
            r0 = r * (0.56 if i % 3 == 0 else 0.64)
            tk.line([(cx + math.cos(a) * r0, cy + math.sin(a) * r0),
                     (cx + math.cos(a) * r * 0.76, cy + math.sin(a) * r * 0.76)],
                    r * (0.13 if i % 3 == 0 else 0.08), caps=False)
        L.over(tk.arr(), hx("#2a1c12"), 0.95)
    return case


def sprite_celador():
    W = 96
    L = Layer(W, W)
    cx, cy = 48.0, 48.0
    ox = hx("#3a1420")
    sh = topdown_shade(W, W, cx, cy, 24, 0.45)
    coat = M(W, W)
    coat.ellipse(cx - 3, cy, 15, 22)
    coat.poly([(cx - 6, cy - 20), (cx - 22, cy - 16), (cx - 29, cy - 3), (cx - 29, cy + 4),
               (cx - 22, cy + 16), (cx - 6, cy + 20)])
    cm = coat.arr()
    arm = M(W, W)
    arm.ribbon([(cx + 1, cy + 16), (cx + 12, cy + 18.5), (cx + 22, cy + 19)], [8, 7, 5.5])
    arm.ellipse(cx + 3, cy - 16.5, 7, 4.5, rot=math.radians(-12))
    arm_m = arm.arr()
    drop_shadow(L, np.maximum(cm, arm_m), 3.0, 0.75, 2, 3)
    L.over(cm, ox * sh)
    # coat folds radiating to the back hem
    folds = M(W, W)
    for a in np.linspace(-0.8, 0.8, 7):
        folds.line([(cx - 8, cy + a * 10), (cx - 28, cy + a * 22)], 0.9)
    L.over(folds.arr() * cm, hx("#14060b"), 0.55)
    hem = rim(cm, -2, 0) * (grid(W, W)[0] < cx - 10)
    L.over(hem, hx("#5a2433"), 0.5)
    L.over(rim(cm, 1, 1), hx("#6b2a3c"), 0.8)
    # epaulettes
    ep = M(W, W)
    ep.rect(cx - 5, cy - 22, cx + 3, cy - 18.5, r=1)
    ep.rect(cx - 5, cy + 18.5, cx + 3, cy + 22, r=1)
    L.over(ep.arr(), C["brass"] * 0.8 * sh)
    # arms
    L.over(arm_m, ox * 0.8 * sh)
    L.over(rim(arm_m, 1, 1), hx("#6b2a3c"), 0.7)
    glove = M(W, W).ellipse(cx + 24, cy + 19, 2.8, 2.6).arr()
    L.over(glove, hx("#2a2a33"))
    # lantern
    lx, ly = cx + 29.5, cy + 19.0
    lg = M(W, W).ellipse(lx, ly, 3.2).arr()
    L.glow(lg, C["amber2"], 9, 0.9)
    L.glow(lg, C["amber"], 3.5, 1.4)
    fr = M(W, W).rect(lx - 4, ly - 4, lx + 4, ly + 4, r=1.2).arr()
    L.over(fr, hx("#6a4a1c"))
    core = M(W, W).rect(lx - 2.6, ly - 2.6, lx + 2.6, ly + 2.6, r=0.6).arr()
    L.over(core, ramp(np.clip(rdist(W, W, lx, ly, 3.2), 0, 1), [(0, "#fff1cc"), (1, "#ffb347")]))
    cross = M(W, W).line([(lx - 3, ly), (lx + 3, ly)], 0.7, caps=False).line([(lx, ly - 3), (lx, ly + 3)], 0.7, caps=False).arr()
    L.over(cross * core, hx("#6a4a1c"), 0.8)
    # high collar
    collar = M(W, W).ellipse(cx - 1, cy, 14, 14.5).arr()
    L.over(collar, hx("#24090f") * sh)
    L.over(rim(collar, 1, 1), hx("#6b2a3c"), 0.6)
    # clock head, exactly at sprite centre; crown knob points forward (+X)
    crown = M(W, W).rect(cx + 10, cy - 2, cx + 13.5, cy + 2, r=0.8).arr()
    L.over(crown, C["brass"])
    clock_disc(L, W, cx, cy, 11.0)
    L.save("sprites/celador.png")


def sprite_pendulo():
    W = 64
    L = Layer(W, W)
    cx, cy = 32.0, 32.0
    R, r_in = 22.0, 9.0
    ring = M(W, W).ellipse(cx, cy, R)
    # mounting brackets
    br = M(W, W)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        p = [(cx + math.cos(a + s) * rr, cy + math.sin(a + s) * rr) for s, rr in
             ((-0.16, R - 2), (-0.09, R + 6), (0.09, R + 6), (0.16, R - 2))]
        br.poly(p)
    bm = br.arr()
    rm = ring.arr()
    drop_shadow(L, np.maximum(rm, bm), 2.5, 0.75, 2, 2)
    L.over(bm, hx("#4a3518") * topdown_shade(W, W, cx, cy, R, 0.5))
    L.over(rim(bm, 1, 1), C["brass"], 0.5)
    xx, yy = grid(W, W)
    ang = np.arctan2(yy - cy, xx - cx)
    d = np.hypot(xx - cx, yy - cy)
    light = 0.5 + 0.5 * np.cos(ang - math.radians(225))
    t = (d - r_in) / (R - r_in)
    bevel = 0.75 + 0.35 * np.sin(np.clip(t, 0, 1) * math.pi)
    colr = ramp(np.clip(light * bevel * 0.9, 0, 1), [(0, "#3e2a10"), (0.45, "#8a6a30"), (0.8, "#c9a45c"), (1, "#f0d590")])
    L.over(rm, colr)
    # engraved grooves and deco notches
    gr = M(W, W).ring(cx, cy, 15.5, 0.6).ring(cx, cy, R - 1.6, 0.5).arr()
    L.over(gr, hx("#2a1c0c"), 0.7)
    nt = M(W, W)
    for k in range(16):
        a = k * math.pi / 8
        rr = R + 0.5
        if k % 2 == 0:
            nt.poly([(cx + math.cos(a - 0.09) * rr, cy + math.sin(a - 0.09) * rr),
                     (cx + math.cos(a) * (R - 4.5), cy + math.sin(a) * (R - 4.5)),
                     (cx + math.cos(a + 0.09) * rr, cy + math.sin(a + 0.09) * rr)])
        else:
            nt.line([(cx + math.cos(a) * 11.5, cy + math.sin(a) * 11.5),
                     (cx + math.cos(a) * 14.3, cy + math.sin(a) * 14.3)], 0.8, caps=False)
    L.over(nt.arr() * rm, hx("#1e1408"), 0.85)
    # bolts
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        bx, by = cx + math.cos(a) * 18.6, cy + math.sin(a) * 18.6
        b = M(W, W).ellipse(bx, by, 1.9).arr()
        L.over(b, hx("#2a1c0c"))
        b2 = M(W, W).ellipse(bx - 0.3, by - 0.3, 1.35).arr()
        L.over(b2, ramp(np.clip(rdist(W, W, bx - 0.8, by - 0.8, 2.2), 0, 1), [(0, "#fff0c0"), (1, "#7a5a20")]))
    # dark socket (code draws the iris)
    sock = M(W, W).ellipse(cx, cy, r_in + 0.8).arr()
    L.over(sock, hx("#2a1c0c"))
    inner = M(W, W).ellipse(cx, cy, r_in).arr()
    L.over(inner, ramp(np.clip(rdist(W, W, cx, cy, r_in), 0, 1), [(0, "#020205"), (0.7, "#07070d"), (1, "#151a2b")]))
    L.over(rim(inner, -1, -1), hx("#5a4a30"), 0.5)
    L.save("sprites/pendulo.png")


def sprite_lapso():
    W = 96
    L = Layer(W, W)
    cx = cy = 48.0
    xx, yy = grid(W, W)
    d = np.hypot(xx - cx, yy - cy) / 44.0
    th = np.arctan2(yy - cy, xx - cx)
    n = fbm(W, W, 12, 701, 3)
    sw = np.sin(5 * th + 11 * d + n * 4)
    streak = smooth(0.55, 1.0, sw) * smooth(0.15, 0.45, d) * (1 - smooth(0.8, 1.0, d))
    void_a = 1 - smooth(0.25, 0.85, d)
    colv = ramp(np.clip(d / 0.8, 0, 1), [(0, "#000000"), (0.5, "#0b0414"), (1, "#2a1040")])
    L.over(void_a, colv, 0.97)
    L.over(streak, hx("#4a2070"), 0.5)
    ringm = np.exp(-((d - 0.78) / 0.07) ** 2)
    L.over(ringm * (0.6 + 0.4 * sw), C["amber2"], 0.35)
    L.over(np.exp(-((d - 0.72) / 0.03) ** 2), hx("#000000"), 0.6)
    L.over(streak * smooth(0.5, 0.75, d), C["amber"], 0.18)
    L.grain(0.02, 702)
    L.save("sprites/lapso.png")


# ==========================================================================
# PROPS
# ==========================================================================
def prop_plate():
    W = 32
    L = Layer(W, W)
    rec = M(W, W).rect(2, 2, 30, 30, r=2).arr()
    L.over(rec, hx("#0a0b11"))
    L.over(rim(rec, -1, -1), hx("#2a2c38"), 0.6)
    pl = M(W, W).rect(4.5, 4.5, 27.5, 27.5, r=1.5).arr()
    L.over(blur(pl, 1), C["ink0"], 0.6)
    sh = topdown_shade(W, W, 16, 16, 16, 0.35)
    tex = 0.92 + 0.08 * fbm(W, W, 6, 11, 3)[..., None]
    L.over(pl, hx("#5d5a52") * sh * tex)
    L.over(rim(pl, 1, 1), hx("#a49c84"), 0.6)
    L.over(rim(pl, -1, -1), hx("#1c1b18"), 0.6)
    # engraved hourglass
    hg = M(W, W)
    hg.line([(10.5, 9), (21.5, 9)], 1.2, caps=False).line([(10.5, 23), (21.5, 23)], 1.2, caps=False)
    hg.line([(11.5, 9.5), (16, 16), (11.5, 22.5)], 0.9).line([(20.5, 9.5), (16, 16), (20.5, 22.5)], 0.9)
    hm = hg.arr()
    L.over(shift(hm, 0, 1) * pl, hx("#b0a88e"), 0.35)
    L.over(hm, hx("#24221e"), 0.9)
    sand = M(W, W).poly([(13.5, 22), (16, 18.5), (18.5, 22)]).arr()
    L.over(sand, hx("#2e2b26"), 0.8)
    for x, y in ((6.5, 6.5), (25.5, 6.5), (6.5, 25.5), (25.5, 25.5)):
        L.over(M(W, W).ellipse(x, y, 0.9).arr(), hx("#2a2824"))
    L.save("sprites/plate.png")


def prop_lever_base():
    W = 32
    L = Layer(W, W)
    base = M(W, W).rect(4, 4, 28, 28, r=3).arr()
    drop_shadow(L, base, 1.2, 0.7, 1, 1)
    L.over(base, hx("#1f2029") * topdown_shade(W, W, 16, 16, 14, 0.35))
    trim = M(W, W).rect(5.5, 5.5, 26.5, 26.5, r=2).arr() - M(W, W).rect(6.5, 6.5, 25.5, 25.5, r=1.5).arr()
    L.over(np.clip(trim, 0, 1), C["brass"], 0.55)
    L.over(rim(base, 1, 1), hx("#4a4c5c"), 0.6)
    slot = M(W, W).rect(7.5, 14.3, 24.5, 17.7, r=1.6).arr()
    L.over(slot, hx("#030306"))
    L.over(rim(slot, -1, -1), hx("#000000"), 0.6)
    L.over(rim(slot, 1, 1) * 0 + (slot - shift(slot, 0, -1)).clip(0, 1), hx("#55586a"), 0.5)
    hub = M(W, W).ellipse(16, 16, 3.3).arr()
    L.over(hub, hx("#3a3020"))
    L.over(M(W, W).ellipse(16, 16, 2.0).arr(), hx("#0a0a0e"))
    for x, y in ((7.5, 7.5), (24.5, 7.5), (7.5, 24.5), (24.5, 24.5)):
        L.over(M(W, W).ellipse(x, y, 1.0).arr(), C["brass"] * 0.7)
    for x in (9.5, 22.5):
        L.over(M(W, W).ellipse(x, 11.5, 0.7).arr(), C["brass"], 0.8)
    L.save("sprites/lever_base.png")


def prop_terminal():
    W = 32
    L = Layer(W, W)
    desk = M(W, W).rect(3, 4, 29, 28, r=2).arr()
    drop_shadow(L, desk, 1.3, 0.75, 1, 1)
    L.over(desk, hx("#1e2029") * topdown_shade(W, W, 16, 16, 14, 0.4))
    L.over(rim(desk, 1, 1), hx("#4a4e62"), 0.6)
    bez = M(W, W).rect(7, 6.5, 25, 18.5, r=1.8).arr()
    L.over(bez, hx("#0b0c10"))
    scr = M(W, W).rect(8.6, 8, 23.4, 17, r=2.2).arr()
    xx, yy = grid(W, W)
    scan = 0.82 + 0.18 * (np.sin(yy * math.pi * 1.0) > 0)
    rd = rdist(W, W, 16, 12.5, 8, 5)
    g = ramp(np.clip(rd, 0, 1), [(0, "#b8e6c4"), (0.6, "#8fb89a"), (1, "#2c4a36")]) * scan[..., None]
    L.glow(scr, C["ward"], 2.0, 0.5)
    L.over(scr, g * 0.85)
    txt = M(W, W)
    for i, ln in enumerate((9, 6, 11, 4)):
        txt.rect(10, 9.6 + i * 1.8, 10 + ln, 10.4 + i * 1.8)
    L.over(txt.arr() * scr, hx("#1c3a24"), 0.6)
    kb = M(W, W).rect(5, 20.5, 27, 26, r=1).arr()
    L.over(kb, C["brass"] * 0.55 * topdown_shade(W, W, 16, 23, 10, 0.4))
    L.over(rim(kb, 1, 1), hx("#f0d590"), 0.5)
    keys = M(W, W)
    for r_ in range(2):
        for c_ in range(8):
            keys.rect(6.5 + c_ * 2.5, 21.5 + r_ * 2.1, 8.0 + c_ * 2.5, 22.9 + r_ * 2.1, r=0.3)
    L.over(keys.arr(), hx("#191512"), 0.85)
    L.over(M(W, W).ellipse(26.2, 8, 0.7).arr(), C["amber"])
    L.glow(M(W, W).ellipse(26.2, 8, 0.7).arr(), C["amber"], 1.2, 0.8)
    L.save("sprites/terminal.png")


def prop_exit():
    W = 48
    L = Layer(W, W)
    c = 24.0
    fr = M(W, W).poly([(4, 8), (8, 4), (40, 4), (44, 8), (44, 40), (40, 44), (8, 44), (4, 40)]).arr()
    drop_shadow(L, fr, 1.6, 0.75, 1, 1)
    xx, yy = grid(W, W)
    L.over(fr, hx("#8a6a30") * topdown_shade(W, W, c, c, 20, 0.45))
    L.over(rim(fr, 1, 1), hx("#f3d898"), 0.7)
    L.over(rim(fr, -1, -1), hx("#2a1c0c"), 0.7)
    inner = M(W, W).rect(8, 8, 40, 40).arr()
    L.over(inner, hx("#2a1c0c"))
    # sunburst wedges
    ang = np.arctan2(yy - c, xx - c)
    wedge = (np.sin(ang * 16) > 0).astype(np.float32)
    burst = inner * wedge
    d = np.maximum(np.abs(xx - c), np.abs(yy - c))
    L.over(burst * smooth(10, 12, d), C["brass"] * topdown_shade(W, W, c, c, 16, 0.4), 0.75)
    # chevrons on each side pointing to the centre
    ch = M(W, W)
    for k in range(4):
        a = k * math.pi / 2
        ca, sa = math.cos(a), math.sin(a)
        for j, rr in enumerate((19.5, 16.5)):
            pts = [(rr, -4.5 + j), (rr - 3, 0), (rr, 4.5 - j)]
            ch.line([(c + x * ca - y * sa, c + x * sa + y * ca) for x, y in pts], 0.9)
    L.over(ch.arr(), hx("#f3d898"), 0.8)
    # dark centre with seam and faint amber edge
    cen = M(W, W).rect(13.5, 13.5, 34.5, 34.5, r=1).arr()
    L.over(cen, hx("#2a1c0c"))
    cen2 = M(W, W).rect(14.5, 14.5, 33.5, 33.5).arr()
    L.over(cen2, ramp(np.clip(d / 10, 0, 1), [(0, "#020205"), (1, "#0d0f1a")]))
    L.over(np.clip(cen2 - blur(cen2, 1.2), 0, 1) * 2, C["amber2"], 0.7)
    seam = M(W, W).line([(c, 14.5), (c, 33.5)], 0.6, caps=False).arr()
    L.over(seam, hx("#2e3246"), 0.8)
    for x, y in ((7, 7), (41, 7), (7, 41), (41, 41)):
        L.over(M(W, W).ellipse(x, y, 1.0).arr(), hx("#3a2a10"))
    L.save("sprites/exit.png")


# ==========================================================================
# TILES (32x32, seamless; drawn at 128 and box-downsampled)
# ==========================================================================
TN = 32
TH = TN * SS


def tile_grid():
    yy, xx = np.mgrid[0:TH, 0:TH].astype(np.float32)
    return (xx + 0.5) / SS, (yy + 0.5) / SS


def tile_save(rgb, rel):
    a = rgb.reshape(TN, SS, TN, SS, 3).mean(axis=(1, 3))
    a = np.clip(a, 0, 1)
    path = ASSETS / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8), "RGB").save(path, optimize=True)
    print("  wrote", rel)


def tmask():
    return Mask(TN, TN, SS)


def tm_hi(m):
    return np.asarray(m.im, np.float32) / 255.0


def over3(rgb, m, c, k=1.0):
    m = np.clip(m * k, 0, 1)[..., None]
    return rgb * (1 - m) + col(c) * m


def wrap_line(m, pts, width):
    """draw a polyline 9 times shifted so it wraps around tile edges."""
    for dx in (-TN, 0, TN):
        for dy in (-TN, 0, TN):
            m.line([(x + dx, y + dy) for x, y in pts], width)


def crack_path(rng, x0, y0, ang, length, steps=9):
    pts = [(x0, y0)]
    for _ in range(steps):
        ang += rng.normal(0, 0.45)
        x0 += math.cos(ang) * length / steps
        y0 += math.sin(ang) * length / steps
        pts.append((x0, y0))
    return pts


def tiles_lobby():
    u, v = tile_grid()
    chk = ((np.floor(u / 16) + np.floor(v / 16)) % 2)[..., None]
    n = fbm(TH, TH, 64, 21, 5, wrap=True)
    n2 = fbm(TH, TH, 32, 22, 4, wrap=True)
    base = chk * hx("#1e1f27") + (1 - chk) * hx("#0d0d13")
    rgb = base * (0.88 + 0.24 * n2[..., None])
    vein = np.exp(-(np.abs(n - 0.5) / 0.006)) + 0.5 * np.exp(-(np.abs(n2 - 0.47) / 0.004))
    rgb = over3(rgb, vein, "#c9a45c", 0.32)
    seam = (np.minimum(u % 16, 16 - u % 16) < 0.35) | (np.minimum(v % 16, 16 - v % 16) < 0.35)
    rgb = over3(rgb, seam.astype(np.float32), "#050508", 0.8)
    hl = ((u % 16 > 0.35) & (u % 16 < 0.7)) | ((v % 16 > 0.35) & (v % 16 < 0.7))
    rgb = over3(rgb, hl.astype(np.float32), "#3a3a48", 0.25)
    tile_save(rgb, "tiles/floor_lobby_0.png")
    rng = np.random.default_rng(23)
    m = tmask()
    m.line(crack_path(rng, 4, 20, -0.6, 13), 0.35)
    m.line(crack_path(rng, 9, 14, 0.9, 5, 4), 0.25)
    r1 = over3(rgb, tm_hi(m), "#020203", 0.9)
    r1 = over3(r1, shift(tm_hi(m), 1, 1), "#3a3a48", 0.25)
    tile_save(r1, "tiles/floor_lobby_1.png")
    m = tmask()
    for k in range(8):
        a = k * math.pi / 4
        rr = 4.2 if k % 2 == 0 else 2.6
        m.poly([(16 + math.cos(a - 0.25) * 0.9, 16 + math.sin(a - 0.25) * 0.9),
                (16 + math.cos(a) * rr, 16 + math.sin(a) * rr),
                (16 + math.cos(a + 0.25) * 0.9, 16 + math.sin(a + 0.25) * 0.9)])
    m.ring(16, 16, 5.3, 0.35)
    r2 = over3(rgb, tm_hi(m), "#c9a45c", 0.55)
    tile_save(r2, "tiles/floor_lobby_2.png")
    # wall: black lacquer with gold stepped deco inset
    w = hx("#08080d") * (0.9 + 0.2 * n2[..., None])
    m = tmask()
    for inset in (2.5, 4.0):
        m.d.rectangle([inset * SS, inset * SS, (TN - inset) * SS, (TN - inset) * SS], outline=255, width=2)
    st = tmask()
    for (cx_, cy_) in ((0, 0), (TN, 0), (0, TN), (TN, TN)):
        st.rect(cx_ - 7, cy_ - 7, cx_ + 7, cy_ + 7)
    w = over3(w, tm_hi(m) * (1 - tm_hi(st)) * 0.9, "#a8823e", 0.55)
    stp = tmask()
    for (sx, sy) in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        ox_, oy_ = (0 if sx > 0 else TN), (0 if sy > 0 else TN)
        stp.line([(ox_ + sx * 2.5, oy_ + sy * 7), (ox_ + sx * 4.5, oy_ + sy * 7), (ox_ + sx * 4.5, oy_ + sy * 4.5),
                  (ox_ + sx * 7, oy_ + sy * 4.5), (ox_ + sx * 7, oy_ + sy * 2.5)], 0.45, caps=False)
    w = over3(w, tm_hi(stp), "#a8823e", 0.55)
    fan = tmask()
    for k in range(7):
        a = math.pi + k * math.pi / 6
        fan.line([(16, 20), (16 + math.cos(a) * 7, 20 + math.sin(a) * 7)], 0.3, caps=False)
    w = over3(w, tm_hi(fan), "#a8823e", 0.18)
    tile_save(w, "tiles/wall_lobby.png")


def tiles_archive():
    u, v = tile_grid()
    strip = np.floor(u / 16)
    lx = u % 16
    even = (strip % 2 == 0)
    off = np.where(even, 0.5 * lx, 0.5 * (16 - lx))
    pv = v + off
    k = np.floor(pv / 4)
    fr = (pv / 4) - k
    kk = (k % 8).astype(int)
    rng = np.random.default_rng(31)
    tint = rng.uniform(0.72, 1.2, (2, 8)).astype(np.float32)
    hue = rng.uniform(-0.06, 0.06, (2, 8)).astype(np.float32)
    si = (strip % 2).astype(int)
    t = tint[si, kk][..., None]
    h = hue[si, kk][..., None]
    wood = hx("#2a1b11") * t + np.array([h[..., 0] * 0.4, h[..., 0] * 0.1, -h[..., 0] * 0.2]).transpose(1, 2, 0) * 0.3
    n = fbm(TH, TH, 16, 32, 4, wrap=True)
    grain = 0.85 + 0.15 * np.sin((fr * 4 + n * 3 + kk[..., ] * 1.7) * math.pi * 3)
    rgb = wood * grain[..., None] * (0.9 + 0.2 * n[..., None])
    gap = ((fr < 0.07) | (lx < 0.3) | (lx > 15.7)).astype(np.float32)
    rgb = over3(rgb, gap, "#07050a", 0.85)
    ed = ((fr > 0.07) & (fr < 0.16)).astype(np.float32)
    rgb = over3(rgb, ed, "#5a3e28", 0.18)
    wear = fbm(TH, TH, 64, 33, 3, wrap=True)
    rgb = rgb * (0.85 + 0.25 * wear[..., None])
    tile_save(rgb, "tiles/floor_archive_0.png")
    # variant: ink stain
    xx, yy = u, v
    st = smooth(0.62, 0.45, np.hypot(xx - 17, yy - 14) / 7 + (fbm(TH, TH, 8, 34, 3, wrap=True) - 0.5) * 0.9)
    r1 = rgb * (1 - 0.55 * st[..., None])
    drops = tmask().ellipse(25, 22, 0.8).ellipse(9, 24, 0.5).ellipse(27, 9, 0.6)
    r1 = over3(r1, tm_hi(drops), "#06040a", 0.6)
    tile_save(r1, "tiles/floor_archive_1.png")
    # variant: dropped index card
    m = tmask()
    m.poly(ellipse_pts(0, 0, 1, 1, 0, 4) and [(10, 12), (20, 9.5), (21.5, 16), (11.5, 18.5)])
    card = tm_hi(m)
    r2 = over3(rgb, blur(card, 3), "#000000", 0.5)
    r2 = over3(r2, card, "#4a4438", 0.95)
    ln = tmask()
    for i in range(3):
        ln.line([(12.2 + i * 0.25 - 0.0, 13.3 + i * 1.5), (19.5 + i * 0.25, 11.5 + i * 1.5)], 0.25, caps=False)
    r2 = over3(r2, tm_hi(ln), "#7a2a2a", 0.55)
    tile_save(r2, "tiles/floor_archive_2.png")
    # wall: dark wood top, brass edge, drawer-like inset panel
    nw = fbm(TH, TH, 32, 35, 4, wrap=True)
    w = hx("#150e09") * (0.85 + 0.3 * (0.5 + 0.5 * np.sin((v + nw * 6) * 1.7)))[..., None]
    m = tmask()
    m.d.rectangle([1.5 * SS, 1.5 * SS, (TN - 1.5) * SS, (TN - 1.5) * SS], outline=255, width=3)
    w = over3(w, tm_hi(m), "#8a6a30", 0.55)
    pn = tmask().rect(7, 7, 25, 25)
    pnh = tm_hi(pn)
    w = over3(w, rim_t(pnh, 1), "#050304", 0.7)
    w = over3(w, rim_t(pnh, -1), "#4a3420", 0.4)
    hdl = tmask().rect(13, 15.3, 19, 16.7, r=0.7)
    w = over3(w, tm_hi(hdl), "#a8823e", 0.6)
    tile_save(w, "tiles/wall_archive.png")


def rim_t(m, d):
    return np.clip(m - shift(m, d * 3, d * 3), 0, 1)


def tiles_ward():
    u, v = tile_grid()
    ti = np.floor(u / 8)
    tj = np.floor(v / 8)
    rng = np.random.default_rng(41)
    tv = rng.uniform(0.85, 1.12, (4, 4)).astype(np.float32)
    t = tv[tj.astype(int) % 4, ti.astype(int) % 4][..., None]
    lu, lv = u % 8, v % 8
    base = hx("#2f3d35") * t
    bev = np.clip(1 - np.minimum(lu, lv) / 1.4, 0, 1) * 0.12 - np.clip(1 - np.minimum(8 - lu, 8 - lv) / 1.4, 0, 1) * 0.12
    rgb = base * (1 + bev[..., None])
    n = fbm(TH, TH, 64, 42, 4, wrap=True)
    stain = smooth(0.52, 0.7, n)
    rgb = rgb * (1 - 0.35 * stain[..., None]) + hx("#2a2412") * 0.25 * stain[..., None]
    gl = np.exp(-((lu - 2.2) ** 2 + (lv - 2.2) ** 2) / 3.0) * 0.08
    rgb = rgb + gl[..., None] * hx("#8fb89a")
    grout = ((np.minimum(lu, 8 - lu) < 0.45) | (np.minimum(lv, 8 - lv) < 0.45)).astype(np.float32)
    rgb = over3(rgb, grout, "#0d1310", 0.92)
    rgb *= (0.92 + 0.1 * fbm(TH, TH, 8, 43, 3, wrap=True))[..., None]
    tile_save(rgb, "tiles/floor_ward_0.png")
    rng = np.random.default_rng(44)
    m = tmask()
    m.line(crack_path(rng, 6, 6, 0.7, 18, 10), 0.3)
    m.line(crack_path(rng, 13, 12, 2.2, 6, 4), 0.22)
    r1 = over3(rgb, tm_hi(m), "#060807", 0.85)
    chip = tmask().poly([(16.5, 16.5), (19.5, 16.5), (18.5, 18.6), (16.5, 19.2)])
    r1 = over3(r1, tm_hi(chip), "#141a16", 0.9)
    tile_save(r1, "tiles/floor_ward_1.png")
    xx, yy = u, v
    pud = smooth(0.95, 0.6, np.hypot((xx - 15) / 1.3, yy - 17) / 7 + (fbm(TH, TH, 8, 45, 3, wrap=True) - 0.5))
    r2 = rgb * (1 - 0.45 * pud[..., None]) + hx("#2a1a0e") * 0.2 * pud[..., None]
    rr = tmask().ring(15, 17, 7.2, 0.25)
    r2 = over3(r2, tm_hi(rr) * pud.clip(0.2, 1), "#3a2a14", 0.2)
    for (x, y, r) in ((25, 8, 0.7), (27, 10, 0.4), (6, 26, 0.6)):
        r2 = over3(r2, tm_hi(tmask().ellipse(x, y, r)), "#1a140c", 0.5)
    tile_save(r2, "tiles/floor_ward_2.png")
    # wall: dark plaster with a small-tile checker trim band
    w = hx("#141b17") * (0.85 + 0.3 * fbm(TH, TH, 16, 46, 4, wrap=True))[..., None]
    band = ((np.minimum(u, TN - u) < 4) | (np.minimum(v, TN - v) < 4))
    chk = ((np.floor(u / 2) + np.floor(v / 2)) % 2 == 0)
    w = over3(w, (band & chk).astype(np.float32), "#2a3a31", 0.55)
    w = over3(w, (band & ~chk).astype(np.float32), "#0b100d", 0.5)
    edge = ((np.abs(np.minimum(u, TN - u) - 4) < 0.3) | (np.abs(np.minimum(v, TN - v) - 4) < 0.3)) & \
           (np.minimum(u, TN - u) >= 3.7) & (np.minimum(v, TN - v) >= 3.7)
    w = over3(w, edge.astype(np.float32), "#4f6a5a", 0.5)
    tile_save(w, "tiles/wall_ward.png")


def tiles_core():
    u, v = tile_grid()
    lu, lv = u % 16, v % 16
    n = fbm(TH, TH, 32, 51, 4, wrap=True)
    rgb = np.broadcast_to(hx("#15171e"), (TH, TH, 3)) * (0.85 + 0.25 * n[..., None])
    # bar grating slots inside each 16px panel
    inside = (lu > 2) & (lu < 14) & (lv > 2) & (lv < 14)
    slot = inside & ((lv - 2.75) % 2.5 < 1.25)
    below = np.exp(-((lu - 8) ** 2 + (lv - 8) ** 2) / 40.0)
    deep = hx("#050407") + hx("#7a4a12") * 0.35 * below[..., None]
    rgb = np.where(slot[..., None], deep, rgb)
    bar_hi = inside & ((lv - 2.75) % 2.5 > 1.25) & ((lv - 2.75) % 2.5 < 1.6)
    rgb = over3(rgb, bar_hi.astype(np.float32), "#3a3c48", 0.4)
    frame_e = ((np.abs(lu - 2) < 0.3) | (np.abs(lv - 2) < 0.3)) & (lu < 14.3) & (lv < 14.3) & (lu > 1.7) & (lv > 1.7)
    rgb = over3(rgb, frame_e.astype(np.float32), "#05050a", 0.7)
    # amber light seams on panel borders (glow wraps)
    seam = ((np.minimum(lu, 16 - lu) < 0.3) | (np.minimum(lv, 16 - lv) < 0.3)).astype(np.float32)
    g = blur(seam, 4.0, wrap=True)
    rgb = rgb + hx("#e08a1e")[None, None] * (g * 0.35)[..., None]
    rgb = over3(rgb, seam, "#c47a1c", 0.55)
    rgb = over3(rgb, ((np.minimum(lu, 16 - lu) < 0.12) | (np.minimum(lv, 16 - lv) < 0.12)).astype(np.float32), "#ffb347", 0.4)
    for (x, y) in ((3.2, 3.2), (12.8, 3.2), (3.2, 12.8), (12.8, 12.8)):
        for ox_ in (0, 16):
            for oy_ in (0, 16):
                pass
    bolts = tmask()
    for ox_ in (0, 16):
        for oy_ in (0, 16):
            for (x, y) in ((1.0, 1.0),):
                bolts.ellipse(ox_ + 8, oy_ + 1.2, 0.45)
    rgb = over3(rgb, tm_hi(bolts), "#4a4c58", 0.7)
    tile_save(rgb, "tiles/floor_core_0.png")
    hot = np.exp(-((u - 24) ** 2 + (v - 8) ** 2) / 18.0)
    r1 = np.where(slot[..., None], rgb + hx("#ffb347") * 0.45 * hot[..., None], rgb)
    tile_save(r1, "tiles/floor_core_1.png")
    m = tmask()
    for i in range(3):
        y0 = 19 + i * 3.2
        m.poly([(4, y0), (8, y0 + 2.4), (12, y0), (12, y0 + 1.2), (8, y0 + 3.6), (4, y0 + 1.2)])
    r2 = over3(rgb, tm_hi(m) * (0.6 + 0.4 * fbm(TH, TH, 4, 52, 2, wrap=True)), "#7a4a12", 0.55)
    tile_save(r2, "tiles/floor_core_2.png")
    # wall: dark steel, chevron deco band, amber pilot seam
    w = np.broadcast_to(hx("#0e0f14"), (TH, TH, 3)) * (0.85 + 0.25 * n[..., None])
    cm = tmask()
    for i in range(-1, 5):
        x0 = i * 8
        cm.poly([(x0, 12), (x0 + 4, 16), (x0, 20), (x0 + 2.5, 20), (x0 + 6.5, 16), (x0 + 2.5, 12)])
    w = over3(w, tm_hi(cm), "#3a2a14", 0.7)
    lines = ((np.abs(v - 10.5) < 0.3) | (np.abs(v - 21.5) < 0.3)).astype(np.float32)
    w = over3(w, lines, "#6a5228", 0.6)
    e = ((np.minimum(u, TN - u) < 0.5) | (np.minimum(v, TN - v) < 0.5)).astype(np.float32)
    w = over3(w, e, "#030305", 0.8)
    rv = tmask()
    for x in (4, 12, 20, 28):
        rv.ellipse(x, 4, 0.6).ellipse(x, 28, 0.6)
    w = over3(w, tm_hi(rv), "#3a3c48", 0.8)
    tile_save(w, "tiles/wall_core.png")


# ==========================================================================
# FIGURES (unit coords: u right, v up, feet at 0, H = standing height)
# ==========================================================================
def fig_stand(m, x, fy, H, hood=True, walk=0.0, flip=False, v=255, lean=0.0):
    t = T(x, fy, H, flip)
    sw = walk * 0.03
    coat = [(-0.15 - sw, 0.27), (-0.1, 0.5), (-0.105, 0.64), (-0.12, 0.75), (-0.07, 0.80),
            (0.07, 0.80), (0.12, 0.75), (0.105, 0.64), (0.1, 0.5), (0.155 + sw, 0.27),
            (0.05, 0.255), (-0.04, 0.265)]
    coat = [(a + lean * b, b) for a, b in coat]
    m.poly(t(coat), v)
    for side in (-1, 1):
        sh_ = (side * 0.115 + lean * 0.77, 0.765)
        hand = (side * 0.15 + lean * 0.4 - (walk * 0.05 * side), 0.44)
        m.ribbon(t([sh_, ((sh_[0] + hand[0]) / 2 + side * 0.012, 0.6), hand]), [0.06 * H, 0.05 * H, 0.04 * H], v)
        m.poly(t(ellipse_pts(hand[0], hand[1] - 0.015, 0.022, 0.03, 0, 16)), v)
    for side in (-1, 1):
        hip = (side * 0.045 + lean * 0.3, 0.3)
        foot = (side * 0.045 + side * walk * 0.13, 0.0)
        m.ribbon(t([hip, ((hip[0] + foot[0]) / 2, 0.15), foot]), [0.058 * H, 0.05 * H, 0.045 * H], v)
        m.poly(t(ellipse_pts(foot[0] + 0.02 * (-1 if flip else 1) * 0 + 0.015, 0.012, 0.045, 0.018, 0, 20)), v)
    hx_ = lean * 0.88
    if hood:
        m.poly(t(ellipse_pts(hx_, 0.885, 0.074, 0.088, 0, 40)), v)
        m.poly(t([(hx_ - 0.07, 0.9), (hx_ - 0.035, 0.995), (hx_ + 0.04, 0.955)]), v)
        m.poly(t([(hx_ - 0.08, 0.86), (-0.125 + lean * 0.77, 0.765), (0.125 + lean * 0.77, 0.765), (hx_ + 0.08, 0.86)]), v)
    else:
        m.poly(t(ellipse_pts(hx_, 0.905, 0.058, 0.07, 0, 40)), v)
        m.poly(t([(hx_ - 0.03, 0.80), (hx_ - 0.03, 0.86), (hx_ + 0.03, 0.86), (hx_ + 0.03, 0.80)]), v)
    return t([(hx_ + 0.03, 0.79)])[0]


def scarf_tail(m, neck, H, direction, seed, length=0.55, v=255, amp=0.05):
    rng = np.random.default_rng(seed)
    ph = rng.uniform(0, 6)
    pts, wd = [], []
    for i in range(40):
        s = i / 39
        x = neck[0] + direction * length * H * s
        y = neck[1] - 0.02 * H * s + amp * H * math.sin(s * 7 + ph) * s - 0.06 * H * s * s
        pts.append((x, y))
        wd.append(0.075 * H * (1 - 0.6 * s))
    m.ribbon(pts, wd, v)
    m.ellipse(neck[0], neck[1], 0.045 * H, 0.03 * H, v=v)


def fig_sit_side(m, x, fy, H, flip=False, v=255):
    t = T(x, fy, H, flip)
    body = [(-0.10, 0.24), (-0.125, 0.33), (-0.12, 0.45), (-0.09, 0.55), (-0.04, 0.60), (0.03, 0.60),
            (0.08, 0.55), (0.10, 0.47), (0.17, 0.38), (0.23, 0.355), (0.255, 0.33), (0.265, 0.29),
            (0.25, 0.25), (0.245, 0.02), (0.295, 0.0), (0.19, 0.0), (0.195, 0.03), (0.2, 0.22),
            (0.10, 0.215), (0.0, 0.215)]
    m.poly(t(body), v)
    m.poly(t(ellipse_pts(0.045, 0.655, 0.07, 0.078, math.radians(20), 40)), v)
    m.poly(t([(-0.035, 0.66), (-0.035, 0.745), (0.03, 0.73)]), v)
    # stool
    m.poly(t([(-0.14, 0.235), (0.06, 0.235), (0.06, 0.205), (-0.14, 0.205)]), v)
    m.ribbon(t([(-0.12, 0.21), (-0.15, 0.0)]), 0.018 * H, v)
    m.ribbon(t([(0.04, 0.21), (0.07, 0.0)]), 0.018 * H, v)
    return t([(0.07, 0.585)])[0]


def fig_sit_back(m, x, seat_y, H, hood=False, cap=False, hunch=0.0, tilt=0.0, v=255):
    t = T(x, seat_y, H)
    tor = [(-0.135, 0.0), (-0.13, 0.2), (-0.11, 0.27), (-0.05, 0.305 - hunch * 0.03), (0.05, 0.305 - hunch * 0.03),
           (0.11, 0.27), (0.13, 0.2), (0.135, 0.0)]
    m.poly(t(tor), v)
    hy = 0.37 - hunch * 0.05
    hxp = tilt
    if hood:
        m.poly(t(ellipse_pts(hxp, hy + 0.01, 0.072, 0.085, tilt * 2, 40)), v)
        m.poly(t([(hxp - 0.03, hy + 0.08), (hxp + 0.01, hy + 0.115), (hxp + 0.05, hy + 0.06)]), v)
        m.poly(t([(-0.09, 0.27), (hxp - 0.075, hy - 0.01), (hxp + 0.075, hy - 0.01), (0.09, 0.27)]), v)
    else:
        m.poly(t([(hxp - 0.028, 0.27), (hxp - 0.028, hy - 0.03), (hxp + 0.028, hy - 0.03), (hxp + 0.028, 0.27)]), v)
        m.poly(t(ellipse_pts(hxp, hy + 0.02, 0.058, 0.068, tilt, 40)), v)
        if cap:
            m.poly(t(ellipse_pts(hxp, hy + 0.06, 0.066, 0.03, 0, 30)), v)
            m.poly(t(ellipse_pts(hxp + 0.005, hy + 0.075, 0.058, 0.032, 0, 30)), v)


def fig_bust_back(m, x, base_y, H, v=255):
    t = T(x, base_y, H)
    m.poly(t([(-0.44, 0), (-0.42, 0.26), (-0.36, 0.38), (-0.17, 0.46), (-0.08, 0.52), (0.08, 0.52),
              (0.17, 0.46), (0.36, 0.38), (0.42, 0.26), (0.44, 0)]), v)
    m.poly(t([(-0.08, 0.45), (-0.085, 0.6), (0.085, 0.6), (0.08, 0.45)]), v)
    m.poly(t(ellipse_pts(0.0, 0.72, 0.13, 0.155, 0, 50)), v)
    m.poly(t(ellipse_pts(0.01, 0.79, 0.135, 0.11, 0.15, 50)), v)
    m.poly(t(ellipse_pts(-0.128, 0.7, 0.016, 0.03, 0, 16)), v)
    m.poly(t(ellipse_pts(0.128, 0.7, 0.016, 0.03, 0, 16)), v)


# ==========================================================================
# CINEMATIC HELPERS
# ==========================================================================
CW, CH = 1600, 900


def deco_building(m, wm, rng, x, w, top, base, win_p=0.12, spire=0.4):
    Ht = base - top
    tiers = int(rng.integers(0, 4))
    yb = top + (Ht * rng.uniform(0.1, 0.25) if tiers else 0)
    m.rect(x, yb, x + w, base + 2)
    y = yb
    if tiers:
        th = (yb - top) / tiers
        for k in range(tiers):
            ins = w * 0.13 * (k + 1)
            m.rect(x + ins, y - th, x + w - ins, y + 1)
            y -= th
    cx = x + w / 2
    r = rng.random()
    if r < spire:
        sw = w * rng.uniform(0.05, 0.12)
        m.poly([(cx - sw, y + 1), (cx, y - Ht * rng.uniform(0.08, 0.2)), (cx + sw, y + 1)])
    elif r < spire + 0.25:
        m.line([(cx, y), (cx, y - Ht * rng.uniform(0.05, 0.14))], max(1.0, w * 0.015), caps=False)
    if wm is not None:
        cwx, cwy = rng.choice([5, 6, 7]), rng.choice([8, 9, 11])
        nx = int((w - 6) // cwx)
        ny = int((base - yb - 6) // cwy)
        p = win_p * rng.uniform(0.4, 1.6)
        for i in range(nx):
            for j in range(ny):
                if rng.random() < p:
                    wx = x + 4 + i * cwx
                    wy = yb + 5 + j * cwy
                    wm.rect(wx, wy, wx + cwx * 0.45, wy + cwy * 0.55, v=int(rng.uniform(90, 255)))
    return y


def particles(m, rng, n, x0, x1, y0, y1, lmin, lmax, wmin, wmax, vmin=80, vmax=255, dx=0.0, xs=None):
    for _ in range(n):
        if xs is not None:
            x = xs()
        else:
            x = rng.uniform(x0, x1)
        y = rng.uniform(y0, y1)
        ln = rng.uniform(lmin, lmax)
        w = rng.uniform(wmin, wmax)
        val = rng.uniform(vmin, vmax)
        if ln < w * 1.5:
            m.ellipse(x, y, w / 2, v=val)
        else:
            m.line([(x, y), (x + dx * ln, y + ln)], w, v=val)


def fog(L, seed, color, k, y0, y1, cell=220, fade=120):
    n = fbm(L.w, L.h, cell, seed, 5)
    n = norm01(n)
    yy = np.arange(L.h, dtype=np.float32)[:, None]
    prof = smooth(y0 - fade, y0 + fade, yy) * (1 - smooth(y1 - fade, y1 + fade, yy))
    L.add(np.broadcast_to(prof, (L.h, L.w)) * (0.4 + 0.9 * n), color, k)


def big_clock(L, cx, cy, r, hands=(10.1, 2.0), k=1.0, glow=True, dim=1.0):
    W, H = L.w, L.h
    disk = M(W, H).ellipse(cx, cy, r).arr()
    if glow:
        L.glow(disk, C["amber2"], r * 1.4, 0.55 * k)
        L.glow(disk, C["amber"], r * 0.35, 0.6 * k)
    rd = rdist(W, H, cx, cy, r)
    face = ramp(np.clip(rd, 0, 1), [(0, "#fff0c8"), (0.35, "#ffc870"), (0.8, "#ffb347"), (1, "#e08a1e")]) * dim
    L.over(disk, face)
    xx, yy = grid(W, H)
    ang = np.arctan2(yy - cy, xx - cx)
    burst = (np.sin(ang * 24) > 0.6) * smooth(0.25, 0.3, rd) * (1 - smooth(0.6, 0.62, rd))
    L.over(burst.astype(np.float32) * disk, C["amber2"] * dim, 0.25)
    tk = M(W, H)
    for i in range(60):
        a = i * math.pi / 30
        big = i % 5 == 0
        r0 = r * (0.78 if big else 0.86)
        tk.line([(cx + math.cos(a) * r0, cy + math.sin(a) * r0), (cx + math.cos(a) * r * 0.93, cy + math.sin(a) * r * 0.93)],
                r * (0.035 if big else 0.012), caps=False)
    tk.ring(cx, cy, r * 0.7, r * 0.012).ring(cx, cy, r * 0.96, r * 0.02)
    L.over(tk.arr(), hx("#2a1408"), 0.85)
    hm = M(W, H)
    for val, ln, wd in ((hands[0] / 12.0, 0.5, 0.06), (hands[1] / 12.0, 0.78, 0.035)):
        a = val * 2 * math.pi - math.pi / 2
        ex, ey = cx + math.cos(a) * r * ln, cy + math.sin(a) * r * ln
        px, py = -math.sin(a), math.cos(a)
        hm.poly([(cx - math.cos(a) * r * 0.1 + px * r * wd * 0.5, cy - math.sin(a) * r * 0.1 + py * r * wd * 0.5),
                 (cx + math.cos(a) * r * ln * 0.6 + px * r * wd, cy + math.sin(a) * r * ln * 0.6 + py * r * wd),
                 (ex, ey),
                 (cx + math.cos(a) * r * ln * 0.6 - px * r * wd, cy + math.sin(a) * r * ln * 0.6 - py * r * wd),
                 (cx - math.cos(a) * r * 0.1 - px * r * wd * 0.5, cy - math.sin(a) * r * 0.1 - py * r * wd * 0.5)])
    hm.ellipse(cx, cy, r * 0.05)
    L.over(hm.arr(), hx("#1a0c06"), 0.95)
    rimm = M(W, H).ring(cx, cy, r * 1.04, r * 0.08).arr()
    L.over(rimm, ramp(np.clip((yy - cy + r) / (2 * r), 0, 1)[..., None][..., 0], [(0, "#f0d590"), (0.5, "#c9a45c"), (1, "#5a3a10")]) * dim)


def rimlight(L, m, c, dx, dy, k=0.8, s=0.8):
    r = rim(m, dx, dy)
    if s:
        r = blur(r, s)
    L.over(np.clip(r * 1.6, 0, 1), c, k)


def fill_sil(L, m, c, k=1.0):
    L.over(m, c, k)


# ==========================================================================
# SCENES
# ==========================================================================
def scene_ciudad():
    W, H = CW, CH
    rng = np.random.default_rng(101)
    sky = vgrad(W, H, [(0, "#04040a"), (0.4, "#0b0d18"), (0.72, "#1a1622"), (1, "#2a1a14")])
    L0 = Layer(W, H, sky)
    cx, cy = 800, 300
    L0.add(np.exp(-rdist(W, H, cx, cy + 80, 650, 420) ** 2), C["amber3"], 0.55)
    # clouds lit from below by the tower
    n = norm01(fbm(W, H, 260, 102, 6))
    xx, yy = grid(W, H)
    cl = smooth(0.5, 0.75, n) * (1 - smooth(260, 520, yy))
    lit = np.exp(-rdist(W, H, cx, cy, 700, 400) ** 2)
    L0.over(cl * 0.85, mix3(C["ink1"], C["amber3"] * 0.9, lit))
    L0.add(cl * lit, C["amber2"], 0.18)
    st = M(W, H)
    particles(st, rng, 140, 0, W, 0, 380, 0, 0, 1.0, 2.2, 40, 200)
    L0.add(st.arr() * (1 - lit), hx("#c8d0ff"), 0.6)
    # god rays from clock
    rays = M(W, H)
    for i in range(18):
        a = i * 2 * math.pi / 18 + 0.1
        rays.poly([(cx, cy), (cx + math.cos(a - 0.04) * 1400, cy + math.sin(a - 0.04) * 1400),
                   (cx + math.cos(a + 0.04) * 1400, cy + math.sin(a + 0.04) * 1400)])
    L0.add(blur(rays.arr(), 14) * np.exp(-rdist(W, H, cx, cy, 900) ** 2), C["amber"], 0.10)
    # far skyline (two depths)
    for depth, (colr, base, hmin, hmax, wmin, wmax, wp) in enumerate([
            ("#151524", 900, 330, 520, 40, 110, 0.10), ("#0e0e19", 900, 220, 420, 60, 150, 0.14)]):
        m, wm = M(W, H), M(W, H)
        x = -20
        while x < W:
            w = rng.uniform(wmin, wmax)
            if not (600 < x + w / 2 < 1000):
                top = base - rng.uniform(hmin, hmax) * (0.8 + 0.5 * math.exp(-((x - 800) / 450) ** 2))
                deco_building(m, wm, rng, x, w, top, base, wp)
            x += w + rng.uniform(-10, 14)
        mm = m.arr()
        fogc = mix3(col(colr), C["amber3"] * 0.7, smooth(500, 900, yy) * 0.6)
        L0.over(mm, fogc)
        L0.add(wm.arr() * mm, C["amber"], 0.35 if depth == 0 else 0.55)
        L0.over(blur(rim(mm, 2, 2), 1) * lit, C["amber2"], 0.35)
    # CRONOS monolith
    tw = M(W, H)
    tw.rect(590, 600, 1010, 905)
    tw.poly([(600, 600), (640, 560), (960, 560), (1000, 600)])
    tw.rect(650, 330, 950, 562)
    tw.rect(690, 180, 910, 332)
    tw.poly([(690, 182), (735, 140), (865, 140), (910, 182)])
    tw.rect(745, 90, 855, 142)
    tw.poly([(745, 92), (800, 10), (855, 92)])
    tw.line([(800, 12), (800, -30)], 4, caps=False)
    tm = tw.arr()
    tcol = vgrad(W, H, [(0, "#14121c"), (0.4, "#0c0c15"), (1, "#0a0910")])
    L0.over(tm, tcol)
    ribs = M(W, H)
    for xr in np.arange(600, 1010, 22):
        ribs.line([(xr, 600), (xr, 900)], 2.2, caps=False)
    for xr in np.arange(660, 950, 20):
        ribs.line([(xr, 335), (xr, 560)], 2.0, caps=False)
    for xr in np.arange(700, 905, 18):
        ribs.line([(xr, 185), (xr, 330)], 1.6, caps=False)
    rb = ribs.arr() * tm
    falloff = np.exp(-rdist(W, H, cx, cy, 260, 520) ** 2)
    L0.over(rb, mix3(hx("#1c1a24"), C["amber2"], falloff * 0.6), 0.9)
    L0.over(blur(rim(tm, -3, 0) + rim(tm, 3, 0), 1.0) * tm, C["amber2"], 0.55)
    # glowing vertical time-conduits in the base
    pipes = M(W, H)
    for xr in (640, 700, 760, 840, 900, 960):
        pipes.line([(xr, 620), (xr, 900)], 3, caps=False)
    pm = pipes.arr()
    L0.glow(pm, C["amber2"], 10, 0.8)
    L0.over(pm * smooth(900, 620, yy) ** 0.5, C["amber"], 0.9)
    big_clock(L0, cx, cy, 118, hands=(10.15, 9.0))
    fog(L0, 103, C["amber3"], 0.25, 700, 950, 260, 160)
    L0.grain(0.018, 104)
    L0.save("cinematics/ciudad/layer_0.png")

    # L1: closer buildings + falling amber light
    L1 = Layer(W, H)
    m, wm = M(W, H), M(W, H)
    for (x, w, top) in ((-40, 190, 230), (150, 140, 360), (290, 170, 470), (1095, 165, 650), (1300, 120, 540),
                        (1420, 220, 170)):
        deco_building(m, wm, rng, x, w, top, 905, 0.07, spire=0.6)
    mm = m.arr()
    L1.over(mm, vgrad(W, H, [(0, "#0a0a12"), (1, "#08070c")]))
    L1.over(wm.arr() * mm, C["amber2"], 0.7)
    side = np.where(xx < 800, 1, -1)
    rimm = np.where(xx < 800, rim(mm, -2, 1), rim(mm, 2, 1))
    L1.over(blur(rimm, 1) * 1.4, C["amber2"], 0.6)
    rain = M(W, H)
    particles(rain, rng, 560, 0, W, -30, H, 5, 20, 0.9, 1.6, 50, 230,
              xs=lambda: float(np.clip(rng.normal(800, 330), 0, W)))
    rm = rain.arr()
    L1.glow(rm, C["amber2"], 3, 0.8)
    L1.over(rm, C["amber"], 0.9)
    fl = np.clip(fbm(W, H, 200, 105, 5) - 0.35, 0, 1) * smooth(620, 900, yy)
    L1.over(fl * 1.3, hx("#2a1c16"), 0.5)
    L1.grain(0.02, 106)
    L1.save("cinematics/ciudad/layer_1.png")

    # L2: rooftop ledge and Vera
    L2 = Layer(W, H)
    roof = M(W, H)
    roof.poly([(-10, 800), (1060, 790), (1060, 742), (1380, 742), (1380, 790), (1610, 795), (1610, 910), (-10, 910)])
    for x in range(40, 1040, 70):
        roof.rect(x, 772, x + 30, 800)
    roof.rect(1080, 712, 1360, 748, r=3)
    roof.poly([(1090, 714), (1220, 690), (1350, 714)])
    roof.line([(180, 800), (180, 610)], 4, caps=False)
    roof.line([(140, 660), (220, 660)], 3, caps=False)
    roof.line([(155, 630), (205, 630)], 3, caps=False)
    rfm = roof.arr()
    L2.over(rfm, hx("#06060a"))
    L2.over(blur(rim(rfm, 0, 2), 1), C["amber2"], 0.7)
    fv = M(W, H)
    neck = fig_stand(fv, 1225, 696, 265, hood=True, lean=0.03)
    vm = fv.arr()
    L2.over(vm, hx("#07070c"))
    L2.over(blur(rim(vm, 3, 0), 1.2) * 1.5, C["amber2"], 0.8)
    L2.over(blur(rim(vm, 0, 3), 1.0), C["amber3"], 0.5)
    sc = M(W, H)
    scarf_tail(sc, (neck[0] - 4, neck[1] + 6), 265, 1, 107, 0.5, amp=0.06)
    sm = sc.arr()
    L2.glow(sm, C["scarf"], 6, 0.25)
    L2.over(sm, mix3(hx("#b33a20"), C["scarf"], np.clip((xx - 1200) / 160, 0, 1)))
    L2.over(blur(rim(sm, 0, 2), 0.8), hx("#ffa070"), 0.6)
    bok = M(W, H)
    particles(bok, rng, 26, 0, W, 0, H, 0, 0, 4, 10, 40, 140)
    L2.add(blur(bok.arr(), 2.5), C["amber"], 0.5)
    L2.grain(0.02, 108)
    L2.save("cinematics/ciudad/layer_2.png")


def mix3(a, b, t):
    t = np.asarray(t, np.float32)
    if t.ndim == 2:
        t = t[..., None]
    return a * (1 - t) + b * t


def scene_leo():
    W, H = CW, CH
    rng = np.random.default_rng(201)
    xx, yy = grid(W, H)
    wall = vgrad(W, H, [(0, "#06070c"), (0.6, "#0d0f1a"), (0.78, "#10121d"), (1, "#0a0a12")])
    L0 = Layer(W, H, wall)
    tex = fbm(W, H, 90, 202, 5)
    L0.a[..., :3] *= (0.85 + 0.3 * tex)[..., None]
    L0.over((np.abs(yy - 690) < 2).astype(np.float32), hx("#1a1d2c"), 0.8)
    L0.over((yy > 692).astype(np.float32), hx("#090a10"), 0.6)
    # window, upper left
    wx0, wy0, wx1, wy1 = 200, 110, 520, 520
    win = M(W, H).rect(wx0, wy0, wx1, wy1).arr()
    skyw = vgrad(W, H, [(0, "#4a5a78"), (0.5, "#2a3450"), (1, "#1c2236")], wy0, wy1)
    L0.glow(win, hx("#5a6a8c"), 60, 0.35)
    L0.over(win, skyw)
    sil = M(W, H)
    x = wx0 - 10
    rr = np.random.default_rng(203)
    while x < wx1:
        w = rr.uniform(25, 60)
        deco_building(sil, None, rr, x, w, wy1 - rr.uniform(60, 220), wy1, 0)
        x += w
    L0.over(sil.arr() * win, hx("#141a2a"), 0.95)
    mull = M(W, H)
    mull.d.rectangle([wx0 * 4, wy0 * 4, wx1 * 4, wy1 * 4], outline=255, width=56)
    mull.rect((wx0 + wx1) / 2 - 6, wy0, (wx0 + wx1) / 2 + 6, wy1)
    mull.rect(wx0, (wy0 + wy1) / 2 - 6, wx1, (wy0 + wy1) / 2 + 6)
    mull.rect(wx0 - 30, wy1, wx1 + 30, wy1 + 22)
    L0.over(mull.arr(), hx("#07080d"))
    # light shafts
    sh = M(W, H)
    sh.poly([(wx0 + 20, wy0 + 10), (wx1 - 10, wy0 + 10), (1250, 900), (640, 900)], v=255)
    shm = blur(sh.arr(), 40) * (1 - smooth(500, 900, yy) * 0.5)
    dust = M(W, H)
    particles(dust, rng, 260, 250, 1200, 150, 880, 0, 0, 1.2, 2.6, 60, 255)
    L0.add(shm, hx("#5a6a8c"), 0.22)
    L0.add(dust.arr() * blur(sh.arr(), 8) * shm * 2, hx("#b8c8e8"), 0.8)
    # wall clock (stopped) on the right
    ck = M(W, H).ellipse(1300, 230, 46).arr()
    L0.over(ck, hx("#11131c"))
    L0.over(M(W, H).ring(1300, 230, 46, 3).arr(), hx("#3a3020"), 0.8)
    L0.over(M(W, H).line([(1300, 230), (1300, 196)], 3).line([(1300, 230), (1322, 240)], 3).arr(), hx("#3a3020"), 0.9)
    # amber source in ceiling darkness
    L0.add(np.exp(-rdist(W, H, 1040, -40, 260, 160) ** 2), C["amber2"], 0.4)
    L0.grain(0.02, 204)
    L0.save("cinematics/leo/layer_0.png")

    L1 = Layer(W, H)
    bed = M(W, H)
    bed.rect(430, 610, 1310, 680, r=8)
    bed.rect(400, 420, 432, 840)
    bed.rect(1300, 560, 1325, 840)
    bed.rect(440, 680, 456, 840).rect(1280, 680, 1296, 840)
    bed.rect(400, 440, 470, 452).rect(400, 520, 470, 530)
    for xb in range(410, 470, 14):
        bed.rect(xb, 440, xb + 4, 610)
    bm = bed.arr()
    L1.over(bm, hx("#0b0c13"))
    L1.over(blur(rim(bm, 2, 2), 1.2), hx("#4a5a78"), 0.6)
    sheet = M(W, H)
    pts = [(470, 612), (500, 575), (560, 548), (640, 540), (720, 550), (800, 556), (880, 560), (980, 566),
           (1080, 572), (1180, 570), (1225, 552), (1258, 566), (1300, 612)]
    sheet.poly(pts + [(1300, 640), (470, 640)])
    sm = sheet.arr()
    shcol = vgrad(W, H, [(0, "#2a3248"), (1, "#151a2b")], 540, 640)
    L1.over(sm, shcol)
    fold = M(W, H)
    for i in range(7):
        x0 = 640 + i * 90
        fold.line(bezier((x0, 560), (x0 + 30, 590), (x0 + 10, 610), (x0 + 50, 640), 20), 2)
    L1.over(fold.arr() * sm, hx("#0c0e18"), 0.6)
    L1.over(blur(rim(sm, 2, 3), 1.5), hx("#6a7a9c"), 0.6)
    pil = M(W, H).ellipse(510, 590, 70, 26, rot=-0.08).arr()
    L1.over(pil, hx("#2e3650"))
    L1.over(blur(rim(pil, 2, 2), 1.5), hx("#7a8aac"), 0.6)
    head = M(W, H)
    head.ellipse(530, 556, 36, 27, rot=0.1)
    head.poly([(540, 532), (551, 516), (558, 534)])
    head.poly([(556, 540), (575, 548), (568, 566), (555, 566)])
    head.ellipse(505, 556, 26, 25)
    head.poly([(570, 566), (612, 548), (612, 575), (570, 580)])
    hm = head.arr()
    L1.over(hm, hx("#0a0a10"))
    L1.over(blur(rim(hm, 2, 3), 1.0) * 1.4, hx("#8a9abc"), 0.7)
    arm = M(W, H)
    arm.ribbon(bezier((610, 548), (700, 560), (780, 575), (870, 585), 30), np.linspace(34, 22, 31))
    arm.ellipse(884, 588, 20, 13, rot=0.2)
    am = arm.arr()
    L1.over(am, hx("#0f1018"))
    tube_pts = bezier((812, 575), (830, 420), (930, 260), (1000, -20), 120)
    tb = M(W, H).ribbon(tube_pts, 6).arr()
    L1.glow(tb, C["amber2"], 24, 0.5)
    L1.glow(tb, C["amber"], 6, 0.9)
    L1.over(tb, ramp(np.clip(yy / 600, 0, 1), [(0, "#ffe2a8"), (1, "#ffb347")]))
    drops = M(W, H)
    for i in range(14):
        p = tube_pts[int(rng.uniform(5, 115))]
        drops.ellipse(p[0], p[1], rng.uniform(4, 7))
    dm = drops.arr()
    L1.glow(dm, C["amber"], 8, 0.9)
    L1.over(dm, C["hot"])
    glowarm = np.exp(-rdist(W, H, 812, 575, 160, 110) ** 2)
    L1.over(np.clip(am * glowarm * 1.4, 0, 1), C["amber2"], 0.55)
    L1.over(np.clip(sm * glowarm, 0, 1), C["amber2"], 0.35)
    cath = M(W, H).rect(800, 566, 826, 582, r=3).arr()
    L1.over(cath, C["brass"])
    L1.grain(0.02, 205)
    L1.save("cinematics/leo/layer_1.png")

    L2 = Layer(W, H)
    rail = M(W, H)
    rail.rect(-20, 812, 1620, 846, r=16)
    for xb in (90, 420, 760, 1100, 1430):
        rail.rect(xb, 830, xb + 26, 910)
    rm = blur(rail.arr(), 9)
    L2.over(rm, hx("#050509"), 0.97)
    L2.over(blur(rail.arr() * (np.abs(yy - 818) < 4), 6) * 2, C["amber3"], 0.6)
    cur = np.clip((xx - 1330) / 70, 0, 1) * (0.75 + 0.25 * np.sin(xx / 26 + np.sin(yy / 140) * 1.4))
    cur = blur(cur.astype(np.float32), 6)
    L2.over(cur, mix3(hx("#12060b"), hx("#2a0e18"), 0.5 + 0.5 * np.sin(xx / 26)), 0.97)
    L2.grain(0.02, 206)
    L2.save("cinematics/leo/layer_2.png")


def arm_masks(W, H, origin, theta, pivot_rot=0.0):
    """forearm + fist in an arm frame (s along arm toward the hand, t across).
    pivot_rot rotates the whole arm about the (off-screen) elbow."""
    ox, oy = origin
    ca, sa = math.cos(theta), math.sin(theta)
    cp, sp = math.cos(pivot_rot), math.sin(pivot_rot)

    def tf(pts):
        out = []
        for s_, t_ in pts:
            s0 = s_ + 1100
            s2, t2 = s0 * cp - t_ * sp - 1100, s0 * sp + t_ * cp
            out.append((ox + s2 * ca - t2 * sa, oy + s2 * sa + t2 * ca))
        return out

    def hw(s_):
        return 118 + (-s_) / 900 * 32 if s_ < 0 else 118 - s_ * 0.15
    S = np.linspace(-1300, 40, 34)
    top = [(s_, -hw(s_)) for s_ in S]
    bot = [(s_, hw(s_)) for s_ in S]
    front = []
    for i, tc in enumerate((-98, -33, 33, 98)):
        for a in np.linspace(-math.pi / 2, math.pi / 2, 11):
            front.append((300 + (14 if i in (1, 2) else 0) + 34 * math.cos(a), tc + 32 * math.sin(a)))
    arm = top + [(70, -112), (150, -124), (235, -130)] + front + [(235, 130), (150, 124), (70, 112)] + bot[::-1]
    thumb = [(60, -105), (140, -150), (215, -170), (262, -160), (268, -138), (200, -122), (120, -112)]
    lines = [[(225, tc), (318, tc)] for tc in (-65, 0, 65)]
    return tf, arm, thumb, lines


def scene_eco():
    W, H = CW, CH
    rng = np.random.default_rng(301)
    xx, yy = grid(W, H)
    bg = ramp(np.clip(rdist(W, H, 800, 430, 1000, 700), 0, 1), [(0, "#141a2b"), (0.6, "#0b0d17"), (1, "#050508")])
    L0 = Layer(W, H, bg)
    gm = M(W, H)
    for (gx, gy, gr, nt) in ((260, 220, 210, 24), (1360, 700, 260, 30), (1300, 120, 120, 16), (170, 760, 150, 18)):
        gear_outline(gm, gx, gy, gr, nt, 18)
    L0.over(blur(gm.arr(), 6), hx("#3a2c18"), 0.35)
    arcs = M(W, H)
    for r in (300, 380, 470, 560):
        arcs.ring(800, 430, r, 1.4)
    L0.over(blur(arcs.arr(), 1.5), C["cyan"], 0.08)
    L0.add(np.exp(-rdist(W, H, 780, 450, 420, 380) ** 2), C["cyan"], 0.22)
    L0.add(np.exp(-rdist(W, H, 780, 450, 160) ** 2), C["cyan"], 0.25)
    L0.grain(0.02, 302)
    L0.save("cinematics/eco/layer_0.png")

    theta = math.atan2(-0.62, 1.0)
    origin = (760, 470)
    # L1: echo afterimages
    L1 = Layer(W, H)
    for pr, a in ((-0.05, 0.34), (-0.1, 0.25), (-0.15, 0.17), (-0.2, 0.11), (0.06, 0.2), (0.12, 0.1)):
        tf, arm, th_, _ = arm_masks(W, H, origin, theta, pr)
        mm = M(W, H).poly(tf(arm)).poly(tf(th_)).arr()
        L1.over(mm, C["cyan"], a * 0.3)
        L1.over(blur(np.clip(mm - blur(mm, 4), 0, 1) * 3, 1.5), C["cyan"], a * 1.6)
        wc_ = tf([(0, 0)])[0]
        L1.over(M(W, H).ring(wc_[0], wc_[1], 120, 5).arr(), C["cyan"], a * 1.4)
    trails = M(W, H)
    for i in range(22):
        r = rng.uniform(150, 520)
        a0 = rng.uniform(0, 2 * math.pi)
        da = rng.uniform(0.3, 1.1)
        trails.line(ellipse_pts(780, 450, r, r * 0.9, 0, 40, a0, a0 + da), rng.uniform(1.5, 4), v=rng.uniform(80, 255))
    tm = trails.arr()
    L1.glow(tm, C["cyan"], 6, 0.5)
    L1.over(tm, C["cyan"], 0.55)
    L1.grain(0.015, 303)
    L1.save("cinematics/eco/layer_1.png")

    # L2: the real arm and the Eco
    L2 = Layer(W, H)
    tf, arm, th_, flines = arm_masks(W, H, origin, theta)
    am = M(W, H).poly(tf(arm)).arr()
    thm = M(W, H).poly(tf(th_)).arr()
    full = np.clip(am + thm, 0, 1)
    cl = np.exp(-rdist(W, H, 780, 450, 380) ** 2)
    skin = mix3(hx("#0e0c12"), hx("#2a5a6a"), cl * 0.9)
    L2.over(full, skin)
    L2.over(blur(np.clip(thm - shift(thm, 0, 6), 0, 1), 2), hx("#07070c"), 0.8)
    L2.over(blur(rim(full, 2, 4), 1.5) * 1.4, C["cyan"], 0.75)
    fl_ = M(W, H)
    for ln in flines:
        fl_.line(tf(ln), 5)
    L2.over(blur(fl_.arr(), 1.2), hx("#05060a"), 0.8)
    kh = M(W, H)
    for tc in (-98, -33, 33, 98):
        kh.ellipse(*tf([(255 + (14 if abs(tc) < 50 else 0), tc)])[0], 16, 10)
    L2.over(blur(kh.arr(), 6), C["cyan"], 0.25)
    # sleeve (coat) + scarf hint
    sleeve = M(W, H).poly(tf([(-1400, -210), (-520, -185), (-485, -60), (-500, 60), (-520, 195), (-1400, 225)])).arr()
    L2.over(sleeve, hx("#12131c"))
    L2.over(blur(rim(sleeve, -3, 3), 1.5), hx("#4a5478"), 0.7)
    cuff = M(W, H).ribbon(tf([(-510, -180), (-485, -60), (-495, 60), (-512, 192)]), 18).arr()
    L2.over(cuff, hx("#262838"))
    sc = M(W, H).ribbon(bezier((-60, 700), (120, 760), (160, 860), (380, 940), 40), np.linspace(60, 90, 41)).arr()
    sc = blur(sc, 5)
    L2.over(sc, mix3(hx("#4a140c"), C["scarf"], 0.55), 0.95)
    # strap
    strap = M(W, H).poly(tf([(-70, -160), (70, -160), (70, 160), (-70, 160)])).arr() * smooth(0, 0.5, am + blur(am, 6))
    L2.over(strap, hx("#1a120c"))
    stitch = M(W, H)
    for s in (-58, 58):
        for t in np.arange(-150, 150, 14):
            stitch.line(tf([(s, t), (s, t + 7)]), 1.6, caps=False)
    L2.over(stitch.arr() * strap, hx("#6a5030"), 0.7)
    # watch case and face
    wc = tf([(0, 0)])[0]
    lugs = M(W, H)
    for sgn in (-1, 1):
        lugs.poly(tf([(-50, sgn * 100), (50, sgn * 100), (40, sgn * 150), (-40, sgn * 150)]))
    L2.over(lugs.arr(), hx("#8a6a30"))
    caseo = M(W, H).ellipse(wc[0], wc[1], 128).arr()
    L2.over(blur(caseo, 10), hx("#000000"), 0.6)
    L2.over(caseo, ramp(np.clip(rdist(W, H, wc[0] - 50, wc[1] - 60, 200), 0, 1), [(0, "#fff0c0"), (0.4, "#c9a45c"), (1, "#3a2408")]))
    kn_ = M(W, H)
    for i in range(90):
        a = i * 2 * math.pi / 90
        kn_.line([(wc[0] + math.cos(a) * 120, wc[1] + math.sin(a) * 120), (wc[0] + math.cos(a) * 128, wc[1] + math.sin(a) * 128)], 1.6, caps=False)
    L2.over(kn_.arr(), hx("#2a1a08"), 0.5)
    crown = M(W, H).poly(tf([(-18, -132), (18, -132), (16, -150), (-16, -150)])).arr()
    L2.over(crown, C["brass"])
    face = M(W, H).ellipse(wc[0], wc[1], 104).arr()
    fr = rdist(W, H, wc[0], wc[1], 104)
    L2.glow(face, C["cyan"], 40, 0.7)
    L2.over(face, ramp(np.clip(fr, 0, 1), [(0, "#d8fbff"), (0.4, "#8eeeff"), (0.85, "#5ce1ff"), (1, "#1e7a95")]))
    # exposed gear cut-out (lower part of dial)
    cut = M(W, H).ellipse(wc[0] + 22, wc[1] + 38, 46).arr()
    L2.over(cut, hx("#0b1418"))
    g = M(W, H)
    gear_solid(g, wc[0] + 8, wc[1] + 46, 30, 14)
    gear_solid(g, wc[0] + 50, wc[1] + 24, 20, 10)
    gear_solid(g, wc[0] + 36, wc[1] + 70, 15, 8)
    gm2 = g.arr() * cut
    L2.over(gm2, ramp(np.clip(rdist(W, H, wc[0], wc[1] + 20, 80), 0, 1), [(0, "#f3d898"), (1, "#7a5a20")]))
    hol = M(W, H).ellipse(wc[0] + 8, wc[1] + 46, 6).ellipse(wc[0] + 50, wc[1] + 24, 4).arr()
    L2.over(hol * cut, hx("#0b1418"))
    L2.over(M(W, H).ring(wc[0] + 22, wc[1] + 38, 46, 3).arr(), C["brass"])
    tk = M(W, H)
    for i in range(12):
        a = i * math.pi / 6
        tk.line([(wc[0] + math.cos(a) * 84, wc[1] + math.sin(a) * 84), (wc[0] + math.cos(a) * 98, wc[1] + math.sin(a) * 98)],
                5 if i % 3 == 0 else 2.5, caps=False)
    tk.ring(wc[0], wc[1], 78, 1.2)
    L2.over(tk.arr(), hx("#0a3a4a"), 0.85)
    hd = M(W, H)
    hd.line([(wc[0], wc[1]), (wc[0] - 40, wc[1] - 62)], 7).line([(wc[0], wc[1]), (wc[0] + 78, wc[1] - 34)], 4)
    hd.ellipse(wc[0], wc[1], 9)
    L2.over(hd.arr(), hx("#08262f"))
    # spiral arrow (rewind) engraved
    sp = M(W, H).line(ellipse_pts(wc[0], wc[1], 64, 64, 0, 40, math.pi * 0.9, math.pi * 1.7), 3).arr()
    L2.over(sp, hx("#ffffff"), 0.5)
    L2.over(M(W, H).ring(wc[0], wc[1], 104, 5).arr(), hx("#7a5a20"))
    hl = M(W, H).line(ellipse_pts(wc[0], wc[1], 96, 96, 0, 30, math.pi * 1.1, math.pi * 1.45), 6).arr()
    L2.over(blur(hl, 2), hx("#ffffff"), 0.55)
    mot = M(W, H)
    particles(mot, rng, 70, 300, 1400, 80, 820, 0, 0, 2, 6, 60, 255)
    mm = mot.arr()
    L2.glow(mm, C["cyan"], 4, 0.7)
    L2.over(mm, hx("#c8f6ff"), 0.8)
    L2.grain(0.018, 304)
    L2.save("cinematics/eco/layer_2.png")


def gear_outline(m, cx, cy, r, teeth, width):
    pts = gear_pts(cx, cy, r, teeth)
    m.line(pts + [pts[0]], width, caps=False)
    m.ring(cx, cy, r * 0.35, width * 0.7)
    for k in range(5):
        a = k * 2 * math.pi / 5
        m.line([(cx + math.cos(a) * r * 0.38, cy + math.sin(a) * r * 0.38), (cx + math.cos(a) * r * 0.85, cy + math.sin(a) * r * 0.85)], width * 0.6)


def gear_pts(cx, cy, r, teeth):
    pts = []
    for i in range(teeth * 4):
        a = i * 2 * math.pi / (teeth * 4)
        rr = r if (i % 4) in (1, 2) else r * 0.86
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return pts


def gear_solid(m, cx, cy, r, teeth):
    m.poly(gear_pts(cx, cy, r, teeth))


def scene_sala():
    W, H = CW, CH
    rng = np.random.default_rng(401)
    xx, yy = grid(W, H)
    vpx, hy, f, camh = 800.0, 360.0, 700.0, 1.7
    XW, CEIL = 5.2, 4.4

    def P(X, Y, Z):
        return (vpx + f * X / Z, hy + f * (camh - Y) / Z)

    fogc = hx("#1a2420")
    base = vgrad(W, H, [(0, "#090c0c"), (0.4, "#121a18"), (0.5, "#1a2420"), (1, "#0d1210")])
    L0 = Layer(W, H, base)
    # floor tiles converging lines + ceiling beams
    lines = M(W, H)
    for X in np.arange(-XW, XW + 0.01, 0.6):
        lines.line([P(X, 0, 1.2), P(X, 0, 60)], 1.2, caps=False)
    for Z in [1.5 * 1.18 ** i for i in range(22)]:
        lines.line([P(-XW, 0, Z), P(XW, 0, Z)], 1.0, caps=False)
    L0.over(lines.arr() * (yy > hy), hx("#0a0f0d"), 0.6)
    beams = M(W, H)
    for Z in np.arange(2.4, 60, 1.6):
        beams.poly([P(-XW, CEIL, Z), P(XW, CEIL, Z), P(XW, CEIL - 0.25, Z + 0.15), P(-XW, CEIL - 0.25, Z + 0.15)])
    L0.over(beams.arr(), hx("#070a09"), 0.7)
    # walls with pillars and dim lamps
    pil = M(W, H)
    lamps = M(W, H)
    for Z in np.arange(2.4, 60, 1.6):
        s = f / Z
        for side in (-1, 1):
            X = side * XW
            pil.poly([P(X, 0, Z), P(X, CEIL, Z), P(X, CEIL, Z + 0.35), P(X, 0, Z + 0.35)])
            lamps.ellipse(*P(side * (XW - 0.1), 3.0, Z + 0.8), max(1.0, 0.07 * s))
        lamps.ellipse(*P(0, CEIL - 0.3, Z + 0.8), max(1.0, 0.1 * s), max(0.6, 0.05 * s))
    depthfade = np.clip(1 - np.exp(-((yy - hy) ** 2 + (xx - vpx) ** 2) ** 0.5 / 300), 0, 1)
    L0.over(pil.arr() * depthfade, hx("#090d0b"), 0.8)
    lm = lamps.arr()
    L0.glow(lm, C["ward"], 10, 0.45)
    L0.add(lm, hx("#a8c8b0"), 0.45)
    L0.add(np.exp(-rdist(W, H, vpx, hy, 160, 110) ** 2), fogc * 2.2, 0.6)
    # beds back to front
    beds = []
    for i in range(16):
        z0 = 3.0 + i * 1.6
        for side in (-1, 1):
            beds.append((z0, side))
    beds.sort(key=lambda b: -b[0])
    tube_trunk = M(W, H)
    L1 = Layer(W, H)
    for (z0, side) in beds:
        L = L0 if z0 > 6 else L1
        draw_bed(L, P, z0, side, rng, fogc, f)
    trunk = [P(0, CEIL - 0.05, Z) for Z in np.linspace(1.6, 60, 120)]
    tube_trunk.ribbon(trunk, [max(1.2, 0.12 * f / Z) for Z in np.linspace(1.6, 60, 120)])
    tt = tube_trunk.arr()
    L0.glow(tt, C["amber2"], 14, 0.5)
    L0.over(tt, C["amber"], 0.9)
    fog(L0, 402, fogc, 0.35, 250, 520, 200, 140)
    L0.grain(0.02, 403)
    L0.save("cinematics/sala/layer_0.png")
    L1.grain(0.02, 404)
    L1.save("cinematics/sala/layer_1.png")

    L2 = Layer(W, H)
    fz = 3.2
    px, py = P(-1.9, 0, fz)
    Hs = 1.68 * f / fz
    fv = M(W, H)
    neck = fig_sit_side(fv, px, py, Hs, flip=True)
    vm = fv.arr()
    L2.over(blur(M(W, H).ellipse(px, py, Hs * 0.22, Hs * 0.03).arr(), 6), hx("#000000"), 0.6)
    L2.over(vm, hx("#07090a"))
    L2.over(blur(rim(vm, -3, 1), 1.0) * 1.2, C["amber2"], 0.45)
    L2.over(blur(rim(vm, 2, 2), 1.0), hx("#4f6a5a"), 0.4)
    sc = M(W, H)
    sc.ribbon(bezier((neck[0] + 4, neck[1] + 4), (neck[0] + 26, neck[1] + 40), (neck[0] + 22, neck[1] + 80),
                     (neck[0] + 40, neck[1] + 110), 30), np.linspace(Hs * 0.045, Hs * 0.02, 31))
    sc.ellipse(neck[0] + 2, neck[1] + 4, Hs * 0.05, Hs * 0.035)
    sm = sc.arr()
    L2.over(sm, mix3(hx("#a8301a"), C["scarf"], 0.6))
    L2.over(blur(rim(sm, -2, 1), 0.8), hx("#ffa070"), 0.6)
    L2.grain(0.02, 405)
    L2.save("cinematics/sala/layer_2.png")


def draw_bed(L, P, z0, side, rng, fogc, f):
    W, H = L.w, L.h
    x0, x1 = (2.9, 4.9) if side > 0 else (-4.9, -2.9)
    za, zb = z0, z0 + 0.95
    hb = 0.62
    inner = x0 if side > 0 else x1
    fogk = 1 - math.exp(-(z0 - 2.0) / 9.0)
    m_frame, m_top, m_body = M(W, H), M(W, H), M(W, H)
    m_frame.poly([P(x0, 0.25, za), P(x1, 0.25, za), P(x1, hb, za), P(x0, hb, za)])
    m_frame.poly([P(inner, 0.25, za), P(inner, 0.25, zb), P(inner, hb, zb), P(inner, hb, za)])
    for (lx, lz) in ((x0, za), (x1, za), (inner, zb)):
        m_frame.poly([P(lx, 0, lz), P(lx, 0.25, lz), P(lx + 0.06, 0.25, lz), P(lx + 0.06, 0, lz)])
    wallx = x1 if side > 0 else x0
    m_frame.poly([P(wallx, 0, za), P(wallx, 1.15, za), P(wallx, 1.15, zb), P(wallx, 0, zb)])
    m_top.poly([P(x0, hb, za), P(x1, hb, za), P(x1, hb, zb), P(x0, hb, zb)])
    # consumed body: lump along X at the bed centre
    zc = (za + zb) / 2
    pts = []
    for i in range(25):
        t = i / 24
        X = x0 + (x1 - x0) * t
        h = 0.17 + 0.07 * math.sin(t * math.pi) + 0.04 * math.sin(t * math.pi * 3)
        pts.append(P(X, hb + h, zc))
    pts += [P(x1, hb + 0.02, zb - 0.1), P(x0, hb + 0.02, zb - 0.1)][::-1 if side < 0 else 1]
    m_body.poly(pts)
    hxp = x1 - 0.25 if side > 0 else x0 + 0.25
    hp = P(hxp, hb + 0.2, zc)
    m_body.ellipse(hp[0], hp[1] - 0.04 * f / zc, 0.15 * f / zc, 0.13 * f / zc)
    frame = m_frame.arr()
    top = m_top.arr()
    body = m_body.arr()
    dark = hx("#0b0f0e") * (1 - fogk) + fogc * fogk
    L.over(frame, dark)
    L.over(top, (hx("#3a4642") * (1 - fogk) + fogc * 1.1 * fogk))
    L.over(body, (hx("#6a706c") * (1 - fogk) + fogc * 1.3 * fogk))
    L.over(blur(rim(body, 0, 2), 1) * 1.2, hx("#8a948f"), 0.5 * (1 - fogk))
    # amber tube rising from the body to the ceiling trunk
    bx = (x0 + x1) / 2
    p0 = P(bx, hb + 0.18, zc)
    p1 = P(bx, 4.35, zc)
    p2 = P(0, 4.35, zc + 1.2)
    tw = max(1.0, 0.05 * f / zc)
    tm = M(W, H).line([p0, p1], tw, caps=False).line(bezier(p1, (p1[0], p1[1] - 10), ((p1[0] + p2[0]) / 2, p2[1]), p2, 20), tw * 0.8).arr()
    k = 1 - fogk * 0.6
    L.glow(tm, C["amber2"], max(2, 8 * f / zc / 100), 0.6 * k)
    L.over(tm, C["amber"], 0.9 * k)


def scene_nucleo():
    W, H = CW, CH
    rng = np.random.default_rng(501)
    xx, yy = grid(W, H)
    bg = vgrad(W, H, [(0, "#040408"), (0.5, "#0d0b10"), (0.66, "#17120e"), (1, "#0a0807")])
    L0 = Layer(W, H, bg)
    scx, scy, R = 800, 360, 215
    # chamber ribs (cylinder wall)
    ribs = M(W, H)
    for a in np.linspace(-1.35, 1.35, 41):
        x = 800 + math.sin(a) * 900
        wd = 3 + 6 * math.cos(a)
        ribs.line([(x, -20), (x * 0.85 + 800 * 0.15, 600)], wd, caps=False)
    rbm = ribs.arr() * smooth(620, 300, yy)
    L0.over(rbm, hx("#2a2014"), 0.6)
    pipes = M(W, H)
    for k in range(7):
        y = 80 + k * 70
        pipes.line([(0, y), (W, y + 20 * math.sin(k))], 2.0, caps=False)
    L0.over(pipes.arr() * smooth(0, 200, np.abs(xx - 800)) * 0.6, hx("#3a2a14"), 0.5)
    # floor platforms
    fl = M(W, H)
    for i, r in enumerate((380, 520, 700, 950, 1300)):
        fl.ring(800, 640, r, 3 + i, ry=r * 0.18)
    L0.over(fl.arr(), hx("#4a3418"), 0.45)
    # reflection
    refl = np.exp(-((xx - scx) / 200) ** 2) * smooth(620, 700, yy) * np.exp(-(yy - 640) / 240)
    L0.add(refl * (0.75 + 0.25 * fbm(W, H, 30, 507, 3)), C["amber2"], 0.45)
    # suspension cables
    cab = M(W, H)
    for x0 in (520, 640, 960, 1080):
        cab.line([(x0, -10), (scx + (x0 - scx) * 0.55, scy - 80)], 3, caps=False)
    L0.over(cab.arr(), hx("#3a2a14"), 0.9)
    rings = [(360, 72, -0.21, 12), (300, 118, 0.42, 10), (420, 46, 0.06, 14)]
    for (rx, ry, rot, wd) in rings:
        back = M(W, H).ribbon(ellipse_pts(scx, scy, rx, ry, rot, 90, math.pi, 2 * math.pi), wd).arr()
        L0.over(back, ramp(np.clip((xx - scx + rx) / (2 * rx), 0, 1), [(0, "#5a3a10"), (0.5, "#c9a45c"), (1, "#5a3a10")]), 0.95)
    sph = M(W, H).ellipse(scx, scy, R).arr()
    L0.glow(sph, C["amber2"], 220, 0.7)
    L0.glow(sph, C["amber"], 60, 0.6)
    d = rdist(W, H, scx, scy, R)
    th = np.arctan2(yy - scy, xx - scx)
    n = fbm(W, H, 50, 502, 5)
    swirl = 0.5 + 0.5 * np.sin(th * 3 + d * 9 + n * 6) * smooth(0.05, 0.4, d)
    body = ramp(np.clip(d, 0, 1), [(0, "#fff2cc"), (0.35, "#ffc870"), (0.75, "#ffb347"), (0.95, "#e08a1e"), (1, "#ffd28a")])
    body = body * (0.82 + 0.3 * swirl)[..., None]
    L0.over(sph, body)
    hl = M(W, H).ellipse(scx - 70, scy - 90, 70, 40, rot=-0.5).arr()
    L0.add(blur(hl, 20) * sph, hx("#ffffff"), 0.35)
    for (rx, ry, rot, wd) in rings:
        front = M(W, H).ribbon(ellipse_pts(scx, scy, rx, ry, rot, 90, 0, math.pi), wd).arr()
        L0.over(front, ramp(np.clip((xx - scx + rx) / (2 * rx), 0, 1), [(0, "#6a4a18"), (0.5, "#f0d590"), (1, "#6a4a18")]))
        L0.over(blur(front, 2) * 0.5, C["amber"], 0.25)
    fog(L0, 503, C["amber3"], 0.2, 520, 760, 220, 140)
    L0.grain(0.02, 504)
    L0.save("cinematics/nucleo/layer_0.png")

    # L1: field of echoes
    L1 = Layer(W, H)
    echoes = []
    for i in range(38):
        z = rng.uniform(4, 22)
        side = rng.choice([-1, 1])
        X = side * rng.uniform(1.2, 9) if rng.random() < 0.85 else rng.uniform(-9, 9)
        if abs(X) < 2.6 and z < 10:
            X = side * rng.uniform(2.6, 9)
        echoes.append((z, X))
    echoes.sort(key=lambda e: -e[0])
    for z, X in echoes:
        s = 700 / z
        x = 800 + X * s
        fy = 580 + 1.7 * s * 0.55
        Hh = 1.7 * s
        if not (-50 < x < W + 50):
            continue
        em = M(W, H)
        fig_stand(em, x, fy, Hh, hood=rng.random() < 0.35, flip=bool(x > 800))
        mm = em.arr()
        a = float(np.clip(1.6 / z, 0.12, 0.5))
        L1.over(blur(mm, 2 + Hh / 40), C["cyan"], a * 0.7)
        L1.over(mm, mix3(C["ink2"], C["cyan"], 0.55), a)
        L1.over(np.clip(mm - blur(mm, 1.5), 0, 1) * 2.5, hx("#b8f4ff"), a)
    L1.grain(0.015, 505)
    L1.save("cinematics/nucleo/layer_1.png")

    L2 = Layer(W, H)
    for (x, fy, Hh, hood, a) in ((150, 980, 640, True, 0.22), (1460, 960, 560, False, 0.2), (330, 930, 430, False, 0.14),
                                 (1290, 900, 380, True, 0.13)):
        em = M(W, H)
        fig_stand(em, x, fy, Hh, hood=hood, flip=x > 800)
        mm = blur(em.arr(), 3)
        L2.over(blur(mm, 20), C["cyan"], a * 0.6)
        L2.over(mm, mix3(C["ink2"], C["cyan"], 0.5), a)
        L2.over(np.clip(mm - blur(mm, 3), 0, 1) * 3, hx("#b8f4ff"), a * 1.5)
    mot = M(W, H)
    particles(mot, rng, 160, 0, W, 0, H, 0, 0, 1.5, 5, 50, 255)
    mm = mot.arr()
    L2.glow(mm, C["amber"], 4, 0.6)
    L2.over(mm, C["hot"], 0.8)
    rail = M(W, H)
    rail.rect(-10, 860, 1610, 872)
    for x in range(20, 1600, 120):
        rail.rect(x, 860, x + 14, 910)
        rail.poly([(x - 6, 860), (x + 7, 846), (x + 20, 860)])
    rm = rail.arr()
    L2.over(rm, hx("#050406"))
    L2.over(blur(rim(rm, 0, 2), 1), C["amber2"], 0.6)
    L2.grain(0.018, 506)
    L2.save("cinematics/nucleo/layer_2.png")


def scene_final_vida():
    W, H = CW, CH
    rng = np.random.default_rng(601)
    xx, yy = grid(W, H)
    sky = vgrad(W, H, [(0, "#1a1d38"), (0.25, "#3a3658"), (0.45, "#7a5a72"), (0.6, "#d0907a"), (0.7, "#f6c08c"), (0.76, "#ffe2b0"), (1, "#f0c890")])
    L0 = Layer(W, H, sky)
    sx, sy = 1000, 660
    L0.add(np.exp(-rdist(W, H, sx, sy, 700, 300) ** 2), hx("#ffd8a0"), 0.35)
    L0.add(np.exp(-rdist(W, H, sx, sy, 120) ** 2), hx("#fff4d8"), 0.8)
    n = fbm(W, H, 200, 602, 6)
    cl = smooth(0.52, 0.7, n * (1 + 0.6 * np.sin(yy / 50 + n * 3))) * smooth(100, 250, yy) * (1 - smooth(480, 600, yy))
    L0.over(cl * 0.6, mix3(hx("#5a4060"), hx("#ffb090"), smooth(200, 520, yy)))
    # far city
    m, wm = M(W, H), M(W, H)
    x = -20
    while x < W:
        w = rng.uniform(40, 120)
        if not (560 < x + w / 2 < 740):
            deco_building(m, wm, rng, x, w, 900 - rng.uniform(180, 340), 900, 0.05)
        x += w + rng.uniform(-8, 8)
    m.rect(580, 360, 720, 905)
    m.rect(605, 280, 695, 362)
    m.rect(625, 220, 675, 282)
    m.poly([(625, 222), (650, 150), (675, 222)])
    mm = m.arr()
    L0.over(mm, mix3(hx("#6a5a78"), hx("#c49a8a"), smooth(500, 900, yy) * 0.7))
    L0.over(M(W, H).ring(650, 300, 34, 4).arr(), hx("#8a6a60"), 0.7)
    fog(L0, 603, hx("#ffd0a0"), 0.25, 650, 950, 200, 150)
    pm = M(W, H)
    for _ in range(420):
        t = rng.random() ** 0.8
        y = 300 - t * 380
        spread = 30 + t * 520
        xp = 650 + rng.normal(0, 1) * spread * 0.45 + t * 120
        pm.ellipse(xp, y + rng.normal(0, 25), rng.uniform(1.0, 2.6), v=rng.uniform(80, 255) * (1 - t * 0.6))
    pa = pm.arr()
    L0.glow(pa, C["amber"], 4, 0.8)
    L0.add(pa, hx("#fff0c8"), 0.9)
    L0.add(np.exp(-rdist(W, H, 650, 200, 140, 260) ** 2), C["amber"], 0.25)
    L0.grain(0.016, 604)
    L0.save("cinematics/final_vida/layer_0.png")

    L1 = Layer(W, H)
    m = M(W, H)
    roofs = [(-20, 690, 260), (230, 720, 200), (420, 700, 170), (580, 740, 260), (830, 710, 210), (1030, 690, 250), (1270, 725, 360)]
    for (x, top, w) in roofs:
        m.rect(x, top, x + w, 910)
        m.poly([(x - 8, top), (x + w / 2, top - 40), (x + w + 8, top)])
        if rng.random() < 0.7:
            cxp = x + rng.uniform(20, w - 40)
            m.rect(cxp, top - 70, cxp + 18, top - 10)
    m.rect(860, 600, 940, 660, r=6)
    m.line([(870, 660), (860, 712)], 4).line([(930, 660), (940, 712)], 4)
    m.poly([(855, 602), (900, 575), (945, 602)])
    m.line([(1150, 690), (1150, 560)], 3).line([(1120, 590), (1180, 590)], 2.5).line([(1130, 610), (1170, 610)], 2.5)
    rm = m.arr()
    L1.over(rm, vgrad(W, H, [(0, "#3a2a40"), (1, "#1a1424")], 560, 900))
    L1.over(blur(rim(rm, 0, 3), 1.2) * 1.4, hx("#ffc890"), 0.7)
    wm = M(W, H)
    for (x, top, w) in roofs:
        for j in range(int(w // 50)):
            if rng.random() < 0.35:
                wm.rect(x + 18 + j * 50, top + 50, x + 34 + j * 50, top + 74)
    L1.over(wm.arr() * rm, hx("#ffcf8a"), 0.6)
    pm = M(W, H)
    for _ in range(80):
        t = rng.random()
        pm.ellipse(rng.normal(700, 300), 640 - t * 600, rng.uniform(1.5, 3.5), v=rng.uniform(80, 255))
    pa = pm.arr()
    L1.glow(pa, C["amber"], 5, 0.8)
    L1.over(pa, hx("#fff0c8"), 0.9)
    L1.grain(0.016, 605)
    L1.save("cinematics/final_vida/layer_1.png")

    L2 = Layer(W, H)
    wx0, wy0, wx1, wy1 = 230, 90, 1370, 780
    frame = np.ones((H, W), np.float32) - M(W, H).rect(wx0, wy0, wx1, wy1).arr()
    shut = M(W, H)
    shut.poly([(wx0, wy0), (wx0 + 120, wy0 + 40), (wx0 + 120, wy1 - 30), (wx0, wy1)])
    shut.poly([(wx1, wy0), (wx1 - 110, wy0 + 40), (wx1 - 110, wy1 - 30), (wx1, wy1)])
    sm = shut.arr()
    inter = vgrad(W, H, [(0, "#0b0a10"), (1, "#141018")])
    spill = np.exp(-rdist(W, H, 800, 450, 900, 600) ** 2)
    L2.over(frame, mix3(inter, hx("#3a2a2a"), spill * 0.5))
    L2.over(sm, hx("#120e14"))
    slats = M(W, H)
    for y in range(wy0 + 60, wy1 - 40, 26):
        slats.line([(wx0 + 8, y), (wx0 + 112, y + 6)], 3, caps=False)
        slats.line([(wx1 - 8, y), (wx1 - 102, y + 6)], 3, caps=False)
    L2.over(slats.arr() * sm, hx("#3a2a28"), 0.8)
    L2.over(blur(rim(sm, 3, 0), 1.5), hx("#ffb080"), 0.5)
    sill = M(W, H).rect(wx0 - 40, wy1 - 6, wx1 + 40, wy1 + 34).arr()
    L2.over(sill, hx("#0e0a0e"))
    L2.over((np.abs(yy - wy1 + 4) < 2.5) * sill, hx("#ffc890"), 0.7)
    cur = np.clip((wx0 + 60 - xx) / 60, 0, 1) * (0.7 + 0.3 * np.sin(xx / 14 + yy / 90)) * smooth(60, 200, yy)
    L2.over(blur(cur.astype(np.float32), 3), hx("#2a1a22"), 0.9)
    lm = M(W, H)
    fig_bust_back(lm, 1090, 940, 470)
    lmm = lm.arr()
    L2.over(lmm, hx("#0c0a0e"))
    L2.over(blur(rim(lmm, 0, 3) + rim(lmm, -3, 0), 1.2) * 1.4, hx("#ffcf9a"), 0.8)
    L2.grain(0.018, 606)
    L2.save("cinematics/final_vida/layer_2.png")


def tree(m, rng, x, y, ang, ln, w, depth):
    ex, ey = x + math.cos(ang) * ln, y + math.sin(ang) * ln
    m.line([(x, y), (ex, ey)], w)
    if depth == 0:
        for _ in range(3):
            m.ellipse(ex + rng.normal(0, 6), ey + rng.normal(0, 5), rng.uniform(6, 12), rng.uniform(5, 9))
        return
    for d in (-1, 1):
        tree(m, rng, ex, ey, ang + d * rng.uniform(0.25, 0.6), ln * rng.uniform(0.62, 0.8), w * 0.68, depth - 1)


def scene_final_tarde():
    W, H = CW, CH
    rng = np.random.default_rng(701)
    xx, yy = grid(W, H)
    sky = vgrad(W, H, [(0, "#2a1c30"), (0.25, "#6a3a40"), (0.45, "#c06a40"), (0.58, "#f0a858"), (0.64, "#ffd690"), (1, "#c08050")])
    L0 = Layer(W, H, sky)
    sx, sy = 1120, 520
    L0.add(np.exp(-rdist(W, H, sx, sy, 800, 260) ** 2), hx("#ffc070"), 0.35)
    L0.add(np.exp(-rdist(W, H, sx, sy, 160) ** 2), hx("#ffe8b8"), 0.7)
    sun = M(W, H).ellipse(sx, sy, 58).arr()
    L0.over(sun, hx("#fff2d0"))
    n = fbm(W, H, 260, 702, 6)
    cl = smooth(0.55, 0.72, n) * smooth(40, 160, yy) * (1 - smooth(360, 480, yy))
    L0.over(cl * 0.7, mix3(hx("#5a2e3a"), hx("#ff9a60"), smooth(80, 460, yy)))
    m = M(W, H)
    x = -20
    while x < W:
        w = rng.uniform(26, 70)
        deco_building(m, None, rng, x, w, 640 - rng.uniform(40, 150), 700, 0)
        x += w + rng.uniform(-4, 6)
    m.rect(420, 420, 480, 700)
    m.rect(432, 380, 468, 422)
    m.poly([(432, 382), (450, 330), (468, 382)])
    mm = m.arr()
    L0.over(mm, hx("#b07858"), 0.7)
    L0.add(np.exp(-rdist(W, H, sx, sy, 75) ** 2), hx("#fff2d0"), 0.55)
    L0.add(np.exp(-rdist(W, H, sx, sy, 260, 120) ** 2), hx("#ffc070"), 0.3)
    fog(L0, 703, hx("#ffc080"), 0.3, 560, 760, 160, 100)
    L0.grain(0.016, 704)
    L0.save("cinematics/final_tarde/layer_0.png")

    L1 = Layer(W, H)
    hill = M(W, H)
    pts = [(-10, 760)]
    for i in range(41):
        x = -10 + i * 41
        y = 700 - 70 * math.exp(-((x - 720) / 520) ** 2) + 12 * math.sin(x / 90)
        pts.append((x, y))
    pts += [(1610, 910), (-10, 910)]
    hill.poly(pts)
    hm = hill.arr()
    L1.over(hm, vgrad(W, H, [(0, "#3a2420"), (1, "#140c0c")], 620, 900))
    L1.over(blur(rim(hm, 0, 3), 1.5) * 1.6, hx("#ffcf80"), 0.8)
    gr = M(W, H)
    for (x, y) in pts[1:-2]:
        for _ in range(4):
            gx = x + rng.uniform(-20, 20)
            gr.line([(gx, y + 4), (gx + rng.uniform(-4, 4), y - rng.uniform(3, 9))], 0.9)
    L1.over(gr.arr(), hx("#2a1a16"))
    def hill_y(x):
        return 700 - 70 * math.exp(-((x - 720) / 520) ** 2) + 12 * math.sin(x / 90)
    # long shadows thrown toward the viewer (sun behind, right)
    shd = M(W, H)
    bx0, bx1 = 540, 900
    by = hill_y(730)
    shd.poly([(bx0, by + 4), (bx1, by + 4), (bx1 - 520, 910), (bx0 - 700, 910)])
    shd.poly([(450, hill_y(450) + 4), (462, hill_y(450) + 4), (100, 910), (60, 910)])
    L1.over(blur(shd.arr(), 6), hx("#0a0606"), 0.55)
    lamp = M(W, H)
    lx = 455
    ly = hill_y(lx)
    lamp.line([(lx, ly + 4), (lx, ly - 230)], 6, caps=False)
    lamp.poly([(lx - 18, ly - 230), (lx + 18, ly - 230), (lx + 10, ly - 268), (lx - 10, ly - 268)])
    lamp.poly([(lx - 6, ly - 268), (lx, ly - 285), (lx + 6, ly - 268)])
    lamp.rect(lx - 14, ly + 4, lx + 14, ly - 14)
    tr = M(W, H)
    tree(tr, rng, 1360, hill_y(1360) + 4, -math.pi / 2 - 0.08, 120, 15, 7)
    lm = np.clip(lamp.arr() + blur(tr.arr(), 0.8), 0, 1)
    L1.over(lm, hx("#140b0a"))
    L1.over(blur(rim(lm, -2, 0), 1.0) * 1.3, hx("#ffcf80"), 0.6)
    bench = M(W, H)
    seat = by - 2
    bench.rect(bx0, seat - 98, bx1, seat - 82)
    bench.rect(bx0, seat - 68, bx1, seat - 54)
    bench.rect(bx0 - 8, seat - 8, bx1 + 8, seat + 3)
    for x in (bx0 + 14, bx1 - 28):
        bench.rect(x, seat - 104, x + 14, seat + 42)
    figs = M(W, H)
    fig_sit_back(figs, 660, seat, 400, cap=True, hunch=1.0, tilt=0.01)
    fm = figs.arr()
    bmm = bench.arr()
    L1.over(fm, hx("#0e0808"))
    L1.over(blur(rim(fm, -2, 2), 1.0) * 1.5, hx("#ffd090"), 0.85)
    L1.over(bmm, hx("#120a08"))
    L1.over(blur(rim(bmm, -2, 2), 1.0), hx("#ffd090"), 0.6)
    ve = M(W, H)
    fig_sit_back(ve, 800, seat, 385, hood=True, tilt=-0.02)
    vm = ve.arr()
    L1.over(blur(vm, 18), C["cyan"], 0.35)
    L1.over(vm, mix3(C["ink2"], C["cyan"], 0.6), 0.32)
    L1.over(np.clip(vm - blur(vm, 2), 0, 1) * 3, hx("#c8f8ff"), 0.7)
    L1.grain(0.016, 705)
    L1.save("cinematics/final_tarde/layer_1.png")

    L2 = Layer(W, H)
    g = M(W, H)
    for _ in range(260):
        x = rng.choice([rng.uniform(-20, 380), rng.uniform(1220, 1620)])
        h = rng.uniform(60, 220)
        b = rng.uniform(-40, 40)
        g.ribbon(bezier((x, 910), (x + b * 0.2, 910 - h * 0.4), (x + b * 0.7, 910 - h * 0.8), (x + b, 910 - h), 12), [6, 5, 5, 4, 4, 3, 3, 2.5, 2, 1.6, 1.2, 1, 0.8])
    gm = blur(g.arr(), 5)
    L2.over(gm, hx("#0c0606"), 0.95)
    L2.over(blur(rim(g.arr(), -2, 1), 5), hx("#ffc070"), 0.4)
    dust = M(W, H)
    particles(dust, rng, 90, 200, 1500, 100, 800, 0, 0, 1.5, 4, 40, 220)
    dm = dust.arr()
    L2.glow(dm, hx("#ffd690"), 3, 0.6)
    L2.over(dm, hx("#fff0c8"), 0.6)
    L2.grain(0.016, 706)
    L2.save("cinematics/final_tarde/layer_2.png")


# ==========================================================================
# UI
# ==========================================================================
def ui_title():
    W, H = 1280, 720
    rng = np.random.default_rng(801)
    xx, yy = grid(W, H)
    L = Layer(W, H, vgrad(W, H, [(0, "#040409"), (0.55, "#0b0c16"), (0.85, "#16121a"), (1, "#0a0809")]))
    cx, cy, r = 935, 255, 150
    L.add(np.exp(-rdist(W, H, cx, cy, 520, 420) ** 2), C["amber3"], 0.6)
    st = M(W, H)
    particles(st, rng, 90, 0, W, 0, 400, 0, 0, 1, 2, 40, 180)
    L.add(st.arr() * (1 - np.exp(-rdist(W, H, cx, cy, 400) ** 2)), hx("#c8d0ff"), 0.5)
    # left buildings leaning in (looking up)
    b = M(W, H)
    b.poly([(-10, 720), (-10, 0), (90, 0), (170, 720)])
    b.poly([(150, 720), (200, 120), (260, 130), (300, 720)])
    b.poly([(1240, 720), (1210, 60), (1290, 40), (1290, 720)])
    bm = b.arr()
    L.over(bm, hx("#08080e"))
    L.over(blur(rim(bm, -2, 0), 1) * 0.8, C["amber2"], 0.3)
    # tower (perspective from below)
    tw = M(W, H)
    tw.poly([(700, 720), (790, 40), (1080, 40), (1170, 720)])
    tw.poly([(780, 100), (820, -20), (1050, -20), (1090, 100)])
    tm = tw.arr()
    L.over(tm, vgrad(W, H, [(0, "#0c0c14"), (1, "#100e14")]))
    ribs = M(W, H)
    for t in np.linspace(0.05, 0.95, 16):
        ribs.line([(700 + 470 * t, 720), (790 + 290 * t, 40)], 2.2, caps=False)
    L.over(ribs.arr() * tm * (1 - M(W, H).ellipse(cx, cy, r * 1.12).arr()),
           mix3(hx("#1c1a24"), C["amber2"], np.exp(-rdist(W, H, cx, cy, 200, 420) ** 2) * 0.6), 0.9)
    L.over(blur(rim(tm, 3, 0) + rim(tm, -3, 0), 1) * tm, C["amber2"], 0.4)
    pipes = M(W, H)
    for t in (0.2, 0.4, 0.6, 0.8):
        pipes.line([(720 + 430 * t, 720), (735 + 400 * t, 470)], 3, caps=False)
    pmm = pipes.arr()
    L.glow(pmm, C["amber2"], 10, 0.6)
    L.over(pmm * smooth(470, 720, yy), C["amber"], 0.8)
    big_clock(L, cx, cy, r, hands=(11.9, 11.0))
    rain = M(W, H)
    particles(rain, rng, 380, 0, W, -20, H, 6, 20, 0.8, 1.5, 50, 220, xs=lambda: float(np.clip(rng.normal(900, 300), 0, W)))
    rmm = rain.arr()
    L.glow(rmm, C["amber2"], 3, 0.5)
    L.add(rmm, C["amber"], 0.6)
    # street
    st2 = M(W, H).rect(-10, 640, W + 10, 730).arr()
    L.over(st2, hx("#060609"))
    L.over((np.abs(yy - 641) < 1.5).astype(np.float32), C["amber3"], 0.7)
    L.add(np.exp(-((xx - cx) / 160) ** 2) * smooth(640, 660, yy) * np.exp(-(yy - 640) / 50), C["amber2"], 0.25)
    # echoes walking in a line (oldest faintest)
    for i in range(6):
        x = 120 + i * 104
        a = 0.12 + i * 0.07
        em = M(W, H)
        fig_stand(em, x, 640, 150, hood=True, walk=0.8 if i % 2 else -0.8)
        mm = em.arr()
        L.add(blur(mm, 10), C["cyan"], a * 0.6)
        L.over(mm, mix3(C["ink1"], C["cyan"], 0.45), a)
        L.over(np.clip(mm - blur(mm, 1.2), 0, 1) * 2.5, hx("#b8f4ff"), a * 1.4)
        L.add(blur(M(W, H).ellipse(x, 641, 30, 3).arr(), 3), C["cyan"], a * 0.6)
    fog(L, 802, C["amber3"], 0.2, 520, 760, 180, 100)
    L.grain(0.018, 803)
    L.save("ui/title_bg.png")


def ui_vignette():
    W, H = 1280, 720
    d = rdist(W, H, W / 2, H / 2, W * 0.62, H * 0.66)
    a = 0.75 * smooth(0.55, 1.15, d)
    L = Layer(W, H)
    L.over(a, hx("#000000"))
    L.grain(0.004, 901)
    L.save("ui/vignette.png")


# ==========================================================================
GROUPS = {
    "sprites": [sprite_vera, sprite_celador, sprite_pendulo, sprite_lapso],
    "props": [prop_plate, prop_lever_base, prop_terminal, prop_exit],
    "tiles": [tiles_lobby, tiles_archive, tiles_ward, tiles_core],
    "ui": [ui_title, ui_vignette],
    "ciudad": [scene_ciudad], "leo": [scene_leo], "eco": [scene_eco], "sala": [scene_sala],
    "nucleo": [scene_nucleo], "final_vida": [scene_final_vida], "final_tarde": [scene_final_tarde],
}


def main(argv):
    names = argv or list(GROUPS)
    for n in names:
        print(n)
        for fn in GROUPS[n]:
            fn()


if __name__ == "__main__":
    main(sys.argv[1:])
