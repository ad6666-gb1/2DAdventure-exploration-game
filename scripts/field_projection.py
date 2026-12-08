"""Project a collapsing painted creature onto the same ground plane as its shadow."""

from dataclasses import dataclass
from math import atan2, cos, pi, sin

from PIL import Image, ImageChops, ImageDraw


@dataclass(frozen=True)
class Collapse:
    pitch: float
    girth: float
    fold: float
    slide: float


RIGS = {
    "fourlegged": Collapse(1.14, .31, .38, .21),
    "hopper": Collapse(1.20, .38, .40, .20),
    "winged": Collapse(1.23, .24, .32, .15),
    "feathered": Collapse(1.37, .31, .33, .22),
    "gryphon": Collapse(1.15, .38, .31, .24),
    "serpent": Collapse(.72, .47, .51, .18),
    "hover": Collapse(.79, .41, .37, .17),
    "soft": Collapse(.55, .57, .40, .15),
    "heavy": Collapse(.94, .55, .30, .12),
    "heavy_biped": Collapse(1.35, .37, .31, .17),
    "upright": Collapse(1.43, .30, .36, .24),
    "cart": Collapse(.57, .71, .10, .22),
}
FALL_DIRECTIONS = ((.61,.79),(.65,-.76),(-.85,.53),(.85,.53))
GROUND_PITCH = .59
HEIGHT_PITCH = .81
FOCAL_DISTANCE = 330.0


def smooth(start, end, phase):
    t = max(0.0,min(1.0,(phase-start)/(end-start)))
    return t*t*(3.0-2.0*t)


def body_vertex(x,y,width,height,design,rig,phase):
    """Lift the paper art into torso, knees/toes and near/far depth planes."""
    across = x/max(1,width)
    down = y/max(1,height)
    center = across-.5
    flank = smooth(.05,.49,abs(center))
    sole = smooth(.57,.98,down)
    knee = smooth(.43,.76,down)*(1.0-.62*sole)
    shoulders = smooth(.10,.40,down)*(1.0-smooth(.49,.75,down))
    crown = 1.0-smooth(.15,.61,down)
    depth = width*rig.girth*((1.0-flank)*shoulders*.80+sole*(.25+center*.82)-crown*.27)
    z = (height-y+GROUND_PITCH*depth)/HEIGHT_PITCH
    x -= width*.5

    yield_knee = smooth(.09,.56,phase)
    settle = smooth(.29,.77,phase)
    if design in ("fourlegged","hopper","gryphon","heavy","heavy_biped","upright"):
        # Hips descend as the knees close, while the outer feet brace before rolling over.
        favor = .73+.25*smooth(.18,.83,across)
        x -= width*center*sole*rig.fold*yield_knee
        depth += height*(knee*.24-sole*.21)*rig.fold*yield_knee*favor
        z -= height*rig.fold*(knee*yield_knee*.69+shoulders*yield_knee*.15+crown*settle*.31)*favor
        if design=="gryphon":
            x -= width*center*flank*shoulders*settle*.25
    elif design in ("winged","feathered"):
        withdraw = smooth(.15,.64,phase+center*.15)
        x -= width*center*flank*withdraw*.43
        depth -= width*flank*withdraw*.23
        z -= height*flank*withdraw*(.06+.15*shoulders)
    elif design=="serpent":
        x += width*rig.fold*settle*sin(down*pi*1.84)*.17
        z -= height*rig.fold*settle*(.12+.38*crown)
        depth += width*settle*(down-.50)*.44
    elif design in ("soft","hover"):
        z -= height*rig.fold*settle*(.20+.49*crown)
        x += width*center*sole*settle*.23
    return x,depth,z


def tumble(x,depth,z,fall,rig,phase,height):
    forward_x,forward_d = fall
    along = x*forward_x+depth*forward_d
    across = depth*forward_x-x*forward_d
    face_limit = atan2(HEIGHT_PITCH,GROUND_PITCH*forward_d)-.20
    # At contact the carcass still has a chest, shoulders and hips above the floor.
    # Stop on that volume before rotating completely edge-on to the overhead view.
    pitch = min(rig.pitch,face_limit)*smooth(.12,.70,phase)-.12*sin(pi*smooth(0.0,.26,phase))
    bounce = sin(pi*smooth(.63,.84,phase))
    pitch -= bounce*.068
    projected_run = along*cos(pitch)+z*sin(pitch)
    projected_height = z*cos(pitch)-along*sin(pitch)
    slide = height*rig.slide*smooth(.27,.87,phase)
    x = (projected_run+slide)*forward_x-across*forward_d
    depth = (projected_run+slide)*forward_d+across*forward_x
    return x,depth,projected_height


def project(x,depth,z,perspective):
    scale = FOCAL_DISTANCE/(FOCAL_DISTANCE-depth*.68*perspective)
    return x*scale,(GROUND_PITCH*depth-HEIGHT_PITCH*z)*scale


