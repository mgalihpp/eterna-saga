"""Tiny SDF raymarcher that turns primitive-built characters into pixel-art sprites.

Pipeline: raymarch at native resolution -> per-pixel material id, depth, normal ->
quantize lighting into each material's colour ramp -> outline pass (coloured
outlines, sel-out on the lit side, depth-break lines) -> orphan-pixel cleanup.
Light is fixed in screen space (top-left), so every facing direction is lit the same way.
"""
import math
import numpy as np

# Facing directions: yaw of the character, radians. S faces the camera.
DIRS = {"S": 0.0, "SW": -45.0, "W": -90.0, "NW": -135.0, "N": 180.0}
PITCH = math.radians(34.0)
# per-material brightness push: skin reads peach and bright like painted chibi faces
BIAS = {"skin": 0.16, "under": 0.08, "cuff": 0.08}
# hair clumps overlap a lot; only draw a line where the depth jump is big
BREAK = {"hair": 6.0, "hairf": 6.0}


def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


# ---------------------------------------------------------------- primitives
class Ellipsoid:
    def __init__(self, mat, c, r):
        self.mat, self.c, self.r = mat, np.array(c, float), np.array(r, float)

    def sdf(self, p):
        q = (p - self.c) / self.r
        k0 = np.linalg.norm(q, axis=-1)
        k1 = np.linalg.norm(q / self.r, axis=-1)
        return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


class Capsule:
    """Round cone: radius goes from ra at a to rb at b."""

    def __init__(self, mat, a, b, ra, rb=None):
        self.mat = mat
        self.a, self.b = np.array(a, float), np.array(b, float)
        self.ra, self.rb = ra, ra if rb is None else rb

    def sdf(self, p):
        pa = p - self.a
        ba = self.b - self.a
        h = np.clip((pa @ ba) / (ba @ ba), 0.0, 1.0)
        d = np.linalg.norm(pa - h[..., None] * ba, axis=-1)
        return d - (self.ra + (self.rb - self.ra) * h)


# ---------------------------------------------------------------- camera
def basis():
    f = np.array([0.0, -math.sin(PITCH), -math.cos(PITCH)])  # camera -> scene
    r = np.array([1.0, 0.0, 0.0])
    u = np.array([0.0, math.cos(PITCH), -math.sin(PITCH)])
    return f, r, u


def rot_y(p, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    return np.stack([c * x + s * z, y, -s * x + c * z], axis=-1)


def project(pt, yaw, pivot):
    """Character-space point -> screen pixel (x, y)."""
    f, r, u = basis()
    w = rot_y(np.array(pt, float), yaw)
    return pivot[0] + w @ r, pivot[1] - w @ u, -(w @ f)  # x, y, depth-toward-camera


def raymarch(prims, w, h, pivot, yaw):
    f, r, u = basis()
    ys, xs = np.mgrid[0:h, 0:w]
    sx = xs + 0.5 - pivot[0]
    sy = pivot[1] - (ys + 0.5)
    o = sx[..., None] * r + sy[..., None] * u - f * 120.0
    o = o.reshape(-1, 3)
    t = np.zeros(len(o))
    hit = np.zeros(len(o), bool)
    inv = -yaw

    def scene(pw):
        pc = rot_y(pw, inv)
        ds = np.stack([pr.sdf(pc) for pr in prims], axis=-1)
        return ds.min(axis=-1), ds.argmin(axis=-1)

    d = np.full(len(o), 1e9)
    for _ in range(500):
        p = o + f * t[:, None]
        d, _ = scene(p)
        hit |= d < 0.02
        t = np.where(hit, t, t + np.maximum(d, 0.05))
        if np.all(hit | (t > 260)):
            break
    # grazing rays (top of the head seen from above) creep along the surface and run out
    # of steps; count them as hits so silhouettes are not shaved flat
    hit |= (d < 0.35) & (t < 260)
    p = o + f * t[:, None]
    d, idx = scene(p)
    hit &= t < 260

    e = 0.25
    n = np.zeros_like(p)
    for k in range(3):
        dv = np.zeros(3)
        dv[k] = e
        n[:, k] = scene(p + dv)[0] - scene(p - dv)[0]
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)

    # cheap ambient occlusion: how open is space along the normal
    ao = np.ones(len(p))
    for i, step in enumerate((1.0, 2.5, 4.5)):
        ao -= (step - np.minimum(scene(p + n * step)[0], step)) / step * (0.28 / (i + 1))
    ao = np.clip(ao, 0.0, 1.0)

    mats = np.array([pr.mat for pr in prims], dtype=object)
    return {
        "hit": hit.reshape(h, w),
        "mat": np.where(hit, mats[idx], None).reshape(h, w),
        "depth": np.where(hit, -t, -1e9).reshape(h, w),  # bigger = closer to camera
        "n": n.reshape(h, w, 3),
        "ao": ao.reshape(h, w),
        "p": p.reshape(h, w, 3),
        "pc": rot_y(p, inv).reshape(h, w, 3),  # character-space hit point, for textures
    }


