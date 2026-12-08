"""Cut the original painted landmarks for the seven island maps."""

from pathlib import Path

from build_drawn_locomotion import read_cell, source_sheet


ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets" / "sprites" / "tiles" / "landmarks"
PLACES = ("home_island", "meadow", "fungal", "ruins", "volcanic", "winter", "void")


def main():
    source = source_sheet(ROOT / "art-src/drawn-landmarks/landmarks.png")
    ART.mkdir(parents=True, exist_ok=True)
    for index, biome in enumerate(PLACES):
        artwork = read_cell(source, 4, 2, index)
        if min(artwork.size)<90:
            raise ValueError(f"Incomplete landmark drawing for {biome}")
        artwork.save(ART / f"{biome}.png", optimize=True)
        print(f"{biome}: {artwork.width}x{artwork.height}")


if __name__ == "__main__":
    main()