def draw_triangle(canvas, texture, dest, source, overlap=False):
    """Draw the inverse affine of a projected mesh triangle without alpha seams."""
    (ax,ay),(bx,by),(cx,cy) = dest
    determinant = (bx-ax)*(cy-ay)-(by-ay)*(cx-ax)
    if abs(determinant)<.02 or (overlap and determinant<0.0):
        return
    left,top = max(0,int(min(ax,bx,cx))-1),max(0,int(min(ay,by,cy))-1)
    right = min(canvas.width,int(max(ax,bx,cx))+2)
    bottom = min(canvas.height,int(max(ay,by,cy))+2)
    if right<=left or bottom<=top:
        return
    params = []
    for first,second,third in zip(*source):
        dx = ((second-first)*(cy-ay)-(third-first)*(by-ay))/determinant
        dy = ((third-first)*(bx-ax)-(second-first)*(cx-ax))/determinant
        params.extend((dx,dy,first+dx*(left-ax)+dy*(top-ay)))
    box = (right-left,bottom-top)
    patch = texture.transform(box,Image.Transform.AFFINE,tuple(params),Image.Resampling.BILINEAR)
    stencil = Image.new("L",box)
    ImageDraw.Draw(stencil).polygon([(x-left,y-top) for x,y in dest],fill=255)
    if overlap:
        # Transparent pixels from a folded limb must not erase the surface beneath it.
        patch.putalpha(ImageChops.multiply(patch.getchannel("A"),stencil))
        canvas.alpha_composite(patch,(left,top))
    else:
        canvas.paste(patch,(left,top),stencil)


def footprint(ground_points, support_points, phase, lift):
    x = sum(u for u,_ in ground_points)/len(ground_points)
    y = sum(v for _,v in ground_points)/len(ground_points)
    contact_mix = .51*smooth(.37,.81,phase)
    contact_x = sum(u for u,_ in support_points)/len(support_points)
    contact_y = sum(v for _,v in support_points)/len(support_points)
    x += (contact_x-x)*contact_mix
    y += (contact_y-y)*contact_mix
    deltas = [(u-x,v-y) for u,v in ground_points]
    xx = sum(u*u for u,_ in deltas)
    yy = sum(v*v for _,v in deltas)
    xy = sum(u*v for u,v in deltas)
    angle = .5*atan2(2*xy,xx-yy)
    c,s = cos(angle),sin(angle)
    a = max(abs(u*c+v*s) for u,v in deltas)*1.05+3.0+lift*.15
    b = max(abs(-u*s+v*c) for u,v in deltas)*1.02+2.7+lift*.084
    strength = (.81+.19*smooth(.38,.75,phase))*(1.0-min(.48,lift*.022))
    strength *= 1.0-.95*smooth(.81,1.0,phase)
    return [round(value,3) for value in (x,y,a,b,angle,strength)]


def render_fall(texture, design, view, phase, altitude, extent, anchor):
    width,height = texture.size
    rig = RIGS[design]
    foot_x,foot_y = anchor
    fall = FALL_DIRECTIONS[view]
    body = Image.new("RGBA",extent)
    alpha = texture.getchannel("A")
    xs = list(range(0,width,8))+[width]
    ys = list(range(0,height,8))+[height]
    points = {}
    occupied = []
    for x in xs:
        for y in ys:
            vertex = body_vertex(x,y,width,height,design,rig,phase)
            points[x,y] = tumble(*vertex,fall,rig,phase,height)
            if alpha.getpixel((min(x,width-1),min(y,height-1)))>108:
                occupied.append(points[x,y])
    if not occupied:
        occupied = [points[width,height],points[0,height],points[width,0]]
    perspective = smooth(.0,.22,phase)
    ground = [project(x,depth,0,perspective) for x,depth,_ in occupied]
    support_count = max(1,round(len(occupied)*(.07+.31*smooth(.48,.84,phase))))
    contact_joint_rim = sorted(occupied,key=lambda vertex:vertex[2])[:support_count]
    support_ground = [project(x,depth,0,perspective) for x,depth,_ in contact_joint_rim]
    recoil = sin(pi*smooth(.58,.80,phase))
    lift = altitude*(1-smooth(.04,.62,phase))+recoil*2.9
    planted = -contact_joint_rim[-1][2]*smooth(.02,.18,phase)
    floor_contact = smooth(.41,.77,phase)
    mapped = {}
    for key,(x,depth,z) in points.items():
        settled = z+planted
        # Hide compression below the contact plane as the body comes to rest.
        settled += max(0.0,-settled)*floor_contact
        u,v = project(x,depth,settled+lift/HEIGHT_PITCH,perspective)
        mapped[key] = (foot_x+u,foot_y+v)
    for x0,x1 in zip(xs,xs[1:]):
        for y0,y1 in zip(ys,ys[1:]):
            tl,tr,bl,br = (x0,y0),(x1,y0),(x0,y1),(x1,y1)
            for shape in ((tl,tr,br),(tl,br,bl)):
                draw_triangle(body,texture,[mapped[corner] for corner in shape],shape)

    fade = 1.0-.91*smooth(.82,1.0,phase)
    shade = .21*smooth(.35,.87,phase)
    gradient = Image.linear_gradient("L").resize(extent).point(lambda value: round(255-shade*value))
    shaded = ImageChops.multiply(body.convert("RGB"),Image.merge("RGB",(gradient,gradient,gradient))).convert("RGBA")
    shaded.putalpha(body.getchannel("A").point(lambda value: round(value*fade)))
    return shaded,footprint(ground,support_ground,phase,lift)
