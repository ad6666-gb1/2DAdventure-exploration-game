"""Joint and depth projection for the six painted farm species."""

from math import cos, hypot, pi, sin, sqrt

from build_creature_motion import ease, support


LEGS = {
    "egg": (
        ((.43, .69), (.46, .83), (.48, .97), 0.0),
        ((.63, .68), (.64, .81), (.65, .91), .5),
    ),
    "milk": (
        ((.19, .59), (.19, .77), (.24, .97), 0.0),
        ((.33, .62), (.34, .79), (.38, .93), .50),
        ((.58, .56), (.56, .77), (.59, .985), .75),
        ((.70, .57), (.67, .75), (.69, .94), .25),
    ),
    "wool": (
        ((.18, .67), (.19, .83), (.21, .97), 0.0),
        ((.32, .68), (.33, .81), (.35, .925), .50),
        ((.53, .67), (.53, .80), (.54, .986), .75),
        ((.66, .64), (.655, .79), (.68, .948), .25),
    ),
}
WALKS = {"egg": (3, 16.5, 7.0), "milk": (1, 18.8, 6.7), "wool": (2, 15.2, 6.4)}


def mix(a, b, weight):
    return a + (b - a) * weight


def project(point):
    x, y, depth = point
    return x * (1 + depth * .004), y + depth * .25


def joint_chain(hip, knee, hoof, lift, stride, settle, bend_depth):
    """Solve fixed upper/lower bone lengths with a projected knee pole."""
    thigh = hypot(knee[0] - hip[0], knee[1] - hip[1])
    shin = hypot(hoof[0] - knee[0], hoof[1] - knee[1])
    x = hoof[0] + stride - hip[0]
    y = hoof[1] - lift - hip[1] - settle
    direction = hypot(x, y)
    distance = max(abs(thigh - shin) + .05, min(thigh + shin - .05, direction))
    ux, uy = (x / direction, y / direction) if direction > .01 else (0, 1)
    reach = (thigh * thigh - shin * shin + distance * distance) / (2 * distance)
    bend = sqrt(max(0, thigh * thigh - reach * reach))
    sign = 1 if (knee[0] - hip[0]) * uy - (knee[1] - hip[1]) * ux > 0 else -1
    anatomical = (hip[0], hip[1] + settle, 0)
    elbow = (anatomical[0] + ux * reach + uy * bend * cos(bend_depth) * sign,
             anatomical[1] + uy * reach - ux * bend * cos(bend_depth) * sign,
             bend * sin(bend_depth))
    contact = (anatomical[0] + ux * distance, anatomical[1] + uy * distance, 0)
    return anatomical, elbow, contact


def segment(point, first, second):
    dx, dy = second[0] - first[0], second[1] - first[1]
    length = max(.001, hypot(dx, dy))
    along = ((point[0] - first[0]) * dx + (point[1] - first[1]) * dy) / (length * length)
    lateral = ((point[0] - first[0]) * -dy + (point[1] - first[1]) * dx) / length
    gap = (along - max(0, min(1, along))) * length
    return along, lateral, hypot(gap, lateral)


def turn(point, pivot, angle, pitch=0.0):
    x, y = point[0] - pivot[0], point[1] - pivot[1]
    return x * cos(angle) - y * sin(angle), (x * sin(angle) + y * cos(angle)) * cos(pitch)


def oval(u, v, x, y, width, height):
    radius = ((u - x) / width) ** 2 + ((v - y) / height) ** 2
    return 1 - ease(.18, 1.0, radius)


