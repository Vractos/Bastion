"""Writes Bastion's app icon as an Icon Composer document (AppIcon.icon).

The "Quiet gate" design: a light field with an ink arch in the Default (light)
appearance, the lifted near-black field with a light arch in the Dark appearance, the
amber door in both.

Usage: python3 scripts/make-app-icon.py Bastion/AppIcon.icon
Check every appearance with Icon Composer's ictool, e.g.
  "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" \
    Bastion/AppIcon.icon --export-image --output-file dark.png --platform macOS \
    --rendition Dark --width 512 --height 512 --scale 1
(renditions: Default, Dark, ClearLight, ClearDark, TintedLight, TintedDark).
"""
import json
import pathlib
import sys

OUT = pathlib.Path(sys.argv[1])

ARCH = "M224 780V492a288 288 0 0 1 576 0V780h-96V492a192 192 0 0 0-384 0V780Z"
DOOR = "M416 780V492a96 96 0 0 1 192 0V780Z"

# Must match Bastion/Design/Theme.swift: the ink is bastionText, the door bastionAccentFill,
# the light field runs from bastionWindow to bastionSurface, the dark one ends on
# bastionSurface (its lifted top has no token).
INK_LIGHT, INK_DARK = "#1B1A18", "#F2EFEA"
DOOR_LIGHT, DOOR_DARK = "#E6AC50", "#E8B15C"
FIELD_LIGHT = ("#FBFAF8", "#EFEDE8")
FIELD_DARK = ("#34312D", "#1D1C1A")

# Each layer once, front to back: its name, its path, and its light and dark fills. The
# SVG asset carries the light fill.
LAYERS = [
    ("door", DOOR, DOOR_LIGHT, DOOR_DARK),
    ("arch", ARCH, INK_LIGHT, INK_DARK),
]


def srgb(hex_colour: str) -> str:
    value = hex_colour.lstrip("#")
    r, g, b = (int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},1.00000"


def gradient(top: str, bottom: str) -> dict:
    return {
        "linear-gradient": [srgb(top), srgb(bottom)],
        "orientation": {"start": {"x": 0.5, "y": 0}, "stop": {"x": 0.5, "y": 1}},
    }


def svg(path: str, colour: str) -> str:
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
        f'<path d="{path}" fill="{colour}"/></svg>\n'
    )


def layer(name: str, light: str, dark: str) -> dict:
    return {
        "name": name,
        "image-name": f"{name}.svg",
        "glass": True,
        "fill-specializations": [
            {"value": {"solid": srgb(light)}},
            {"appearance": "dark", "value": {"solid": srgb(dark)}},
        ],
        "position": {"scale": 1, "translation-in-points": [0, 0]},
    }


document = {
    "fill-specializations": [
        {"value": gradient(*FIELD_LIGHT)},
        {"appearance": "dark", "value": gradient(*FIELD_DARK)},
    ],
    "groups": [
        {
            "name": "Gate",
            "layers": [layer(name, light, dark) for name, _, light, dark in LAYERS],
            "shadow": {"kind": "neutral", "opacity": 0.5},
            "translucency": {"enabled": False, "value": 0.4},
        }
    ],
    "supported-platforms": {"squares": ["macOS"]},
}

assets = OUT / "Assets"
assets.mkdir(parents=True, exist_ok=True)
for name, path, light, _ in LAYERS:
    (assets / f"{name}.svg").write_text(svg(path, light))
(OUT / "icon.json").write_text(json.dumps(document, indent=2) + "\n")
print(f"wrote {OUT}")
