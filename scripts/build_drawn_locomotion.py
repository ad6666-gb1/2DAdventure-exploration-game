"""Slice and align original full-body pose sheets for the playable wardrobe."""

import argparse
import json
from pathlib import Path
from statistics import median

from PIL import Image, ImageChops, ImageStat

from build_character_art import clean
from build_player_wardrobe import dye_mask, refined_proportions
from build_traveler_art import BASELINE, HEIGHT, WIDTH, feet_on_canvas, remove_pale_stage
from pack_locomotion_cels import main as pack_locomotion

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src" / "redraw"
DEST = ROOT / "assets" / "sprites" / "characters" / "cels"
CONFIG = ROOT / "config" / "locomotion_cels.json"
VIEWS = ("front", "back", "side")
POSES = ("walk", "run")
COMBOS = {
    "trader": (1, 0), "ranger": (2, 0), "guard": (3, 0), "sage": (4, 0), "apron": (5, 0),
    "bob": (0, 1), "curls": (0, 2), "swept": (0, 3), "braid": (0, 4),
}
COMBOS.update({f"{coat}_{hair}": (coat, hair) for coat in range(1, 6) for hair in range(1, 5)})


def source_sheet(path):
    with Image.open(path) as source:
        return remove_pale_stage(source.convert("RGBA"))


def read_cell(sheet, columns, rows, at):
    row, column = divmod(at, columns)
    left, right = round(column * sheet.width / columns), round((column + 1) * sheet.width / columns)
    alpha = sheet.getchannel("A")
    search = max(3, round(sheet.height / rows * .30))

    def gutter(index):
        nominal = round(index * sheet.height / rows)
        if index in (0, rows):
            return nominal
        marks = alpha.crop((left, nominal - search, right, nominal + search + 1)).point(
            lambda value: 1 if value > 96 else 0).tobytes()
        stride = right - left
        return min(range(nominal - search, nominal + search + 1),
                   key=lambda y: sum(marks[(y - nominal + search) * stride:(y - nominal + search + 1) * stride])
                   + .12 * abs(y - nominal))

    return clean(sheet.crop((left, gutter(row), right, gutter(row + 1))))


def aligned(cels, running, stance_height):
    base_scale = stance_height / median(cel.height for cel in cels)
    heights = [min(208, max(181, base_scale * cel.height)) for cel in cels]
    stance = median(heights[index] for index in (0, 1, 3, 4))
    result = []
    for index, frame in enumerate(cels):
        height = heights[index]
        flight = 1 if index in (2, 5) else 0
        if running and index in (2, 5):
            # A tucked foot shortens the outline. Raise that drawing instead of dropping its head.
            height = min(height, 202)
            flight = min(18, int(BASELINE - height - 6), max(6, round(stance + 4 - height)))
        elif not running:
            height = min(height, 208 - flight)
        result.append(refined_proportions(feet_on_canvas(frame, height / frame.height, flight)))
    return result


def descriptor(sprite):
    painted = Image.new("RGB", sprite.size, "#c6bca6")
    painted.paste(sprite, (0, 0), sprite)
    return painted.crop((18, 76, WIDTH - 18, 222)).resize((43, 48), Image.Resampling.LANCZOS)


def distance(first, second):
    return sum(ImageStat.Stat(ImageChops.difference(first, second)).mean)


def exposures(keys, tween_keys):
    """Choose a complete inbetween only if it fits both surrounding action drawings."""
    if not tween_keys:
        return [key for key in keys for _ in range(2)]
    left = [descriptor(key) for key in keys]
    inserts = [descriptor(key) for key in tween_keys]
    choices = []
    for index, first in enumerate(left):
        last = left[(index + 1) % 6]
        travel = distance(first, last) + .1
        for candidate, insert in enumerate(inserts):
            start, finish = distance(first, insert), distance(insert, last)
            if max(start, finish) <= travel * 1.12 and start + finish <= travel * 1.75:
                choices.append((max(start, finish) / travel + abs(start - finish) * .025, index, candidate))
    fitted = {}
    used = set()
    for _, index, candidate in sorted(choices):
        if index not in fitted and candidate not in used:
            fitted[index] = tween_keys[candidate]
            used.add(candidate)
    return [picture for index, key in enumerate(keys) for picture in (key, fitted.get(index, key))]


