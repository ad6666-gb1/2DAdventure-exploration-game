"""Prepare the 16 painted swatches used by the world-space terrain shader."""

from pathlib import Path

from PIL import Image, ImageEnhance


ROOT = Path(__file__).resolve().parents[1]
SWATCHES = ROOT / "art-src" / "redraw" / "terrain-world-atlas.png"
TARGET = ROOT / "assets" / "sprites" / "tiles" / "surfaces" / "terrain_atlas.png"
SIZE = 128
PAD = 3
CELL = SIZE + PAD * 2
COLS = (296, 611, 924, 1238)
ROWS = (136, 386, 637, 887)


def periodic(texture):
    """Feather the edges together, then pad with wrapped texels for filtering."""
    for axis in (0, 1):
        edited = texture.copy()
        for y in range(SIZE):
            for x in range(SIZE):
                edge = min(x, SIZE - 1 - x) if axis == 0 else min(y, SIZE - 1 - y)
                if edge >= 16:
                    continue
                mirror = (SIZE - x - 1, y) if axis == 0 else (x, SIZE - y - 1)
                weight = (1.0 - edge / 16.0) ** 2 * 0.5
                mixed = tuple(round(a * (1 - weight) + b * weight)
                              for a, b in zip(texture.getpixel((x, y)), texture.getpixel(mirror)))
                edited.putpixel((x, y), mixed)
        texture = edited
    result = Image.new("RGB", (CELL, CELL))
    for y in range(CELL):
        for x in range(CELL):
            result.putpixel((x, y), texture.getpixel(((x - PAD) % SIZE, (y - PAD) % SIZE)))
    return result


def main():
    source = Image.open(SWATCHES).convert("RGBA")
    atlas = Image.new("RGB", (CELL * 4, CELL * 4))
    for row, center_y in enumerate(ROWS):
        for col, center_x in enumerate(COLS):
            sprite = source.crop((center_x - 126, center_y - 108, center_x + 126, center_y + 108))
            if sprite.getchannel("A").getextrema()[0] < 180:
                raise ValueError(f"Map swatch {row + 1}, {col + 1} contains transparent gutter")
            texture = sprite.convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
            texture = ImageEnhance.Color(texture).enhance(0.87)
            atlas.paste(periodic(texture), (col * CELL, row * CELL))
    atlas.save(TARGET, optimize=True)
    print(f"Baked 16 seamless {SIZE}×{SIZE} painterly swatches into {TARGET.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
