"""Fledgling (job awal) body + head sprites, male and female. Stand pose, 5 directions.

Run: python tools/sprite_gen/fledgling.py
Output: assets/sprites/player/*.png and a 4x preview in tools/sprite_gen/out/.
"""
import math
import os
import numpy as np
from PIL import Image

from render import DIRS, Capsule as C, Ellipsoid as E, project, render, hexrgb

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "sprites", "player")
PREVIEW = os.path.join(os.path.dirname(__file__), "out")

# Ramps: darkest (outline) -> lightest. Own colours, warm with red/purple-shifted shadows.
MATS = {
    "skin":   ["#5a2a26", "#8c4a3e", "#b66d58", "#d6957a", "#ecb999", "#fad8bd", "#fff0de"],
    "tunic":  ["#26332e", "#3c4f43", "#566d58", "#728a6c", "#93a985", "#b8c9a1", "#dde6c2"],
    "under":  ["#55402f", "#806549", "#a88b68", "#c9ae88", "#e2cfaa", "#f4e7c9", "#fffbea"],
    "shorts": ["#3d2318", "#5e3a27", "#80563a", "#a37350", "#c2936a", "#dcb68c", "#f2d9b4"],
    "legs":   ["#2a1a1f", "#43282d", "#5f3b3c", "#7d5450", "#9c6f66", "#bb8d80", "#d8ae9e"],
    "belt":   ["#241410", "#3e2418", "#5a3624", "#784a32", "#965f42", "#b37a58", "#cf9a76"],
    "boot":   ["#211514", "#382422", "#523433", "#6d4843", "#8a5f54", "#a97c6a", "#c79b84"],
    "cuff":   ["#5b4636", "#866b52", "#ad9070", "#cdb08e", "#e5ceac", "#f5e6ca", "#fffaea"],
    "bag":    ["#3a2914", "#5d4420", "#82622f", "#a68142", "#c4a05c", "#dcbe7e", "#f1dca6"],
    "hair":   ["#2e1a14", "#4c2c20", "#6c432f", "#8d5c40", "#ad7854", "#c9966c", "#e4b98e"],
    "hairf":  ["#3b1f1c", "#5e3229", "#824837", "#a5614a", "#c27e60", "#d99d7d", "#efc2a2"],
    "brass":  ["#3a2410", "#64421a", "#8e6524", "#b88c36", "#dcb556", "#f3d884", "#fff4c0"],
    "sole":   ["#2a1c16", "#4a3426", "#6e5038", "#8e6c4c", "#ab8a66", "#c6a782", "#dcc2a0"],
}

BODY_W, BODY_H, BODY_PIVOT = 72, 80, (36, 76)
HEAD_W, HEAD_H, HEAD_PIVOT = 52, 66, (26, 60)
HEAD_SCALE = 1.38
NECK = (0.0, 57.0, 0.0)


def legs_and_boots(prims, hip_w, leg_mat, thigh_r):
    for s in (-1, 1):
        x = s * hip_w
        prims += [
            E("sole", (x * 1.08, 1.9, 2.7), (7.0, 1.9, 9.8)),        # thick sole, sticks out past the upper
            E("boot", (x * 1.08, 4.4, 2.4), (6.4, 4.9, 9.0)),        # foot, long toward front
            C("boot", (x, 4.5, 0), (x, 13.5, -0.3), 5.6, 5.0),         # shaft
            E("cuff", (x, 14.4, -0.2), (6.1, 2.2, 6.1)),             # folded cuff
            C(leg_mat, (x, 14, 0), (x * 0.95, 27, 0), thigh_r - 1.4, thigh_r),
        ]


def arms(prims, sh_x, sleeve_mat):
    for s in (-1, 1):
        prims += [
            E(sleeve_mat, (s * sh_x, 51.5, 0), (4.8, 5.0, 4.8)),      # puffy short sleeve
            E("under", (s * (sh_x + 0.3), 47.4, 0.1), (4.2, 1.2, 4.2)),  # sleeve trim
            C("skin", (s * (sh_x + 0.8), 49, 0), (s * (sh_x + 1.6), 40, 0.3), 2.9, 2.7),
            C("skin", (s * (sh_x + 1.6), 40, 0.3), (s * (sh_x + 2.0), 32, 1.2), 2.7, 2.6),
            E("skin", (s * (sh_x + 2.1), 29.2, 1.5), (3.3, 3.9, 3.2)),  # mitten hand
        ]


