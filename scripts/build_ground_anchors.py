"""Record the opaque contact and visible bounds of the shipped standing sprites."""

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "assets" / "sprites"


def bounds(path):
    with Image.open(path) as source:
        alpha = source.convert("RGBA").getchannel("A")
    rectangle = alpha.getbbox()
    if rectangle is None:
        return None
    left, top, right, bottom = rectangle
    solid = alpha.point(lambda value: int(value >= 146))
    foot_rows = [sum(solid.crop((left, y, right, y + 1)).tobytes()) for y in range(top, bottom)]
    contact = next((top + index + 1 for index in range(len(foot_rows) - 1, -1, -1)
                    if foot_rows[index] >= min(3, right - left)), bottom)
    return [alpha.width, alpha.height, left, top, right - left, contact - top]


def main():
    roots = ("buildings", "items", "enemies", "tiles/ecology", "tiles/landmarks")
    paths = [path for folder in roots for path in (SPRITES / folder).glob("*.png")
             if not path.stem.endswith(("_motion", "_sheet"))]
    paths.append(SPRITES / "tiles" / "portal.png")
    anchors = {}
    for path in sorted(paths):
        box = bounds(path)
        if box is not None:
            anchors["res://" + path.relative_to(ROOT).as_posix()] = box
    (ROOT / "config" / "ground_anchors.json").write_text(
        json.dumps(anchors, separators=(",", ":")) + "\n", encoding="utf-8"
    )
    print(f"Recorded {len(anchors)} contact rectangles")


if __name__ == "__main__":
    main()
