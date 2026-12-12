#!/usr/bin/env python3
"""Render every raster the app icon needs from one vector source.

The mark is a "T" made of two rounded bars: one laid flat, one stood squarely
under it, with an even gap between them. Two things put in order, which is what
the product is for, and few enough shapes to survive at 16px.

Two flavours come out of it. Prod is the brand violet; dev is amber and, on the
large renderings, carries a "DEV" tag. Same mark and grid, so a dev build is
unmistakable in the Dock without being a different logo. See
`lib/core/config/flavor.dart` for the other half.

Everything here is generated, never hand-edited: run
`python3 scripts/generate_icons.py` and the PNGs under `assets/icon/` are
rebuilt, then `flutter_launcher_icons` and `flutter_native_splash` fan the
*prod* ones out to the platform folders. The dev macOS icon has no generator to
hand it to — `flutter_launcher_icons` only knows about one icon per platform —
so this script writes `AppIcon-dev.appiconset` into the asset catalog itself.

Requires `rsvg-convert` (brew install librsvg).
"""

import math
import json
import pathlib
import subprocess
from dataclasses import dataclass

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "icon"
SRC = OUT / "src"
CATALOG = ROOT / "macos" / "Runner" / "Assets.xcassets"


@dataclass(frozen=True)
class Flavor:
    """A build flavour's tile colours.

    `ramp` is the top-lit gradient the tile is painted with and `shadow` the
    colour it casts onto the canvas; they move together. `badge` is the ink of
    the "DEV" tag, or None for a build that carries no tag.
    """

    key: str
    ramp: tuple[tuple[float, str], ...]
    shadow: str
    badge: str | None = None


FLAVORS = {
    # The brand violet. Two stops and no gloss: the mark does the work.
    "prod": Flavor(
        key="prod",
        ramp=((0.0, "#8F74F8"), (1.0, "#5730D0")),
        shadow="#2A0E5E",
    ),
    # Amber, because it is the furthest thing from the brand violet that still
    # looks deliberate.
    "dev": Flavor(
        key="dev",
        ramp=((0.0, "#FBAE2B"), (1.0, "#D46A08")),
        shadow="#5C2C06",
        badge="#8A3D04",
    ),
}


def ramp_defs(id_: str, flavor: Flavor) -> str:
    stops = "".join(
        f'<stop offset="{o}" stop-color="{c}"/>' for o, c in flavor.ramp
    )
    return (
        f'<linearGradient id="{id_}" x1="0" y1="0" x2="0" y2="1">{stops}</linearGradient>'
    )


def glyph(size: float, cx: float, cy: float, ink: str = "#FFFFFF",
          stem_opacity: float = 0.74) -> str:
    """The mark itself, drawn in a 48x48 grid and scaled to `size`.

    Not flavour-aware: the glyph is the product's identity; only what sits
    around it changes between builds. `BrandMark` repeats this geometry.
    """
    s = size / 48.0
    x, y = cx - size / 2, cy - size / 2
    return f"""<g transform="translate({x:.3f} {y:.3f}) scale({s:.6f})">
    <rect x="6" y="7.5" width="36" height="11" rx="5.5" fill="{ink}"/>
    <rect x="18.5" y="21.5" width="11" height="19" rx="5.5" fill="{ink}" fill-opacity="{stem_opacity}"/>
  </g>"""


def badge(flavor: Flavor, cx: float, cy: float, height: float) -> str:
    """The "DEV" tag: a white pill, lettered in paths so no font is needed."""
    if flavor.badge is None:
        return ""
    s = height / 20.0
    return f"""<g transform="translate({cx - 27 * s:.3f} {cy - 10 * s:.3f}) scale({s:.6f})">
    <rect width="54" height="20" rx="10" fill="#FFFFFF"/>
    <path d="M11 5.5h3a4.5 4.5 0 0 1 0 9h-3zM30 5.5h-6v9h6M24 10h5M34.5 5.5l4 9 4-9"
          fill="none" stroke="{flavor.badge}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>
  </g>"""


def squircle(cx: float, cy: float, half: float, n: float = 5.0,
             steps: int = 720) -> str:
    """Apple's continuous corner, as a superellipse rather than an arc.

    A plain `rx` rounded rect reads as visibly *not* a macOS icon next to real
    ones — the corner leaves the straight edge too abruptly. |x|^n + |y|^n = 1
    with n=5 is the shape Apple's grid actually uses.
    """
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        ct, st = math.cos(t), math.sin(t)
        px = half * math.copysign(abs(ct) ** (2 / n), ct)
        py = half * math.copysign(abs(st) ** (2 / n), st)
        pts.append(f"{cx + px:.2f},{cy + py:.2f}")
    return "M" + "L".join(pts) + "Z"


