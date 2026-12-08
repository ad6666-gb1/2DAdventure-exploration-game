"""Store repeated cel exposures once, preserving their pixels and playback order."""

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
DIRECTORY = ROOT / "assets" / "sprites" / "characters" / "cels"
INDEX = ROOT / "config" / "locomotion_packing.json"
WIDTH = 164
HEIGHT = 224
EXPOSURES = 12
VIEWS = 3


def open_copy(path):
    with Image.open(path) as source:
        return source.copy()


def cell_at(sheet, column, row):
    x, y = column * WIDTH, row * HEIGHT
    return sheet.crop((x, y, x + WIDTH, y + HEIGHT))


def head_center(image):
    """Locate solid head ink in the top band of an already ground-registered cel."""
    alpha = image.getchannel("A")
    solid = alpha.point(lambda value: 255 if value >= 92 else 0)
    bounds = solid.getbbox()
    if not bounds:
        raise ValueError("Empty cel")
    top = bounds[1]
    columns = alpha.crop((0, top + 7, WIDTH, top + 61)).tobytes()
    mass = sum(columns)
    return round(sum((i % WIDTH + 0.5) * value for i, value in enumerate(columns)) / mass, 2)


def pack(body_path, previous):
    mask_path = body_path.with_stem(body_path.stem + "_mask")
    body = open_copy(body_path)
    mask = open_copy(mask_path) if mask_path.exists() else None
    if body.height != HEIGHT * VIEWS or body.width % WIDTH or (mask and body.size != mask.size):
        raise ValueError(f"Unexpected dimensions: {body_path.name}")
    source_indices = [list(range(EXPOSURES)) for _ in range(VIEWS)]
    old_size = body.width // WIDTH
    if old_size < EXPOSURES:
        if previous.get("columns") != old_size:
            raise ValueError(f"Missing mapping for already-packed {body_path.name}")
        source_indices = previous["slots"]

    rows, mask_rows, positions, anchors = [], [], [], []
    for row in range(VIEWS):
        unique = {}
        drawings, colors, indices, centers = [], [], [], []
        for column in source_indices[row]:
            art = cell_at(body, column, row)
            dye = cell_at(mask, column, row) if mask else None
            key = (art.tobytes(), dye.tobytes() if dye else b"")
            if key not in unique:
                unique[key] = len(drawings)
                drawings.append(art)
                if dye:
                    colors.append(dye)
            indices.append(unique[key])
            centers.append(head_center(art))
        rows.append(drawings)
        mask_rows.append(colors)
        positions.append(indices)
        anchors.append(centers)

    width = max(map(len, rows))
    if width < EXPOSURES:
        # A compact atlas retains every distinct body-and-dye pair, without resampling.
        for path, images, original in [(body_path, rows, body), (mask_path, mask_rows, mask)]:
            if original is None:
                continue
            result = Image.new(original.mode, (width * WIDTH, VIEWS * HEIGHT))
            for row, drawings in enumerate(images):
                for column, drawing in enumerate(drawings):
                    result.paste(drawing, (column * WIDTH, row * HEIGHT))
            if result.size != original.size or result.tobytes() != original.tobytes():
                temporary = path.with_suffix(".pending")
                result.save(temporary, format="PNG")
                temporary.replace(path)
    else:
        positions = [list(range(EXPOSURES)) for _ in range(VIEWS)]
    return {"columns": width, "slots": positions, "anchors": anchors}


def main():
    previous = json.loads(INDEX.read_text(encoding="utf-8")) if INDEX.exists() else {}
    layouts = {}
    saved = 0
    for path in sorted(DIRECTORY.glob("*.png")):
        if path.stem.endswith("_mask"):
            continue
        layout = pack(path, previous.get(path.stem, {}))
        layouts[path.stem] = layout
        texture_count = 2 if path.with_stem(path.stem + "_mask").exists() else 1
        saved += (EXPOSURES - layout["columns"]) * WIDTH * HEIGHT * VIEWS * 4 * texture_count
    INDEX.write_text(json.dumps(layouts, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"Packed {len(layouts)} clips. Their combined RGBA8 equivalent is {saved / 1024**2:.1f} MiB smaller.")


if __name__ == "__main__":
    main()
