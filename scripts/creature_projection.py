"""Art-space anatomy, planted joint chains and projected live creature poses."""

from dataclasses import dataclass
from math import atan2, cos, hypot, pi, sin, sqrt

from PIL import Image

from field_projection import GROUND_PITCH, HEIGHT_PITCH, draw_triangle, smooth


@dataclass(frozen=True)
class Point:
    x: float
    d: float
    z: float

    def __add__(self, other):
        return Point(self.x+other.x,self.d+other.d,self.z+other.z)

    def __sub__(self, other):
        return Point(self.x-other.x,self.d-other.d,self.z-other.z)

    def __mul__(self, amount):
        return Point(self.x*amount,self.d*amount,self.z*amount)

    def dot(self, other):
        return self.x*other.x+self.d*other.d+self.z*other.z

    def length(self):
        return sqrt(self.dot(self))

    def unit(self):
        return self*(1.0/max(.0001,self.length()))


@dataclass(frozen=True)
class Leg:
    joints: tuple
    near: bool
    beat: float
    soft_radius: float
    planted: bool = True
    foot: tuple = ()

    @property
    def lengths(self):
        root,knee,toe = self.joints
        return (knee-root).length(),(toe-knee).length()


LEGGED = {"fourlegged","gryphon","heavy","heavy_biped","upright","hopper"}
WINGED = {"winged","feathered","gryphon"}
FRONT_AXES = ((0.0,1.0),(0.0,-1.0),(-1.0,0.0),(1.0,0.0))


def screen(point):
    zoom = 300.0/(300.0-point.d*.68)
    return point.x*zoom,(point.d*GROUND_PITCH-point.z*HEIGHT_PITCH)*zoom


def unproject(x,y,depth):
    zoom = 300.0/(300.0-depth*.68)
    return Point(x/zoom,depth,(depth*GROUND_PITCH-y/zoom)/HEIGHT_PITCH)


def foot_cycle(phase,stride,lift,run):
    duty = .52 if run else .63
    step = phase%1.0
    reach = stride*duty/2.0
    if step<=duty:
        return reach-stride*step,0.0
    swing = (step-duty)/(1.0-duty)
    eased = smooth(0.0,1.0,swing)
    tangent = -stride*(1.0-duty)*swing*(1.0-swing)*(1.0-2.0*swing)
    return -reach+2.0*reach*eased+tangent,lift*sin(pi*swing)**2


def chain(root,knee,toe,upper,lower):
    """Resolve a two-bone hinge while keeping both authored lengths."""
    delta = toe-root
    distance = max(abs(upper-lower)+.015,min(delta.length(),upper+lower-.015))
    line = delta.unit()
    along = (distance*distance+upper*upper-lower*lower)/(2.0*distance)
    bend = sqrt(max(0.0,upper*upper-along*along))
    pole = knee-root
    normal = pole-line*pole.dot(line)
    if normal.length()<.03:
        pole = Point(1.0,0.0,0.0)
        normal = pole-line*pole.dot(line)
    solved = root+line*along+normal.unit()*bend
    return root,solved,root+line*distance


