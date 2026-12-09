"""Writes the logo and icon SVGs and renders every platform icon from them.

The drawing lives here (KNIFE, PENCIL, SPOON and their colours): change it
here and run scripts/make_icons.sh, never edit the generated files by hand.
Writes app/assets/logo*.svg, app/assets/icon/*, app/web/favicon.*,
app/web/icons/*, and the iOS and Android launcher icons.

Needs rsvg-convert (brew install librsvg) and Pillow; make_icons.sh sets
both up.
"""
import io
import subprocess
import sys
from pathlib import Path

from PIL import Image

APP = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "app"

PAPER = "#F7EFDF"
RULE = "#E4D6B8"

KNIFE = (
    '<g transform="translate(-62 2) translate(120 120) scale(0.86) translate(-120 -107)">'
    '<path d="M106 122L106 34C106 24 112 20 118 20C132 24 140 50 140 84L140 110C140 118 136 122 130 122Z" fill="{blade}"/>'
    '<path d="M108 118L132 118L132 182A12 12 0 0 1 108 182Z" fill="{handle}"/>'
    '<rect x="108" y="122" width="24" height="7" fill="{bolster}"/></g>'
)
PENCIL = (
    '<g transform="translate(0 2) translate(120 120) scale(0.82) translate(-120 -113.5)">'
    '<g transform="translate(0 227) scale(1 -1)">'
    '<path d="M107 176L133 176L120 216Z" fill="{wood}"/>'
    '<path d="M116.1 204L123.9 204L120 216Z" fill="{lead}"/>'
    '<path d="M107 46L133 46L133 178Q128.7 187 124.3 178Q120 187 115.7 178Q111.3 187 107 178Z" fill="{body}"/>'
    '<rect x="107" y="34" width="26" height="13" fill="{ferrule}"/>'
    '<path d="M107 35L107 24A13 13 0 0 1 133 24L133 35Z" fill="{eraser}"/></g></g>'
)
SPOON = (
    '<g transform="translate(62 2) translate(120 120) scale(0.8) translate(-120 -114)">'
    '<ellipse cx="120" cy="54" rx="33" ry="42" fill="{spoon}"/>'
    '<path d="M94 80L146 80C139.7 90.2 133 100 133 112L133 204L107 204L107 112C107 100 100.3 90.2 94 80Z" fill="{spoon}"/>'
    '<ellipse cx="120" cy="51" rx="21" ry="29" fill="{bowl}"/>'
    '<path d="M107 203L133 203A13 13 0 0 1 107 203Z" fill="{spoon}"/></g>'
)

COLOURS = dict(
    blade="#688E26", handle="#688E26", bolster="#4E6B1C",
    wood="#E9C48D", lead="#550527", body="#FAA613", ferrule="#B7A78F", eraser="#A10702",
    spoon="#F44708", bowl="#A10702",
)


def utensils(colours=COLOURS):
    return KNIFE.format(**colours) + PENCIL.format(**colours) + SPOON.format(**colours)


ONE_INK_KNIFE = (
    '<g transform="translate(-62 2) translate(120 120) scale(0.86) translate(-120 -107)">'
    '<path d="M106 122L106 34C106 24 112 20 118 20C132 24 140 50 140 84L140 110C140 118 136 122 130 122Z"/>'
    '<path d="M108 129L132 129L132 182A12 12 0 0 1 108 182Z"/>'
    '<rect x="108" y="122" width="24" height="7" opacity=".45"/></g>'
)
ONE_INK_PENCIL = (
    '<g transform="translate(0 2) translate(120 120) scale(0.82) translate(-120 -113.5)">'
    '<g transform="translate(0 227) scale(1 -1)">'
    '<path d="M107 178L133 178L120 216Z" opacity=".4"/>'
    '<path d="M116.1 204L123.9 204L120 216Z"/>'
    '<path d="M107 47L133 47L133 178Q128.7 187 124.3 178Q120 187 115.7 178Q111.3 187 107 178Z"/>'
    '<rect x="107" y="35" width="26" height="12" opacity=".55"/>'
    '<path d="M107 35L107 24A13 13 0 0 1 133 24L133 35Z"/></g></g>'
)
# The bowl is a hole in the spoon (drawn the other way round), filled paler.
ONE_INK_SPOON = (
    '<g transform="translate(62 2) translate(120 120) scale(0.8) translate(-120 -114)">'
    '<path d="M87 54A33 42 0 1 1 153 54A33 42 0 1 1 87 54Z'
    'M99 51A21 29 0 1 0 141 51A21 29 0 1 0 99 51Z"/>'
    '<path d="M94 80L146 80C139.7 90.2 133 100 133 112L133 204L107 204L107 112C107 100 100.3 90.2 94 80Z'
    'M107 203L133 203A13 13 0 0 1 107 203Z"/>'
    '<ellipse cx="120" cy="51" rx="21" ry="29" opacity=".45"/></g>'
)


def one_ink():
    """One colour (black, tinted in the app); the details are paler, never
    drawn on top of the same ink, so they still show."""
    return ONE_INK_KNIFE + ONE_INK_PENCIL + ONE_INK_SPOON


