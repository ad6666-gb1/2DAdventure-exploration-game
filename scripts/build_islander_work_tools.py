"""Prepare the painted work tools held by the chef and herbalist."""

from pathlib import Path

from build_drawn_locomotion import read_cell, source_sheet


ROOT = Path(__file__).resolve().parents[1]


def main():
    board = source_sheet(ROOT / "art-src/redraw/islander-work-tools.png")
    output = ROOT / "assets/sprites/characters/tools"
    for slot, name in enumerate(("mixing_spoon", "herb_shears")):
        artwork = read_cell(board, 2, 1, slot)
        if min(artwork.size) < 70:
            raise ValueError(f"Incomplete painting for {name}")
        artwork.thumbnail((256, 256))
        artwork.save(output / f"{name}.png", optimize=True)


if __name__ == "__main__":
    main()
