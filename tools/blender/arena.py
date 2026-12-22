"""Build the original Smash Hits arena. Run in a clean Blender background process.

The authoring coordinates match Godot in metres. Frames face into the court,
with local X moving to the right when the viewer faces a board. Geometry is
converted to Blender Z-up once when building each mesh.
"""
from collections import defaultdict
from functools import lru_cache
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector, geometry

ROOT = Path(__file__).resolve().parents[2]
BLEND = ROOT / "art/blender/arena.blend"
GLB = ROOT / "assets/models/arena.glb"
RNG = Random(27)
UP = Vector((0, 1, 0))
DECK = -0.02
BLUE = "203c5c"
INK = "0a192b"
STEEL = "597288"
WHITE = "d0e8f1"
GOLD = "ecaf52"
JADE = "139689"
STRIP = {"teal": "44cbbd", "amber": "e9ac5a", "blue": "5aaacf"}
PARTS = defaultdict(list)


@lru_cache(None)
def rgb(code):
    return tuple(int(code[i:i + 2], 16) / 255 for i in (0, 2, 4))


def tint(code, strength):
    return tuple(min(1, c * strength) for c in rgb(code))


def face(part, color, *verts):
    # Bake the covered stands and their inward-facing lights into the vertex
    # paint. The court light alone would leave half the bowl in silhouette.
    flat = color in STRIP or part.endswith("Ribbon boards")
    painted = flat or part.startswith(("East", "West", "Lower bowl", "Gallery", "Court staff / Officials"))
    if color in STRIP:
        color = STRIP[color]
    tone = rgb(color) if isinstance(color, str) else color
    if painted and not flat:
        n = geometry.normal(verts)
        x, _, z = verts[0]
        key = Vector((-x - 3.5, 14, -z + 3)).normalized()
        rim = Vector((x + 3.5, 8, z - 3)).normalized()
        light = 0.45 + 0.44 * max(n.dot(key), 0) + 0.18 * max(n.dot(rim), 0)
        tone = tuple(level * light + bounce for level, bounce in zip(tone, (0.005, 0.018, 0.04)))
    if part.endswith("Ribbon boards"):
        tone = tuple(c * 0.86 for c in tone)
    PARTS[part].append((int(painted), tone, verts))


class Frame:
    def __init__(self, position=(0, 0, 0), angle=0, pitch=0):
        self.p = Vector(position)
        self.angle = angle
        self.right = Vector((cos(angle), 0, sin(angle)))
        front = Vector((-sin(angle), 0, cos(angle)))
        self.top = UP * cos(pitch) + front * sin(pitch)
        self.front = front * cos(pitch) - UP * sin(pitch)

    def at(self, x, y, z):
        return self.p + x * self.right + y * self.top + z * self.front

    def offset(self, x, y, z, angle=0):
        return Frame(self.at(x, y, z), self.angle + angle)

    def panel(self, part, color, points, z=0):
        # Accept either winding for front-facing board artwork.
        vertices = [self.at(x, y, z) for x, y in points]
        normal = sum(points[i - 1][0] * y - x * points[i - 1][1]
                     for i, (x, y) in enumerate(points))
        face(part, color, *(vertices if normal > 0 else reversed(vertices)))

    def block(self, part, color, center, size, tilt=0):
        dx, dy, dz = (s / 2 for s in size)
        up = self.top * cos(tilt) + self.front * sin(tilt)
        front = self.front * cos(tilt) - self.top * sin(tilt)
        cuboid(part, color, self.at(*center), dx * self.right, dy * up, dz * front)

    def beam(self, part, color, start, end, width, depth=None):
        a, b = self.at(*start), self.at(*end)
        u = (b - a).normalized()
        n = self.front if abs(u.dot(self.front)) < 0.99 else UP
        across = u.cross(n).normalized()
        cuboid(part, color, (a + b) / 2, across * (width / 2), (b - a) / 2,
               across.cross(u) * ((depth or width) / 2))

    def ridge(self, part, color, start, end, width, depth=None):
        # Only the court-facing facets of distant arms and legs are visible.
        a, b = self.at(*start), self.at(*end)
        u = (b - a).normalized()
        n = self.front if abs(u.dot(self.front)) < 0.99 else UP
        across = u.cross(n).normalized()
        peak = across.cross(u) * ((depth or width) / 2)
        edge = across * (width / 2)
        face(part, color, a - edge, a + peak, b + peak, b - edge)
        face(part, color, a + peak, a + edge, b + edge, b + peak)

    def spindle(self, part, color, start, end, r0, r1, sides=7):
        # A capped frustum, used for legs, tubing and short props.
        p, q = self.at(*start), self.at(*end)
        direction = (q - p).normalized()
        ref = self.front if abs(direction.dot(self.front)) < 0.98 else UP
        a = direction.cross(ref).normalized()
        b = direction.cross(a)
        axes = [a * cos(i * tau / sides) + b * sin(i * tau / sides) for i in range(sides)]
        lower = [p + r0 * axis for axis in axes]
        upper = [q + r1 * axis for axis in axes]
        face(part, color, *reversed(lower))
        face(part, color, *upper)
        for i in range(sides):
            face(part, color, lower[i - 1], lower[i], upper[i], upper[i - 1])


