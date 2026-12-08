"""Prepare grounded full-figure artwork and sole landmarks for the shared gait."""
import json
from pathlib import Path
from statistics import median
from math import cos, sin

from PIL import Image, ImageChops, ImageDraw

from build_character_art import clean, split

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "art-src" / "redraw"
CHARACTERS = ROOT / "assets" / "sprites" / "characters"
OUT = CHARACTERS / "travel"
WIDTH, HEIGHT = 164, 224
ISLANDER_WIDTH = 192
BASELINE = 217
DRAW_HEIGHT = 204
CHIN_LINE = 103
LEG_LINE = 177
# Jaw and lower-leg landmarks measured on the grounded art, front/back/profile.
LANDMARKS = {
    "hero": ((110,177),(108,179),(109,177)),
    "wardrobe": ((117,181),(112,181),(114,180)),
    "farmer": ((123,177),(110,178),(112,175)), "merchant": ((119,190),(111,191),(113,187)),
    "chef": ((123,183),(112,191),(117,184)), "smith": ((113,175),(111,176),(110,175)),
    "guard": ((114,177),(110,182),(111,171)), "herbalist": ((123,189),(116,190),(116,185)),
    "clerk_0": ((123,191),(113,192),(118,184)), "clerk_1": ((124,174),(121,174),(120,171)),
    "clerk_2": ((124,186),(112,183),(117,172)), "clerk_3": ((122,189),(110,189),(119,184)),
    "clerk_4": ((125,173),(111,176),(115,171)), "clerk_5": ((129,188),(117,188),(124,183)),
    "clerk_6": ((123,182),(110,180),(112,176)), "clerk_7": ((125,191),(114,191),(125,184)),
    "clerk_8": ((125,190),(116,192),(120,185)), "clerk_9": ((125,178),(120,176),(122,178)),
    "clerk_10": ((126,185),(114,187),(121,183)), "clerk_11": ((126,180),(119,181),(120,179)),
}


def open_sheet(stem):
    return Image.open(RAW / f"{stem}.png").convert("RGBA")


def remove_pale_stage(cell):
    # The first turn sheet has a light backdrop even though its PNG has alpha.
    light = Image.new("L", cell.size)
    light.putdata([255 if min(r, g, b) > 188 and max(r,g,b)-min(r,g,b) < 37 else 0
                   for r,g,b,_ in cell.getdata()])
    w, h = cell.size
    stage = light.load()
    for x, y in [(x, y) for x in range(w) for y in (0, h-1)] + [(x,y) for y in range(h) for x in (0,w-1)]:
        if stage[x,y] == 255:
            ImageDraw.floodfill(light,(x,y),128)
    mask = light.point(lambda p: 0 if p==128 else 255)
    cell.putalpha(ImageChops.multiply(cell.getchannel("A"), mask))
    return cell


def feet_on_canvas(sprite, ratio=None, airborne=0, width=WIDTH):
    factor = min(ratio if ratio is not None else DRAW_HEIGHT/sprite.height,
                 (width-10)/sprite.width,(BASELINE-3)/sprite.height)
    sprite = sprite.resize((round(sprite.width*factor),round(sprite.height*factor)),Image.Resampling.LANCZOS)
    alpha = sprite.getchannel("A")
    chest = alpha.crop((0,round(sprite.height*.54),sprite.width,round(sprite.height*.76))).getbbox()
    center = (chest[0]+chest[2])*0.5 if chest else sprite.width*0.5
    offset_x = round(width*0.5-center)
    offset_x = min(max(3,offset_x),width-3-sprite.width)
    canvas = Image.new("RGBA",(width,HEIGHT))
    canvas.alpha_composite(sprite,(offset_x,BASELINE-sprite.height-airborne))
    return canvas