# ---------------------------------------------------------------- shading
def shade(buf, materials, light=(-0.5, 0.62, 0.85), stripes=None):
    """Return (h, w) arrays: tone index per pixel and material names."""
    f, r, u = basis()
    lc = np.array(light, float)
    lc /= np.linalg.norm(lc)
    L = lc[0] * r + lc[1] * u - lc[2] * f
    n = buf["n"]
    ndl = n @ L
    lam = np.clip(ndl * 0.55 + 0.45, 0, 1) ** 1.9  # wrapped lambert = soft, painterly
    inten = 0.02 + 0.9 * lam
    inten += np.clip(ndl - 0.66, 0, 1) * 2.0       # cream highlight clusters on top-left planes
    ao_w = np.where(buf["mat"] == "skin", 0.2, 0.45)          # keep faces/skin clean, not muddy
    inten = inten * (1 - ao_w + ao_w * buf["ao"]) + 0.06
    for m, bias in BIAS.items():
        inten = np.where(buf["mat"] == m, inten + bias, inten)
    if stripes is not None:
        inten = inten + stripes(buf)
    h, w = buf["hit"].shape
    tone = np.zeros((h, w), int)
    for y in range(h):
        for x in range(w):
            m = buf["mat"][y, x]
            if m is None:
                continue
            ramp = materials[m]
            k = len(ramp)
            # leave darkest tone for outlines
            tone[y, x] = int(np.clip(1 + inten[y, x] * (k - 1), 1, k - 1))
    return tone


def outline(buf, tone, materials, break_depth=1.3):
    h, w = tone.shape
    mat, depth = buf["mat"], buf["depth"]
    out = tone.copy()
    for y in range(h):
        for x in range(w):
            m = mat[y, x]
            if m is None:
                continue
            nb = [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
            empty_side = []
            behind = False
            for (nx, ny) in nb:
                if not (0 <= nx < w and 0 <= ny < h) or mat[ny, nx] is None:
                    empty_side.append((nx - x, ny - y))
                elif depth[ny, nx] - depth[y, x] > BREAK.get(m, break_depth):
                    behind = True  # a neighbour sits clearly in front of us
            if empty_side:
                # sel-out: edges facing the top-left light use a mid tone, not the darkest
                lit = any(dx < 0 or dy < 0 for dx, dy in empty_side) and not any(
                    dx > 0 or dy > 0 for dx, dy in empty_side)
                out[y, x] = 1 if lit and tone[y, x] >= 3 else 0
            elif behind:
                out[y, x] = 0
            else:
                for (nx, ny) in nb:
                    m2 = mat[ny, nx]
                    if m2 is not None and m2 != m and depth[ny, nx] > depth[y, x] + 0.4:
                        out[y, x] = max(0, min(out[y, x], 1))
                        break
    return out


def cleanup(tone, mat):
    """Kill orphan pixels: a tone no 4-neighbour of the same material shares."""
    h, w = tone.shape
    t2 = tone.copy()
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            m = mat[y, x]
            if m is None or tone[y, x] == 0:
                continue
            nbs = [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
            same = [tone[ny, nx] for nx, ny in nbs if mat[ny, nx] == m and tone[ny, nx] != 0]
            if len(same) >= 3 and tone[y, x] not in same:
                t2[y, x] = int(np.median(same))
    return t2


def to_rgba(tone, mat, materials):
    h, w = tone.shape
    img = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        for x in range(w):
            m = mat[y, x]
            if m is None:
                continue
            img[y, x, :3] = hexrgb(materials[m][tone[y, x]])
            img[y, x, 3] = 255
    return img


def render(prims, materials, w, h, pivot, yaw, stripes=None, decals=None):
    buf = raymarch(prims, w, h, pivot, yaw)
    tone = shade(buf, materials, stripes=stripes)
    tone = cleanup(tone, buf["mat"])
    tone = outline(buf, tone, materials)
    img = to_rgba(tone, buf["mat"], materials)
    if decals:
        decals(img, buf, yaw, pivot)
    return img
