"""Align whole illustrated human heads and clean hand-held tool art for the runtime rig."""
from pathlib import Path

from PIL import Image, ImageFilter

from build_character_art import clean, split
from build_traveler_art import remove_pale_stage

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src" / "redraw"
CHARACTERS = ROOT / "assets" / "sprites" / "characters"
HEAD_SIZE = (152, 132)
COLLAR = (76, 108)


def skin_mask(head):
    """Separate the pale peach skin from the lower-value brown base hair."""
    mask = Image.new("L",head.size)
    output = []
    for r,g,b,a in head.getdata():
        brightness = min(1.0,max(0.0,(r-159)/47.0))
        blush = min(1.0,max(0.0,(g-99)/40.0))
        warm = min(1.0,max(0.0,(g-b-5)/13.0))
        output.append(round(min(a,255*brightness*blush*warm)))
    mask.putdata(output)
    return mask.filter(ImageFilter.GaussianBlur(.7))


def fitted_head(cell, direction, hair):
    head = clean(cell)
    mask = skin_mask(head)
    # The braid can extend under the neck. Use the neck skin, not the braid tip.
    search = (int(head.width*.25),int(head.height*.81),int(head.width*.75),head.height)
    patch = mask.crop(search).point(lambda value:255 if value>178 else 0)
    bounds = patch.getbbox()
    if bounds:
        neck_x = search[0]+(bounds[0]+bounds[2])*.5
        neck_y = search[1]+bounds[3]
    else:
        neck_x = head.width*(.57 if direction==2 else .5)
        neck_y = head.height*(.92 if hair==4 else .98)
    factor = 92.0/neck_y
    dims = (round(head.width*factor),round(head.height*factor))
    point = (round(COLLAR[0]-neck_x*factor),round(COLLAR[1]-neck_y*factor))
    image = Image.new("RGBA",HEAD_SIZE)
    image.alpha_composite(head.resize(dims,Image.Resampling.LANCZOS),point)
    painted_skin = Image.new("L",HEAD_SIZE)
    painted_skin.paste(mask.resize(dims,Image.Resampling.LANCZOS),point)
    return image,painted_skin


def build():
    heads = CHARACTERS/"human_heads"
    heads.mkdir(parents=True,exist_ok=True)
    for style in ("firm", "soft"):
        illustration = Image.open(SOURCE/f"traveler-heads-{style}.png").convert("RGBA")
        for direction in range(3):
            for hair in range(5):
                image,mask = fitted_head(split(illustration,5,3,direction*5+hair),direction,hair)
                prefix = heads/f"{style}_{direction}_{hair}"
                image.save(prefix.with_suffix(".png"),optimize=True)
                mask.save(heads/f"{prefix.stem}_skin.png",optimize=True)
    tools = CHARACTERS/"tools"
    tools.mkdir(parents=True,exist_ok=True)
    source = Image.open(SOURCE/"traveler-tools.png").convert("RGBA")
    for n,tool in enumerate(("axe","pick","hoe","water","plant","fertilize","harvest","basket")):
        image = clean(remove_pale_stage(split(source,4,2,n)))
        image.thumbnail((152,152),Image.Resampling.LANCZOS)
        image.save(tools/f"{tool}.png",optimize=True)
    print("Compiled 30 full human heads, 30 skin masks and eight carried tools")


if __name__=="__main__":
    build()
