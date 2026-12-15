"""Concept sprite generator for fledgling_m (body) + head_m (hair01).

Follows docs/art/sprite_prompt.json: headless body 72x80 (pivot 36,76),
head 40x48 (pivot 20,44), 5 drawn directions (S, SW, W, NW, N), colored
selective outline, 5-6 tone ramps, light from top-left.

Shapes are drawn as material labels, then shaded from a distance-field
height map and outlined per material. Output is a concept to redraw/clean
in Aseprite, not final art.

Run: python docs/art/concept/gen_fledgling_m.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).parent

def hx(c):
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4))

# Ramps: light -> dark. Last tone = outline for that material.
SKIN = ["#FFEBD2", "#F6CFAE", "#E3AA86", "#C8866A", "#9E5E49", "#6E3A2C"]
CLOTH1 = ["#FBF1D0", "#EAD3A8", "#D2B184", "#B08A63", "#85634A", "#5A3E2E"]
CLOTH2 = ["#B07E5A", "#8E5E44", "#6E4433", "#523026", "#3B211B"]
BOOTS = ["#C9A2A8", "#9C6E7E", "#74485A", "#52303F"]
PACK = ["#D8B98E", "#B99466", "#977249", "#735335", "#4A2419"]
HAIR = {
    "brown": ["#E1B89D", "#C3907A", "#AE7662", "#8E5E4B", "#6E4634", "#4E2E1C"],
    "black": ["#9C9AA8", "#6E6C7E", "#4E4C5E", "#36343F", "#24222B", "#16141B"],
    "blonde": ["#FFF6C8", "#F5DE92", "#E0BC66", "#BE9346", "#8E6834", "#5E4224"],
    "red": ["#F7B49C", "#E4806A", "#C65448", "#9C3634", "#6E2228", "#46161C"],
}
EYE = "#3B211B"
EYE_HI = "#FFF6D6"
MOUTH = "#9E5E49"

SKIN_L, CLOTH1_L, CLOTH2_L, BOOTS_L, PACK_L, HAIR_L = 1, 2, 3, 4, 5, 6
EYE_L, EYEHI_L, MOUTH_L = 7, 8, 9
FLAT = {EYE_L: EYE, EYEHI_L: EYE_HI, MOUTH_L: MOUTH}


class Canvas:
    """Label + z-order buffers. Each draw call is one layer in front of the last."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.label = np.zeros((h, w), np.uint8)
        self.z = np.zeros((h, w), np.int32)
        self.n = 0

    def _apply(self, mask, lab, clip=None):
        if clip is not None:
            mask &= clip
        self.n += 1
        self.label[mask] = lab
        self.z[mask] = self.n

    def _mask(self, fn):
        img = Image.new("L", (self.w, self.h), 0)
        fn(ImageDraw.Draw(img))
        return np.array(img) > 0

    def poly(self, pts, lab, clip=None):
        self._apply(self._mask(lambda d: d.polygon(pts, fill=1)), lab, clip)

    def ell(self, box, lab, clip=None):
        self._apply(self._mask(lambda d: d.ellipse(box, fill=1)), lab, clip)

    def rrect(self, box, r, lab, clip=None):
        self._apply(self._mask(lambda d: d.rounded_rectangle(box, r, fill=1)), lab, clip)

    def rect(self, box, lab, clip=None):
        self._apply(self._mask(lambda d: d.rectangle(box, fill=1)), lab, clip)

    def px(self, x, y, lab):
        self.n += 1
        self.label[y, x] = lab
        self.z[y, x] = self.n

    def rows(self, y0, y1):
        m = np.zeros((self.h, self.w), bool)
        m[y0:y1 + 1] = True
        return m


def dist_field(mask):
    """Chamfer distance to nearest pixel outside mask (edge pixels = 1)."""
    big = 999.0
    d = np.where(mask, big, 0.0)
    h, w = d.shape
    pad = np.zeros((h + 2, w + 2))
    pad[1:-1, 1:-1] = d
    d = pad
    s2 = 1.414
    for y in range(1, h + 1):
        for x in range(1, w + 1):
            if d[y, x]:
                d[y, x] = min(d[y, x], d[y - 1, x] + 1, d[y, x - 1] + 1,
                              d[y - 1, x - 1] + s2, d[y - 1, x + 1] + s2)
    for y in range(h, 0, -1):
        for x in range(w, 0, -1):
            if d[y, x]:
                d[y, x] = min(d[y, x], d[y + 1, x] + 1, d[y, x + 1] + 1,
                              d[y + 1, x + 1] + s2, d[y + 1, x - 1] + s2)
    return d[1:-1, 1:-1]