def cuboid(part, color, p, dx, dy, dz):
    a, b, c, d = p - dx - dy, p + dx - dy, p + dx + dy, p - dx + dy
    front = (a + dz, b + dz, c + dz, d + dz)
    back = (a - dz, b - dz, c - dz, d - dz)
    face(part, color, *front)
    face(part, color, *reversed(back))
    for i in range(4):
        face(part, color, back[i - 1], back[i], front[i], front[i - 1])


# Hand-drawn slanted block capitals on an 8 × 10 grid. No font dependency.
LETTERS = {
    "S": [[(8, 10), (1.5, 10), (0, 8.5), (0, 5.5), (1.5, 4), (5.8, 4),
           (5.8, 2), (0, 2), (0, 0), (6.5, 0), (8, 1.5), (8, 4.5),
           (6.5, 6), (2.2, 6), (2.2, 8), (8, 8)]],
    "M": [[(0, 0), (0, 10), (2.2, 10), (4, 6.8), (5.8, 10), (8, 10),
           (8, 0), (5.9, 0), (5.9, 6), (4, 2.9), (2.1, 6), (2.1, 0)]],
    "A": [[(0, 0), (2.6, 10), (5.4, 10), (8, 0), (5.7, 0), (4, 7.4), (2.3, 0)],
          [(2.6, 2), (5.4, 2), (5, 4), (3, 4)]],
    "H": [[(0, 0), (0, 10), (2.3, 10), (2.3, 6.1), (5.7, 6.1), (5.7, 10),
           (8, 10), (8, 0), (5.7, 0), (5.7, 4), (2.3, 4), (2.3, 0)]],
    "I": [[(2.8, 0), (5.2, 0), (5.2, 10), (2.8, 10)]],
    "T": [[(2.8, 0), (5.2, 0), (5.2, 8), (8, 8), (8, 10), (0, 10), (0, 8), (2.8, 8)]],
    "0": [[(0, 1.4), (0, 8.6), (1.4, 10), (6.6, 10), (8, 8.6), (8, 1.4),
           (6.6, 0), (5.8, 0), (5.8, 8), (2.2, 8), (2.2, 0), (1.4, 0)],
          [(2.2, 0), (5.8, 0), (5.8, 2), (2.2, 2)]],
    "1": [[(2.6, 0), (5, 0), (5, 10), (3.8, 10), (0, 8), (0, 6), (2.6, 7.2)]],
}


def lettering(f, part, text, x, y, z, size, color, accent=None):
    widths = [5 if c in "I " else 9.6 for c in text]
    cursor = -sum(widths) * 0.5
    for c, width in zip(text, widths):
        if c == " ":
            color = accent or color
        else:
            for polygon in LETTERS[c]:
                f.panel(part, color,
                        [(x + size * (cursor + u + v * 0.16 - (2.3 if c == "I" else 0)) / 10,
                          y + size * (v - 5) / 10) for u, v in polygon], z)
        cursor += width


def emblem(f, part, x, y, z, size, color, accent):
    # Three trailing feathers over a faceted gold cork.
    for i, outline in enumerate((
        [(-4.0, 0.8), (-3.9, 4.2), (-0.4, 5), (-1.7, 1.2)],
        [(0.4, 5), (4.7, 4.0), (1, -0.9), (-1.1, 0.8)],
        [(4.8, 3.0), (4.1, -1.0), (0.2, -3.1), (0.4, -2.2)],
        [(-4.4, -0.2), (-2.4, 0.5), (-0.3, -1.4), (-0.6, -3.2),
         (-2, -4.5), (-4.1, -4.2), (-5, -2.7)],
    )):
        f.panel(part, accent if i == 3 else color,
                [(x + u * size / 10, y + v * size / 10) for u, v in outline], z)


def board(f, length, design):
    part = "Courtside / Ribbon boards"
    f.block(part, INK, (0, 0.40, -0.07), (length, 0.84, 0.14))
    f.block(part, "305373", (0, 0.825, -0.07), (length, 0.025, 0.14))
    f.block(part, "274360", (0, 0.035, 0.025), (length, 0.11, 0.07))
    w = length * 0.5 - 0.035
    f.panel(part, "103b4e" if design == "chevron" else "112742",
            [(-w, 0.09), (w, 0.09), (w, 0.795), (-w, 0.795)], 0.007)
    if design == "word":
        h = min(0.315, length / 11.3)
        emblem(f, part, -4.75 * h, 0.45, 0.018, 1.5 * h, WHITE, GOLD)
        lettering(f, part, "SMASH HITS", 0.95 * h, 0.45, 0.018, h, WHITE, "4ad4c5")
    elif design == "chevron":
        for i in range(6):
            x = (i - 2.5) * w * 0.29
            color = ["16445b", "1a586a", "18737a", "1ba69a", "48c7b8", GOLD][i]
            f.panel(part, color, [(x - 0.22, 0.09), (x + 0.01, 0.09),
                                  (x + 0.26, 0.795), (x + 0.03, 0.795)], 0.018)
    elif design == "centre":
        for s in [-1, 1]:
            for i in range(3):
                x = w - 1.08 + 0.34 * i
                f.panel(part, ["254d65", "236179", "287783"][i],
                        [(s * x, 0.24), (s * (x + 0.14), 0.24),
                         (s * (x + 0.33), 0.65), (s * (x + 0.19), 0.65)], 0.018)
    else:
        emblem(f, part, 0, 0.44, 0.018, 0.51, "77bdbb", GOLD)
        for sign in (-1, 1):
            f.block(part, "19727c", (sign * (w + 0.39) / 2, 0.44, 0.017),
                    (w - 0.4, 0.045, 0.012))


