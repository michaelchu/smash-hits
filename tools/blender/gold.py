"""Shared detailed athlete mesh and dedicated Gold authoring pass."""

import sys
import importlib
from pathlib import Path
from math import sin, cos, pi, tau
import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
base = importlib.import_module("athletes")
INK, WHITE, HAIR, SIDES = base.INK, base.WHITE, base.HAIR, base.SIDES

DARK = "180f21"


class Athlete(base.Skin):
    def __init__(self, team):
        super().__init__(team)
        self.closure = {"Palm.L": {}, "Palm.R": {}}

    def build(self, collection, material):
        rig = super().build(collection, material)
        body = rig.children[0]
        for face in body.data.polygons:
            face.use_smooth = True
        body.shape_key_add(name="Basis")
        for hand, changes in self.closure.items():
            key = body.shape_key_add(name="Squeeze" + hand[-1], from_mix=False)
            for index, offset in changes.items():
                key.data[index].co += offset
        return rig

    def point(self, bone, point, blend=None):
        if bone == "Head":
            point = Vector(point) + Vector((0, 0.068, 0))
        if self.team in ("Mint", "Coral"):
            # Broader shoulders, fuller jaw and slightly heavier upper arms.
            point = Vector(point)
            if bone == "Torso":
                point.x *= 1.08
            elif bone == "Head" and point.y < 0.12:
                point.x *= 1 + 0.10 * max(0, 1 - abs(point.y - 0.06) / 0.06)
            elif bone.startswith("UpperArm"):
                point.x *= 1.09
                point.z *= 1.09
        return super().point(bone, point, blend)

    def loft(self, bone, rows, sides=32):
        """Contour rings with a fore/aft offset and optional curved piping."""
        prev = None
        for y, x, z, depth, color, bend in rows:
            ring = []
            for i in range(sides):
                t = tau * i / sides
                h = y + bend * cos(t)
                weight = (
                    ("Hips", max(0, (0.28 - h) / 0.26))
                    if bone == "Torso" and h < 0.28
                    else None
                )
                ring.append(
                    self.point(bone, (x * cos(t), h, depth + z * sin(t)), weight)
                )
            if prev is None:
                self.face(color, *ring)
            else:
                for i in range(sides):
                    self.face(color, prev[i - 1], ring[i - 1], ring[i], prev[i])
            prev = ring
        self.face(color, *reversed(prev))

    def jersey(self):
        g = self.colour
        self.oval("Hips", (0, 0, 0.012), (0.225, 0.146, 0.156), INK, 32)
        self.loft(
            "Torso",
            [
                (0.036, 0.236, 0.179, 0.006, g, 0),
                (0.052, 0.237, 0.179, 0.006, INK, 0),
                (0.08, 0.23, 0.171, 0.006, g, 0),
                (0.14, 0.195, 0.14, 0, g, 0),
                (0.21, 0.177, 0.128, 0, g, 0),
                (0.26, 0.18, 0.13, 0, g, 0),
                (0.314, 0.196, 0.144, -0.01, g, 0.038),
                (0.37, 0.214, 0.16, -0.018, g, 0.05),
                (0.399, 0.222, 0.164, -0.018, WHITE, 0.048),
                (0.421, 0.227, 0.16, -0.016, INK, 0.044),
                (0.46, 0.235, 0.144, -0.012, g, 0.03),
                (0.49, 0.249, 0.132, -0.004, g, 0.012),
                (0.536, 0.226, 0.119, 0, g, 0),
                (0.566, 0.157, 0.105, 0, g, 0),
                (0.575, 0.13, 0.10, 0, WHITE, 0),
                (0.586, 0.098, 0.087, 0, INK, 0),
                (0.59, 0.078, 0.073, 0, INK, 0),
                (0.65, 0.072, 0.07, 0, self.skin, 0),
                (0.736, 0.077, 0.074, 0, self.skin, 0),
            ],
        )
        self.oval("Torso", (0, 0.556, 0), (0.096, 0.04, 0.091), INK, 24)

    def head(self):
        skin = self.skin

        def oval(p, r, c, angle=0):
            self.oval("Head", p, r, c, 20, Matrix.Rotation(angle, 3, "Y"))

        self.loft(
            "Head",
            [
                (-0.048, 0.037, 0.043, -0.095, skin, 0),
                (-0.039, 0.068, 0.077, -0.074, skin, 0),
                (-0.012, 0.1, 0.104, -0.055, skin, 0),
                (0.037, 0.136, 0.132, -0.036, skin, 0),
                (0.085, 0.157, 0.148, -0.027, skin, 0),
                (0.122, 0.162, 0.153, -0.023, skin, 0),
                (0.165, 0.164, 0.16, -0.02, skin, 0),
                (0.21, 0.158, 0.159, -0.015, skin, 0),
                (0.263, 0.137, 0.139, -0.01, skin, 0),
                (0.306, 0.08, 0.091, 0, skin, 0),
            ],
        )
        hair = {"Azure": "8d3924", "Coral": "241827"}.get(self.team, HAIR)
        oval((0, 0.184, 0.046), (0.189, 0.185, 0.186), hair)
        if self.team == "Azure":
            oval((-0.084, 0.336, 0.137), (0.083, 0.068, 0.074), self.cuff)
            oval((-0.15, 0.36, 0.191), (0.101, 0.094, 0.10), hair)
            self.oval("Head", (-0.215, 0.24, 0.205), (0.069, 0.161, 0.082),
                      hair, 20, Matrix.Rotation(-0.30, 3, "Z"))
        elif self.team == "Coral":
            oval((0, 0.323, 0.016), (0.18, 0.098, 0.174), hair)
            for j in range(9):
                a = j * tau / 9
                oval((0.119 * cos(a), 0.356, 0.113 * sin(a)),
                     (0.068, 0.066, 0.075), hair)
        elif self.team == "Mint":
            oval((0.035, 0.304, -0.071), (0.149, 0.084, 0.11), hair, 0.26)
            oval((-0.081, 0.276, -0.092), (0.106, 0.082, 0.085), hair)
        else:
            oval((0, 0.331, 0.141), (0.108, 0.074, 0.102), self.colour)
            for j in range(7):
                a = j * tau / 7
                oval(
                    (0.054 * cos(a), 0.406 + 0.041 * sin(a), 0.17),
                    (0.083, 0.091, 0.124),
                    HAIR,
                )
        self.profile(
            "Head",
            [
                (0.196, 0.19, 0.202, self.trim),
                (0.202, 0.193, 0.205, self.trim),
                (0.245, 0.192, 0.204, self.trim),
                (0.251, 0.19, 0.203, self.trim),
            ],
            (0, 0, 0.006),
            40,
            Matrix.Rotation(-0.115, 3, "X"),
        )
        for s, _ in SIDES:
            oval((s * 0.063, 0.257, -0.072), (0.119, 0.094, 0.114), hair, s * 0.31)
            oval((s * 0.149, 0.16, -0.052), (0.03, 0.084, 0.05), hair, s * 0.56)
            oval((s * 0.161, 0.071, -0.018), (0.032, 0.05, 0.024), skin)
            if self.team in ("Gold", "Azure"):
                oval((s * 0.164, 0.043, -0.04), (0.009, 0.009, 0.009), WHITE)
            # Layer eyelid, sclera, iris, pupil and catchlight on the cheek tangent.
            a = -s * 0.39
            oval((s * 0.069, 0.102, -0.161), (0.049, 0.039, 0.012), DARK, a)
            oval((s * 0.068, 0.098, -0.163), (0.046, 0.035, 0.012), WHITE, a)
            oval((s * 0.059, 0.1, -0.173), (0.025, 0.033, 0.009), "673325", a)
            oval((s * 0.058, 0.102, -0.178), (0.019, 0.027, 0.008), DARK, a)
            oval((s * 0.058 - 0.006, 0.116, -0.186), (0.006, 0.007, 0.003), WHITE)
            # Sweep one tapered arch along the brow ridge.
            for i in range(17):
                t = i / 16
                center = Vector(
                    (
                        s * (0.016 + 0.104 * t),
                        0.14 + 0.019 * t + 0.013 * sin(pi * t),
                        -0.182 + 0.048 * t * t,
                    )
                )
                r = (0.012 - 0.008 * t) * min(1, i * 0.68, (16 - i) * 0.58)
                ring = [
                    self.point(
                        "Head",
                        center
                        + Vector((0, r * cos(j * pi / 6), s * r * sin(j * pi / 6))),
                    )
                    for j in range(12)
                ]
                if i:
                    for j in range(12):
                        self.face(HAIR, prev[j - 1], prev[j], ring[j], ring[j - 1])
                prev = ring
        oval((0, 0.063, -0.171), (0.019, 0.021, 0.02), skin)
        oval((0, 0.016, -0.165), (0.035, 0.009, 0.005), "af4946")
        oval((0, 0.019, -0.167), (0.034, 0.003, 0.004), "642833")

    def arm(self, side, suffix):
        upper, lower, hand = "UpperArm" + suffix, "Forearm" + suffix, "Palm" + suffix
        g, k = self.colour, self.skin
        self.profile(
            upper,
            [
                (y, r, r, c)
                for y, r, c in [
                    (-0.156, 0.084, INK),
                    (-0.15, 0.088, INK),
                    (-0.13, 0.089, INK),
                    (-0.126, 0.09, WHITE),
                    (-0.06, 0.099, g),
                    (-0.012, 0.106, self.trim),
                    (0.024, 0.102, self.trim),
                    (0.051, 0.087, g),
                    (0.073, 0.062, g),
                    (0.085, 0.025, g),
                ]
            ],
            sides=24,
        )
        self.profile(
            lower,
            [
                (-0.275, 0.018, 0.018, k),
                (-0.26, 0.032, 0.033, k),
                (-0.242, 0.037, 0.038, k),
                (-0.238, 0.045, 0.045, self.cuff if self.partner else WHITE),
                (-0.185, 0.051, 0.051, WHITE),
                (-0.18, 0.047, 0.047, WHITE),
                (-0.15, 0.053, 0.053, k),
                (-0.086, 0.065, 0.066, k),
                (-0.04, 0.061, 0.062, k, (upper, 0.08)),
                (0, 0.068, 0.069, k, (upper, 0.5)),
                (0.042, 0.066, 0.068, k, (upper, 0.93)),
                (0.105, 0.075, 0.078, k, (upper, 1)),
                (0.22, 0.081, 0.08, k, (upper, 1)),
            ],
            sides=20,
        )
        self.oval(lower, (0, -0.258, 0), (0.032, 0.032, 0.032), k, 16)
        # One continuous closed hand. The broad outer surface is the
        # back of the hand, with a soft thumb pad on the inside only.
        previous = None
        for y, radius, shift in [
            (-0.056, 0.44, 0.000),
            (-0.052, 0.70, 0.002),
            (-0.040, 0.92, 0.004),
            (-0.018, 1.00, 0.006),
            (0.009, 1.00, 0.004),
            (0.032, 0.96, 0.000),
            (0.046, 0.80, -0.003),
            (0.052, 0.49, -0.003),
        ]:
            ring = []
            for j in range(16):
                angle = j * tau / 16
                x, z = cos(angle), sin(angle)
                pad = max(0, z * 0.8 - side * x * 0.6) ** 4
                pad *= max(0, 1 - ((y - 0.012) / 0.046) ** 2)
                width = radius * (0.046 + 0.007 * pad)
                depth = radius * (0.043 + 0.009 * pad)
                tight = Vector((x * width - side * shift, y, z * depth))
                loose = tight + Vector((x, 0, z)) * (0.003 * radius)
                index = self.point(hand, loose)
                self.closure[hand][index] = (
                    base.TO_BLENDER @ self.bones[hand][3] @ (tight - loose)
                )
                ring.append(index)
            if previous is None:
                self.face(k, *ring)
            else:
                for j in range(16):
                    self.face(k, previous[j - 1], ring[j - 1], ring[j], previous[j])
            previous = ring
        self.face(k, *reversed(previous))

    def handle(self, grip):
        self.profile(
            grip,
            [
                (-0.102, 0.024, 0.024, INK),
                (-0.095, 0.024, 0.024, self.colour),
                (-0.079, 0.020, 0.020, INK),
                (0.077, 0.020, 0.020, INK),
                (0.085, 0.021, 0.021, self.colour),
                (0.098, 0.020, 0.020, INK),
                (0.126, 0.012, 0.012, INK),
            ],
            sides=8,
        )

    def leg(self, side, suffix):
        thigh, calf, shoe = "Thigh" + suffix, "Calf" + suffix, "Shoe" + suffix
        self.profile(
            thigh,
            [
                (-0.188, 0.114, 0.124, self.colour),
                (-0.175, 0.116, 0.126, self.colour),
                (-0.168, 0.116, 0.127, WHITE),
                (-0.09, 0.121, 0.14, INK, ("Hips", 0.16)),
                (0, 0.115, 0.139, INK, ("Hips", 0.58)),
                (0.049, 0.092, 0.104, INK, ("Hips", 0.8)),
            ],
            sides=24,
        )
        self.profile(
            calf,
            [
                (-0.46, 0.05, 0.05, WHITE),
                (-0.34, 0.056, 0.056, WHITE),
                (-0.326, 0.058, 0.058, INK),
                (-0.318, 0.058, 0.058, WHITE),
                (-0.31, 0.054, 0.054, WHITE),
                (-0.24, 0.064, 0.07, self.skin),
                (-0.156, 0.079, 0.085, self.skin),
                (-0.105, 0.079, 0.082, self.skin),
                (-0.051, 0.073, 0.075, self.skin, (thigh, 0.05)),
                (0, 0.085, 0.091, self.skin, (thigh, 0.5)),
                (0.055, 0.084, 0.087, self.skin, (thigh, 0.94)),
                (0.13, 0.091, 0.099, self.skin, (thigh, 1)),
                (0.226, 0.105, 0.115, self.skin, (thigh, 1)),
                (0.31, 0.084, 0.092, self.skin, (thigh, 1)),
            ],
            sides=24,
        )
        self.loft(
            shoe,
            [
                (-0.092, 0.074, 0.149, -0.066, INK, 0),
                (-0.081, 0.084, 0.161, -0.066, INK, 0),
                (-0.062, 0.086, 0.163, -0.066, WHITE, 0),
                (-0.048, 0.085, 0.161, -0.066, WHITE, 0),
                (-0.041, 0.084, 0.158, -0.065, INK, 0),
                (-0.012, 0.082, 0.146, -0.061, WHITE, 0),
                (0.014, 0.076, 0.119, -0.04, WHITE, 0),
                (0.045, 0.07, 0.088, -0.008, WHITE, 0),
                (0.052, 0.067, 0.077, -0.005, INK, 0),
            ],
        )
        for s, _ in SIDES:
            self.rod(
                shoe,
                (s * 0.081, -0.038, -0.103),
                (s * 0.065, 0.024, 0.024),
                0.012,
                self.colour,
            )
        for i in range(4):
            self.rod(
                shoe,
                (-0.036, 0.019 + i * 0.009, -0.157 + i * 0.02),
                (0.036, 0.019 + i * 0.009, -0.157 + i * 0.02),
                0.005,
                INK,
            )


if __name__ == "__main__":
    if "--export-only" in sys.argv:
        base.export(["Gold"])
    else:
        scene = bpy.context.scene
        old = bpy.data.objects["Gold"]
        material = old.children[0].data.materials[0]
        action = old.animation_data.action
        pos = old.location.copy()
        for obj in [*old.children, old]:
            bpy.data.objects.remove(obj, do_unlink=True)
        rig = Athlete("Gold").build(scene.collection, material)
        rig.location = pos
        rig.animation_data_create().action = action
        scene.frame_set(1)
        bpy.ops.wm.save_as_mainfile(
            filepath=str(base.SOURCE.with_name("gold.blend")), compress=True
        )
        base.export(["Gold"])
