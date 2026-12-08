"""Register complete painted livestock poses against their original farm scales."""

import argparse
from pathlib import Path
from statistics import median

from PIL import Image

from build_drawn_locomotion import read_cell

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src" / "drawn-livestock"
ASSETS = ROOT / "assets" / "sprites" / "livestock"
CELL = (128, 112)
BASELINE = 93
KEYS = 6
STATES = ("idle", "travel", "feed")
KINDS = ("egg", "milk", "wool", "honey", "trout", "silk")
GROUND = frozenset(("egg", "milk", "wool"))
HOLDS = ((4, 2, 2, 2, 3, 3), (3, 2, 3, 3, 2, 3), (2, 3, 3, 3, 2, 3))


def contact(pose, ground):
    mask = pose.getchannel("A").point(lambda value: 255 if value >= 105 else 0)
    bounds = mask.getbbox()
    start = round(pose.height * (0.67 if ground else 0.74))
    band = mask.crop((0, start, pose.width, pose.height)).tobytes()
    weighted_columns = [sum(band[x::pose.width]) for x in range(pose.width)]
    total = sum(weighted_columns)
    center = (sum(x * weight for x, weight in enumerate(weighted_columns)) / total
              if total else pose.width * 0.5)
    return center, bounds[3]


def mount(pose, factor, ground):
    picture = pose.resize((round(pose.width * factor), round(pose.height * factor)), Image.Resampling.LANCZOS)
    x, y = contact(picture, ground)
    left = min(CELL[0] - 3 - picture.width, max(3, round(CELL[0] * 0.5 - x)))
    canvas = Image.new("RGBA", CELL)
    canvas.alpha_composite(picture, (left, BASELINE - y))
    return canvas


def compile_board(kind, board):
    drawings = [[read_cell(board, KEYS, len(STATES), row * KEYS + key)
                 for key in range(KEYS)] for row in range(len(STATES))]
    all_poses = [cel for row in drawings for cel in row]
    with Image.open(ASSETS / f"{kind}.png") as original:
        reference = original.convert("RGBA").getchannel("A").getbbox()
    nominal_height = min(76.0, 105 * (reference[3] - reference[1]) / (reference[2] - reference[0]))
    factor = min(nominal_height / median(cel.height for cel in drawings[0]),
                 110 / max(cel.width for cel in all_poses),
                 87 / max(cel.height for cel in all_poses))
    atlas = Image.new("RGBA", (CELL[0] * sum(HOLDS[0]), CELL[1] * len(STATES)))
    for row, keys in enumerate(drawings):
        slot = 0
        distinct = set()
        for hold, pose in zip(HOLDS[row], keys, strict=True):
            aligned = mount(pose, factor, kind in GROUND)
            ink = aligned.getchannel("A").point(lambda value: 255 if value >= 65 else 0)
            left, top, right, bottom = ink.getbbox()
            if left < 1 or top < 1 or right >= CELL[0] or abs(bottom - BASELINE) > 2:
                raise ValueError(f"{kind} {STATES[row]} slot {slot} clipped or missing contact")
            distinct.add(aligned.tobytes())
            for index in range(hold):
                atlas.paste(aligned, ((slot + index) * CELL[0], row * CELL[1]))
            slot += hold
        if len(distinct) != KEYS:
            raise ValueError(f"{kind} {STATES[row]} needs six separate painted poses")
    return atlas


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kinds", nargs="*")
    options = parser.parse_args()
    target = ASSETS / "authored"
    target.mkdir(exist_ok=True)
    for kind in options.kinds or KINDS:
        if kind not in KINDS:
            parser.error(f"Unknown livestock {kind}")
        with Image.open(SOURCE / f"{kind}.png") as source:
            atlas = compile_board(kind, source.convert("RGBA"))
        atlas.save(target / f"{kind}.png", optimize=True)
        print(f"PASS {kind}: three behaviors, 18 full poses, 48 exposures", flush=True)


if __name__ == "__main__":
    main()
