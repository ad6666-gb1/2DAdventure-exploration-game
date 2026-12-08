"""Bake farm animal behavior from the mounted paintings in assets/sprites/livestock."""
from pathlib import Path

from PIL import Image

from livestock_rig import LivestockRig

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets" / "sprites" / "livestock"
CELL = (128,112)
BASELINE = 93
DRAW_HEIGHT = 76
COUNT = 16
KINDS = ("honey","egg","milk","trout","silk","wool")


def setup(kind):
    source = Image.open(ART/f"{kind}.png").convert("RGBA")
    source=source.crop(source.getbbox())
    ratio=min(105.0/source.width,DRAW_HEIGHT/source.height)
    dimensions=tuple(round(length*ratio) for length in source.size)
    source=source.resize(dimensions,Image.Resampling.LANCZOS)
    frame=Image.new("RGBA",CELL)
    box=((CELL[0]-source.width)//2,BASELINE-source.height,*source.size)
    frame.alpha_composite(source,box[:2])
    return frame,box


def cel(source, box, kind, phase, walking):
    x0, y0, width, height = box
    rig = LivestockRig(kind, width, height, phase, walking)
    xs = list(range(0, CELL[0], 4)) + [CELL[0]]
    ys = list(range(0, CELL[1], 4)) + [CELL[1]]
    points={}
    for x in xs:
        for y in ys:
            source_x, source_y = rig.source_point(x - x0, y - y0)
            points[x,y] = (source_x + x0, source_y + y0)
    mesh=[]
    for left,right in zip(xs,xs[1:]):
        for top,bottom in zip(ys,ys[1:]):
            quad=points[left,top]+points[left,bottom]+points[right,bottom]+points[right,top]
            mesh.append(((left,top,right,bottom),quad))
    return source.transform(CELL,Image.Transform.MESH,mesh,Image.Resampling.BICUBIC)


def main():
    directory=ART/"motion"
    directory.mkdir(exist_ok=True)
    for kind in KINDS:
        source, box = setup(kind)
        sheet = Image.new("RGBA", (CELL[0] * COUNT, CELL[1] * 2))
        for behavior in range(2):
            for index in range(COUNT):
                walking = behavior == 1 and kind in ("egg", "milk", "wool")
                phase = index / (COUNT - 1 if walking else COUNT)
                picture = cel(source, box, kind, phase, behavior == 1)
                sheet.alpha_composite(picture, (index * CELL[0], behavior * CELL[1]))
        sheet.save(directory / f"{kind}.png", compress_level=6)
    print(f"Baked {len(KINDS)} livestock atlases, {len(KINDS)*COUNT*2} cels")


if __name__=="__main__":
    main()