# ── The sources ─────────────────────────────────────────────────────────────

def full_bleed(flavor: Flavor, tagged: bool = True) -> str:
    """iOS, web and the Android legacy icon: the ramp edge to edge.

    No rounded corners baked in — every one of those platforms masks the icon
    itself, and a pre-rounded source ends up with the corner cut twice.
    """
    S = 1024
    tag = tagged and flavor.badge is not None
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">
  <defs>{ramp_defs('fb-ramp', flavor)}</defs>
  <rect width="{S}" height="{S}" fill="url(#fb-ramp)"/>
  {glyph(640, S / 2, S / 2 - (56 if tag else 0))}
  {badge(flavor, S / 2, 844, 116) if tag else ""}
</svg>"""


def macos_tile(flavor: Flavor, tagged: bool = True) -> str:
    """macOS and Windows: the tile drawn *inside* the canvas, with its shadow.

    Apple's grid leaves the outer ~10% empty; an edge-to-edge macOS icon looks
    oversized in a Dock full of correctly-inset ones.
    """
    S = 1024
    half = 824 / 2
    cx = S / 2
    cy = S / 2 - 8  # Apple's grid sits the body a touch above centre.
    path = squircle(cx, cy, half)
    tag = tagged and flavor.badge is not None
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">
  <defs>
    {ramp_defs('mac-ramp', flavor)}
    <filter id="mac-shadow" x="-25%" y="-25%" width="150%" height="150%">
      <feDropShadow dx="0" dy="18" stdDeviation="18" flood-color="{flavor.shadow}" flood-opacity="0.32"/>
    </filter>
  </defs>
  <path d="{path}" fill="url(#mac-ramp)" filter="url(#mac-shadow)"/>
  {glyph(512, cx, cy - (46 if tag else 0))}
  {badge(flavor, cx, cy + 274, 100) if tag else ""}
</svg>"""


def adaptive_foreground(flavor: Flavor) -> str:
    """Android adaptive foreground: glyph only, inside the 66% safe zone.

    Android crops this to whatever shape the launcher wants, so anything
    outside the middle two thirds can and will be cut off.
    """
    S = 1024
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">
  {glyph(540, S / 2, S / 2)}
</svg>"""


def splash_mark(flavor: Flavor) -> str:
    """The launch mark: the tile on transparency, so it sits on either canvas.

    Smaller than the app icon on purpose — a splash mark that fills the screen
    reads as an error state.
    """
    S = 512
    half = 452 / 2
    c = S / 2
    path = squircle(c, c, half)
    tag = flavor.badge is not None
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">
  <defs>{ramp_defs('sp-ramp', flavor)}</defs>
  <path d="{path}" fill="url(#sp-ramp)"/>
  {glyph(280, c, c - (25 if tag else 0))}
  {badge(flavor, c, c + 150, 55)}
</svg>"""


def menu_bar(flavor: Flavor) -> str:
    """The macOS status item: black on transparency, for a template image.

    AppKit recolours a template image to match the menu bar, so only the
    silhouette matters — hence a solid stem and no ramp, and one rendering for
    both flavours.
    """
    S = 44
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">
  {glyph(42, S / 2, S / 2, ink="#000000", stem_opacity=1)}
</svg>"""


def favicon(flavor: Flavor) -> str:
    """The landing page's vector favicon: a rounded tile on a 64-unit grid."""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <defs>{ramp_defs('tile', flavor)}</defs>
  <rect width="64" height="64" rx="14.4" fill="url(#tile)"/>
  {glyph(40, 32, 32)}