def male_body():
    p = []
    legs_and_boots(p, 5.0, "shorts", 6.2)
    p += [
        E("shorts", (0, 28.5, 0), (11.6, 7.5, 7.8)),               # baggy shorts seat
        E("under", (0, 30.6, 0.2), (12.0, 1.1, 8.5)),               # hem trim
        E("tunic", (0, 33.5, 0.2), (11.8, 4.2, 8.3)),               # tunic hem
        E("belt", (0, 36.6, 0.2), (11.0, 1.9, 7.9)),
        E("brass", (0, 36.6, 7.9), (1.9, 1.8, 0.9)),                # buckle
        E("bag", (-8.4, 33.6, 5.0), (2.6, 3.0, 2.2)),               # belt pouch
        E("tunic", (0, 43.5, 0), (10.4, 9.5, 7.0)),                 # belly / chest
        E("tunic", (0, 50.5, 0.3), (11.2, 6.2, 7.0)),               # chest + shoulders
        E("under", (0, 55.2, 1.5), (6.2, 2.4, 5.0)),                # undershirt collar
        C("skin", (0, 53, 0), (0, 58.5, 0), 3.4),                   # neck stump
        E("bag", (0, 46.0, -8.6), (7.6, 8.2, 4.2)),                 # backpack
        E("bag", (0, 52.6, -8.0), (7.0, 2.6, 3.6)),                 # backpack flap
        C("belt", (-8.6, 53.5, 3.0), (7.8, 37.5, 7.6), 1.15),       # diagonal strap
        E("brass", (-1.6, 46.2, 7.6), (1.3, 1.3, 0.8)),             # strap ring
        C("belt", (-4.5, 54.0, -4.6), (-4.5, 41.0, -7.9), 1.0),     # backpack straps
        C("belt", (4.5, 54.0, -4.6), (4.5, 41.0, -7.9), 1.0),
        E("brass", (0, 50.0, -12.4), (1.4, 1.2, 0.8)),              # flap clasp
        E("sole", (0, 39.0, -12.0), (5.6, 1.3, 1.6)),               # bedroll roll at bag bottom
    ]
    arms(p, 11.0, "tunic")
    return p


def female_body():
    p = []
    legs_and_boots(p, 4.3, "legs", 4.9)
    p += [
        E("tunic", (0, 30.0, 0), (11.6, 6.4, 8.6)),                 # flared skirt
        E("tunic", (0, 26.4, 0), (12.6, 3.0, 9.4)),                 # skirt hem flare
        E("cuff", (0, 24.6, 0), (12.4, 1.4, 9.2)),                  # hem trim
        E("belt", (0, 36.6, 0.2), (9.4, 1.8, 7.0)),
        E("brass", (0, 36.6, 7.0), (1.7, 1.6, 0.8)),
        E("under", (0, 44.0, 6.0), (2.6, 8.0, 1.0)),                # laced front panel
        E("tunic", (0, 43.5, 0), (9.0, 9.5, 6.4)),
        E("tunic", (0, 50.2, 0.3), (9.8, 6.0, 6.4)),
        E("under", (0, 55.0, 1.5), (5.6, 2.3, 4.6)),
        C("skin", (0, 53, 0), (0, 58.5, 0), 3.1),
        E("bag", (10.2, 31.5, 2.0), (3.6, 4.4, 3.4)),               # hip satchel
        E("bag", (10.4, 34.0, 2.2), (3.8, 1.6, 3.6)),               # satchel flap
        E("brass", (12.4, 32.6, 4.4), (0.9, 1.0, 0.8)),
        C("belt", (-7.6, 53.0, 3.0), (9.6, 34.5, 3.6), 1.0),        # satchel strap
    ]
    arms(p, 9.6, "tunic")
    return p


def male_head():
    p = [
        E("skin", (0, 13.0, 0), (10.6, 10.8, 10.0)),                # skull
        E("skin", (0, 8.6, 3.4), (8.8, 7.0, 7.4)),                  # cheeks / chin
        E("hair", (0, 16.4, -1.2), (11.6, 10.6, 11.0)),             # hair cap
    ]
    # spikes: two bent segments each, uneven lengths so the silhouette is not a cone
    n = 18
    for i in range(n):
        a = i / n * 2 * math.pi + 0.15 * math.sin(i * 1.7)
        sx, sz = math.sin(a), math.cos(a)
        if sz > 0.55:  # face side: handled by bangs
            continue
        L = 1.0 + 0.22 * math.sin(i * 2.3)
        base = (sx * 5.0, 23.0, sz * 5.0 - 1.2)
        mid = (sx * 10.6, 17.5, sz * 10.2 - 1.2)
        tip = (sx * 12.2 * L, 12.0 - 1.6 * L + abs(sz) * 0.8, sz * 11.6 * L - 1.2)
        p += [C("hair", base, mid, 3.4, 2.6), C("hair", mid, tip, 2.6, 0.8)]
    # crown tufts flicking back; uneven heights keep the top round, not a flat ridge
    for bx, by, bz in ((-4.6, 25.6, -6.5), (-2.2, 28.4, -4.0), (0.6, 29.6, -5.8), (3.2, 27.6, -3.6), (5.0, 25.0, -6.8)):
        p.append(C("hair", (bx * 0.4, 24.0, -0.5), (bx, by, bz), 3.1, 0.9))
    for i, x in enumerate((-7.8, -4.8, -1.8, 1.4, 4.4, 7.4)):     # bangs, swept slightly right
        L = (1.0, 1.25, 0.9, 1.2, 1.0, 0.85)[i]
        p.append(C("hair", (x * 0.7, 20.2, 6.4), (x * 1.08 + 1.0, 19.0 - 2.6 * L, 10.3), 3.0, 0.8))
    for s in (-1, 1):                                              # sideburns
        p.append(C("hair", (s * 9.5, 16, 3), (s * 10.6, 7.5, 3.6), 2.8, 0.9))
    return p


