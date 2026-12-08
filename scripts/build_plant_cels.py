"""Slice hand-painted crop, harvest and wild-plant frames."""

import argparse
import json
from pathlib import Path
from statistics import median

from PIL import Image

from build_character_art import clean
from build_drawn_locomotion import read_cell, source_sheet

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "art-src" / "drawn-plants"
ART = ROOT / "assets" / "sprites" / "plants" / "cels"
META = ROOT / "config" / "plant_cels.json"
CELL = (128, 136)
GROUND = (64, 121)
FALL_CELL = (226, 182)
FALL_GROUND = (82, 116)
KEYS = 6
WILD = ("pine", "oak", "birch", "snow_fir", "rift_tree", "berry_bush",
        "marsh", "fern", "wildflowers", "mushrooms", "coral_tuft")
BIOME_PLANTS = ("frost_heather", "cinder_aloe", "tide_rush")
# Measured clear gutters on the uneven original boards, whose stubble and fallen
# branches occupy only the bottom of their rows.
ROW_GUTTERS = {
    ("harvest", 0): (0, 200, 384, 570, 699, 854, 1024),
    ("topple", 0): (0, 191, 373, 548, 719, 872, 1024),
}


def ground_connection(art, around=None):
    alpha = art.getchannel("A")
    if around is None:
        left, right = 0, art.width
    else:
        radius = max(2, round(art.width * .07))
        left, right = max(0, round(around) - radius), min(art.width, round(around) + radius + 1)
    for y in range(art.height - 1, max(-1, art.height - 25), -1):
        contact = [x for x in range(left, right) if alpha.getpixel((x, y)) >= 115]
        if contact:
            return median(contact), y + 1
    if around is not None:
        return ground_connection(art)
    raise ValueError("No painted stem or root reaches the foot line")


def mount_row(keys, harvesting):
    ref_height = keys[0].height if harvesting else median(cel.height for cel in keys)
    origins = [ground_connection(cel) for cel in keys]
    rooted_width = max(max(x, cel.width - x) for cel, (x, _) in zip(keys, origins))
    ratio = min(113 / max(cel.height for cel in keys),
                55 / rooted_width, 106 / ref_height)
    poses = []
    for key, (root, _) in zip(keys, origins):
        pose = key.resize((max(2, round(key.width * ratio)), max(2, round(key.height * ratio))),
                          Image.Resampling.LANCZOS)
        root_x, root_y = ground_connection(pose, root * pose.width / key.width)
        x = round(GROUND[0] - root_x)
        if x<1 or x+pose.width>=CELL[0]:
            raise ValueError("Not enough clearance around the planted root")
        image = Image.new("RGBA", CELL)
        image.alpha_composite(pose, (x, GROUND[1] - root_y))
        ink = image.getchannel("A").point(lambda a: 255 if a > 65 else 0).getbbox()
        if not ink or ink[0] < 1 or ink[1] < 1 or ink[2] >= CELL[0] or ink[3] >= CELL[1]:
            raise ValueError(f"A planted frame was clipped at {ink}")
        poses.append(image)
    if len({pose.tobytes() for pose in poses}) < 5:
        raise ValueError("A plant action must contain at least five independent full drawings")
    boxes = [pose.getchannel("A").getbbox() for pose in poses]
    extent = [round(median(b[2] - b[0] for b in boxes)), round(median(b[3] - b[1] for b in boxes))]
    if harvesting:
        box = boxes[0]
        extent = [box[2] - box[0], box[3] - box[1]]
    return poses, extent


def plant_cell(source, rows, row, phase, gutters):
    if gutters is None:
        return read_cell(source, KEYS, rows, row * KEYS + phase)
    left = round(phase * source.width / KEYS)
    right = round((phase + 1) * source.width / KEYS)
    return clean(source.crop((left, gutters[row], right, gutters[row + 1])))


def assemble(source, rows, first, count, harvesting=False, gutters=None):
    board = Image.new("RGBA", (CELL[0] * KEYS, CELL[1] * count))
    extents = []
    for row in range(count):
        drawings = [plant_cell(source, rows, first + row, key, gutters) for key in range(KEYS)]
        poses, nominal = mount_row(drawings, harvesting)
        extents.append(nominal)
        for index, pose in enumerate(poses):
            board.alpha_composite(pose, (index * CELL[0], row * CELL[1]))
    return board, extents


