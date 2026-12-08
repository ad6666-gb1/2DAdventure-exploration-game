"""Assemble original creature action paintings without distorting body geometry."""

from argparse import ArgumentParser
import json
from pathlib import Path
from statistics import median
from tempfile import NamedTemporaryFile

from PIL import Image, ImageOps

from build_character_art import clean
from build_creature_motion import BASELINE, COUNT, FRAME, ROOT, body_plan, load_views, setup
from build_field_outcomes import BODY_FOOT, BODY_FRAME
from build_traveler_art import remove_pale_stage


SOURCE_LAYOUT = {
    "travel": (6,6,{"walk": (0,0,6), "run": (3,0,6)}),
    "rest": (6,3,{"sleep": (0,0,6)}),
    "defeat": (4,3,{"defeat": (0,0,4)}),
    "life": (8,6,{"idle": (0,0,4), "eat": (0,4,4), "sleep": (3,0,4)}),
    "action": (8,6,{"warn": (0,0,4), "attack": (0,4,4), "hurt": (3,0,4), "defeat": (3,4,4)}),
    "motion": (6,9,{"walk": (0,0,6), "run": (3,0,6), "sleep": (6,0,6)}),
    "behavior": (8,9,{"idle": (0,0,4), "eat": (0,4,4), "warn": (3,0,4),
                     "attack": (3,4,4), "hurt": (6,0,4), "defeat": (6,4,4)}),
}
FLOATING = {"winged", "hover", "serpent"}
SUSPENDED = {"winged", "hover", "serpent", "feathered"}
AIRBORNE_STRIDES = {"fourlegged", "hopper", "gryphon", "soft"}
ADVANCE = {"warn": (0,-1,-2,-3), "attack": (-1,2,6,0), "hurt": (0,-2,-4,0),
           "defeat": (0,1,3,5)}
HEADINGS = ((0.0,.55),(0.0,-.55),(1.0,0.0))


def split_board(sheet,columns,rows):
    """Find painted gutters around a fixed atlas grid, even with imperfect row spacing."""
    top = sheet.crop((0,0,sheet.width,1))
    bottom = sheet.crop((0,sheet.height-1,sheet.width,sheet.height))
    pale = sum(a>56 and min(r,g,b)>202 and max(r,g,b)-min(r,g,b)<30
               for edge in (top,bottom) for r,g,b,a in edge.getdata())
    if min(sheet.getchannel("A").getextrema())>32 or pale>sheet.width*.45:
        sheet = remove_pale_stage(sheet)
    alpha = sheet.getchannel("A")
    canvas = []
    row_ink = alpha.tobytes()
    height,width = sheet.height,sheet.width
    full_occupancy = [sum(pixel>=112 for pixel in row_ink[y*width:(y+1)*width]) for y in range(height)]
    average_height = height/rows
    radius = round(average_height*.46)
    row_centers = []
    previous = 0
    for index in range(1,rows):
        y = round(index*average_height)
        minimum = max(y-radius,previous+round(average_height*.63))
        previous = min(range(minimum,y+radius+1),key=lambda j:full_occupancy[j]+1.3*abs(j-y))
        row_centers.append(previous)

    def column_boundary(index,top,bottom):
        nominal = round(index*sheet.width/columns)
        if index in (0,columns):
            return nominal
        span = round(sheet.width/columns*.29)
        crop = alpha.crop((nominal-span,top,nominal+span+1,bottom))
        width = crop.width
        ink = crop.tobytes()
        return nominal-span+min(range(width),key=lambda x:
            sum(a>=112 for a in ink[x::width])+.20*abs(x-span))

    for column in range(columns):
        left_sample = round((column+.14)*sheet.width/columns)
        right_sample = round((column+.86)*sheet.width/columns)
        strip = alpha.crop((left_sample,0,right_sample,sheet.height)).tobytes()
        width = right_sample-left_sample
        occupancy = [sum(pixel>=112 for pixel in strip[y*width:(y+1)*width]) for y in range(sheet.height)]
        local_radius = round(average_height*.13)
        boundaries = [0]
        for y in row_centers:
            boundaries.append(min(range(y-local_radius,y+local_radius+1),key=lambda j:occupancy[j]+.26*abs(j-y)))
        boundaries.append(sheet.height)
        for row,(top,bottom) in enumerate(zip(boundaries,boundaries[1:])):
            left = column_boundary(column,top,bottom)
            right = column_boundary(column+1,top,bottom)
            try:
                figure = clean(sheet.crop((left,top,right,bottom)))
                if figure.width<(right-left)*.12 or figure.height<(bottom-top)*.25:
                    raise ValueError("Figure does not fill the painted cel")
            except ValueError as error:
                raise ValueError(f"Artwork missing at row {row+1}, column {column+1} ({left}, {top}, {right}, {bottom})") from error
            canvas.append((row*columns+column,figure))
    return [cel for _,cel in sorted(canvas)]


def read_pose_board(path,part):
    columns,rows,layout = SOURCE_LAYOUT[part]
    with Image.open(path) as source:
        cels = split_board(source.convert("RGBA"),columns,rows)
    return {pose: [[cels[(row+direction)*columns+column+i] for i in range(count)]
                   for direction in range(3)] for pose,(row,column,count) in layout.items()}


def anchor(figure):
    """Return the figure's central mass and its lowest solid support in source pixels."""
    alpha = figure.getchannel("A")
    width,height = figure.size
    data = alpha.tobytes()
    trunk = data[round(height*.41)*width:round(height*.75)*width]
    mass = sum(trunk)
    x = sum((i%width+.5)*ink for i,ink in enumerate(trunk))/mass if mass else width*.5
    bottom = height
    for y in range(height-1,-1,-1):
        contact = data[y*width:(y+1)*width]
        if sum(value>=138 for value in contact)>=max(2,round(width*.023)):
            bottom = y+1
            break
    return x,bottom