def female_head():
    p = [
        E("skin", (0, 13.0, 0), (10.2, 10.6, 9.8)),
        E("skin", (0, 8.8, 3.4), (8.4, 6.8, 7.2)),
        E("hairf", (0, 16.2, -1.0), (11.0, 10.4, 10.6)),
    ]
    n = 18
    for i in range(n):                                             # wavy locks to the shoulders
        a = i / n * 2 * math.pi
        sx, sz = math.sin(a), math.cos(a)
        if sz > 0.4:
            continue
        L = 1.0 + 0.18 * math.sin(i * 2.9)
        wave = 1.2 * math.sin(i * 1.3)
        top = (sx * 7.5, 21.0, sz * 7.0 - 1.0)
        mid = (sx * 11.4, 11.0, sz * 10.8 - 1.0)
        tip = (sx * 11.8 + wave * sz, 4.5 - 2.5 * L, sz * 11.2 - 1.0 + wave * sx)
        p += [C("hairf", top, mid, 3.2, 2.6), C("hairf", mid, tip, 2.6, 0.9)]
    for s in (-1, 1):                                              # side locks framing the face
        p += [C("hairf", (s * 8.4, 17, 5.2), (s * 10.2, 8.0, 5.6), 2.6, 2.0),
              C("hairf", (s * 10.2, 8.0, 5.6), (s * 9.6, 1.5, 5.0), 2.0, 0.8)]
    for i, x in enumerate((-6.4, -3.6, -0.8, 2.0, 4.8, 7.0)):     # bangs, uneven, side-parted
        L = (1.0, 1.2, 1.1, 0.95, 1.15, 0.9)[i]
        p.append(C("hairf", (x * 0.8 - 0.8, 20.4, 6.6), (x, 19.3 - 2.4 * L, 10.3), 2.7, 0.9))
    p += [E("brass", (8.6, 16.6, 7.4), (1.0, 2.0, 1.0))]           # hair clip above the right side lock
    return p


def scaled(prims, k):
    for pr in prims:
        if isinstance(pr, E):
            pr.c, pr.r = pr.c * k, pr.r * k
        else:
            pr.a, pr.b, pr.ra, pr.rb = pr.a * k, pr.b * k, pr.ra * k, pr.rb * k
    return prims


def textures(buf):
    """Painterly surface detail: cloth folds, boot wrinkles, hair strands and a shine band."""
    pc, n, mat = buf["pc"], buf["n"], buf["mat"]
    x, y, z = pc[..., 0], pc[..., 1], pc[..., 2]
    ang = np.arctan2(x, z)
    d = np.zeros(x.shape)

    def on(m, v):
        nonlocal d
        d = np.where(mat == m, d + v, d)

    hang = np.clip((45.0 - y) / 9.0, 0, 1)                        # folds only below the chest
    on("tunic", 0.13 * np.sin(ang * 6.0 + y * 0.10) * hang
               + 0.07 * np.sin(ang * 11.0 - y * 0.35) * (y > 46)
               - 0.14 * ((y > 37.6) & (y < 39.0)))                # shadow crease over the belt
    on("shorts", 0.16 * np.tanh(2 * np.sin(y * 0.75 + ang * 2.5)) + 0.06 * np.sin(ang * 9)
                - 0.2 * (np.abs(np.abs(ang) - 1.57) < 0.12))                       # side seams
    on("legs", 0.06 * np.sin(y * 1.1 + ang))
    on("boot", 0.1 * np.sin(y * 1.8) * ((y > 6) & (y < 13))
              + 0.24 * (z > 7.0)                                                # toe cap shine
              - 0.22 * ((y > 6.2) & (y < 7.4) & (z > 2.5)))                    # instep crease
    on("bag", 0.05 * np.sin(x * 1.5) * np.sin(y * 1.5))
    on("under", 0.06 * np.sin(ang * 8)
               - 0.3 * ((np.sin(y * 2.4 + np.abs(x) * 2.4) > 0.55) & (y > 37) & (y < 52) & (z > 4)))  # front lacing
    for hm, ring in (("hair", 27.0), ("hairf", 26.0)):
        strands = 0.2 * np.tanh(2.5 * np.sin(ang * 13 + y * 0.22)) + 0.07 * np.sin(ang * 31 + 1.7)
        shine = 0.2 * np.exp(-((y - ring) / 1.7) ** 2) * (n[..., 1] > -0.2)
        on(hm, strands + shine)
    return d


