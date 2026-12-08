"""Cut the reviewed portrait sheets into the dialogue sprite assets."""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src" / "portrait-folio"
DESTINATION = ROOT / "assets" / "sprites" / "characters" / "npcs"
SIZE = (384, 384)

SHEETS = (
    ("traders.png", ("farmer", "merchant", "chef", "smith", "guard", "herbalist"), 522),
    ("staff-a.png", tuple(f"clerk_{index}" for index in range(6)), 512),
    ("staff-b.png", tuple(f"clerk_{index}" for index in range(6, 12)), 512),
)


def main():
    for name, characters, lower_first_cut in SHEETS:
        with Image.open(SOURCE / name) as source:
            if source.mode != "RGBA" or source.size != (1536, 1024):
                raise ValueError(f"Unexpected portrait sheet format: {name}")
            for index, character in enumerate(characters):
                row, column = divmod(index, 3)
                vertical = (0, 512, 1024)
                horizontal = (0, lower_first_cut if row else 512, 1024, 1536)
                drawing = source.crop((horizontal[column], vertical[row], horizontal[column + 1], vertical[row + 1]))
                bounds = drawing.getchannel("A").point(lambda alpha: 255 if alpha > 60 else 0).getbbox()
                if bounds is None or bounds[2] - bounds[0] < 250 or bounds[3] - bounds[1] < 300:
                    raise ValueError(f"Missing complete portrait for {character}")
                drawing = drawing.crop(bounds)
                drawing.thumbnail((352, 354), Image.Resampling.LANCZOS)
                portrait = Image.new("RGBA", SIZE)
                portrait.alpha_composite(drawing, ((SIZE[0] - drawing.width) // 2, SIZE[1] - drawing.height - 10))
                portrait.save(DESTINATION / f"{character}.png", optimize=True)
    print("PASS 18 reviewed dialogue portraits with preserved transparency")


if __name__ == "__main__":
    main()
