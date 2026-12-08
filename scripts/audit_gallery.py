"""Render the shipped artwork beside its catalog names for visual review."""
from pathlib import Path
import json

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets" / "sprites"
DEST = ROOT / "release" / "美术核查"
FONT = "C:/Windows/Fonts/msyh.ttc"
LABEL = ImageFont.truetype(FONT, 15)
HEAD = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 27)
CATEGORIES = (
    ("items","物品与装备"),("buildings","建筑与陈设"),("enemies","敌怪与袭营"),
    ("crops","农作物"),("npcs","岛民"),("stock","养殖活体"),
)
ANIMALS = {"honey":"蜂群","egg":"母鸡","milk":"奶牛","trout":"鳟鱼","silk":"蚕","wool":"绵羊"}


def catalog(name):
    return json.loads((ROOT/"config"/f"{name}.json").read_text(encoding="utf-8"))


def entries(group):
    if group == "stock":
        return [(name, ART/"livestock"/f"{key}.png") for key,name in ANIMALS.items()]
    products = {row["id"]:row["name"] for row in catalog("items")} if group=="crops" else {}
    result = []
    for row in catalog(group):
        if group == "npcs":
            if row["type"] == "order":
                continue
            path = ART/"characters"/"npcs"/f"{row['id']}.png"
        elif group == "crops":
            path = ART/"crops"/f"{row['id']}.png"
        else:
            path = ROOT/row["sprite_path"].removeprefix("res://")
        name = products[row["harvest_item_id"]] if group=="crops" else row["name"]
        result.append((name,path))
    return result


def draw_page(position, heading, chunk):
    columns, cell_width, cell_height = 8, 124, 117
    if len(chunk)==6:
        columns, cell_width, cell_height = 6, 154, 151
    elif heading=="岛民":
        columns, cell_width, cell_height = 6, 160, 157
    used = (len(chunk)+columns-1)//columns
    paper = Image.new("RGB",(24+columns*cell_width,66+used*cell_height),"#eadfc8")
    draw = ImageDraw.Draw(paper)
    draw.text((19,14),heading,fill="#3c3329",font=HEAD)
    draw.line((19,51,paper.width-19,51),fill="#a29378",width=1)
    for i,(name,path) in enumerate(chunk):
        place = (12+(i%columns)*cell_width,60+(i//columns)*cell_height)
        x,y = place
        draw.rounded_rectangle((x+3,y+2,x+cell_width-3,y+cell_height-4),radius=5,fill="#d6c8ad")
        with Image.open(path) as loaded:
            art = loaded.convert("RGBA")
            art.thumbnail((cell_width-18,cell_height-30), Image.Resampling.LANCZOS)
            paper.paste(art,(x+(cell_width-art.width)//2,y+4+(cell_height-32-art.height)//2),art)
        if draw.textlength(name,font=LABEL)>cell_width-9:
            draw.multiline_text((x+cell_width//2,y+cell_height-33),name[:7]+"\n"+name[7:],
                                anchor="mt",font=LABEL,fill="#3c3329",spacing=-2,align="center")
        else:
            draw.text((x+cell_width//2,y+cell_height-24),name,anchor="mt",font=LABEL,fill="#3c3329")
    paper.save(DEST/f"{position:02d}-{heading}.png",optimize=True)


def main():
    DEST.mkdir(parents=True,exist_ok=True)
    position = total = 0
    for group, title in CATEGORIES:
        art=entries(group)
        total+=len(art)
        per_page=72 if group=="items" else 64
        for start in range(0,len(art),per_page):
            position+=1
            draw_page(position,title,art[start:start+per_page])
    print(f"Prepared {position} catalog plates reviewing {total} installed subjects")


if __name__=="__main__":
    main()

