"""Generate hand-drawn cookbook icon variants as SVG + a comparison sheet (HTML).

Lines are polylines that get resampled, nudged by seeded noise and smoothed
(Catmull-Rom -> cubic Bezier), matching the wobbly style of assets/recipe_icons.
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
INDIGO = "#3D405B"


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


# ---- handwritten letters (x, baseline y, x-height h) -> list of polylines ----
def letter(ch, x, y, h):
    """Monoline lowercase letters: x-height h, baseline y. Returns (polylines, advance)."""
    w = h * 0.84
    asc = h * 1.62
    if ch == "c":
        return [arc(x + w / 2, y - h / 2, w / 2, h / 2, -42, -318, 10)], w
    if ch == "o":
        return [arc(x + w / 2, y - h / 2, w / 2, h / 2, -95, 272, 12)], w
    if ch == "k":
        return [[(x, y - asc), (x, y)],
                [(x + w * 0.88, y - h), (x + 0.15, y - h * 0.4)],
                [(x + w * 0.32, y - h * 0.6), (x + w * 0.92, y)]], w
    if ch == "b":
        return [[(x, y - asc), (x, y)], arc(x + w / 2, y - h / 2, w / 2, h / 2, 180, 535, 12)], w
    raise ValueError(ch)


def word(s, x, y, h, gap=None, seed=0):
    """Letters with a little hand-placed irregularity: per-letter tilt and baseline drift."""
    gap = h * 0.3 if gap is None else gap
    rnd = random.Random(seed)
    lines = []
    for ch in s:
        ls, w = letter(ch, x, y, h)
        a = math.radians(rnd.uniform(-4, 4))
        dy = rnd.uniform(-0.25, 0.25)
        cx, cy = x + w / 2, y - h / 2
        lines += [[(cx + (px - cx) * math.cos(a) - (py - cy) * math.sin(a),
                    cy + (px - cx) * math.sin(a) + (py - cy) * math.cos(a) + dy) for px, py in l] for l in ls]
        x += w + gap
    return lines


# ---- the book ----
# Upright geometry in a 48 grid, rotated as a whole.
COVER = (16.5, 7, 39.5, 36.5)
def book_lines(cover_frame=True):
    x0, y0, x1, y1 = COVER
    lines = []
    closed = []
    closed.append(rrect(x0, y0, x1, y1, 2.2))                       # front cover
    if cover_frame:
        closed.append(rrect(x0 + 2.6, y0 + 2.6, x1 - 2.6, y1 - 2.6, 1.2))  # inner frame
    # spine: back edge to the left, joins cover top-left and bottom-left
    lines.append([(x0 + 1.2, y0 + 0.2), (x0 - 3.2, y0 + 1.6), (x0 - 4.4, y0 + 3.6),
                  (x0 - 4.4, y1 + 1.6), (x0 - 3.0, y1 + 3.6), (x0 + 0.6, y1 + 3.4)])
    lines.append([(x0 - 2.4, y0 + 3.0), (x0 - 2.4, y1 + 2.2)])        # spine fold
    # page block along the bottom: outer edge + page lines
    lines.append([(x0 + 0.4, y1 + 3.4), (x1 - 1.4, y1 + 3.0), (x1 - 0.2, y1 + 1.6), (x1 + 0.1, y1 - 1.2)])
    lines.append([(x0 + 1.8, y1 + 1.7), (x1 - 2.4, y1 + 1.4)])
    # bookmark tabs out of the top
    lines.append([(x0 + 6.0, y0 + 0.1), (x0 + 6.0, y0 - 3.6), (x0 + 8.6, y0 - 3.8), (x0 + 8.8, y0)])
    lines.append([(x0 + 10.4, y0 - 0.1), (x0 + 10.6, y0 - 5.0), (x0 + 13.4, y0 - 4.8), (x0 + 13.4, y0 - 0.2)])
    # ribbon out of the bottom
    lines.append([(x0 + 8.0, y1 + 3.3), (x0 + 8.3, y1 + 5.6), (x0 + 7.6, y1 + 7.4), (x0 + 8.4, y1 + 9.4)])
    return lines, closed


def spine_label():
    x0, y0, x1, y1 = COVER
    return rrect(x0 - 1.7, y0 + 7, x0 - 0.3, y0 + 13, 0.5)


def emblem_text():
    x0, y0, x1, y1 = COVER
    h = 3.6
    width = 4 * h * 0.84 + 3 * h * 0.3
    left = (x0 + x1) / 2 - width / 2
    return word("cook", left - 0.4, y0 + 13.6, h, seed=3) + word("book", left + 0.5, y0 + 22.6, h, seed=5)


def emblem_utensils():
    """Crossed spoon and fork in the middle of the cover."""
    cx, cy = (COVER[0] + COVER[2]) / 2, (COVER[1] + COVER[3]) / 2
    s = []
    # spoon: bowl + handle, leaning right
    def rot(pts, deg):
        a = math.radians(deg)
        return [(cx + (x - cx) * math.cos(a) - (y - cy) * math.sin(a), cy + (x - cx) * math.sin(a) + (y - cy) * math.cos(a)) for x, y in pts]
    bowl = arc(cx, cy - 5.5, 2.3, 3.4, 0, 360, 14)
    handle = [(cx, cy - 2.1), (cx + 0.1, cy + 9)]
    s += [rot(bowl, 28), rot(handle, 28)]
    # fork: shaft + three tines, leaning left
    fork = [[(cx, cy - 1.2), (cx - 0.1, cy + 9)],
            [(cx - 2.2, cy - 8.5), (cx - 2.1, cy - 3.4), (cx, cy - 1.2), (cx + 2.1, cy - 3.4), (cx + 2.2, cy - 8.5)],
            [(cx, cy - 8.5), (cx, cy - 3)]]
    s += [rot(p, -28) for p in fork]
    return s


def emblem_whisk():
    cx, cy = (COVER[0] + COVER[2]) / 2, (COVER[1] + COVER[3]) / 2 + 0.5
    loops = [arc(cx, cy - 3.6, r, 6.4, 0, 360, 16) for r in (4.4, 2.2)] + [[(cx, cy - 10), (cx, cy + 2.4)]]
    handle = [[(cx - 0.9, cy + 2.2), (cx - 0.8, cy + 8.6), (cx + 0.9, cy + 8.6), (cx + 0.8, cy + 2.2)]]
    return loops + handle


def emblem_steam_pot():
    cx, cy = (COVER[0] + COVER[2]) / 2, (COVER[1] + COVER[3]) / 2 + 1.5
    pot = [[(cx - 6.5, cy - 1.0), (cx + 6.5, cy - 1.2)],
           [(cx - 5.6, cy - 1.0), (cx - 5.3, cy + 4.2), (cx - 3.8, cy + 6.0), (cx + 3.8, cy + 6.0), (cx + 5.3, cy + 4.2), (cx + 5.6, cy - 1.2)]]
    steam = []
    for dx in (-2.6, 0.2, 3.0):
        steam.append([(cx + dx, cy - 3.0), (cx + dx + 1.0, cy - 4.6), (cx + dx - 0.2, cy - 6.4), (cx + dx + 0.8, cy - 8.2)])
    return pot + steam


ONLY = {"A_lettered"}
VARIANTS = {
    "A_lettered":  dict(emblem=emblem_text, frame=True, emblem_sw=0.72, emblem_amp=0.03, emblem_step=99, title="A · lettered cover", note="Cleaner lettering: thinner, steadier strokes, open counters."),
    "B_utensils":  dict(emblem=emblem_utensils, frame=True, title="B · spoon & fork", note="Same book, crossed spoon and fork on the cover."),
    "C_whisk":     dict(emblem=emblem_whisk, frame=True, title="C · whisk", note="Same book, a whisk on the cover. Ties in with the whisk avatar."),
    "D_pot":       dict(emblem=emblem_steam_pot, frame=False, title="D · steaming pot", note="No inner frame. A steaming pot instead, which stays readable at small sizes."),
}

TILT = -9  # degrees, top leaning right like the reference


def build(name, v, seed, color, sw=None):
    sw = sw or (1.5 if color else 1.9)
    rnd = random.Random(seed)
    lines, closed = book_lines(v["frame"])
    em = v["emblem"]()
    paths = [smooth(wobble(p, rnd, closed=True)) for p in closed]
    paths.append(smooth(wobble(spine_label(), rnd, amp=0.1, step=99, closed=True)))
    paths += [smooth(wobble(p, rnd)) for p in lines]
    em_amp = v.get("emblem_amp", 0.12)
    em_paths = [smooth(wobble(p, rnd, amp=em_amp, step=v.get("emblem_step", 1.2))) for p in em]
    stroke = "".join(f'<path d="{d}"/>' for d in paths)
    esw = sw * v.get("emblem_sw", 1.0)
    em_stroke = "".join(f'<path d="{d}"/>' for d in em_paths)

    fills = ""
    if color:
        x0, y0, x1, y1 = COVER
        def fill(pts, c, dx=0.7, dy=0.6):
            pts = [(x + dx, y + dy) for x, y in pts]
            return f'<path d="{smooth(wobble(pts, rnd, amp=0.1, closed=True))}" fill="{c}" stroke="none"/>'
        fills += fill([(x0 - 4.2, y0 + 2.0), (x0, y0 + 0.2), (x0, y1 + 3.2), (x0 - 4.2, y1 + 2.0)], '#C8A974', 0.4, 0.3)  # spine
        fills += fill([(x0 - 1, y1 - 1), (x1, y1 - 1), (x1 - 0.3, y1 + 1.8), (x1 - 1.4, y1 + 3.1), (x0 + 0.4, y1 + 3.5), (x0 - 1, y1 + 3)], PAPER, 0.2, 0.1)
        fills += fill(rrect(x0, y0, x1, y1, 2.2), APRICOT)                                   # cover
        fills += fill([(x0 + 6.0, y0 - 3.6), (x0 + 8.7, y0 - 3.8), (x0 + 8.8, y0), (x0 + 6, y0)], TEAL, 0.3, 0.3)
        fills += fill([(x0 + 10.6, y0 - 5.0), (x0 + 13.4, y0 - 4.8), (x0 + 13.4, y0), (x0 + 10.5, y0)], PEACH, 0.3, 0.3)
        fills += fill([(x0 + 7.4, y1 + 3.4), (x0 + 8.9, y1 + 3.4), (x0 + 8.9, y1 + 9.4), (x0 + 7.9, y1 + 9.6)], PEACH, 0.2, 0.0)

    # Coloured: a paper-coloured edge behind everything, like a die-cut sticker, so
    # the dark outline still reads on night paper (invisible on day paper).
    halo = ""
    if color:
        halo = (f'<g fill="none" stroke="{PAPER}" stroke-width="{sw + 2.4}" stroke-linecap="round" '
                f'stroke-linejoin="round">{stroke}</g>')
    g = (f'<g transform="rotate({TILT} 24 24)">{halo}{fills}'
         f'<g fill="none" stroke="{INK if color else "#000000"}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round">{stroke}'
         f'<g stroke-width="{esw:.2f}">{em_stroke}</g></g></g>')
    return g


def svg(inner, bg=None, pad=0):
    vb = f"{-pad} {-pad} {48 + 2 * pad} {48 + 2 * pad}"
    rect = f'<rect x="{-pad}" y="{-pad}" width="{48 + 2 * pad}" height="{48 + 2 * pad}" fill="{bg}"/>' if bg else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}">{rect}{inner}</svg>'


cards = []
for i, (name, v) in enumerate(VARIANTS.items()):
    if name not in ONLY:
        continue
    mono = build(name, v, 7 + i, color=False)
    col = build(name, v, 7 + i, color=True)
    (OUT / f"{name}_mono.svg").write_text(svg(mono))
    (OUT / f"{name}_launcher.svg").write_text(svg(col, bg=PAPER, pad=3.5))
    launcher = svg(col, bg=PAPER, pad=3.5)
    cards.append(f"""
    <div class="card">
      <h2>{v['title']}</h2>
      <p>{v['note']}</p>
      <div class="row">
        <div class="big">{launcher}</div>
        <div class="col">
          <div class="mono">{svg(mono)}</div>
          <div class="sizes">
            <div class="ic s96">{launcher}</div><div class="ic s60">{launcher}</div>
            <div class="ic s40">{launcher}</div><div class="ic s29">{launcher}</div>
          </div>
          <div class="inapp"><span class="m28">{svg(mono)}</span> Cookbook</div>
        </div>
      </div>
    </div>""")

html = f"""<!DOCTYPE html><html><head><meta charset="utf-8"><style>
body{{margin:0;padding:28px;background:#E8E2C6;font-family:-apple-system,Helvetica,sans-serif;color:{INK}}}
.grid{{display:grid;grid-template-columns:1fr;gap:22px;max-width:620px}}
.card{{background:{PAPER};border-radius:14px;padding:18px 20px}}
h2{{margin:0 0 2px;font-size:20px}} p{{margin:0 0 12px;font-size:13px;opacity:.75}}
.row{{display:flex;gap:18px;align-items:flex-start}}
.big svg{{width:260px;height:260px;border-radius:58px;box-shadow:0 2px 8px #0003;display:block}}
.col{{display:flex;flex-direction:column;gap:12px}}
.mono svg{{width:120px;height:120px;background:#fff;border-radius:10px}}
.sizes{{display:flex;gap:10px;align-items:flex-end}}
.ic svg{{display:block;box-shadow:0 1px 4px #0003}}
.s96 svg{{width:96px;height:96px;border-radius:21px}} .s60 svg{{width:60px;height:60px;border-radius:13px}}
.s40 svg{{width:40px;height:40px;border-radius:9px}} .s29 svg{{width:29px;height:29px;border-radius:7px}}
.inapp{{display:flex;align-items:center;gap:8px;font-size:18px;font-weight:600}}
.m28 svg{{width:28px;height:28px;display:block}}
</style></head><body><div class="grid">{''.join(cards)}</div></body></html>"""
(OUT / "sheet.html").write_text(html)

APP = Path(sys.argv[2]) if len(sys.argv) > 2 else None
if APP:
    v = VARIANTS["A_lettered"]
    i = list(VARIANTS).index("A_lettered")
    mono = build("A_lettered", v, 7 + i, color=False)
    col = build("A_lettered", v, 7 + i, color=True)
    (APP / "assets/logo.svg").write_text(svg(mono))
    (APP / "assets/logo_colour.svg").write_text(svg(col))
    (OUT / "icon.svg").write_text(svg(col, bg=PAPER, pad=3.5))
    # Android adaptive foreground: art inside the 66/108 safe zone, transparent around it.
    (OUT / "icon_foreground.svg").write_text(svg(col, pad=15))
print("ok", OUT)