</svg>
"""


SOURCES = {
    "app_icon": full_bleed,
    "app_icon_macos": macos_tile,
    "app_icon_foreground": adaptive_foreground,
    "splash_mark": splash_mark,
    "menu_bar_icon": menu_bar,
}

# name -> list of (output path relative to the flavour's asset dir, pixel width)
RENDERS = [
    ("app_icon", "app_icon.png", 1024),
    ("app_icon_macos", "app_icon_macos.png", 1024),
    ("app_icon_foreground", "app_icon_foreground.png", 1024),
    ("splash_mark", "splash_mark.png", 512),
    ("splash_mark", "splash_mark_android12.png", 960),
]

# The macOS asset catalog's sizes, as `flutter_launcher_icons` writes them for
# prod. Kept here so the dev set is the same ten entries pointing at the same
# seven files, rather than a hand-copied catalog that drifts.
APPICON_PIXELS = (16, 32, 64, 128, 256, 512, 1024)
APPICON_IMAGES = (
    ("16x16", "1x", 16),
    ("16x16", "2x", 32),
    ("32x32", "1x", 32),
    ("32x32", "2x", 64),
    ("128x128", "1x", 128),
    ("128x128", "2x", 256),
    ("256x256", "1x", 256),
    ("256x256", "2x", 512),
    ("512x512", "1x", 512),
    ("512x512", "2x", 1024),
)


def render(svg: pathlib.Path, png: pathlib.Path, size: int) -> None:
    png.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(png), str(svg)],
        check=True,
    )


def src_dir(flavor: Flavor) -> pathlib.Path:
    return SRC if flavor.key == "prod" else SRC / flavor.key


def write_appiconset(flavor: Flavor) -> None:
    """Write a macOS `.appiconset` straight into the Xcode asset catalog.

    Only for the non-prod flavours: prod's set is `flutter_launcher_icons`'
    output and stays that way, so there is exactly one tool responsible for it.
    """
    icon_set = CATALOG / f"AppIcon-{flavor.key}.appiconset"
    icon_set.mkdir(parents=True, exist_ok=True)

    # The "DEV" tag is unreadable mush at 64px and below, where the colour
    # already says which build it is.
    small = src_dir(flavor) / "app_icon_macos_small.svg"
    small.write_text(macos_tile(flavor, tagged=False))

    for size in APPICON_PIXELS:
        source = small if size <= 64 else src_dir(flavor) / "app_icon_macos.svg"
        render(source, icon_set / f"app_icon_{size}.png", size)

    contents = {
        "info": {"version": 1, "author": "xcode"},
        "images": [
            {
                "size": size,
                "idiom": "mac",
                "filename": f"app_icon_{px}.png",
                "scale": scale,
            }
            for size, scale, px in APPICON_IMAGES
        ],
    }
    (icon_set / "Contents.json").write_text(json.dumps(contents, indent=4) + "\n")
    print(f"  AppIcon-{flavor.key}.appiconset  {len(APPICON_PIXELS)} sizes")


def main() -> None:
    for flavor in FLAVORS.values():
        print(f"{flavor.key}:")
        sources = src_dir(flavor)
        sources.mkdir(parents=True, exist_ok=True)
        for name, builder in SOURCES.items():
            (sources / f"{name}.svg").write_text(builder(flavor))

        if flavor.key == "prod":
            # The PNGs under `assets/icon/` exist because `pubspec.yaml` names
            # them: `flutter_launcher_icons` and `flutter_native_splash` read
            # them to fan prod's icon out to every platform.
            for name, out_name, size in RENDERS:
                render(sources / f"{name}.svg", OUT / out_name, size)
                print(f"  assets/icon/{out_name}  {size}px")
        else:
            # Nothing reads a rasterised dev icon except macOS, and macOS reads
            # the asset catalog — so that is the only thing rendered. The SVGs
            # above are the whole of the rest: if a dev flavour ever ships for
            # iOS or Android, the sources are already there to render from.
            write_appiconset(flavor)

    (ROOT / "web" / "favicon.svg").write_text(favicon(FLAVORS["prod"]))
    print("  web/favicon.svg")

    # Linux's window icon: `flutter_launcher_icons` has no Linux target, so it
    # is rendered here.
    render(SRC / "app_icon_macos.svg",
           ROOT / "linux" / "runner" / "resources" / "app_icon.png", 256)
    print("  linux/runner/resources/app_icon.png  256px")

    # The status item ships straight into the macOS asset catalog: AppKit wants
    # 1x and 2x, and no other size. One image for both flavours — it is a
    # template, so AppKit paints it whatever colour the menu bar needs.
    menubar_set = CATALOG / "MenuBarIcon.imageset"
    for scale, size in ((1, 22), (2, 44)):
        suffix = "" if scale == 1 else f"@{scale}x"
        render(SRC / "menu_bar_icon.svg", menubar_set / f"MenuBarIcon{suffix}.png", size)
        print(f"  MenuBarIcon{suffix}.png  {size}px")


if __name__ == "__main__":
    main()