class CreatureRig:
    """A rig over one authored turnaround, solved before its texture is projected."""

    def __init__(self,art,box,shape,view,strength,frame):
        self.texture = art.crop((box[0],box[1],box[0]+box[2],box[1]+box[3]))
        self.box = box
        self.shape,self.view,self.strength,self.frame = shape,view,strength,frame
        self.width,self.height = self.texture.size
        self.ax,self.ay = FRONT_AXES[view]
        self.alpha = self.texture.getchannel("A")
        self.legs = self._find_legs()
        self.steps = (self._measure_stride(False),self._measure_stride(True))
        self.limbs = self.legs+self._find_arms()
        self.spine = self._rest_spine() if self.shape=="serpent" else []
        xs = list(range(0,self.width,7))+[self.width]
        ys = list(range(0,self.height,7))+[self.height]
        self.bind = {(x,y):self._bind(x,y) for x in xs for y in ys}
        self.faces = self._faces(xs,ys)
        if self.legs:
            self.gait_bind,self.gait_faces,self.foot_skin = self._gait_mesh(xs,ys)

    def _find_legs(self):
        if self.shape not in LEGGED:
            return []
        width,height = self.width,self.height
        side = self.view>=2
        split = (4 if side else 3) if self.shape in ("fourlegged","gryphon","heavy") else 2
        points = []
        for group in range(split):
            if self.shape=="heavy" and not side and group==1:
                # The central low paint is the pincer pair, not another pair of feet.
                continue
            a,b = (round(width*(group+.06)/split),round(width*(group+1-.06)/split))
            a,b = max(0,a),min(width,max(a+1,b))
            toes = []
            for x in range(a,b):
                for y in range(height-1,round(height*(.65 if self.shape=="heavy" else .71)),-1):
                    if self.alpha.getpixel((x,y))>115:
                        toes.append((x,y))
                        break
            if not toes:
                continue
            bottom = max(y for _,y in toes)
            # Take the center of the paint that really touches the lowest drawing row.
            level = [(x,y) for x,y in toes if y>=bottom-max(1.0,height*.024)]
            x = sum(px for px,_ in level)/len(level)+.5
            y = float(bottom)+.5
            span = (.27 if self.shape in ("upright","heavy_biped") else .32)*height
            if self.shape=="heavy":
                span = .43*height
            socket_y = max(height*.46,y-span)
            s = -1.0 if group%2 else 1.0
            depth = width*.13*s if side else width*.07*s
            socket_x = x+(width*.5-x)*.16
            knee_x = (socket_x+x)*.5+(self.ax if side else s)*width*.055
            root = self._point(socket_x,socket_y,depth*.64)
            knee = self._point(knee_x,(socket_y+y)*.50,depth+self.ay*.06*height)
            toe = self._point(x,y,depth)
            beat = (.00,.58,.24,.78)[group] if split==4 else (.00,.48,.72)[group]
            if self.shape=="hopper":
                beat = (.04,.14)[group]
            # Each leg's footprint has a finite width and follows its own hinge.
            radius = max(4.0,width*(.20 if split==2 else .13))
            ankle = max(0,bottom-max(3,round(span*(.34 if split==2 else .25))))
            cover = [px for px,py in toes if py>=ankle]
            foot = (min(cover),max(cover)+1,ankle,min(height,bottom+2))
            points.append(Leg((root,knee,toe),group%2==0,beat,radius,foot=foot))
        return points

    def _gait_mesh(self,xs,ys):
        # Place tessellation edges at the sole and ankle, where the paint switches from rigid to blended.
        more_x = set(xs)
        more_y = set(ys)
        for leg in self.legs:
            left,right,ankle,sole = leg.foot
            more_x.update((max(0,left-3),left,right,min(self.width,right+3)))
            more_y.update((max(0,ankle-4),ankle,sole,min(self.height,sole+3)))
        xs,ys = sorted(more_x),sorted(more_y)
        faces = self._faces(xs,ys)
        vertices = {point for face in faces for point in face}
        binds = {point:self._bind(*point,gait=True) for point in vertices}
        skin = {}
        for x,y in vertices:
            best = (0.0,0)
            for index,leg in enumerate(self.legs):
                left,right,ankle,sole = leg.foot
                edge = max(left-x,x-right,0)
                weight = ((1.0-smooth(0.0,3.0,edge))*smooth(ankle-4,ankle,y)*
                          (1.0-smooth(sole,sole+3,y)))
                if weight>best[0]:
                    best = (weight,index)
            if best[0]>0.0:
                skin[x,y] = best
        return binds,faces,skin

    def _rest_spine(self):
        nodes = []
        for index in range(8):
            t = .10+.80*index/7.0
            if self.view>=2:
                x = round(self.width*(t if self.ax<0 else 1.0-t))
                samples = [y for y in range(self.height) if self.alpha.getpixel((x,y))>108]
                y = (sum(samples)/len(samples)) if samples else self.height*.55
            else:
                y = round(self.height*t)
                samples = [x for x in range(self.width) if self.alpha.getpixel((x,y))>108]
                x = (sum(samples)/len(samples)) if samples else self.width*.5
            nodes.append(self._point(x,y,sin(t*pi)*self.width*.18))
        return nodes

    def _measure_stride(self,run):
        standard = 82.0*(.99 if run else .76)
        if self.shape=="heavy":
            standard *= .73
        if not self.legs:
            return standard
        # Match engine distance to a stride whose toe and both joints can reach together.
        shortest = min(sum(leg.lengths) for leg in self.legs)
        stride = min(standard,max(11.0,shortest*(2.07 if run else 1.71)))
        if self.shape=="hopper":
            stride = min(stride,self.height*(.52 if run else .43))
        pose = "run" if run else "walk"
        for _ in range(6):
            reach = 0.0
            for frame in range(16):
                p = frame/16.0
                acting = self._acting(pose,p)
                for leg in self.legs:
                    resolved,target,lift = self._target(leg,p,acting,pose,stride)
                    if lift==0.0:
                        actual = screen(resolved[-1])
                        reach = max(reach,hypot(actual[0]-target[0],actual[1]-target[1]))
            if reach<.5:
                break
            stride *= .84
        return round(stride,3)

    def _find_arms(self):
        if self.shape not in ("upright","heavy_biped","heavy"):
            return []
        arms = []
        width,height = self.width,self.height
        for side in (-1,1):
            claw = self.shape=="heavy"
            wrist_x = width*((.36 if side<0 else .64) if claw else (.23 if side<0 else .77))
            wrist_y = height*(.78 if claw else .70)
            radius = max(3.5,width*.14)
            depth = side*width*.13
            shoulder = self._point(width*(.37 if side<0 else .63),height*(.52 if claw else .43),depth*.76)
            elbow = self._point((wrist_x+width*.5)*.50,height*(.66 if claw else .575),depth+2.0)
            wrist = self._point(wrist_x,wrist_y,depth)
            arms.append(Leg((shoulder,elbow,wrist),side>0,.52 if side>0 else .03,radius,False))
        return arms

    def _point(self,x,y,d):
        return unproject(x-self.width*.5,y-self.height,d)

    def _bind(self,x,y,gait=False):
        u,v = x/self.width,y/self.height
        depth = self.width*.24*(1.0-abs(2.0*u-1.0))*(sin(pi*v)-.38)
        vertex = self._point(x,y,depth)
        weighting = []
        for n,leg in enumerate(self.limbs):
            y_weight = smooth(.47,.93,v) if leg.planted else smooth(.35,.62,v)*(1.0-smooth(.72,.83,v))
            coordinates = [screen(joint) for joint in leg.joints]
            local = (x-self.width*.5,y-self.height)
            best = None
            for index,(a,b) in enumerate(zip(coordinates,coordinates[1:])):
                ux,uy = b[0]-a[0],b[1]-a[1]
                portion = min(1.0,max(0.0,((local[0]-a[0])*ux+(local[1]-a[1])*uy)/max(.001,ux*ux+uy*uy)))
                near = (a[0]+ux*portion,a[1]+uy*portion)
                gap = hypot(local[0]-near[0],local[1]-near[1])
                if best is None or gap<best[0]:
                    best = (gap,n,index,portion,local[0]-near[0],local[1]-near[1],ux,uy)
            gap,n,index,portion,px,py,ux,uy = best
            if leg.planted and index==1:
                y_weight = max(y_weight,smooth(.38,.83,portion))
            if gait and leg.planted:
                # A foreleg below an overhanging muzzle only pulls the leg and ankle paint.
                collar = leg.foot[2]/self.height
                y_weight *= smooth(collar-.27,collar-.05,v)
                if self.view>=2 and self.shape in {"fourlegged","hopper","gryphon"}:
                    front = u if self.ax>0 else 1.0-u
                    y_weight *= 1.0-smooth(.68,.82,front)*(1.0-smooth(collar,collar+.04,v))
            weight = y_weight*(1.0-smooth(leg.soft_radius*.43,leg.soft_radius*1.07,gap))
            if weight>0.0:
                weighting.append((weight,n,index,portion,px,py,ux,uy))
        weighting.sort(reverse=True)
        return vertex,u,v,weighting[:1] if v>.85 else weighting[:2]

    def _faces(self,xs,ys):
        faces = []
        for x0,x1 in zip(xs,xs[1:]):
            for y0,y1 in zip(ys,ys[1:]):
                if self.alpha.crop((max(x0-1,0),max(y0-1,0),min(x1+1,self.width),min(y1+1,self.height))).getbbox() is None:
                    continue
                tl,tr,bl,br = (x0,y0),(x1,y0),(x0,y1),(x1,y1)
                faces.extend(((tl,tr,br),(tl,br,bl)))
        return faces

    def _acting(self,pose,p):
        moving = pose in ("walk","run")
        run = pose=="run"
        wave = sin(p*2.0*pi)
        hips = (.48+abs(wave)*.68)*self.strength if moving else .50*wave
        advance,lean,head = 0.0,0.0,0.0
        if pose=="warn":
            coil = smooth(0.05,.91,p)
            hips -= 8.0*coil
            advance -= coil*4.0
            lean = -coil*.10
            head = coil*4.0
        elif pose=="attack":
            strike = sin(pi*smooth(.04,.88,p))
            hips += 3.5*strike
            advance = strike*10.0
            lean = strike*.16
            head = -4.5*strike
        elif pose=="hurt":
            recoil = (1.0-p)**2
            hips += recoil*1.9
            advance = -recoil*5.2
            lean = -.15*recoil
            head = -2.8*recoil
        elif pose=="sleep":
            hips = -self.height*.14+wave*.8
            lean = self.height*.0017
            head = self.height*.076
        elif pose=="eat":
            peck = .5-.5*cos(p*2.0*pi)
            head = (14.0 if self.shape in WINGED else 9.0)*peck
            lean = peck*.13
            hips -= peck*1.4
        elif self.shape=="hopper" and moving:
            rise = max(0.0,sin((p-.48)*2.0*pi))
            hips += rise*(6.2 if run else 4.1)-2.3*max(0.0,sin((p+.24)*2.0*pi))
        elif self.shape in WINGED|{"hover"}:
            hips += wave*(3.8 if self.shape=="winged" else 3.1)
        rib_sway = cos(p*2.0*pi)*1.34 if pose in ("idle","sleep") and self.shape not in {"serpent","hover"} else 0.0
        return moving,run,advance,lean,hips,head,rib_sway

    def _torso(self,vertex,acting,p):
        moving,run,advance,lean,hips,head,rib_sway = acting
        wave = sin(p*2.0*pi)
        side = Point(-self.ay,self.ax,0)
        # Turn the volume, then tip around the hip hinge instead of stretching the canvas.
        spin = wave*(.109 if run else .075) if moving else lean*.38+wave*.033
        x = vertex.x*cos(spin)-vertex.d*sin(spin)
        depth = vertex.x*sin(spin)+vertex.d*cos(spin)
        direction = Point(self.ax,self.ay,0.0)
        original = Point(x,depth,vertex.z-self.height*.40)
        forward = original.dot(direction)
        tilt = lean+(wave*.054 if moving else 0.0)
        # The rib cage shifts sideways after drawing breath; the planted legs absorb the shift.
        sway = wave*.48+rib_sway*smooth(0.0,self.height*.70,vertex.z)
        swing = direction*(forward*cos(tilt)+original.z*sin(tilt)+advance)+side*(original.dot(side)+sway)
        z = original.z*cos(tilt)-forward*sin(tilt)+self.height*.40+hips
        return Point(swing.x,swing.d,z)

    def _target(self,leg,p,acting,pose,stride=None):
        moving,run,advance,lean,hips,head,_rib_sway = acting
        root,knee,toe = leg.joints
        tx,ty = screen(toe)
        reach,lift = 0.0,0.0
        if not leg.planted:
            swing = sin((p+leg.beat)*2.0*pi)
            if moving:
                motion = .34 if self.shape=="heavy" else 1.0
                reach = swing*(8.0 if run else 4.4)*self.strength*motion
                lift = max(0.0,swing)*3.4*motion
            elif pose=="attack" and leg.near:
                hit = sin(pi*smooth(.05,.91,p))
                reach,lift = 13.5*hit,7.0*hit
            elif pose in ("warn","eat"):
                draw = (smooth(.1,.8,p) if pose=="warn" else .5-.5*cos(p*2.0*pi))
                reach,lift = -3.0*draw,4.0*draw
        elif moving:
            clearance = (6.9 if run else 4.8)*self.strength
            if self.shape=="heavy":
                clearance *= .76
            if self.shape=="hopper":
                clearance *= 1.20
            reach,lift = foot_cycle(p+leg.beat,self.steps[run] if stride is None else stride,clearance,run)
        elif pose=="attack" and leg.near:
            strike = sin(pi*smooth(.06,.86,p))
            reach,lift = strike*7.7,strike*4.5
        if not leg.planted:
            tx += advance*self.ax
            ty += advance*self.ay-hips*HEIGHT_PITCH
        depth = toe.d+reach*self.ay/GROUND_PITCH
        target = unproject(tx+reach*self.ax,ty+reach*self.ay-lift,depth)
        root = self._torso(root,acting,p)
        knee = self._torso(knee,acting,p)
        upper,lower = leg.lengths
        # A loaded chain lowers the hip as needed so the toe can still reach a planted mark.
        planar = hypot(root.x-target.x,root.d-target.d)
        if (root-target).length()>upper+lower-.03 and planar<upper+lower-.035:
            max_z = sqrt(max(0.0,(upper+lower-.035)**2-planar**2))
            root = Point(root.x,root.d,target.z+max_z)
        return chain(root,knee,target,upper,lower),(tx+reach*self.ax,ty+reach*self.ay-lift),lift

    def _swim(self,p,acting):
        if not self.spine:
            return []
        shape = [self.spine[0]]
        for index,(a,b) in enumerate(zip(self.spine,self.spine[1:])):
            segment = b-a
            angle = sin(p*2.0*pi-index*.60)*(.47 if acting[0] else .24)
            spun = Point(segment.x*cos(angle)-segment.d*sin(angle),
                         segment.x*sin(angle)+segment.d*cos(angle),segment.z)
            # Vertebrae carry one fixed-length segment apiece, even through the turn.
            if abs(spun.length()-segment.length())>.001:
                raise ValueError("a swimming spine changed segment length")
            shape.append(shape[-1]+spun)
        return [a-b for a,b in zip(shape,self.spine)]

    def _surface(self,bound,p,acting,pose,swim):
        vertex,u,v,weights = bound
        moving,run,advance,lean,hips,head,_rib_sway = acting
        crown = 1.0-smooth(.29,.66,v)
        point = self._torso(vertex,acting,p)
        point += Point(self.ax*head*.16*crown,self.ay*head*.16*crown,-head*crown)
        if self.shape in WINGED:
            outer = smooth(.09,.45,abs(u-.5))*(1.0-smooth(.63,.94,v))
            strength = 2.0 if self.shape=="winged" else 1.0
            flap = sin(p*2.0*pi*strength-(v*.58))
            if pose in ("sleep","eat"):
                flap = -.48
            pivot = self._point(self.width*(.63 if u>.5 else .37),self.height*.47,vertex.d)
            rim = vertex-pivot
            angle = flap*(.79 if self.shape=="winged" else .49)*outer*(-1.0 if u>.5 else 1.0)
            rotated = Point(rim.x*cos(angle)-rim.z*sin(angle),rim.d,rim.x*sin(angle)+rim.z*cos(angle))
            point += rotated-rim
            if moving and self.shape=="winged":
                # The shoulder follows the downstroke with a slower bank on alternating wingbeats.
                bank = cos(p*2.0*pi)*outer
                point += Point(1.25*bank,.65*bank,(u-.5)*4.2*bank)
        elif self.shape=="serpent":
            along = (u if self.ax<0 else 1.0-u) if self.view>=2 else v
            joint = smooth(.10,.90,along)*(len(swim)-1)
            low = min(len(swim)-2,int(joint))
            t = max(0.0,joint-low)
            point += swim[low]*(1.0-t)+swim[low+1]*t
        elif self.shape=="soft":
            compression = sin(p*2.0*pi)*(.14 if moving else .07)
            if pose=="sleep":
                compression -= .12
            if moving:
                # A gel releases compression from its base toward the crown, then pitches forward.
                recovery = cos(p*2.0*pi-v*.58)
                arch = recovery*smooth(.87,.10,v)*(3.4 if run else 2.6)
                point += Point(self.ax*arch,self.ay*arch,.36*arch)
            point = Point(point.x/sqrt(1.0+compression),point.d,point.z*(1.0+compression))
        elif self.shape=="hover":
            twist = sin(p*2.0*pi-v*pi*1.4)*abs(2*u-1)*5.4
            point += Point(twist,twist*.46,cos(p*2.0*pi-v*pi)*2.4)
        elif self.shape=="cart" and moving:
            center_x = .48 if self.view>=2 else (.25 if u<.5 else .75)
            x,y = (u-center_x)*self.width,(v-.76)*self.height
            rim = 1.0-smooth(self.width*.121,self.width*.236,hypot(x,y))
            rotation = p*2.0*pi*(-1.0 if self.ax<0 else 1.0)
            point += Point((x*(cos(rotation)-1.0)-y*sin(rotation))*rim,0.0,
                           -(x*sin(rotation)+y*(cos(rotation)-1.0))*rim)
        return screen(point)

    def render(self,pose,p):
        acting = self._acting(pose,p)
        swim = self._swim(p,acting)
        chains = []
        feet = []
        gait = acting[0] and bool(self.legs)
        for leg in self.limbs:
            solved,target,lift = self._target(leg,p,acting,pose)
            chains.append(tuple(screen(joint) for joint in solved))
            if acting[0] and leg.planted and lift==0.0:
                actual = chains[-1][-1]
                if hypot(actual[0]-target[0],actual[1]-target[1])>.72:
                    raise ValueError(f"unreachable planted foot {self.shape}/{self.view} {pose} at {p:.3f}")
            upper,lower = leg.lengths
            if abs((solved[1]-solved[0]).length()-upper)>.075 or abs((solved[2]-solved[1]).length()-lower)>.075:
                raise ValueError(f"changed joint length {self.shape}/{self.view} at {p:.3f}")
            if gait and leg.planted:
                a,b = screen(leg.joints[1]),screen(leg.joints[2])
                c,d = chains[-1][1:]
                ux,uy,vx,vy = b[0]-a[0],b[1]-a[1],d[0]-c[0],d[1]-c[1]
                bend = atan2(ux*vy-uy*vx,ux*vx+uy*vy)
                # Grounded soles stay flat. Airborne feet may roll through a small natural angle.
                roll = min(.15,max(-.15,bend*.35))*smooth(0.0,4.0,lift)
                feet.append((b,d,cos(roll),sin(roll)))
        mapped = {}
        references = {}
        binds,faces = (self.gait_bind,self.gait_faces) if gait else (self.bind,self.faces)
        for key,bound in binds.items():
            tx,ty = self._surface(bound,p,acting,pose,swim)
            total = 0.0
            dx,dy = 0.0,0.0
            for weight,index,joint,portion,px,py,ux,uy in bound[3]:
                a,b = chains[index][joint:joint+2]
                vx,vy = b[0]-a[0],b[1]-a[1]
                norm = max(.001,hypot(ux,uy)*hypot(vx,vy))
                c,s = (ux*vx+uy*vy)/norm,(ux*vy-uy*vx)/norm
                dx += (a[0]+vx*portion+px*c-py*s-tx)*weight
                dy += (a[1]+vy*portion+px*s+py*c-ty)*weight
                total += weight
            tx += dx/max(1.0,total)
            ty += dy/max(1.0,total)
            if gait and key in self.foot_skin:
                weight,index = self.foot_skin[key]
                anchor,current,c,s = feet[index]
                x,y = key[0]-self.width*.5-anchor[0],key[1]-self.height-anchor[1]
                tx += (current[0]+x*c-y*s-tx)*weight
                ty += (current[1]+x*s+y*c-ty)*weight
                if weight==1.0:
                    source,destination = references.setdefault(index,(key,(tx,ty)))
                    before = hypot(key[0]-source[0],key[1]-source[1])
                    after = hypot(tx-destination[0],ty-destination[1])
                    if abs(before-after)>.01:
                        raise ValueError(f"Stretched painted foot {self.shape}/{self.view} {pose} at {p:.3f}")
            mapped[key] = (self.box[0]+self.width*.5+tx,self.box[1]+self.height+ty)
        surface = Image.new("RGBA",self.frame)
        for face in faces:
            draw_triangle(surface,self.texture,[mapped[point] for point in face],face,overlap=gait)
        return surface
