"""Compile painted full-body NPC poses into their ground-registered game atlas."""
import argparse
from pathlib import Path
from statistics import median

from PIL import Image

from build_character_art import clean, split
from build_traveler_art import BASELINE, HEIGHT, OUT, WIDTH, remove_pale_stage
from pack_locomotion_cels import DIRECTORY as PACKED_CELS, main as pack_locomotion

FRAMES = 12
VIEWS = 3
WALK_HEIGHT = (0, 0, 0, 0, 0, 0)
RUN_HEIGHT = (0, 0, 7, 0, 0, 7)


def cut(cell):
    """Keep the painted silhouette and discard only the connected stage."""
    alpha = cell.getchannel("A")
    corners = (alpha.getpixel((x,y)) for x,y in ((0,0),(cell.width-1,0),
               (0,cell.height-1),(cell.width-1,cell.height-1)))
    if min(corners)>90:
        cell = remove_pale_stage(cell)
        cell.putalpha(cell.getchannel("A").point(lambda a: min(255,round(a*1.14))))
    return clean(cell)


def paired_cell(sheet, columns, row, column):
    """Use the transparent row gutter even when a painted row is off-grid by a few pixels."""
    count = VIEWS*2
    left = round(column*sheet.width/columns)
    right = round((column+1)*sheet.width/columns)
    limit = max(3,round(sheet.height/count*.095))
    alpha = sheet.getchannel("A")

    def gutter(index):
        middle = round(index*sheet.height/count)
        if index in (0,count):
            return middle
        return min(range(middle-limit,middle+limit+1),key=lambda y:
                   sum(a>=112 for a in alpha.crop((left,y,right,y+1)).tobytes())+.18*abs(y-middle))

    return sheet.crop((left,gutter(row),right,gutter(row+1)))


def chest_center(sprite):
    alpha = sprite.getchannel("A")
    shoulders = alpha.crop((0,round(.53*sprite.height),sprite.width,round(.71*sprite.height)))
    profile = [sum(shoulders.crop((x,0,x+1,shoulders.height)).tobytes()) for x in range(shoulders.width)]
    center = sum((x+.5)*strength for x,strength in enumerate(profile))/sum(profile)
    return center


def ground_row(sprite):
    alpha = sprite.getchannel("A")
    for y in range(sprite.height-1,max(0,sprite.height-19),-1):
        if sum(value>160 for value in alpha.crop((0,y,sprite.width,y+1)).tobytes())>=3:
            return y+1
    raise ValueError("No painted foot contact in the bottom 18 pixels")


def make_cycle(cels, target_height, motion):
    if len(cels) not in (6,FRAMES):
        raise ValueError("Each heading needs 6 key cels or 12 drawn cels")
    hold = FRAMES//len(cels)
    target_scale = target_height/median(cel.height for cel in cels)
    scale = min(target_scale, (WIDTH-2)/max(cel.width for cel in cels),
                (BASELINE-7)/max(cel.height for cel in cels))
    if scale<target_scale*.94:
        raise ValueError("Drawn pose cannot fit without noticeably shrinking this actor")
    scaled_poses = []
    for frame,cel in enumerate(cels):
        key = frame//(len(cels)//6)
        lift = (RUN_HEIGHT if motion=="run" else WALK_HEIGHT)[key]
        scaled = cel.resize((round(cel.width*scale),round(cel.height*scale)),Image.Resampling.LANCZOS)
        scaled_poses.append((scaled,ground_row(scaled),lift))
    walking_crown = round(median(BASELINE-ground for _,ground,lift in scaled_poses if not lift))
    result = []
    for frame,(scaled,ground,lift) in enumerate(scaled_poses):
        x = min(WIDTH-scaled.width-1,max(1,round(WIDTH*.5-chest_center(scaled))))
        y = BASELINE-ground-lift
        if lift:
            # A tucked knee shortens the silhouette. Keep the head up during flight.
            y = min(y,walking_crown-3)
        if y<2 or x<1 or scaled.width+x>WIDTH-1:
            raise ValueError(f"Authored frame {frame} crosses the canvas boundary")
        image = Image.new("RGBA",(WIDTH,HEIGHT))
        image.alpha_composite(scaled,(x,y))
        result.extend([image]*hold)
    if len({cel.tobytes() for cel in result})<6:
        raise ValueError("Repetitive drawing sequence missed one or more required key cels")
    return result


def compile_sheet(actor, motion, reference, output, columns=6, master_dir=OUT, paired=False):
    with Image.open(reference) as source:
        sheet = source.convert("RGBA")
    atlas = Image.new("RGBA",(WIDTH*FRAMES,HEIGHT*VIEWS))
    rows = VIEWS*2 if paired else VIEWS
    first_row = VIEWS if paired and motion=="run" else 0
    for direction in range(VIEWS):
        with Image.open(master_dir/f"{actor}_{direction}.png") as standing:
            ink = standing.getchannel("A").point(lambda a: 255 if a>=100 else 0).getbbox()
        row = first_row+direction
        cel_group = [cut(paired_cell(sheet,columns,row,index) if paired else
                         split(sheet,columns,rows,row*columns+index)) for index in range(columns)]
        for index,cel in enumerate(make_cycle(cel_group,ink[3]-ink[1],motion)):
            atlas.alpha_composite(cel,(index*WIDTH,direction*HEIGHT))
    output.mkdir(parents=True,exist_ok=True)
    target = output/f"{actor}_{motion}.png"
    atlas.save(target,optimize=True)
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("actor")
    parser.add_argument("motion",choices=("walk","run"))
    parser.add_argument("reference",type=Path)
    parser.add_argument("output",type=Path)
    parser.add_argument("--columns",type=int,choices=(6,12),default=6)
    parser.add_argument("--paired",action="store_true",help="Input uses three walk rows followed by three run rows")
    args = parser.parse_args()
    print(compile_sheet(args.actor,args.motion,args.reference,args.output,args.columns,paired=args.paired))
    if args.output.resolve() == PACKED_CELS:
        pack_locomotion()


if __name__=="__main__":
    main()