class LivestockRig:
    def __init__(self, kind, width, height, phase, walking):
        self.kind, self.width, self.height = kind, width, height
        self.phase = phase
        self.wave = 2 * pi * phase
        self.walking = walking
        self.legs = []
        self.soles = []
        self.settle = 0.0
        if kind in LEGS:
            steps, stride, lift = WALKS[kind]
            pace = ease(0.0, .16, phase) * (1 - ease(.84, 1.0, phase)) if walking else 0.0
            self.settle = pace * (1.18 + .72 * cos(self.wave * steps * 2))
            for hip, knee, hoof, offset in LEGS[kind]:
                rest = tuple((u * width, v * height) for u, v in (hip, knee, hoof))
                slide, rise = support(phase * steps + offset, stride, lift, False)
                depths = (-1 if offset in (.25, .5) else 1) * (.31 + .065 * rise)
                solved = joint_chain(*rest, rise * pace, slide * pace, self.settle, depths)
                posed = tuple(project(joint) for joint in solved)
                if not walking:
                    posed = rest
                self.legs.append((rest, posed))
                pitch = sin(self.wave * steps + offset * 2 * pi) * ease(0.0, 4.0, rise * pace) * .18
                self.soles.append((rest[2], posed[2], pitch))

    def source_point(self, x, y):
        """Map the output back through the nearest painted joints without seams."""
        u, v = x / self.width, y / self.height
        if self.kind not in LEGS:
            return self._small_body(x, y, u, v)

        torso = 1 - ease(.63, .96, v)
        dx = sin(self.wave * 2) * self.settle * .11
        dy = self.settle * torso + sin(self.wave) * .65 * torso
        head = oval(u, v, .78, .31, .33, .52)
        peck = sin(pi * ease(.26, .90, self.phase)) ** 2 if not self.walking else 0
        angle = peck * (.48 if self.kind == "egg" else .34) + sin(self.wave * 2) * .064
        pivot = (self.width * .64, self.height * .45)
        hx, hy = turn((x, y), pivot, angle, peck * .47)
        dx += head * (hx - (x - pivot[0])) + peck * head * 2.4
        dy += head * (hy - (y - pivot[1]))
        tail = oval(u, v, .09, .49, .28, .35)
        tx, ty = turn((x, y), (self.width * .23, self.height * .45), sin(self.wave + .58) * .23)
        dx += tail * (tx - (x - self.width * .23))
        dy += tail * (ty - (y - self.height * .45))
        if not self.walking or v < .53:
            return x - dx, y - dy

        options = []
        for rest, pose in self.legs:
            for index in (0, 1):
                along, lateral, distance = segment((x, y), *pose[index:index + 2])
                a, b = rest[index:index + 2]
                heading = ((b[0] - a[0]) / max(.001, hypot(b[0] - a[0], b[1] - a[1])),
                           (b[1] - a[1]) / max(.001, hypot(b[0] - a[0], b[1] - a[1])))
                px = mix(a[0], b[0], along) - heading[1] * lateral
                py = mix(a[1], b[1], along) + heading[0] * lateral
                options.append((distance, px, py))
        distance, px, py = min(options)
        weight = ease(.54, .76, v) * (1 - ease(self.width * .06, self.width * .13, distance))
        trouser_x, trouser_y = mix(x - dx, px, weight), mix(y - dy, py, weight)
        rest, hoof, angle = min(self.soles, key=lambda foot: hypot(x - foot[1][0], y - foot[1][1]))
        hoof_x, hoof_y = turn((x, y), hoof, -angle)
        radius = hypot(hoof_x / (self.width * .10), (hoof_y + self.height * .023) / (self.height * .098))
        rigid = (1 - ease(.65, 1.03, radius)) * ease(-self.height * .085, -self.height * .042, hoof_y)
        return mix(trouser_x, rest[0] + hoof_x, rigid), mix(trouser_y, rest[1] + hoof_y, rigid)

    def _small_body(self, x, y, u, v):
        t = self.wave
        activity = sin(pi * self.phase) ** 2 if self.walking else 0.0
        if self.kind == "honey":
            for index, (center, line) in enumerate(((.34, .31), (.73, .22))):
                flight = oval(u, v, center, line, .31, .30)
                if flight <= 0:
                    continue
                angle = t + index * 1.94
                depth = cos(angle) * (1 + activity * .36)
                wing = oval(u, v, center - .035, line - .155, .16, .18)
                flap = sin(t * 4 + index) * (1 + activity * .24)
                pivot = (center * self.width, (line - .045) * self.height)
                hx, hy = turn((x, y), pivot, flap * .44, flap * .62)
                x -= flight * (sin(angle) * (4.6 + depth + activity) + wing * (hx - (u - center) * self.width))
                y -= flight * (depth * 2.5 + wing * (hy - (v - line + .045) * self.height))
        elif self.kind == "trout":
            for center, line, side in ((.46, .34, -1.0), (.59, .67, 1.0)):
                edge = ease(.065, .18, u) * (1 - ease(.85, .95, u))
                water = oval(u, v, center, line, .46, .23) * edge
                tail = ease(.02, .30, (u - center) * side)
                drive = t * 2 + side + activity * 1.32
                roll = cos(t + side) * (.37 + activity * .19)
                pivot = (center * self.width, line * self.height)
                fx, fy = turn((x, y), pivot, sin(drive - side * u * 3) * tail * .55, roll)
                x -= water * (sin(t + side) * 4.1 + fx - (u - center) * self.width)
                y -= water * (cos(t + side) * 1.65 + fy - (v - line) * self.height)
        else:
            for center, line, side in ((.38, .33, 1.0), (.62, .62, -1.0)):
                animal = oval(u, v, center, line, .31, .24)
                wave = t * 2 - side * u * 12 + activity * .92
                chain = sin(wave)
                depth = cos(wave)
                x -= animal * (sin(t + side) * 2.2 + chain * 1.35)
                y -= animal * (chain * 1.75 + depth * .58)
        return x, y
