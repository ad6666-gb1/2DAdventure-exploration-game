"""Extract alpha-trimmed game textures from the source art atlases."""
from pathlib import Path
from PIL import Image
import argparse

ROOT = Path(__file__).resolve().parents[1] / "assets" / "sprites"
GROUPS = {
    "island": (4, 2, [
        "characters/adventurer", "tiles/tree", "tiles/rock", "tiles/bush",
        "buildings/shelf", "crops/wheat", "enemies/slime", "tiles/portal",
    ]),
    "bosses": (3, 2, [f"enemies/boss_{id}" for id in ("meadow","fungal","ruins","volcanic","winter","void")]),
    "icons": (4, 4, ["items/" + id for id in ("sword","bow","staff","crossbow","pick","axe","hoe","can",
        "hood","coat","boots","tonic","seed","stew","bar","wood")]),
    "facilities": (4, 3, ["buildings/" + id for id in ("anvil","cooking_pot","noticeboard","bed","counter","stock_chest","market_sign","arrow_tower","apiary","animal_pen","fish_pond","silkworm_box")]),
    "people": (4, 3, [
        "enemies/mush","enemies/boar","enemies/wasp","enemies/owl","enemies/salamander","enemies/golem",
        "enemies/shade","enemies/wolf","characters/merchant","characters/herbalist","buildings/furnace","buildings/workbench",
    ])
}

def extract(path, layout):
    cols, rows, names = layout
    sheet = Image.open(path).convert("RGBA")
    for index, name in enumerate(names):
        x, y = index % cols, index // cols
        sprite = sheet.crop((x * sheet.width // cols, y * sheet.height // rows,
                             (x + 1) * sheet.width // cols, (y + 1) * sheet.height // rows))
        bounds = sprite.getchannel("A").point(lambda alpha: 255 if alpha > 48 else 0).getbbox()
        if bounds is None:
            raise ValueError(f"Empty sprite: {name}")
        sprite = sprite.crop(bounds)
        sprite.thumbnail((256, 280), Image.Resampling.LANCZOS)
        dest = ROOT / (name + ".png")
        dest.parent.mkdir(parents=True, exist_ok=True)
        sprite.save(dest, optimize=True)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("set", choices=GROUPS)
    parser.add_argument("image", type=Path)
    args = parser.parse_args()
    extract(args.image, GROUPS[args.set])
