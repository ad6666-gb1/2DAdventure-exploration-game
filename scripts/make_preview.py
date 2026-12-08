"""Prepare screenshots, real-time motion and islander artwork for delivery."""
import json
from pathlib import Path
from shutil import copyfile

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
RUN = ROOT / "logs" / "art-1.11"
ARCHIVED_CHARACTER_RUN = ROOT / "logs" / "art-1.14"
RELEASE_RUN = ROOT / "logs" / "art-1.15"
SCREENSHOTS = RELEASE_RUN.with_name(RELEASE_RUN.name+"-release")
DEST = ROOT / "release"

def animated_preview(paths, title, duration, output_size, region=None):
    images = []
    for path in paths:
        with Image.open(path) as source:
            shot = source.convert("RGB")
            if region:
                shot = shot.crop(region)
            shot.thumbnail(output_size,Image.Resampling.LANCZOS)
            images.append(shot.quantize(colors=208,method=Image.Quantize.MEDIANCUT))
    images[0].save(DEST/title,save_all=True,append_images=images[1:],loop=0,duration=duration,optimize=True)

def proof(kind):
    return RUN.with_name(f"{RUN.name}-{kind}")


def map_preview():
    routes = RELEASE_RUN.with_name(RELEASE_RUN.name+"-routes")
    roster = json.loads((ROOT/"config"/"biomes.json").read_text(encoding="utf-8"))
    islands = [("home_island","灰帆岛"), *((row["id"],row["name"]) for row in roster)]
    sheet = Image.new("RGB",(1280,425*len(islands)),"#e4d8bd")
    labels = ImageDraw.Draw(sheet)
    font = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc",19)
    for index,(biome,name) in enumerate(islands):
        top = index*425
        labels.text((10,top+5),name+" · 实景与地图",fill="#44392c",font=font)
        for column,kind in enumerate(("landmark","chart")):
            with Image.open(routes/f"{kind}-{biome}.png") as screenshot:
                view = screenshot.convert("RGB").resize((640,400),Image.Resampling.LANCZOS)
            sheet.paste(view,(column*640,top+25))
    sheet.save(DEST/"七地图实机对照.jpg",quality=94,optimize=True)


avatar_proof = ARCHIVED_CHARACTER_RUN.with_name(ARCHIVED_CHARACTER_RUN.name+"-avatar")
field_proof = ARCHIVED_CHARACTER_RUN.with_name(ARCHIVED_CHARACTER_RUN.name+"-field")
livestock_proof = proof("livestock")
encounter_proof = proof("encounter")
footfall_proof = ARCHIVED_CHARACTER_RUN.with_name(ARCHIVED_CHARACTER_RUN.name+"-authored")
plant_proof = proof("plants")
handwork = sorted(avatar_proof.glob("handwork-*.png"))
falling_tree = sorted(field_proof.glob("field-tree-*.png"))
defeated_creature = sorted(field_proof.glob("field-creature-*.png"))
harvesting_crop = sorted(field_proof.glob("field-crop-*.png"))
livestock = sorted(livestock_proof.glob("livestock-*.png"))
encounters = sorted(encounter_proof.glob("encounters-*.png"))
footfalls = sorted(footfall_proof.glob("gait-*.png"))
plant_cels = sorted(plant_proof.glob("plants-*.png"))
if tuple(map(len,(handwork,falling_tree,defeated_creature,livestock,encounters,footfalls,harvesting_crop,plant_cels)))!=(22,23,19,96,128,75,18,48):
    raise SystemExit("Required animation and field harvest captures are incomplete")
animated_preview(handwork,"主角工具动作.gif",53,(873,410))
animated_preview(falling_tree,"砍树倒地实机.gif",72,(416,320),(400,112,816,432))
animated_preview(defeated_creature,"生物倒地实机.gif",74,(320,232),(432,160,752,392))
animated_preview(livestock,"养殖动作实机.gif",100,(1000,700))
animated_preview(encounters,"敌怪整身动作实机.gif",70,(810,352))
animated_preview(footfalls,"主角与岛民整身走跑.gif",[30,30,40]*25,(1150,616))
animated_preview(harvesting_crop,"作物采收实机.gif",44,(320,232),(400,170,720,402))
animated_preview(plant_cels,"作物三阶段实机.gif",83,(788,482))
map_preview()
copyfile(field_proof/"field-ore.png",DEST/"矿脉开采实机.png")
copyfile(ROOT/"logs"/"art114-wardrobe-compare.png",DEST/"角色画质对照.png")
copyfile(ROOT/"logs"/"art111-occupation-cels.jpg",DEST/"岛民工作细节.jpg")
copyfile(avatar_proof/"randomized-appearance.png",DEST/"随机外观四向实机.png")
copyfile(avatar_proof/"avatar-comparison.png",DEST/"主角与岛民画风对照.png")
frames = sorted((SCREENSHOTS / "motion").glob("*.png"))
if len(frames) != 126:
    raise SystemExit("Capture the game motion sequence before packaging")
if len({p.stat().st_size for p in frames}) < 12:
    raise SystemExit("Animation capture is not moving")
images = []
for frame in frames:
    source = Image.open(frame).convert("RGB")
    view = source.resize((672,432),Image.Resampling.LANCZOS)
    images.append(view.quantize(colors=192,method=Image.Quantize.MEDIANCUT))
