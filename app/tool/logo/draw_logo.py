"""Draw the cookbook's logo: a wooden spoon crossed with a pencil (cooking, and
writing it down), in the hand-drawn style of assets/recipe_icons.

Lines are polylines that get resampled, nudged by seeded noise and smoothed
(Catmull-Rom -> cubic Bezier). Colour fills sit a little off the lines, like a
print slightly out of register.

    python3 tool/logo/draw_logo.py <out-dir> [<app-dir>]

writes the icon sources to <out-dir> (icon.svg on paper, icon_foreground.svg
for Android's adaptive icon) and, given the app's folder, assets/logo.svg (one
ink, tinted by the app) and assets/logo_colour.svg.
"""
import math
import random
import sys
from pathlib import Path

OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)


INK = "#2B2D40"
PAPER = "#F4F1DE"
APRICOT = "#F2CC8F"
PEACH = "#E07A5F"
TEAL = "#81B29A"
WOOD = "#E3B778"


def f(v):
    t = f"{v:.1f}"
    if t.endswith(".0"):
        t = t[:-2]
    if t == "-0":
        t = "0"
    return t.replace("0.", ".", 1) if t.startswith("0.") else (t.replace("-0.", "-.", 1) if t.startswith("-0.") else t)


def j(*vals):
    """Join numbers SVG-style: a '-' always starts a new number; a leading '.' does only if the
    previous number already has a '.'; otherwise separate with a space."""
    out, last = "", ""
    for v in vals:
        if out and not (v.startswith("-") or (v.startswith(".") and "." in last)):
            out += " "
        out += v
        last = v
    return out


def wobble(points, rnd, amp=0.12, step=5.5, closed=False):
    pts = list(points)
    if closed:
        pts = pts + [pts[0]]
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        d = math.hypot(x1 - x0, y1 - y0)
        n = max(1, round(d / step))
        nx, ny = (-(y1 - y0) / d, (x1 - x0) / d) if d else (0, 0)
        for i in range(n):
            t = i / n
            j = rnd.uniform(-amp, amp) if out else 0
            out.append((x0 + (x1 - x0) * t + nx * j, y0 + (y1 - y0) * t + ny * j))
    out.append(pts[-1])
    if closed:
        # hand-drawn overshoot past the start
        (ax, ay), (bx, by) = out[0], out[1]
        out.append((ax + (bx - ax) * 0.5 + rnd.uniform(-0.2, 0.2), ay + (by - ay) * 0.5 + rnd.uniform(-0.2, 0.2)))
    return out


def smooth(pts):
    """Catmull-Rom through pts as relative cubics; coordinates rounded to .1 first so offsets don't drift."""
    r = lambda p: (round(p[0], 1), round(p[1], 1))
    if len(pts) < 3:
        a = r(pts[0])
        d = "M" + j(f(a[0]), f(a[1]))
        for p in pts[1:]:
            b = r(p)
            d += "l" + j(f(b[0] - a[0]), f(b[1] - a[1]))
            a = b
        return d
    cur = r(pts[0])
    d = "M" + j(f(cur[0]), f(cur[1]))
    for i in range(len(pts) - 1):
        p0 = pts[i - 1] if i else pts[0]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[i + 2] if i + 2 < len(pts) else p2
        c1 = r((p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6))
        c2 = r((p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6))
        e = r(p2)
        d += "c" + j(*(f(v) for v in (c1[0] - cur[0], c1[1] - cur[1], c2[0] - cur[0], c2[1] - cur[1], e[0] - cur[0], e[1] - cur[1])))
        cur = e
    return d


def rrect(x0, y0, x1, y1, r):
    """Rounded rectangle as a polyline (corners sampled), clockwise from top-left."""
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for k in range(3):
            a = math.radians(a0 + k * 45)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts[7:] + pts[:7]  # start mid-left-ish so the overshoot sits on a side


def arc(cx, cy, rx, ry, a0, a1, n=10):
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def rot(pts, deg, cx=24, cy=24):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts]


def move(pts, dx, dy):
    return [(x + dx, y + dy) for x, y in pts]


class Drawing:
    def __init__(self):
        self.fills = []   # (pts, colour)
        self.closed = []
        self.lines = []
        self.thin = []    # finer ink (details)

    def rotate(self, deg, cx=24, cy=24):
        self.fills = [(rot(p, deg, cx, cy), c) for p, c in self.fills]
        self.closed = [rot(p, deg, cx, cy) for p in self.closed]
        self.lines = [rot(p, deg, cx, cy) for p in self.lines]
        self.thin = [rot(p, deg, cx, cy) for p in self.thin]
        return self

    def add(self, other):
        self.fills += other.fills
        self.closed += other.closed
        self.lines += other.lines
        self.thin += other.thin
        return self


# ------------------------------------------------------------------ pieces

