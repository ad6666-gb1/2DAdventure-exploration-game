"""Extract the NPC work props from the original calibrated fixture paintings."""
from pathlib import Path

from PIL import Image

from build_character_art import clean, split


def main():
    root = Path(__file__).resolve().parents[1]
    out = root / "assets" / "sprites" / "characters" / "tools"
    sheet = Image.open(root / "art-src" / "redraw" / "fixture-parts.png").convert("RGBA")
    for name, layout in {"work_hammer": 15, "ledger": 14}.items():
        piece = clean(split(sheet, 4, 4, layout))
        piece.thumbnail((164, 164), Image.Resampling.LANCZOS)
        piece.save(out / f"{name}.png", optimize=True)
    print("Baked two role-specific props from the original fixture plate")


if __name__ == "__main__":
    main()