def perimeter():
    for s in [-1, 1]:
        board(Frame((s * 3.94, 0, -9.52)), 3.82, "word")
        board(Frame((s * 6.58, 0, -8.82), s * pi / 4), 1.95, "chevron")
        # Leave a walk-through between the benches and the end boards.
        board(Frame((s * 6.58, 0, 9.57), s * 3 * pi / 4), 1.95, "chevron")
        board(Frame((s * 3.94, 0, 10.27), pi), 3.82, "word")
        for i, mark in enumerate(["emblem", "centre", "chevron", "word", "emblem"]):
            board(Frame((s * 7.30, 0, -6.50 + i * 3.24), s * pi / 2), 3.21, mark)
    board(Frame((0, 0, -9.52)), 4.0, "centre")
    board(Frame((0, 0, 10.27), pi), 4.0, "centre")


def person(f, part, shirt, light=1.0, official=False, distant=False):
    """A seated spectator. Small posture and silhouette changes read at game scale."""
    if official:
        part = "Court staff / Officials"
    hair = tint(RNG.choice(["101728", "151722", "2c2426", "764d38", "282026"]), light)
    skin = tint(RNG.choice(["af7967", "764e44", "9c6b5e", "ce9e84", "c98d65"]), light)
    cloth = tint(shirt, light)
    pants = tint("192639", light)
    lean = RNG.uniform(-0.06, 0.06) if not official else 0
    shoulder = RNG.uniform(0.83, 0.97) if not official else 0.92
    width = RNG.uniform(0.17, 0.207)
    cap = not official and RNG.random() < 0.13
    cap_color = tint("417595", light) if cap else hair
    sides = 4 if distant else 6
    limb = f.ridge if distant else f.beam

    def ring(y, radius, depth, dz, dx=0):
        return [f.at(dx + radius * sin(i * tau / sides), y, dz + depth * cos(i * tau / sides))
                for i in range(sides)]

    def connect(a, b, color):
        for i in range(sides):
            face(part, color, a[i - 1], a[i], b[i], b[i - 1])

    lap = ring(0.45, 0.16, 0.15, 0.0)
    upper = ring(shoulder, width, 0.135, 0.025, lean)
    neck = ring(shoulder + 0.07, 0.079, 0.072, 0.055, lean)
    jaw = ring(shoulder + 0.10, 0.085, 0.089, 0.08, lean)
    brow = ring(shoulder + 0.246, 0.12, 0.126, 0.064, lean)
    crown = ring(shoulder + 0.326, 0.075, 0.073, 0.04, lean)
    connect(lap, upper, cloth)
    connect(upper, neck, cloth)
    connect(neck, jaw, skin)
    for i in range(sides):
        color = hair if i in (sides // 2, sides // 2 + 1) else skin
        face(part, color, jaw[i - 1], jaw[i], brow[i], brow[i - 1])
    connect(brow, crown, cap_color)
    face(part, cap_color, *crown)
    if cap:
        f.block(part, cap_color, (lean, shoulder + 0.25, 0.20), (0.22, 0.025, 0.16))
    if official:
        for s in (-1, 1):
            f.block(part, INK, (s * 0.042, shoulder + 0.201, 0.192), (0.028, 0.021, 0.012))
    elif RNG.random() < 0.26:
        f.panel(part, tint("81a4ba", light), [
            (lean - 0.128, shoulder - 0.1), (lean + 0.128, shoulder - 0.1),
            (lean + 0.128, shoulder - 0.055), (lean - 0.128, shoulder - 0.055)
        ], 0.164)
    gesture = RNG.random() if not official else 1.0
    for s in [-1, 1]:
        elbow = (s * 0.20, 0.63, 0.115)
        hand = (s * RNG.uniform(0.06, 0.12), 0.55, 0.32)
        if gesture < 0.058:
            elbow = (s * 0.235, shoulder + 0.10, 0.12)
            hand = (s * 0.216, shoulder + 0.39, 0.08)
        elif gesture < 0.33:
            elbow = (s * 0.214, shoulder - 0.21, 0.139)
            hand = (s * 0.057, shoulder + 0.02, 0.246)
        elif gesture < 0.49:
            hand = (-s * 0.082, shoulder - 0.21 + s * 0.04, 0.185)
        limb(part, cloth, (s * width + lean, shoulder - 0.03, 0.02), elbow, 0.103, 0.13)
        limb(part, skin, elbow, hand, 0.072, 0.079)
        limb(part, pants, (s * 0.095, 0.45, 0), (s * 0.117, 0.455, 0.34), 0.146, 0.126)
        if official:
            f.spindle(part, pants, (s * 0.117, 0.45, 0.33), (s * 0.13, 0.1, 0.39),
                      0.076, 0.052)
            f.block(part, INK, (s * 0.13, 0.06, 0.445), (0.13, 0.09, 0.236))
            f.beam(part, WHITE, (s * 0.095, shoulder + 0.053, 0.121),
                   (0.0, shoulder - 0.045, 0.164), 0.026)
        else:
            limb(part, pants, (s * 0.117, 0.45, 0.32), (s * 0.11, 0.02, 0.31), 0.104)
    if gesture < 0.022:
        color = tint(RNG.choice([GOLD, JADE]), light)
        f.block(part, color, (0, shoulder + 0.397, 0.085), (0.548, 0.102, 0.023))
    if official:
        f.block(part, GOLD, (-0.105, shoulder - 0.07, 0.146), (0.048, 0.037, 0.012))


def seat(f, part, light, row, distant=False):
    padding = tint(RNG.choice(["266981", "276286", "25516f", "196477"]), light)
    if distant:
        face(part, padding, f.at(-0.245, 0.4, -0.11), f.at(0.245, 0.4, -0.11),
             f.at(0.245, 0.9, -0.17), f.at(-0.245, 0.9, -0.17))
        face(part, padding, f.at(-0.238, 0.44, 0.235), f.at(0.238, 0.44, 0.235),
             f.at(0.238, 0.44, -0.145), f.at(-0.238, 0.44, -0.145))
    else:
        f.block(part, padding, (0, 0.65, -0.174), (0.49, 0.5, 0.077), -0.12)
        f.block(part, padding, (0, 0.40, 0.045), (0.476, 0.080, 0.38))
    if RNG.random() < 0.16 + 0.015 * row:
        f.block(part, tint("1c344a", light), (0, 0.20, 0), (0.13, 0.38, 0.11))
        return
    color = RNG.choice(["31699a", "317373", "24405e", "86404c", "4377a2", "1c7586",
                        "4e548c", "257f8b", "90a2b6", "244462", "ae7c49", "216084",
                        "15685c", "5b505d", "24324c", "42769e"])
    person(f.offset(0, 0, 0, RNG.uniform(-0.28, 0.28)), part, color, light, distant=distant)


# Each side follows the bowl from the entrance around to the near baseline.
# The near curve starts 0.75 m farther out to clear the end-court camera.
CURVE_RADIUS = 3.42
STEP_DEPTH = 0.79
RISE = 0.435
ROWS = 6


def wall(side, segment, fraction, depth):
    if segment >= 6:
        # Walk the far curve and aisle in reverse, looking back into court.
        if segment == 8:
            return Frame((side * 4.63 * (1 - fraction), 0, 8.6 + CURVE_RADIUS + depth), side * pi)
        far = wall(side, 8 - segment, 1 - fraction, depth)
        return Frame((far.p.x, 0, 0.75 - far.p.z), side * pi - far.angle)
    if segment == 0:
        return Frame((side * (2.10 + 2.53 * fraction), 0, -7.85 - CURVE_RADIUS - depth))
    if segment == 1:
        return Frame((side * (4.63 + 0.84 * fraction), 0, -7.85 - CURVE_RADIUS - depth))
    if segment == 2:
        a = pi / 2 * fraction
        r = CURVE_RADIUS + depth
        return Frame((side * (5.47 + sin(a) * r), 0, -7.85 - cos(a) * r), side * a)
    start, end = {3: (-7.85, -0.51), 4: (-0.51, 0.51), 5: (0.51, 8.6)}[segment]
    return Frame((side * (5.47 + CURVE_RADIUS + depth), 0, start + (end - start) * fraction),
                 side * pi / 2)


def frontage(part, color, a, b, low, high, inset=0):
    face(part, color, a.at(0, low, inset), b.at(0, low, inset),
         b.at(0, high, inset), a.at(0, high, inset))


def walk(part, color, a, b, height, start, finish):
    face(part, color, a.at(0, height, start), b.at(0, height, start),
         b.at(0, height, finish), a.at(0, height, finish))


def track(side, segment, depth, count):
    path = [wall(side, segment, n / count, depth) for n in range(count + 1)]
    if side < 0:
        path.reverse()
    return zip(path, path[1:])


def stairs(side, segment, row, depth, height):
    part = "Lower bowl / Steps and handrails"
    f = wall(side, segment, 0.5, depth)
    width = 0.84 if segment in (1, 7) else 1.02
    for j in range(2):
        y = height + j * RISE / 2
        z = -j * STEP_DEPTH / 2
        f.block(part, "29415b", (0, y - 0.126, z - STEP_DEPTH / 4), (width, 0.25, STEP_DEPTH / 2))
        f.block(part, "517289", (0, y - 0.02, z + 0.012), (width, 0.04, 0.024))
        for s in [-1, 1]:
            f.block(part, "amber", (s * (width / 2 - 0.08), y - 0.08, z + 0.017),
                    (0.077, 0.032, 0.01))
    if row < ROWS:
        f.beam(part, STEEL, (0, height + 0.78, 0), (0, height + 0.78 + RISE, -STEP_DEPTH), 0.04)
        f.block(part, STEEL, (0, height + 0.38, 0), (0.037, 0.80, 0.037))


def stands():
    # Generate the original camera's crowd first so its seed sequence stays
    # intact. The replay angles also see the upper rows of the side banks.
    extra = []
    for side in [-1, 1]:
        for segment in range(9):
            stair = segment in (1, 4, 7)
            curve = segment in (2, 6)
            count = 24 if curve else 1
            for a, b in track(side, segment, 0, count):
                part = "Lower bowl / Barriers"
                frontage(part, "102037", a, b, DECK, 0.55 if stair else 1.09)
                if not stair:
                    frontage(part, "23717b", a, b, 0.83, 0.93, 0.01)
                    frontage(part, STEEL, a, b, 1.09, 1.14, 0.01)
                    walk(part, STEEL, a, b, 1.14, 0.01, -0.061)
            for row in range(ROWS):
                depth = row * STEP_DEPTH
                height = 0.54 + row * RISE
                if stair:
                    stairs(side, segment, row, depth, height)
                    continue
                part = "Lower bowl / Concrete"
                for a, b in track(side, segment, depth, count):
                    walk(part, "122035", a, b, height, 0, -STEP_DEPTH)
                    frontage(part, INK, a, b, height, height + RISE, -STEP_DEPTH)
                seats = int((CURVE_RADIUS + depth + 0.385) * pi / 1.25) if curve else {
                    0: 4, 3: 12, 5: 13, 8: 7
                }[segment]
                for i in range(seats):
                    f = wall(side, segment, (i + 0.5) / seats, depth + 0.42).offset(0, height, 0)
                    part = ("East" if side > 0 else "West") + f" / Row {row + 1:02d}"
                    fade = 0.83 - 0.070 * row
                    if segment in (0, 8):
                        fade *= 0.77
                    if segment >= 6 or (abs(f.p.x) > 11 and f.p.z > 4):
                        extra.append((f, part, fade, row))
                        continue
                    seat(f, part, fade * RNG.uniform(0.83, 1.08), row)
            gallery(side, segment, count)
    for f, part, fade, row in extra:
        seat(f, part, fade * RNG.uniform(0.83, 1.08), row, distant=True)


def gallery(side, segment, count):
    part = "Gallery / Facade"
    depth = ROWS * STEP_DEPTH
    for a, b in track(side, segment, depth, count):
        frontage(part, "0f1d31", a, b, 2.9, 11.0)
        frontage(part, "192d46", a, b, 3.69, 4.79, 0.18)
        walk(part, "101e34", a, b, 3.69, 0.22, 0)
        frontage(part, "315470", a, b, 3.7, 3.82, 0.23)
        frontage(part, "1e6177", a, b, 3.82, 3.96, 0.228)
        frontage(part, "teal", a, b, 3.865, 3.929, 0.24)
        frontage(part, "22445c", a, b, 4.39, 4.52, 0.23)
        frontage(part, "31867e", a, b, 4.43, 4.50, 0.24)
        frontage(part, "203951", a, b, 4.78, 5.01, 0.23)
        walk(part, INK, a, b, 5.01, 0.23, 0.0)
        frontage(part, "081528", a, b, 5.02, 6.68, 0.01)
        frontage(part, "1c354e", a, b, 6.68, 6.93, 0.14)
        frontage(part, "183045", a, b, 7.35, 7.84, 0.11)
    bays = [2, 1, 7, 4, 1, 5, 7, 1, 3][segment]
    for i in range(bays):
        f = wall(side, segment, (i + 0.5) / bays, depth)
        a = wall(side, segment, i / bays, depth)
        b = wall(side, segment, (i + 1) / bays, depth)
        width = (a.p - b.p).length
        if segment in (2, 6) and i in (1, 5):
            for n, color in enumerate(["2d6379", "2a8790", "49b4ae", "baa061"]):
                x = (n - 1.5) * 0.21
                f.panel(part, color, [(x - 0.16, 4.03), (x - 0.02, 4.03),
                                      (x + 0.16, 4.34), (x + 0.02, 4.34)], 0.266)
        part = "Gallery / Skyboxes"
        f.block(part, "132e44", (0, 5.67, 0.08), (width - 0.12, 1.08, 0.13))
        for s in [-1, 1]:
            f.block(part, "274862", (s * (width / 2 - 0.06), 5.73, 0.18), (0.057, 1.47, 0.19))
        f.block(part, "20455e", (0, 5.18, 0.19), (width, 0.064, 0.16))
        f.block(part, "163347", (0, 5.82, 0.19), (width - 0.06, 0.19, 0.072))
        f.block(part, "29627c", (0, 6.21, 0.24), (width * 0.63, 0.039, 0.13))
        if segment in (2, 6) and i in (0, 1, 5, 6) or segment in (3, 5, 8) and i % 3 == 0:
            f.block(part, "266892", (0, 6.34, 0.21), (width * 0.73, 0.147, 0.12))
            f.block(part, "blue", (0, 6.34, 0.28), (width * 0.65, 0.069, 0.067))
        part = "Gallery / Steelwork"
        f.beam(part, "2c4863", (-width * 0.48, 7.34, 0.18),
               (width * 0.48, 6.92, 0.18), 0.066)
        f.beam(part, "1b374f", (-width * 0.48, 6.92, 0.18),
               (width * 0.48, 7.34, 0.18), 0.066)
        f.block(part, "2c4863", (0, 7.34, 0.15), (width, 0.046, 0.09))
        f.block(part, "13283c", (0, 7.40, 0.16), (0.17, 1.02, 0.20))


def entrance():
    f = Frame((0, 0, -11.27))
    part = "Gallery / Players entrance"
    f.block(part, "060f1c", (0, 5.50, -4.52), (4.22, 11.03, 0.4))
    f.block(part, "0c1726", (0, 1.4, -1.48), (3.94, 2.85, 0.12))
    for s in [-1, 1]:
        f.block(part, "122a41", (s * 1.87, 2.05, -2.36), (0.48, 4.16, 4.72))
        f.block(part, "254562", (s * 1.80, 1.19, 0.04), (0.40, 2.42, 0.12))
        f.block(part, "1b7a7a", (s * 1.61, 1.23, 0.12), (0.05, 2.50, 0.06))
        f.block(part, "967242", (s * 1.74, 1.15, 0.12), (0.038, 2.34, 0.047))
        f.beam(part, "349da0", (s * 1.61, 1.86, 0.14), (s * 1.12, 2.37, 0.14), 0.044)
        f.beam(part, "325570", (s * 1.89, 2.38, 0.20), (s * 1.89, 4.8, -4.58), 0.21)
        f.beam(part, "20837d", (s * 1.73, 2.38, 0.20), (s * 1.73, 4.8, -4.58), 0.036)
        for j in range(3):
            f.block(part, "204159", (s * 1.59, 1.18, -0.42 * j - 0.33), (0.08, 2.4, 0.13))
        f.block(part, "0f263a", (s * 1.29, 5.77, -4.20), (1.52, 4.5, 0.32))
        f.block(part, "114554", (s * 1.82, 6.09, -3.98), (0.061, 2.86, 0.17))
        f.block(part, "23485e", (s * 1.29, 5.77, -3.99), (0.035, 2.26, 0.14))
        for y in [2.05, 2.26]:
            f.block(part, "184357", (s * 0.49, y, -1.401), (0.617, 0.043, 0.03))
        f.block(part, "12314b", (s * 0.713, 1.18, -1.39), (0.066, 1.55, 0.034))
    f.block(part, "132d44", (0, 2.66, -0.37), (4.21, 0.66, 0.82))
    f.block(part, "296777", (0, 2.34, 0.08), (3.23, 0.064, 0.06))
    f.block(part, "16304a", (0, 3.63, -2.34), (3.79, 0.33, 4.80), 0.45)
    f.block(part, "1d3654", (0, 4.27, -4.28), (4.18, 0.92, 0.67))
    lettering(f, part, "01", 0, 2.68, 0.077, 0.38, "99b4ba")
    crest = Frame(f.at(0, 3.63, -2.34), pitch=0.45 - pi / 2)
    emblem(crest, part, 0, 0.18, 0.19, 1.43, "438890", "c4915a")
    for s in [-1, 1]:
        for j in range(3):
            crest.block(part, "20506b", (s * 1.25, 0.37 - j * 0.21, 0.196),
                        (0.76 - j * 0.12, 0.072, 0.024))


def podium():
    part = "Court staff / Umpire"
    f = Frame((-5.52, DECK, 0.05), -pi / 2)
    for s in [-1, 1]:
        for end in [-1, 1]:
            f.beam(part, "285071", (s * 0.46, 0, end * 0.47),
                   (s * 0.34, 1.66, end * 0.28), 0.075)
            f.block(part, INK, (s * 0.46, 0.055, end * 0.47), (0.14, 0.11, 0.16))
        f.beam(part, BLUE, (s * 0.44, 0.25, -0.44), (s * 0.35, 1.52, 0.27), 0.05)
        f.beam(part, "2d6181", (s * 0.44, 0.25, 0.44), (s * 0.35, 1.52, -0.27), 0.05)
        f.block(part, "19557a", (s * 0.345, 1.64, 0), (0.078, 0.64, 0.79))
        f.block(part, GOLD, (s * 0.345, 1.97, 0), (0.085, 0.043, 0.79))
        face_frame = f.offset(s * 0.386, 1.65, 0, -s * pi / 2)
        emblem(face_frame, part, 0, 0, 0.006, 0.40, WHITE, GOLD)
    for i in range(5):
        f.block(part, STEEL, (0, 0.30 * i + 0.22, -0.47 + i * 0.032), (0.83, 0.05, 0.12))
    f.block(part, BLUE, (0, 1.30, 0.11), (0.76, 0.13, 1.06))
    f.block(part, "17405d", (0, 1.673, 0), (0.66, 0.15, 0.64))
    f.block(part, BLUE, (0, 1.87, -0.296), (0.67, 0.72, 0.098), -0.10)
    f.beam(part, INK, (0.30, 1.92, 0.30), (0.29, 2.16, 0.31), 0.024)
    f.block(part, INK, (0.234, 2.20, 0.326), (0.25, 0.17, 0.028), 0.40)
    person(f.offset(0, 1.33, -0.04, 0.12), part, "316886", 1.0, True)


def trolley(f, part):
    for s in [-1, 1]:
        f.beam(part, STEEL, (s * 0.25, 0.07, -0.21), (s * 0.25, 0.52, 0.21), 0.032)
        f.beam(part, STEEL, (s * 0.25, 0.07, 0.21), (s * 0.25, 0.52, -0.21), 0.032)
        for z in [-0.21, 0.21]:
            f.spindle(part, INK, (s * 0.25, 0.067, z), (s * 0.29, 0.067, z), 0.063, 0.063)
    f.block(part, "19425d", (0, 0.53, 0), (0.58, 0.33, 0.47))
    f.block(part, GOLD, (0, 0.706, 0), (0.63, 0.045, 0.52))
    f.block(part, INK, (0, 0.731, 0), (0.55, 0.02, 0.44))
    for i in range(6):
        x, z = 0.156 * (i % 3 - 1), 0.17 * (i // 3 - 0.5)
        f.spindle(part, WHITE, (x, 0.736, z), (x, 0.74 + RNG.uniform(0.08, 0.18), z), 0.023, 0.052)


def equipment():
    part = "Courtside / Team benches"
    for s in [-1, 1]:
        f = Frame((6.18, DECK, s * 4.1), pi / 2)
        for i in [-1, 1]:
            f.block(part, STEEL, (i * 0.91, 0.213, 0), (0.061, 0.432, 0.38))
            f.block(part, INK, (i * 0.91, 0.036, 0), (0.15, 0.073, 0.52))
        f.block(part, "19314a", (0, 0.411, 0), (2.72, 0.09, 0.46))
        for i in range(4):
            x = (i - 1.5) * 0.67
            f.block(part, "096976", (x, 0.755, -0.161), (0.57, 0.68, 0.11), -0.16)
            f.block(part, "27909b", (x, 0.493, 0.042), (0.57, 0.091, 0.48))
            f.block(part, "61a8ab", (x, 1.09, -0.219), (0.57, 0.042, 0.11))
        f.block(part, WHITE, (-s * 1.00, 0.915, -0.134), (0.35, 0.434, 0.049), -0.16)
        f.block(part, WHITE, (-s * 1.00, 1.123, -0.225), (0.35, 0.034, 0.21))
        f.block(part, BLUE, (s * 0.21, 0.13, 0.31), (0.91, 0.256, 0.36))
        f.block(part, JADE, (s * 0.21, 0.257, 0.31), (0.84, 0.072, 0.34))
        for i in [-1, 1]:
            f.block(part, INK, (s * 0.21 + i * 0.26, 0.167, 0.31), (0.058, 0.31, 0.38))
        f.block(part, GOLD, (s * 0.21, 0.17, 0.503), (0.24, 0.073, 0.026))
        for i in range(2):
            x = -s * (0.65 + i * 0.15)
            f.spindle(part, "67b4bf", (x, 0.01, 0.481), (x, 0.22, 0.481), 0.05, 0.047)
            f.spindle(part, WHITE, (x, 0.22, 0.481), (x, 0.257, 0.481), 0.030, 0.028)
        chair = Frame((-6.00, DECK, s * 5.92), -pi / 2 - s * 0.5)
        chair.block(part, BLUE, (0, 0.43, 0), (0.49, 0.074, 0.43))
        chair.block(part, "164876", (0, 0.68, -0.19), (0.503, 0.52, 0.068), -0.14)
        for i in [-1, 1]:
            for j in [-1, 1]:
                chair.beam(part, STEEL, (i * 0.208, 0, j * 0.246),
                           (i * 0.2, 0.43, j * 0.19), 0.037)
        person(chair, part, "237578", 0.94, True)
    trolley(Frame((-5.84, DECK, 1.45), -pi / 2), "Courtside / Shuttle cart")
    f = Frame((5.96, DECK, -0.32), pi / 2 + 0.12)
    part = "Court staff / Broadcast camera"
    for a in [0, tau / 3, 2 * tau / 3]:
        x, z = 0.49 * cos(a), 0.49 * sin(a)
        f.beam(part, STEEL, (x, 0.00, z), (0.12 * x, 1.19, 0.12 * z), 0.048)
        f.beam(part, INK, (0.74 * x, 0.35, 0.74 * z), (0.12 * x, 1.19, 0.12 * z), 0.064)
    f.block(part, "15273a", (0, 1.27, 0), (0.342, 0.27, 0.48))
    f.block(part, "203752", (0, 1.46, -0.16), (0.29, 0.15, 0.141))
    f.spindle(part, INK, (0, 1.30, 0.21), (0, 1.30, 0.44), 0.088, 0.146)
    f.spindle(part, "45869d", (0, 1.30, 0.45), (0, 1.30, 0.46), 0.11, 0.11)
    f.block(part, "amber", (0.18, 1.36, 0.14), (0.025, 0.03, 0.04))


def materials():
    mats = []
    for key in ["Court fittings", "Illuminated signage and stands"]:
        mat = bpy.data.materials.new(key)
        if bpy.app.version < (5, 0, 0):
            mat.use_nodes = True
        nodes = mat.node_tree.nodes
        pbr = nodes.get("Principled BSDF")
        paint = nodes.new("ShaderNodeVertexColor")
        paint.layer_name = "Pigment"
        paint.location = (-460, 320)
        if key == "Court fittings":
            pbr.inputs["Roughness"].default_value = 0.84
            pbr.inputs["Specular IOR Level"].default_value = 0.18
            mat.node_tree.links.new(paint.outputs["Color"], pbr.inputs["Base Color"])
            pbr.inputs["Emission Color"].default_value = (0.006, 0.012, 0.022, 1)
            pbr.inputs["Emission Strength"].default_value = 1.0
        else:
            nodes.remove(pbr)
            output = nodes.get("Material Output")
            mat.node_tree.links.new(paint.outputs["Color"], output.inputs["Surface"])
        mats.append(mat)
    return mats


def make_object(label, faces, mats, destination):
    indices = {}
    vertices = []
    elements = []
    pigment = []
    slots = []
    seen = set()
    for slot, color, coords in faces:
        indices_for_face = []
        for v in coords:
            pos = (v.x, -v.z, v.y)
            if pos not in indices:
                indices[pos] = len(vertices)
                vertices.append(pos)
            indices_for_face.append(indices[pos])
        # Two adjacent beams can meet on exactly the same cap.
        key = tuple(sorted(indices_for_face))
        if key in seen:
            continue
        seen.add(key)
        elements.append(indices_for_face)
        slots.append(slot)
        pigment.extend((*color, 1.0) * len(coords))

    mesh = bpy.data.meshes.new(label)
    mesh.from_pydata(vertices, [], elements)
    for mat in mats:
        mesh.materials.append(mat)
    mesh.polygons.foreach_set("material_index", slots)
    layer = mesh.color_attributes.new(name="Pigment", type="BYTE_COLOR", domain="CORNER")
    layer.data.foreach_set("color", pigment)
    mesh.update()
    if mesh.validate(verbose=True):
        raise RuntimeError(f"Invalid geometry in {label}")
    obj = bpy.data.objects.new(label, mesh)
    destination.objects.link(obj)
    return obj


def preview(scene):
    scene.unit_settings.system = 'METRIC'
    scene.render.resolution_x, scene.render.resolution_y = 1280, 800
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Night")
    scene.world.color = (0.005, 0.012, 0.025)
    camera = bpy.data.cameras.new("End court")
    camera.sensor_fit = "VERTICAL"
    camera.angle = 59.9 * pi / 180
    node = bpy.data.objects.new("End court", camera)
    scene.collection.objects.link(node)
    node.location = (0, -13.45, 7.35)
    node.rotation_euler = (Vector((0, -1.98, 1.57)) - node.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = node
    sun = bpy.data.lights.new("Preview key", type="SUN")
    sun.energy = 3.5
    key = bpy.data.objects.new("Preview key", sun)
    scene.collection.objects.link(key)
    key.location = (-4, -7, 8)
    key.rotation_euler = Vector((0.198, 0.425, -0.883)).to_track_quat("-Z", "Y").to_euler()
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.shading.color_type = "VERTEX"
                area.spaces.active.region_3d.view_distance = 26
                area.spaces.active.region_3d.view_location = (0, 3, 2)


def generate():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.preferences.filepaths.file_preview_type = 'NONE'
    PARTS.clear()
    RNG.seed(27)
    scene = bpy.context.scene
    mats = materials()
    perimeter()
    podium()
    equipment()
    entrance()
    stands()

    collections = {}
    for label, faces in PARTS.items():
        # Leave the complete 9.2 × 16.4 m court mat to Godot. Each face must
        # fit entirely outside at least one of the mat's four edges.
        for _, _, vertices in faces:
            if not any(all(s * v[axis] >= limit for v in vertices)
                       for axis, limit in ((0, 4.6), (2, 8.2)) for s in (-1, 1)):
                raise RuntimeError(f"{label} extends onto the play mat")
        group, piece = label.split(" / ")
        if group not in collections:
            collections[group] = bpy.data.collections.new(group)
            scene.collection.children.link(collections[group])
        make_object(piece, faces, mats, collections[group])
    preview(scene)
    BLEND.parent.mkdir(parents=True, exist_ok=True)
    GLB.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND), compress=True)

    # Keep independent sections in the authored file. Export a single static mesh.
    merged = make_object("Arena", (f for faces in PARTS.values() for f in faces), mats, scene.collection)
    bpy.ops.object.select_all(action="DESELECT")
    merged.select_set(True)
    bpy.context.view_layer.objects.active = merged
    bpy.ops.export_scene.gltf(
        filepath=str(GLB), export_format="GLB", use_selection=True, export_yup=True,
        export_animations=False, export_vertex_color="ACTIVE", export_texcoords=False,
        export_cameras=False, export_lights=False, export_tangents=False,
    )
    print(f"Exported {len(PARTS)} pieces, {len(merged.data.loop_triangles):,} triangles, "
          f"{GLB.stat().st_size:,} GLB bytes.")


if __name__ == "__main__":
    generate()