def face_decals(eye_y=10.2 * HEAD_SCALE, eye_x=4.0 * HEAD_SCALE, female=False):
    eye = hexrgb("#2b1820")
    iris = hexrgb("#6d4a8a")
    shine = hexrgb("#fff8f0")
    blush = hexrgb("#f2a48e")
    mouth = hexrgb("#b0614f")

    def draw(img, buf, yaw, pivot):
        def visible(pt):
            x, y, dep = project(pt, yaw, pivot)
            xi, yi = int(math.floor(x)), int(math.floor(y))
            if not (0 <= xi < img.shape[1] and 0 <= yi < img.shape[0]):
                return None
            if buf["mat"][yi, xi] != "skin" or abs(buf["depth"][yi, xi] - (dep - 120.0)) > 1.6:
                return None
            return xi, yi

        def put(x, y, c):
            if 0 <= x < img.shape[1] and 0 <= y < img.shape[0] and img[y, x, 3]:
                img[y, x, :3] = c

        for s in (-1, 1):
            v = visible((s * eye_x, eye_y, 9.6 * HEAD_SCALE))
            if not v:
                continue
            x, y = v
            # 2x3 eye: dark top two rows, coloured iris below, one shine pixel
            for dy in range(4):
                put(x, y - 2 + dy, eye if dy < 3 else iris)
                put(x + 1, y - 2 + dy, eye if dy < 2 else iris)
            put(x + (1 if s < 0 else 0), y - 2, shine)
            if female:
                put(x - 1 if s < 0 else x + 2, y - 2, eye)  # lash flick
            b = visible((s * (eye_x + 1.0), eye_y - 3.6, 8.6 * HEAD_SCALE))
            if b:
                put(b[0], b[1], blush)
        m = visible((0, 5.4 * HEAD_SCALE, 9.4 * HEAD_SCALE))
        if m:
            put(m[0], m[1], mouth)
    return draw


def bake(prims, w, h, pivot, stripes=None, decals=None):
    return {d: render(prims, MATS, w, h, pivot, math.radians(a), stripes, decals) for d, a in DIRS.items()}


def strip(frames):
    w = frames["S"].shape[1]
    sheet = np.zeros((frames["S"].shape[0], w * 5, 4), np.uint8)
    for i, d in enumerate(DIRS):
        sheet[:, i * w:(i + 1) * w] = frames[d]
    return Image.fromarray(sheet, "RGBA")


def composite(body, head, yaw):
    """Paste head on body at the neck anchor (what the game will do at runtime)."""
    img = Image.fromarray(body, "RGBA")
    ax, ay, _ = project(NECK, yaw, BODY_PIVOT)
    hx = int(round(ax - HEAD_PIVOT[0]))
    hy = int(round(ay - HEAD_PIVOT[1] + 6))  # head sinks 3 px onto the neck
    canvas = Image.new("RGBA", (BODY_W, BODY_H + 44), (0, 0, 0, 0))
    canvas.alpha_composite(img, (0, 44))
    canvas.alpha_composite(Image.fromarray(head, "RGBA"), (hx, hy + 44))
    return canvas


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)
    sets = {
        "m": (male_body(), scaled(male_head(), HEAD_SCALE), "hair", False),
        "f": (female_body(), scaled(female_head(), HEAD_SCALE), "hairf", True),
    }
    rows = []
    for g, (bp, hp, hm, fem) in sets.items():
        body = bake(bp, BODY_W, BODY_H, BODY_PIVOT, textures)
        head = bake(hp, HEAD_W, HEAD_H, HEAD_PIVOT, textures, face_decals(female=fem))
        strip(body).save(os.path.join(OUT, f"fledgling_{g}_body_stand.png"))
        strip(head).save(os.path.join(OUT, f"head_{g}_01_stand.png"))
        rows.append([composite(body[d], head[d], math.radians(a)) for d, a in DIRS.items()])

    cw, ch = rows[0][0].size
    pv = Image.new("RGBA", (cw * 5, ch * len(rows)), (191, 200, 208, 255))
    for r, row in enumerate(rows):
        for c, im in enumerate(row):
            pv.alpha_composite(im, (c * cw, r * ch))
    pv = pv.resize((pv.width * 4, pv.height * 4), Image.NEAREST)
    pv.save(os.path.join(PREVIEW, "fledgling_preview.png"))
    print("ok", pv.size)


if __name__ == "__main__":
    main()