def extract(coat, hair, sheet_name=None, poses=POSES):
    by_pose = {pose: [] for pose in poses}
    whole = source_sheet(SOURCE / f"locomotion-{sheet_name}.png") if sheet_name else None
    for view, angle in enumerate(VIEWS):
        standing = Image.open(ROOT / "assets" / "sprites" / "characters" / "wardrobe" / f"{coat}_{hair}_{view}.png")
        stance_height = BASELINE - standing.getchannel("A").getbbox()[1]
        shot = None if whole else source_sheet(SOURCE / f"locomotion-linen-{angle}.png")
        middle_path = SOURCE / (f"locomotion-{sheet_name}-between.png" if whole else f"locomotion-linen-{angle}-between.png")
        middle = source_sheet(middle_path) if middle_path.exists() else None
        for index, pose in enumerate(POSES):
            if pose not in by_pose:
                continue
            row = index * 3 + view if whole else index
            ordered = [read_cell(whole or shot, 6, 6 if whole else 2, row * 6 + cell) for cell in range(6)]
            keys = aligned(ordered, pose == "run", stance_height)
            inserts = None
            if middle:
                samples = [read_cell(middle, 6, 6 if whole else 2, row * 6 + cell) for cell in range(6)]
                inserts = aligned(samples, pose == "run", stance_height)
            by_pose[pose].append(exposures(keys, inserts))
    return by_pose


def compile_clip(name, pose, views, fittings):
    painted = Image.new("RGBA", (WIDTH * 12, HEIGHT * 3))
    dyes = Image.new("RGB", painted.size)
    frames = {}
    for view, row in enumerate(views):
        if len({cell.tobytes() for cell in row}) < 6:
            raise ValueError(f"{name}/{pose}/{view} had fewer than six original poses")
        for index, cell in enumerate(row):
            alpha = cell.getchannel("A").point(lambda pixel: 255 if pixel > 38 else 0)
            bounds = alpha.getbbox()
            if not bounds or bounds[0] < 2 or bounds[2] > WIDTH - 2 or bounds[1] < 1 or bounds[3] > HEIGHT - 2:
                raise ValueError(f"{name}/{pose}/{view}/{index} has an empty or clipped pose: {bounds}")
            mask, _, crown = dye_mask(cell, view)
            frames[f"{view}:{index}"] = {"crown": crown, "eyes": crown[1] + 53}
            at = (index * WIDTH, view * HEIGHT)
            painted.paste(cell, at)
            dyes.paste(mask, at)
    painted.save(DEST / f"{name}_{pose}.png", optimize=True)
    dyes.save(DEST / f"{name}_{pose}_mask.png", optimize=True)
    fittings.setdefault(name, {})[pose] = frames


def main():
    options = argparse.ArgumentParser(description=__doc__)
    options.add_argument("actors", nargs="*", help="Build only these outfit_hair IDs")
    options.add_argument("--pose", choices=POSES, help="Build only one type of locomotion")
    args = options.parse_args()
    selected = set(args.actors)
    poses = (args.pose,) if args.pose else POSES
    DEST.mkdir(parents=True, exist_ok=True)
    fittings = json.loads(CONFIG.read_text(encoding="utf-8")) if CONFIG.exists() else {}
    choices = {"linen": (0, 0), **COMBOS}
    for source, (coat, hair) in choices.items():
        if source != "linen" and not (SOURCE / f"locomotion-{source}.png").exists():
            continue
        name = f"{coat}_{hair}"
        if selected and name not in selected:
            continue
        for pose, views in extract(coat, hair, None if source == "linen" else source, poses).items():
            compile_clip(name, pose, views, fittings)
        print(f"Compiled {name} with {36 * len(poses)} complete action cels", flush=True)
    CONFIG.write_text(json.dumps(fittings, separators=(",", ":")) + "\n", encoding="utf-8")
    pack_locomotion()


if __name__ == "__main__":
    main()