def place_key(figure,ratio,extent,ground,lift=0.0,crown=None):
    scaled = figure.resize((max(1,round(figure.width*ratio)),max(1,round(figure.height*ratio))),
                           Image.Resampling.LANCZOS)
    center,foot = anchor(scaled)
    x = round(ground[0]-center)
    y = round(ground[1]-foot-lift)
    if lift>0.0 and crown is not None:
        y = min(y,crown)
    if x<1 or y<1 or x+scaled.width>=extent[0] or y+scaled.height>=extent[1]:
        raise ValueError(f"Painted pose {scaled.size} clips {extent} after registration to ({x}, {y})")
    frame = Image.new("RGBA",extent)
    frame.alpha_composite(scaled,(x,y))
    return frame


def _registration(source,refs,shape):
    """Match each separately painted board to the same in-game turntable proportions."""
    neutral = next(pose for pose in ("idle","walk","warn","sleep","defeat") if pose in source)
    preferred = source[neutral]
    ratio = []
    for direction,cels in enumerate(preferred):
        _,box = setup(refs[direction].copy(),shape)
        wanted_w,wanted_h = box[2:]
        if neutral=="defeat":
            cels = cels[:1]
        actual_h,actual_w = median(cel.height for cel in cels),median(cel.width for cel in cels)
        if neutral=="sleep":
            wanted_w,wanted_h = max(wanted_w*1.15,wanted_h*0.96),wanted_h*0.72
        ratio.append(min(wanted_h/actual_h,wanted_w*1.16/actual_w))
    return ratio


def key_poses(cels,ratio,shape,pose,heading):
    defeat = pose=="defeat"
    extent = BODY_FRAME if defeat else FRAME
    ground = BODY_FOOT if defeat else (FRAME[0]//2,BASELINE)
    flying = shape in FLOATING
    resting_on_ground = pose=="sleep" and shape=="winged"
    ordinary_hover = 6 if flying and not resting_on_ground else 0
    standing_crown = round(ground[1]-ordinary_hover-median(cel.height for cel in cels)*ratio)-2
    result = []
    direction_x,direction_y = HEADINGS[heading]
    for index,cel in enumerate(cels):
        lift = ordinary_hover
        crown = None
        if defeat:
            lift = max(0,ordinary_hover*(1-index*.5))
        elif pose=="run" and shape in AIRBORNE_STRIDES and (index==2 or (shape=="soft" and index==3)):
            lift += 8 if shape=="soft" and index==3 else 5
            crown = standing_crown
        elif shape in SUSPENDED and pose in ("idle","walk","run"):
            lift += (0,1,2,1,0,1)[index]
        advance = ADVANCE[pose][index] if pose in ADVANCE else 0
        contact = (ground[0]+direction_x*advance,ground[1]+direction_y*advance)
        result.append(place_key(cel,ratio,extent,contact,lift,crown))
    if len({frame.tobytes() for frame in result})!=len(result):
        raise ValueError(f"Repeated painted key in {pose}")
    return result


def exposings(keys,pose):
    for index in range(COUNT):
        cel = keys[index*len(keys)//COUNT]
        if pose=="defeat" and index>12:
            cel = cel.copy()
            cel.putalpha(cel.getchannel("A").point(lambda a:round(a*(1.0-(index-12)*.24))))
        yield cel


def assemble(poses,refs,species):
    shape = body_plan(species)
    scales = _registration(poses,refs,shape)
    output = {}
    for pose,rows in poses.items():
        try:
            keys = [key_poses(cels,scales[view],shape,pose,view) for view,cels in enumerate(rows)]
        except ValueError as error:
            raise ValueError(f"{species} {pose}: {error}") from error
        keys.insert(2,[ImageOps.mirror(cel) for cel in keys[2]])
        width,height = keys[0][0].size
        atlas = Image.new("RGBA",(width*COUNT,height*4))
        for row,cels in enumerate(keys):
            for frame,cel in enumerate(exposings(cels,pose)):
                if not cel.getbbox():
                    raise ValueError(f"Blank frame in {species} {pose} direction {row} step {frame}")
                atlas.alpha_composite(cel,(frame*width,row*height))
        output[pose] = atlas
    return output


def compile_art(species,boards,output):
    roster = json.loads((ROOT/"config/enemies.json").read_text(encoding="utf-8"))
    refs = next((frames[0],frames[1],frames[3]) for row,frames in load_views(roster) if row["id"]==species)
    atlases = {}
    for part,path in boards.items():
        atlases.update(assemble(read_pose_board(path,part),refs,species))
    output.mkdir(parents=True,exist_ok=True)
    for pose,atlas in atlases.items():
        name = f"down_{species}.png" if pose=="defeat" else f"{species}_{pose}.png"
        with NamedTemporaryFile(dir=output,prefix=f".{name}.",suffix=".pending",delete=False) as staging:
            pending = Path(staging.name)
            try:
                atlas.save(staging,format="PNG",compress_level=6)
            except Exception:
                staging.close()
                pending.unlink(missing_ok=True)
                raise
        try:
            pending.replace(output/name)
        finally:
            pending.unlink(missing_ok=True)
    return sorted(atlases)


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("species")
    parser.add_argument("output",type=Path)
    for part in SOURCE_LAYOUT:
        parser.add_argument(f"--{part}",type=Path)
    args = parser.parse_args()
    boards = {part:getattr(args,part) for part in SOURCE_LAYOUT if getattr(args,part) is not None}
    print(args.species,*compile_art(args.species,boards,args.output))


if __name__=="__main__":
    main()
