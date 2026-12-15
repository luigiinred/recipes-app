"""Builds Design/System/data.js for index.html: rendered components, the spacing and corner values used in
the app's SwiftUI code, and a few full-screen snapshots for context."""
import json
import re
import shutil
import struct
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
IOS = HERE.parent.parent / "apps" / "ios"
APP = IOS / "App"
SNAPSHOTS = IOS / "RecipesTests" / "__Snapshots__"
SCREENS = [
    ("Home", "AppScreenSnapshotTests/homeSearch.light.png"),
    ("Home sections", "FeedStreamSnapshotTests/testHomeShelf.light.png"),
    ("Drinks", "DrinksSnapshotTests/shelvesBySpirit.light.png"),
    ("Layout settings", "SettingsSnapshotTests/layout.light.png"),
    ("Mealie server", "MealieSettingsSnapshotTests/connected.light.png"),
    ("Recipe", "RecipeScreenSnapshotTests/detail.light.png"),
]
SCALE = 2


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as file:
        file.read(16)
        width, height = struct.unpack(">II", file.read(8))
    return width, height


def catalog() -> dict:
    folder = HERE / "components"
    path = folder / "catalog.json"
    if not path.exists():
        return {"themes": [], "components": []}
    catalog = json.loads(path.read_text())
    for entry in catalog["components"]:
        entry["images"] = {}
        for theme in catalog["themes"]:
            for mode in ("light", "dark"):
                name = f"{entry['id']}.{theme['id']}-{mode}.png"
                if (folder / name).exists():
                    entry["images"][f"{theme['id']}-{mode}"] = f"components/{name}"
        first = folder / f"{entry['id']}.{catalog['themes'][0]['id']}-light.png"
        if first.exists():
            width, height = png_size(first)
            entry["size"] = [round(width / SCALE), round(height / SCALE)]
    return catalog


PATTERNS = {
    "spacing": re.compile(r"spacing: (\d+(?:\.\d+)?)\b"),
    "padding": re.compile(r"\.padding\((?:\.[a-zA-Z]+, )?(\d+(?:\.\d+)?)\)"),
    "corner": re.compile(r"cornerRadius: (\d+(?:\.\d+)?)\b"),
    "width": re.compile(r"(?:cardWidth|width): CGFloat = (\d+)|\.frame\(width: (\d+)\b"),
}


def audit() -> dict:
    found = {kind: defaultdict(list) for kind in PATTERNS}
    for path in sorted(APP.rglob("*.swift")):
        for number, line in enumerate(path.read_text(errors="ignore").splitlines(), 1):
            if line.strip().startswith("//"):
                continue
            for kind, pattern in PATTERNS.items():
                for match in pattern.finditer(line):
                    value = next(group for group in match.groups() if group)
                    found[kind][value].append(f"{path.relative_to(APP)}:{number}")
    return {
        kind: sorted(
            ({"value": float(value), "count": len(places), "places": places[:12]} for value, places in values.items()),
            key=lambda item: item["value"],
        )
        for kind, values in found.items()
    }


def screens() -> list[dict]:
    out = HERE / "screens"
    out.mkdir(exist_ok=True)
    shown = []
    for title, relative in SCREENS:
        source = SNAPSHOTS / relative
        if source.exists():
            target = out / source.name
            shutil.copyfile(source, target)
            shown.append({"title": title, "image": f"screens/{source.name}"})
    return shown


data = {**catalog(), "audit": audit(), "screens": screens()}
(HERE / "data.js").write_text("window.DESIGN_SYSTEM = " + json.dumps(data, indent=1) + ";\n")
print(f"{len(data['components'])} components, {len(data['screens'])} screens")
