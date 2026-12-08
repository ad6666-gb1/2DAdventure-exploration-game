"""Preview the exact motion cels used by every NPC and creature."""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "release"
FONT = "C:/Windows/Fonts/msyh.ttc"
HEADING = ImageFont.truetype(FONT, 23)
CAPTION = ImageFont.truetype(FONT, 12)
PHASES = (
    ("idle","正面待机",0,125),("walk","向右行走",3,81),("run","向左奔跑",2,68),
    ("warn","背向蓄力",1,78),("attack","侧向出招",3,63),("hurt","受击回身",0,49),
    ("sleep","背向休息",1,140),("eat","低头进食",0,89),("defeat","侧向倒地",3,65),
)
NPC_PHASES = (
    ("idle","正面待机",0,135),("walk","向右行走",3,82),("run","向左奔跑",2,71),
    ("talk","正面交谈",0,112),("work","背向工作",1,106),
    ("look","左侧张望",2,133),("listen","静听同伴",3,130),("greet","招手问候",0,121),
)


def roster(name):
    return json.loads((ROOT/"config"/f"{name}.json").read_text(encoding="utf-8"))


def make_gallery(actors, assets, phases, output, columns, title, *, humanoid_cels=None, creature_cels=None):
    layouts = roster("locomotion_packing") if humanoid_cels else {}
    cels = 16
    size = (108, 96)
    rows=(len(actors)+columns-1)//columns
    canvas_size = (size[0]*columns, 51+size[1]*rows)
    frames=[]
    durations=[]
    for pose,label,heading,millis in phases:
        sheet_images=[]
        for actor in actors:
            name = f"{actor['id']}_{pose}.png"
            path = assets / name
            if creature_cels:
                if pose == "defeat":
                    name = f"down_{actor['id']}.png"
                    path = assets.parent.parent / "field" / name
                painted = creature_cels / name
                if painted.exists():
                    path = painted
            authored = False
            if humanoid_cels and pose in ("walk", "run"):
                drawn = humanoid_cels / name
                if drawn.exists():
                    path, authored = drawn, True
            with Image.open(path) as source:
                sheet_images.append((source.convert("RGBA"), authored))
        for frame in range(cels):
            page=Image.new("RGB",canvas_size,"#e6dcc5")
            draw=ImageDraw.Draw(page)
            draw.text((13,9),title+" · "+label,font=HEADING,fill="#493a2e")
            for index,(actor,(sheet,authored)) in enumerate(zip(actors,sheet_images)):
                x,y=(index%columns)*size[0],51+(index//columns)*size[1]
                draw.rounded_rectangle((x+3,y,x+size[0]-3,y+size[1]-4),radius=5,fill="#cfc1a7")
                if authored:
                    layout = layouts.get(f"{actor['id']}_{pose}", {})
                    w, h = sheet.width // layout.get("columns", 12), sheet.height // 3
                    slot, row = frame * 12 // cels, min(heading, 2)
                    if layout:
                        slot = layout["slots"][row][slot]
                else:
                    w, h = sheet.width // cels, sheet.height // 4
                    slot, row = frame, heading
                art=sheet.crop((slot*w,row*h,(slot+1)*w,(row+1)*h))
                if authored and heading == 2:
                    art = ImageOps.mirror(art)
                art.thumbnail((size[0]-12,size[1]-19),Image.Resampling.LANCZOS)
                page.paste(art,(x+(size[0]-art.width)//2,y+4),art)
                draw.text((x+size[0]//2,y+size[1]-18),actor["name"],anchor="mt",font=CAPTION,fill="#493a2e")
            frames.append(page.quantize(colors=176,method=Image.Quantize.MEDIANCUT))
            durations.append(millis)
    frames[0].save(OUT/output,save_all=True,append_images=frames[1:],loop=0,duration=durations,optimize=True)
    print(f"{len(actors)} actors, {len(frames)} gallery frames")


if __name__=="__main__":
    art=ROOT/"assets"/"sprites"
    people=[row for row in roster("npcs") if row["type"]!="order"]
    make_gallery(people,art/"characters"/"npcs"/"motion",NPC_PHASES,"岛民动作图鉴.gif",6,"岛民动作图鉴",
                 humanoid_cels=art/"characters"/"cels")
    make_gallery(roster("enemies"),art/"enemies"/"motion",PHASES,"敌怪动作图鉴.gif",8,"敌怪动作图鉴",
                 creature_cels=art/"enemies"/"authored")