LIGHT = np.array([-0.55, -0.65, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def render(cv, ramps):
    lab, z = cv.label, cv.z
    h, w = lab.shape
    out = np.zeros((h, w, 4), np.uint8)
    fig = lab > 0
    for L, ramp in ramps.items():
        m = lab == L
        if not m.any():
            continue
        d = np.minimum(dist_field(m), 6.0) ** 0.7
        gy, gx = np.gradient(d)
        n = np.dstack([-gx * 1.3, -gy * 1.3, np.ones_like(d)])
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        lam = n @ LIGHT
        v = np.clip((lam - 0.05) / 0.85, 0, 1)
        nfill = len(ramp) - 1
        idx = np.clip(((1 - v) * nfill).astype(int), 0, nfill - 1)
        cols = np.array([hx(c) for c in ramp])
        rgb = cols[idx]
        for y, x in zip(*np.nonzero(m)):
            out[y, x, :3] = rgb[y, x]
            out[y, x, 3] = 255
    for L, c in FLAT.items():
        m = lab == L
        out[m, :3] = hx(c)
        out[m, 3] = 255

    def nb(y, x):
        return [(y - 1, x, "u"), (y + 1, x, "d"), (y, x - 1, "l"), (y, x + 1, "r")]

    res = out.copy()
    for y, x in zip(*np.nonzero(fig)):
        L = lab[y, x]
        if L not in ramps:
            continue
        ramp = ramps[L]
        empty_sides = set()
        front_other = False
        for yy, xx, side in nb(y, x):
            if not (0 <= yy < h and 0 <= xx < w) or not fig[yy, xx]:
                empty_sides.add(side)
            elif lab[yy, xx] != L and lab[yy, xx] not in FLAT and z[yy, xx] > z[y, x]:
                front_other = True
        if empty_sides:
            # sel-out: edges facing the light (up/left only) get a softer tone
            lit = empty_sides <= {"u", "l"}
            res[y, x, :3] = hx(ramp[-2] if lit else ramp[-1])
        elif front_other:
            res[y, x, :3] = hx(ramp[-2])
    return Image.fromarray(res, "RGBA")


# ---------------------------------------------------------------- body ----

def mirror(pts, cx=36):
    return [(2 * cx - x, y) for x, y in pts]


def boots_front(cv, dx=0, toe_dx=0, toe_up=0):
    for bx in (25 + dx, 37 + dx):
        cv.rect((bx + 3, 48, bx + 8, 60), SKIN_L)
    for bx in (25 + dx, 37 + dx):
        cv.rrect((bx, 57, bx + 10, 75), 4, BOOTS_L)
        cv.ell((bx - 1 + toe_dx, 68 - toe_up, bx + 11 + toe_dx, 76), BOOTS_L)
        cv.rect((bx - 1, 57, bx + 11, 60), BOOTS_L)  # cuff


def body_S():
    cv = Canvas(72, 80)
    boots_front(cv)
    cv.poly([(25, 40), (47, 40), (48, 52), (38, 53), (36, 47), (34, 53), (24, 52)], CLOTH2_L)
    cv.rect((33, 10, 39, 17), SKIN_L)
    cv.poly([(28, 14), (44, 14), (47, 18), (48, 30), (51, 45), (21, 45), (24, 30), (25, 18)], CLOTH1_L)
    cv.poly([(32, 14), (40, 14), (36, 20)], SKIN_L)
    cv.rect((23, 34, 49, 37), CLOTH2_L)
    cv.rect((34, 34, 38, 37), BOOTS_L)
    for side in (lambda p: p, mirror):
        cv.rect(side_box(side, (29, 15, 30, 27)), CLOTH2_L)  # pack straps
        cv.poly(side([(26, 15), (20, 19), (18, 29), (25, 29), (27, 22)]), CLOTH1_L)
        cv.rrect(side_box(side, (19, 27, 24, 38)), 2, SKIN_L)
        cv.ell(side_box(side, (17, 35, 25, 43)), SKIN_L)
    return cv, (36, 15)


def side_box(side, box):
    (x0, y0), (x1, y1) = side([(box[0], box[1]), (box[2], box[3])])
    return (min(x0, x1), y0, max(x0, x1), y1)


def body_SW():
    cv = Canvas(72, 80)
    cv.rrect((42, 18, 49, 38), 3, PACK_L)  # pack edge peeking behind
    # far arm (viewer right), partly hidden
    cv.poly([(44, 16), (49, 20), (50, 29), (44, 29)], CLOTH1_L)
    cv.rrect((45, 27, 50, 37), 2, SKIN_L)
    cv.ell((44, 34, 51, 42), SKIN_L)
    boots_front(cv, dx=-1, toe_dx=-2)
    cv.poly([(25, 40), (46, 40), (47, 52), (37, 53), (35, 47), (33, 53), (24, 52)], CLOTH2_L)
    cv.rect((32, 10, 38, 17), SKIN_L)
    cv.poly([(27, 14), (43, 14), (46, 18), (47, 30), (49, 45), (21, 45), (23, 30), (24, 18)], CLOTH1_L)
    cv.poly([(30, 14), (37, 14), (33, 20)], SKIN_L)
    cv.rect((22, 34, 48, 37), CLOTH2_L)
    cv.rect((30, 34, 34, 37), BOOTS_L)
    cv.rect((41, 15, 42, 27), CLOTH2_L)
    # near arm (viewer left), in front
    cv.poly([(25, 15), (19, 19), (17, 29), (24, 29), (26, 22)], CLOTH1_L)
    cv.rrect((18, 27, 23, 38), 2, SKIN_L)
    cv.ell((16, 35, 24, 43), SKIN_L)
    return cv, (35, 15)


def body_W():
    cv = Canvas(72, 80)
    # far leg/boot
    cv.rect((36, 48, 41, 60), SKIN_L)
    cv.rrect((33, 57, 43, 74), 4, BOOTS_L)
    cv.ell((29, 67, 43, 75), BOOTS_L)
    cv.rect((32, 57, 44, 60), BOOTS_L)
    cv.rrect((40, 15, 51, 38), 4, PACK_L)
    cv.rect((40, 15, 51, 21), CLOTH2_L, clip=cv.label == PACK_L)
    # near leg/boot
    cv.rect((30, 48, 35, 61), SKIN_L)
    cv.rrect((27, 58, 37, 76), 4, BOOTS_L)
    cv.ell((22, 69, 38, 77), BOOTS_L)
    cv.rect((26, 58, 38, 61), BOOTS_L)
    cv.poly([(28, 40), (44, 40), (45, 51), (38, 52), (29, 52), (27, 50)], CLOTH2_L)
    cv.rect((32, 9, 38, 16), SKIN_L)
    cv.poly([(30, 14), (42, 14), (44, 20), (46, 44), (26, 45), (28, 30), (29, 18)], CLOTH1_L)
    cv.rect((27, 34, 45, 37), CLOTH2_L)
    cv.rect((38, 14, 39, 22), CLOTH2_L)  # strap
    cv.poly([(31, 15), (39, 15), (40, 27), (31, 28)], CLOTH1_L)
    cv.rrect((32, 26, 38, 37), 2, SKIN_L)
    cv.ell((30, 35, 39, 43), SKIN_L)
    return cv, (35, 14)


def body_NW():
    cv = Canvas(72, 80)
    # near arm (viewer left)
    cv.poly([(26, 15), (20, 19), (18, 29), (25, 29), (27, 22)], CLOTH1_L)
    cv.rrect((19, 27, 24, 38), 2, SKIN_L)
    cv.ell((18, 35, 25, 42), SKIN_L)
    boots_front(cv, dx=-1, toe_dx=-1, toe_up=2)
    cv.poly([(25, 40), (47, 40), (48, 52), (38, 53), (36, 48), (34, 53), (24, 52)], CLOTH2_L)
    cv.rect((33, 10, 39, 17), SKIN_L)
    cv.poly([(28, 14), (44, 14), (47, 18), (48, 30), (50, 45), (22, 45), (24, 30), (25, 18)], CLOTH1_L)
    cv.rect((23, 34, 49, 37), CLOTH2_L)
    cv.poly([(45, 16), (51, 20), (52, 29), (46, 29)], CLOTH1_L)
    cv.rrect((46, 27, 51, 38), 2, SKIN_L)
    cv.ell((45, 35, 53, 43), SKIN_L)
    cv.rrect((30, 16, 48, 39), 4, PACK_L)
    cv.rect((30, 16, 48, 22), CLOTH2_L, clip=cv.label == PACK_L)
    cv.rect((37, 30, 41, 33), BOOTS_L)  # buckle
    return cv, (36, 15)


def body_N():
    cv = Canvas(72, 80)
    boots_front(cv, toe_up=2)
    cv.poly([(25, 40), (47, 40), (48, 52), (38, 53), (36, 48), (34, 53), (24, 52)], CLOTH2_L)
    cv.rect((33, 10, 39, 17), SKIN_L)
    cv.poly([(28, 14), (44, 14), (47, 18), (48, 30), (51, 45), (21, 45), (24, 30), (25, 18)], CLOTH1_L)
    cv.rect((23, 34, 49, 37), CLOTH2_L)
    for side in (lambda p: p, mirror):
        cv.poly(side([(26, 15), (20, 19), (18, 29), (25, 29), (27, 22)]), CLOTH1_L)
        cv.rrect(side_box(side, (19, 27, 24, 38)), 2, SKIN_L)
        cv.ell(side_box(side, (17, 35, 25, 43)), SKIN_L)
    cv.rrect((26, 16, 46, 39), 4, PACK_L)
    cv.rect((26, 16, 46, 22), CLOTH2_L, clip=cv.label == PACK_L)
    cv.rect((34, 30, 38, 33), BOOTS_L)
    return cv, (36, 15)


# ---------------------------------------------------------------- head ----

def tufts(cv, dx=0):
    cv.poly([(10 + dx, 22), (8 + dx, 17), (13 + dx, 18), (14 + dx, 13), (18 + dx, 16),
             (21 + dx, 12), (23 + dx, 17), (29 + dx, 15), (27 + dx, 19), (31 + dx, 21)], HAIR_L)


def cap(cv, box):
    cv.ell(box, HAIR_L, clip=cv.rows(0, 26))


def eye(cv, x, y=32):
    cv.rect((x, y, x + 1, y + 2), EYE_L)
    cv.px(x, y, EYEHI_L)


def head_S():
    cv = Canvas(40, 48)
    cv.ell((8, 17, 32, 39), HAIR_L)
    cv.ell((8, 29, 12, 35), SKIN_L)
    cv.ell((28, 29, 32, 35), SKIN_L)
    cv.ell((11, 23, 29, 43), SKIN_L)
    cap(cv, (9, 16, 31, 38))
    tufts(cv)
    cv.poly([(10, 24), (12, 30), (15, 26), (18, 31), (21, 26), (24, 30), (27, 26), (29, 29), (30, 24)], HAIR_L)
    cv.poly([(9, 24), (12, 24), (12, 33), (9, 31)], HAIR_L)
    cv.poly([(31, 24), (28, 24), (28, 33), (31, 31)], HAIR_L)
    eye(cv, 14)
    eye(cv, 24)
    cv.rect((19, 39, 20, 39), MOUTH_L)
    return cv


def head_SW():
    cv = Canvas(40, 48)
    cv.ell((9, 17, 33, 40), HAIR_L)
    cv.ell((10, 23, 28, 43), SKIN_L)
    cv.ell((26, 29, 30, 35), SKIN_L)
    cap(cv, (8, 16, 32, 38))
    tufts(cv)
    cv.poly([(9, 24), (11, 30), (14, 26), (17, 31), (20, 26), (23, 30), (25, 25), (27, 24)], HAIR_L)
    cv.poly([(26, 23), (33, 23), (33, 35), (29, 37), (29, 28)], HAIR_L)
    eye(cv, 12)
    eye(cv, 21)
    cv.rect((16, 39, 17, 39), MOUTH_L)
    return cv


def head_W():
    cv = Canvas(40, 48)
    cv.ell((11, 17, 34, 40), HAIR_L)
    cv.ell((8, 23, 26, 43), SKIN_L)
    cap(cv, (8, 16, 32, 38))
    tufts(cv)
    cv.poly([(8, 24), (10, 30), (13, 26), (16, 30), (19, 24)], HAIR_L)
    cv.poly([(20, 23), (34, 23), (34, 36), (27, 38), (25, 30)], HAIR_L)
    cv.ell((21, 29, 25, 35), SKIN_L)
    eye(cv, 11)
    cv.rect((10, 39, 11, 39), MOUTH_L)
    return cv


def head_NW():
    cv = Canvas(40, 48)
    cv.ell((8, 25, 16, 43), SKIN_L)  # cheek sliver
    cv.ell((7, 29, 11, 35), SKIN_L)
    cv.rect((16, 38, 24, 43), SKIN_L)
    cv.ell((9, 17, 32, 41), HAIR_L)
    tufts(cv, dx=1)
    return cv


def head_N():
    cv = Canvas(40, 48)
    cv.ell((7, 29, 11, 34), SKIN_L)
    cv.ell((29, 29, 33, 34), SKIN_L)
    cv.rect((16, 37, 24, 43), SKIN_L)
    cv.ell((9, 17, 31, 41), HAIR_L)
    tufts(cv)
    cv.poly([(14, 38), (17, 43), (20, 39), (23, 43), (26, 38)], HAIR_L)
    return cv


# -------------------------------------------------------------- output ----

DIRS = ["S", "SW", "W", "NW", "N"]
BODIES = {"S": body_S, "SW": body_SW, "W": body_W, "NW": body_NW, "N": body_N}
HEADS = {"S": head_S, "SW": head_SW, "W": head_W, "NW": head_NW, "N": head_N}
BODY_RAMPS = {SKIN_L: SKIN, CLOTH1_L: CLOTH1, CLOTH2_L: CLOTH2, BOOTS_L: BOOTS, PACK_L: PACK}


def head_ramps(hair):
    return {SKIN_L: SKIN, HAIR_L: HAIR[hair]}


def compose(body_img, anchor, head_img):
    """72x104 frame: body at y offset 24, head pivot (20,44) on neck anchor."""
    frame = Image.new("RGBA", (72, 104), (0, 0, 0, 0))
    frame.alpha_composite(body_img, (0, 24))
    frame.alpha_composite(head_img, (anchor[0] - 20, anchor[1] + 24 - 44))
    return frame


def main():
    bodies, anchors, heads = {}, {}, {h: {} for h in HAIR}
    for d in DIRS:
        cv, anchor = BODIES[d]()
        bodies[d], anchors[d] = render(cv, BODY_RAMPS), anchor
        hcv = HEADS[d]()
        for hair in HAIR:
            heads[hair][d] = render(hcv, head_ramps(hair))

    body_sheet = Image.new("RGBA", (72 * 5, 80))
    head_sheet = Image.new("RGBA", (40 * 5, 48 * len(HAIR)))
    for i, d in enumerate(DIRS):
        body_sheet.alpha_composite(bodies[d], (72 * i, 0))
        for r, hair in enumerate(HAIR):
            head_sheet.alpha_composite(heads[hair][d], (40 * i, 48 * r))
    body_sheet.save(OUT / "fledgling_m_body_stand.png")
    head_sheet.save(OUT / "head_m_hair01.png")

    # 8-direction preview: SE/E/NE are mirrors of SW/W/NW.
    order = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
    src = {"NE": "NW", "E": "W", "SE": "SW"}
    rows = []
    for hair in HAIR:
        row = Image.new("RGBA", (72 * 8, 104))
        for i, d in enumerate(order):
            base = src.get(d, d)
            f = compose(bodies[base], anchors[base], heads[hair][base])
            if d in src:
                f = f.transpose(Image.FLIP_LEFT_RIGHT)
            row.alpha_composite(f, (72 * i, 0))
        rows.append(row)
    scale = 4
    pad = 8
    W, H = 72 * 8 * scale, (104 * scale + pad) * len(rows)
    sheet = Image.new("RGBA", (W, H), hx("#3E4A3D") + (255,))
    draw = ImageDraw.Draw(sheet)
    for r, row in enumerate(rows):
        y = r * (104 * scale + pad)
        for i in range(8):  # ground ellipse (done in Godot; here only for preview)
            cx = (72 * i + 36) * scale
            fy = y + (24 + 76) * scale
            draw.ellipse((cx - 18 * scale, fy - 4 * scale, cx + 18 * scale, fy + 4 * scale),
                         fill=hx("#2F392E") + (255,))
        sheet.alpha_composite(row.resize((row.width * scale, row.height * scale), Image.NEAREST), (0, y))
    for i, d in enumerate(order):
        draw.text((72 * i * scale + 8, 6), d, fill=(255, 246, 214, 255))
    sheet.save(OUT / "fledgling_m_preview.png")


if __name__ == "__main__":
    main()