def spoon(cx=24, top=5, length=38, bowl_w=4.6, bowl_h=6.8):
    """A wooden spoon, upright: bowl on top."""
    d = Drawing()
    by = top + bowl_h
    bowl = arc(cx, by, bowl_w, bowl_h, -90, 270, 18)
    d.closed.append(bowl)
    d.fills.append((bowl, WOOD))
    neck = by + bowl_h
    end = top + length
    handle = [(cx - 0.9, neck - 0.3), (cx - 1.0, neck + 3), (cx - 1.4, end - 2.0), (cx - 1.1, end - 0.4),
              (cx, end + 0.3), (cx + 1.1, end - 0.4), (cx + 1.4, end - 2.0), (cx + 1.0, neck + 3), (cx + 0.9, neck - 0.3)]
    d.lines.append(handle)
    d.fills.append((handle, WOOD))
    # a dip in the bowl
    d.thin.append(arc(cx - 0.6, by + 0.4, bowl_w * 0.45, bowl_h * 0.55, 120, 230, 6))
    return d


def pencil(cx=24, top=5, length=38, w=5.2):
    d = Drawing()
    hw = w / 2
    cone = top + 6.5
    fer = top + length - 7.5
    end = top + length
    body = [(cx - hw, cone), (cx - hw, fer), (cx + hw, fer), (cx + hw, cone)]
    d.closed.append(body)
    d.fills.append((body, TEAL))
    tip = [(cx - hw, cone), (cx, top), (cx + hw, cone)]
    d.lines.append(tip)
    d.fills.append(([(cx - hw, cone), (cx, top + 0.6), (cx + hw, cone)], PAPER))
    d.fills.append(([(cx - 1.0, top + 2.3), (cx, top), (cx + 1.0, top + 2.3)], INK))
    d.thin.append([(cx - 1.1, top + 2.4), (cx + 1.1, top + 2.4)])
    d.thin.append([(cx - 0.2, cone + 1.5), (cx - 0.2, fer - 1.5)])   # facet
    ferrule = [(cx - hw, fer), (cx - hw, fer + 2.6), (cx + hw, fer + 2.6), (cx + hw, fer)]
    d.lines.append(ferrule)
    d.fills.append((ferrule, APRICOT))
    eraser = [(cx - hw, fer + 2.6), (cx - hw + 0.2, end - 1.6), (cx - hw + 1.2, end), (cx + hw - 1.2, end),
              (cx + hw - 0.2, end - 1.6), (cx + hw, fer + 2.6)]
    d.lines.append(eraser)
    d.fills.append((eraser, PEACH))
    return d


# ------------------------------------------------------------------ options

def opt_spoon_pencil():
    """A wooden spoon and a pencil, crossed: cooking and writing it down."""
    return [pencil(cx=24, top=4.5, length=39).rotate(34), spoon(cx=24, top=4.5, length=39).rotate(-34)]


def render(layers, seed, color, sw=None):
    sw = sw or (1.6 if color else 2.3)
    rnd = random.Random(seed)
    return "".join(render_layer(d, rnd, color, sw) for d in layers)


def render_layer(d, rnd, color, sw):
    ink = "".join(f'<path d="{smooth(wobble(p, rnd, closed=True))}"/>' for p in d.closed)
    ink += "".join(f'<path d="{smooth(wobble(p, rnd))}"/>' for p in d.lines)
    thin = "".join(f'<path d="{smooth(wobble(p, rnd, amp=0.05, step=99))}"/>' for p in d.thin)
    fills = ""
    halo = ""
    if color:
        for pts, c in d.fills:
            p = move(pts, 0.6, 0.5)
            fills += f'<path d="{smooth(wobble(p, rnd, amp=0.1, closed=True))}" fill="{c}" stroke="none"/>'
        halo = (f'<g fill="none" stroke="{PAPER}" stroke-width="{sw + 2.6}" stroke-linecap="round" '
                f'stroke-linejoin="round">{ink}</g>')
    stroke = INK if color else "#000000"
    return (f'{halo}{fills}<g fill="none" stroke="{stroke}" stroke-width="{sw}" stroke-linecap="round" '
            f'stroke-linejoin="round">{ink}<g stroke-width="{sw * 0.7:.2f}">{thin}</g></g>')


def svg(inner, bg=None, pad=0.0):
    g = lambda v: f"{v + 0:g}"  # 0 not -0.0, 48 not 48.0
    vb = f"{g(-pad)} {g(-pad)} {g(48 + 2 * pad)} {g(48 + 2 * pad)}"
    rect = f'<rect x="{g(-pad)}" y="{g(-pad)}" width="{g(48 + 2 * pad)}" height="{g(48 + 2 * pad)}" fill="{bg}"/>' if bg else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}">{rect}{inner}</svg>'


SEED = 11


def logo():
    """Bottom first: the pencil, then the spoon lying across it."""
    return [pencil(cx=24, top=4.5, length=39).rotate(34), spoon(cx=24, top=4.5, length=39).rotate(-34)]


mono = render(logo(), SEED, color=False)
col = render(logo(), SEED, color=True)
(OUT / "icon.svg").write_text(svg(col, bg=PAPER, pad=3.5))
# Android adaptive foreground: the drawing inside the 66/108 safe zone, transparent around it.
(OUT / "icon_foreground.svg").write_text(svg(col, pad=17))
APP = Path(sys.argv[2]) if len(sys.argv) > 2 else None
if APP:
    (APP / "assets/logo.svg").write_text(svg(mono))
    (APP / "assets/logo_colour.svg").write_text(svg(col))
print("ok", OUT)