def sole_landmarks(sprite):
    width = sprite.width
    alpha = sprite.getchannel("A")
    scan = alpha.crop((0,BASELINE-16,width,BASELINE-1))
    strength = [sum(scan.getpixel((x,y)) for y in range(scan.height)) for x in range(width)]
    threshold = max(strength)*0.26
    runs = []
    for x, value in enumerate(strength):
        if value>=threshold:
            if runs and runs[-1][-1]==x-1:
                runs[-1].append(x)
            else:
                runs.append([x])
    runs = sorted((run for run in runs if len(run)>3),key=len,reverse=True)
    if len(runs)>=2:
        left, right = sorted(sum(run)/len(run) for run in runs[:2])
    else:
        run = runs[0] if runs else list(range(round(width*0.4),round(width*0.6)))
        left = sum(run)/len(run)-max(5,len(run)*.21)
        right = sum(run)/len(run)+max(5,len(run)*.21)
    return [round(left/width,4),round(right/width,4)]


def normalize_humanoid(sprite, person, view, neutral_side=False):
    """Retarget the figure around its collar and boots in a single continuous warp."""
    chin, legs = LANDMARKS[person][view]
    width, height = sprite.size
    alpha = sprite.getchannel("A")
    chest = alpha.crop((0,chin+7,width,min(legs-2,chin+33))).getbbox()
    center = (chest[0]+chest[2])/2 if chest else width/2
    head_ratio = max(.86,min(.975,.97-(chin-CHIN_LINE)*.004))
    # Keep cloak hems natural. Most shortening below the hem is lateral in profile,
    # where the original posed illustration had its boots already split in a step.
    fitted_legs = round(LEG_LINE*.5+legs*.5)
    guides = [(0,0),(CHIN_LINE,chin),(fitted_legs,legs),(BASELINE,BASELINE),(height,height)]

    def source(y):
        for (low, start), (high, end) in zip(guides,guides[1:]):
            if low <= y <= high:
                return start+(end-start)*(y-low)/(high-low)
        return height

    def source_edge(x,y):
        jaw_blend = min(1,max(0,(y-85)/44))
        scale = head_ratio+(1-head_ratio)*jaw_blend
        if view==2 and neutral_side:
            settling = min(1,max(0,(y-153)/50))
            scale *= 1-.34*settling*settling*(3-2*settling)
        return center+(x-center)/scale

    rows = sorted(set(range(0,height,4)) | {row for row,_ in guides})
    mesh = []
    for y,next_y in zip(rows,rows[1:]):
        sy, ey = source(y),source(next_y)
        mesh.append(((0,y,width,next_y),(source_edge(0,y),sy,source_edge(0,next_y),ey,
                     source_edge(width,next_y),ey,source_edge(width,y),sy)))
    aligned = sprite.transform(sprite.size,Image.Transform.MESH,mesh,Image.Resampling.BICUBIC)
    return standing_profile(aligned) if view==2 and neutral_side else aligned


def standing_profile(sprite):
    """Bring the authored heel-toe stride to a neutral profile before rigging."""
    width,height=sprite.size
    left,right=(v*width for v in sole_landmarks(sprite))
    middle=(left+right)*.5
    shift=max(0,(right-left-25.0)*.5)

    def ramp(y,start,stop):
        t=max(0,min(1,(y-start)/(stop-start)))
        return t*t*(3-2*t)

    def mesh(source, map_pixel):
        columns=sorted(set(range(0,width,6))|{round(middle),width})
        rows=sorted(set(range(0,height,4))|{180,194,BASELINE,height})
        cells=[]
        for x,nx in zip(columns,columns[1:]):
            for y,ny in zip(rows,rows[1:]):
                quad=map_pixel(x,y)+map_pixel(x,ny)+map_pixel(nx,ny)+map_pixel(nx,y)
                cells.append(((x,y,nx,ny),quad))
        return source.transform(source.size,Image.Transform.MESH,cells,Image.Resampling.BICUBIC)

    def relaxed(x,y):
        reach=ramp(y,168,204)
        front=ramp(x,middle-11,middle+11)
        unwind=ramp(y,180,207)
        twist=(.36-.64*front)*unwind
        pivot=left+(right-left)*front
        source_x=x+shift*(front*2-1)*reach
        dx=source_x-pivot
        dy=y-201
        return pivot+cos(twist)*dx-sin(twist)*dy,201+sin(twist)*dx+cos(twist)*dy

    posed=mesh(sprite,relaxed)
    alpha=posed.getchannel("A")

    def floor(begin,end):
        for y in range(height-2,195,-1):
            if sum(value>136 for value in alpha.crop((begin,y,end,y+1)).tobytes())>=3:
                return y+1
        return BASELINE

    back_floor=floor(0,round(middle))
    front_floor=floor(round(middle),width)

    def ground(x,y):
        front=ramp(x,middle-6,middle+6)
        correction=(back_floor-BASELINE)*(1-front)+(front_floor-BASELINE)*front
        return x,y+max(-9,min(9,correction))*ramp(y,187,213)

    return mesh(posed,ground)