def assemble_fall(source, rows, row, gutters):
    keys = [plant_cell(source, rows, row, key, gutters) for key in range(KEYS)]
    roots = []
    for index, pose in enumerate(keys):
        measured, ground = ground_connection(pose)
        if index < 2:
            roots.append((measured, ground))
            continue
        expected = pose.width * (.50, .42, .21, .16, .12, .10)[index]
        patch = pose.getchannel("A").crop((0, max(0, ground - round(pose.height*.16)), pose.width, ground))
        possible = [x for x in range(pose.width) if patch.crop((x,0,x+1,patch.height)).getextrema()[1] >= 135]
        close = [x for x in possible if abs(x - expected) < pose.width*.15]
        roots.append((median(close) if close else measured, ground))
    scale = min(96 / max(keys[0].size),
                (FALL_CELL[0] - FALL_GROUND[0] - 3) / max(cel.width - x for cel, (x, _) in zip(keys, roots)),
                (FALL_GROUND[0] - 3) / max(x for x, _ in roots),
                (FALL_GROUND[1] - 3) / max(y for _, y in roots))
    atlas = Image.new("RGBA", (FALL_CELL[0] * KEYS, FALL_CELL[1]))
    for index, (cel, (x, y)) in enumerate(zip(keys, roots)):
        c = cel.resize((round(cel.width * scale), round(cel.height * scale)), Image.Resampling.LANCZOS)
        left, top = FALL_GROUND[0] - round(x * scale), FALL_GROUND[1] - round(y * scale)
        if left<1 or top<1 or left+c.width>=FALL_CELL[0] or top+c.height>=FALL_CELL[1]:
            raise ValueError(f"Falling art crossed the edge of pose {index}")
        atlas.alpha_composite(c, (index * FALL_CELL[0] + left, top))
    return atlas, [[round(keys[0].width * scale), round(keys[0].height * scale)]]


def crops():
    table = json.loads((ROOT / "config" / "crops.json").read_text(encoding="utf-8"))
    return [record["id"] for record in table if not record["husbandry"]]

def build_biome_plants(family, meta):
    variant = "wind" if family == "wild" else "topple"
    sheet = source_sheet(RAW / f"ecology-{variant}.png")
    count = len(BIOME_PLANTS)
    for index, species in enumerate(BIOME_PLANTS):
        if family == "wild":
            rendered, geometry = assemble(sheet, count, index, 1)
            source = read_cell(sheet, KEYS, count, index * KEYS)
            source.save(ROOT / "assets" / "sprites" / "tiles" / "ecology" / f"{species}.png", optimize=True)
        else:
            rendered, geometry = assemble_fall(sheet, count, index, None)
        rendered.save(ART / f"{family}_{species}.png", optimize=True)
        meta.setdefault(family, {})[species] = geometry
        print(f"Compiled {family} {species}: {KEYS} registered full drawings", flush=True)


def build():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--family", choices=("crops", "wild", "harvest", "topple"))
    parser.add_argument("--board", type=int, help="Build just one raw board of the selected family")
    args = parser.parse_args()
    ART.mkdir(parents=True, exist_ok=True)
    meta = json.loads(META.read_text(encoding="utf-8")) if META.exists() else {}
    failures = []
    for family in ("crops", "wild", "harvest", "topple"):
        if args.family and args.family != family:
            continue
        if family in ("wild", "topple") and args.board in (None, 2):
            build_biome_plants(family, meta)
        identifiers = list(WILD) if family in ("wild", "topple") else crops()
        per_board = 2 if family == "crops" else 6
        rows_per_plant = 3 if family == "crops" else 1
        for start in range(0, len(identifiers), per_board):
            number = start // per_board
            if args.board is not None and number != args.board:
                continue
            path = RAW / f"{family}-{number:02d}.png"
            if not path.exists():
                continue
            group = identifiers[start:start + per_board]
            source = source_sheet(path)
            gutters = ROW_GUTTERS.get((family, number))
            shaped_source = RAW / "harvest-shaped.png"
            corrections = {"bean": 0, "pumpkin": 1}
            refined = source_sheet(shaped_source) if family == "harvest" and number == 1 and shaped_source.exists() else None
            for index, code in enumerate(group):
                try:
                    if family == "topple":
                        rendered, dimensions = assemble_fall(source, len(group), index, gutters)
                    elif refined is not None and code in corrections:
                        rendered, dimensions = assemble(refined, 2, corrections[code], 1, True)
                    else:
                        rendered, dimensions = assemble(source, len(group) * rows_per_plant, index * rows_per_plant,
                                                    rows_per_plant, family == "harvest", gutters)
                    wheat_source = RAW / "wheat-rooted.png"
                    if code == "wheat" and family in ("crops", "harvest") and wheat_source.exists():
                        wheat = source_sheet(wheat_source)
                        if family == "harvest":
                            rendered, dimensions = assemble(wheat, 2, 1, 1, True)
                        else:
                            ripe, ripe_dimensions = assemble(wheat, 2, 0, 1)
                            rendered.paste(ripe, (0, CELL[1] * 2))
                            dimensions[2] = ripe_dimensions[0]
                except ValueError as error:
                    failures.append(f"{family} {code}: {error}")
                    continue
                rendered.save(ART / f"{family}_{code}.png", optimize=True)
                meta.setdefault(family, {})[code] = dimensions
                print(f"Compiled {family} {code}: {rows_per_plant * KEYS} registered full drawings", flush=True)
    META.write_text(json.dumps(meta, separators=(",", ":")) + "\n", encoding="utf-8")
    if failures:
        raise SystemExit("\n".join(failures))


if __name__ == "__main__":
    build()