def rules():
    return "".join(f'<rect x="0" y="{y}" width="240" height="4" fill="{RULE}"/>' for y in (58, 100, 142, 184))


def svg(body, view="0 0 240 240"):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}">{body}</svg>\n'


def scaled(body, s):
    """[body] scaled by [s] about the icon's centre."""
    return f'<g transform="translate(120 120) scale({s}) translate(-120 -120)">{body}</g>'


paper = f'<rect width="240" height="240" fill="{PAPER}"/>'
rounded_clip = '<clipPath id="r"><rect width="240" height="240" rx="54"/></clipPath>'

SOURCES = {
    # The app icon, square: iOS rounds it itself.
    "assets/icon/icon.svg": svg(paper + rules() + utensils()),
    # Rounded: the browser tab, the web app and old Android launchers.
    "assets/icon/icon_rounded.svg": svg(
        f'<defs>{rounded_clip}</defs><g clip-path="url(#r)">{paper}{rules()}{utensils()}</g>'
    ),
    # Maskable / Android adaptive: the utensils kept inside the safe circle.
    "assets/icon/icon_maskable.svg": svg(paper + rules() + scaled(utensils(), 0.76)),
    "assets/icon/icon_background.svg": svg(paper + rules()),
    "assets/icon/icon_foreground.svg": svg(scaled(utensils(), 0.95)),
    # The browser tab: the utensils a little bigger, to read at 16 px.
    "web/favicon.svg": svg(
        f'<defs>{rounded_clip}</defs><g clip-path="url(#r)">{paper}{rules()}{scaled(utensils(), 1.12)}</g>'
    ),
    # In the app: the cover label (colour) and the one-ink mark.
    "assets/logo_colour.svg": svg(utensils(), "37 33 180 180"),
    # Like the avatars: 48 x 48, black, tinted in the app.
    "assets/logo.svg": svg(
        f'<g fill="#000000" transform="scale({48 / 180:.6f}) translate(-37 -33)">{one_ink()}</g>', "0 0 48 48"
    ),
}


def render(src, size):
    out = subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size), str(APP / src)],
        check=True, capture_output=True,
    ).stdout
    return Image.open(io.BytesIO(out)).convert("RGBA")


def save(img, dest, opaque):
    dest = APP / dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    (img.convert("RGB") if opaque else img).save(dest, optimize=True)


def main():
    for path, text in SOURCES.items():
        (APP / path).write_text(text)

    # Big PNGs of the sources, as before.
    save(render("assets/icon/icon.svg", 1024), "assets/icon/icon.png", True)
    save(render("assets/icon/icon_maskable.svg", 1024), "assets/icon/icon_maskable.png", True)
    save(render("assets/icon/icon_background.svg", 1024), "assets/icon/icon_background.png", True)
    save(render("assets/icon/icon_foreground.svg", 1024), "assets/icon/icon_foreground.png", False)

    # iOS: square and opaque (no alpha, or the App Store refuses it).
    ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for name, pts, scale in [
        ("1024x1024@1x", 1024, 1), ("20x20@1x", 20, 1), ("20x20@2x", 20, 2), ("20x20@3x", 20, 3),
        ("29x29@1x", 29, 1), ("29x29@2x", 29, 2), ("29x29@3x", 29, 3),
        ("40x40@1x", 40, 1), ("40x40@2x", 40, 2), ("40x40@3x", 40, 3),
        ("50x50@1x", 50, 1), ("50x50@2x", 50, 2), ("57x57@1x", 57, 1), ("57x57@2x", 57, 2),
        ("60x60@2x", 60, 2), ("60x60@3x", 60, 3), ("72x72@1x", 72, 1), ("72x72@2x", 72, 2),
        ("76x76@1x", 76, 1), ("76x76@2x", 76, 2), ("83.5x83.5@2x", 83.5, 2),
    ]:
        save(render("assets/icon/icon.svg", round(pts * scale)), f"{ios}/Icon-App-{name}.png", True)

    # Android: adaptive layers (108 dp) and the legacy launcher icon (48 dp).
    for dpi, k in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
        res = "android/app/src/main/res"
        save(render("assets/icon/icon_background.svg", round(108 * k)), f"{res}/drawable-{dpi}/ic_launcher_background.png", True)
        save(render("assets/icon/icon_foreground.svg", round(108 * k)), f"{res}/drawable-{dpi}/ic_launcher_foreground.png", False)
        save(render("assets/icon/icon_rounded.svg", round(48 * k)), f"{res}/mipmap-{dpi}/ic_launcher.png", False)

    # Web.
    for s in (192, 512):
        save(render("assets/icon/icon_rounded.svg", s), f"web/icons/Icon-{s}.png", False)
        save(render("assets/icon/icon_maskable.svg", s), f"web/icons/Icon-maskable-{s}.png", True)
    save(render("assets/icon/icon.svg", 180), "web/icons/apple-touch-icon.png", True)
    save(render("web/favicon.svg", 32), "web/favicon.png", False)


main()