durations = [30 if index%3!=2 else 40 for index in range(len(images))]
images[0].save(DEST / "实机动作.gif",save_all=True,append_images=images[1:],duration=durations,loop=0, optimize=True)
life_frames = sorted((SCREENSHOTS / "life-motion").glob("*.png"))
if len(life_frames) != 56:
    raise SystemExit("Capture the real NPC conversation and furnishing interaction first")
life_images = []
for frame in life_frames:
    with Image.open(frame) as source:
        life_images.append(source.convert("RGB").resize((672, 432),Image.Resampling.LANCZOS)
                           .quantize(colors=192,method=Image.Quantize.MEDIANCUT))
life_images[0].save(DEST/"岛民与家具实机.gif",save_all=True,append_images=life_images[1:],
                    duration=90,loop=0,optimize=True)
with Image.open(RELEASE_RUN.with_name(RELEASE_RUN.name+"-frontier") / "01-empty-home.png") as home:
    home.save(DEST / "家园预览.png",optimize=True)
copyfile(SCREENSHOTS / "19-character-detail.png", DEST / "角色与岛民预览.png")
copyfile(SCREENSHOTS / "15-haggle.png", DEST / "对话立绘预览.png")
copyfile(SCREENSHOTS / "20-shelter-scale.png", DEST / "房屋比例预览.png")
copyfile(SCREENSHOTS / "26-furniture-scale.png", DEST / "家具比例预览.png")
copyfile(SCREENSHOTS / "24-livestock.png", DEST / "养殖实机预览.png")
copyfile(SCREENSHOTS / "27-npc-social.png", DEST / "岛民交谈预览.png")
copyfile(SCREENSHOTS / "28-fixture-motion.png", DEST / "家具互动预览.png")
comparison = Image.new("RGB",(1040,574),"#e8dfcd")
captions = ImageDraw.Draw(comparison)
caption_font = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc",24)
for column, (filename, label) in enumerate((("22-placement-before.png","放置前"),("23-placement-after.png","放置后"))):
    with Image.open(SCREENSHOTS/filename) as scene:
        middle = scene.width//2
        picture = scene.convert("RGB").crop((middle-248,28,middle+248,min(548,scene.height)))
        comparison.paste(picture,(column*520+12,48))
        captions.text((column*520+12,10),label,fill="#403a32",font=caption_font)
comparison.save(DEST/"建筑落地预览.png",optimize=True)

people = json.loads((ROOT / "config" / "npcs.json").read_text(encoding="utf-8"))
people = [person for person in people if person["type"] != "order"]
assert len(people) == 18
portraits = ROOT / "assets" / "sprites" / "characters" / "npcs"
ink = "#2f2b27"
page = Image.new("RGB", (1240, 799), "#e8dfcd")
paint = ImageDraw.Draw(page)
heading = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 34)
label = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 20)
paint.text((37, 33), "灰帆岛的十八位岛民", fill=ink, font=heading)
paint.line((40, 88, 1203, 88), fill="#7a9382", width=2)
for index, person in enumerate(people):
    column, row = index % 6, index // 6
    left, top = 36 + column * 196, 108 + row * 218
    paint.rounded_rectangle((left, top, left + 182, top + 205), radius=8,
                            fill="#d3d4be", outline="#ad9e85", width=1)
    with Image.open(portraits / (person["id"] + ".png")) as source:
        portrait = source.convert("RGBA")
        portrait.thumbnail((155, 155), Image.Resampling.LANCZOS)
        page.paste(portrait, (left + 100 - portrait.width//2, top + 170 - portrait.height), portrait)
    with Image.open(portraits / (person["id"] + "_motion.png")) as source:
        idle = source.crop((0, 0, source.width//6, source.height)).convert("RGBA")
        idle = idle.crop(idle.getbbox())
        idle.thumbnail((53, 70), Image.Resampling.LANCZOS)
        page.paste(idle, (left + 15, top + 175 - idle.height), idle)
    paint.text((left + 91, top + 184), person["name"], fill=ink, font=label, anchor="mt")
page.save(DEST / "岛民角色图鉴.png", optimize=True)

roster = [("hero", "主角")] + [(person["id"], person["name"]) for person in people]
lineup = Image.new("RGB", (1196, 510), "#e8dfcd")
paper = ImageDraw.Draw(lineup)
paper.text((36, 16), "灰帆岛 · 全部成年角色实机比例", font=heading, fill=ink)
masters = ROOT / "assets" / "sprites" / "characters" / "travel"
for index, (person, name) in enumerate(roster):
    column, row = index % 7, index // 7
    x, y = 38 + column*162, 80 + row*138
    paper.rounded_rectangle((x,y,x+151,y+128),radius=7,fill="#d8d2bb")
    paper.line((x+6,y+94,x+145,y+94),fill="#ad9e85",width=1)
    for view in (0,1,2):
        path = masters.parent / "wardrobe" / f"0_0_{view}.png" if person == "hero" else masters / f"{person}_{view}.png"
        with Image.open(path) as sprite:
            picture = sprite.convert("RGBA").resize((round(sprite.width*.38),round(sprite.height*.38)),Image.Resampling.LANCZOS)
        lineup.paste(picture,(x+27+view*47-picture.width//2,y+94-round(217*.38)),picture)
    paper.text((x+76,y+102),name,font=label,fill=ink,anchor="mt")
lineup.save(DEST/"角色比例对照.png",optimize=True)
print(f"Verified {len(frames)} locomotion, {len(life_frames)} social, {len(handwork)} tool, and {len(falling_tree)+len(defeated_creature)} outcome frames")