def authored_gaits():
    total = 0
    for direction, stem in enumerate(("stride-front","stride-back","stride-side")):
        sheet = open_sheet(stem)
        cels = [clean(split(sheet,6,2,cell)) for cell in range(12)]
        ratio = DRAW_HEIGHT/median(cel.height for cel in cels[:6])
        for index, cel in enumerate(cels):
            run, phase = divmod(index,6)
            airborne = (4,0,5,4,0,5)[phase] if run else 0
            normalized = normalize_humanoid(feet_on_canvas(cel,ratio,airborne),"hero",direction)
            normalized.save(OUT/f"stride_{direction}_{run}_{phase}.png",optimize=True)
            total += 1
    return total


def build():
    OUT.mkdir(parents=True,exist_ok=True)
    info = {}
    def save(name, sprite, width=WIDTH, person="hero", view=0):
        normalized = normalize_humanoid(feet_on_canvas(clean(sprite),width=width),person,view,
                                       neutral_side=person!="hero")
        normalized.save(OUT/f"{name}.png",optimize=True)
        info[name] = sole_landmarks(normalized)

    hero = open_sheet("traveler-turnaround")
    wardrobe = open_sheet("traveler-outfits")
    turns = open_sheet("turning-wardrobe")
    for direction, cell in enumerate((0,2,1)):
        save(f"hero_{direction}",split(hero,3,2,cell),view=direction)
    for outfit in range(6):
        save(f"outfit_{outfit}_0",split(wardrobe,3,2,outfit),person="wardrobe",view=0)
        save(f"outfit_{outfit}_1",split(turns,6,2,6+outfit),person="wardrobe",view=1)
        save(f"outfit_{outfit}_2",split(turns,6,2,outfit),person="wardrobe",view=2)

    people = [row["id"] for row in json.loads((ROOT/"config"/"npcs.json").read_text(encoding="utf-8"))
              if row["type"]!="order"]
    for group in range(3):
        sheet = open_sheet(f"turning-islanders-{group+1}")
        for column, person in enumerate(people[group*6:group*6+6]):
            front = Image.open(CHARACTERS/"painted"/f"{person}_field.png").convert("RGBA")
            save(f"{person}_0",front,ISLANDER_WIDTH,person,0)
            for direction, row in ((1,1),(2,0)):
                cell = split(sheet,6,2,row*6+column)
                if group==0:
                    cell = remove_pale_stage(cell)
                save(f"{person}_{direction}",cell,ISLANDER_WIDTH,person,direction)
    (ROOT/"config"/"avatar_motion.json").write_text(json.dumps(info,indent=2)+"\n",encoding="utf-8")
    poses = authored_gaits()
    print(f"Compiled {len(info)} full character views and {poses} hand-painted motion frames")
    return len(info)+poses


if __name__=="__main__":
    build()

