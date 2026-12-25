"""Build the four original Smash Hits players, or export an edited athlete file.

Run from Blender in background mode. See docs/athletes.md for the commands.
Geometry is authored in Godot space (metres, +Y up, -Z forward). Bone heads,
tails and mesh coordinates cross into Blender space together at the boundary.
"""

from collections import defaultdict
from functools import lru_cache
import json
from math import cos, pi, radians, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/blender/athletes.blend"
OUTPUT = ROOT / "assets/models"
TO_BLENDER = Matrix.Rotation(pi / 2, 3, "X")
UP = Vector((0, 1, 0))
INK, WHITE, HAIR = "172845", "eef6ff", "282036"
TEAMS = {
    "Mint": ("77ffcb", "b96143"),
    "Gold": ("ffbd60", "ea9761"),
    "Azure": ("37adff", "ffb987"),
    "Coral": ("ff614d", "88432d"),
}
PARTNERS = {"Azure": "Mint", "Coral": "Gold"}
SIDES = [(-1, ".L"), (1, ".R")]
GRIP = 0.515


@lru_cache(None)
def linear(code):
    def component(i):
        c = int(code[i:i + 2], 16) / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return tuple(component(i) for i in (0, 2, 4)) + (1.0,)


def skeleton():
    """Parent, head, tail and local artwork axes in the common A-pose."""
    bones = {}
    hips = Vector((0, 0.992, 0))

    def bone(name, parent, start, offset, axes=Matrix.Identity(3)):
        end = start + axes @ Vector(offset)
        bones[name] = parent, start, end, axes
        return end

    bone("Hips", None, hips, (0, 0.11, 0))
    neck = bone("Torso", "Hips", hips, (0, 0.615, -0.007))
    bone("Head", "Torso", neck, (0, 0.296, 0))
    for side, suffix in SIDES:
        arm = Matrix.Rotation(radians(side * 31), 3, "Z")
        shaft = Matrix.Rotation(radians(-side * 65), 3, "Z")
        shoulder = hips + Vector((side * 0.226, 0.474, 0))
        elbow = bone("UpperArm" + suffix, "Torso", shoulder, (0, -0.32, 0), arm)
        hand = bone("Forearm" + suffix, "UpperArm" + suffix, elbow, (0, -0.30, 0), arm)
        bone("Grip" + suffix, "Forearm" + suffix, hand, (0, 0.14, 0), shaft)
        # The shaft and palm can rotate independently during grip changes.
        bone("Palm" + suffix, "Grip" + suffix, hand, (0, 0.08, 0), shaft)
        thumb = hand + shaft @ Vector((-side * 0.044, 0.008, -0.029))
        bone("Thumb" + suffix, "Palm" + suffix, thumb, (0, 0.054, 0), shaft)
        thigh = hips + Vector((side * 0.109, 0, 0))
        knee = bone("Thigh" + suffix, "Hips", thigh, (0, -0.45, 0))
        ankle = bone("Calf" + suffix, "Thigh" + suffix, knee, (0, -0.45, 0))
        bone("Shoe" + suffix, "Calf" + suffix, ankle, (0, -0.04, -0.18))
    return bones


class Skin:
    """One skinned, vertex-painted draw surface. Welding keeps rings editable."""

    def __init__(self, team):
        self.team = team
        self.colour, self.skin = TEAMS[team]
        self.club = PARTNERS.get(team, team)
        self.partner = team in PARTNERS
        self.trim = TEAMS[self.club][0]
        self.cuff = "ffcf66" if self.partner else INK
        self.bones = skeleton()
        self.verts, self.faces, self.pigment = [], [], []
        self.weights = defaultdict(list)
        self.indices = {}

    def point(self, bone, point, blend=None):
        _, origin, _, axes = self.bones[bone]
        pos = TO_BLENDER @ (origin + axes @ Vector(point))
        key = (tuple(round(c, 6) for c in pos), bone, blend)
        if key not in self.indices:
            index = len(self.verts)
            self.indices[key] = index
            self.verts.append(tuple(pos))
            amount = blend[1] if blend else 0.0
            self.weights[(bone, 1.0 - amount)].append(index)
            if blend:
                self.weights[blend].append(index)
        return self.indices[key]

    def face(self, colour, *points):
        loop = list(dict.fromkeys(points))
        if len(loop) >= 3:
            self.faces.append(loop)
            self.pigment.extend(linear(colour) * len(loop))

    def profile(self, bone, rings, origin=(0, 0, 0), sides=12, frame=None):
        """Rows give height, X/Z radii, colour below and optional other bone weight."""
        circle = [(cos(i * tau / sides), sin(i * tau / sides)) for i in range(sides)]
        offset = Vector(origin)
        previous = None
        for y, rx, rz, colour, *blend in rings:
            current = []
            for x, z in circle:
                p = Vector((rx * x, y, rz * z))
                current.append(self.point(bone, offset + (frame @ p if frame else p),
                                          blend[0] if blend else None))
            if previous is None:
                self.face(colour, *current)
            else:
                for i in range(sides):
                    self.face(colour, previous[i-1], current[i-1], current[i], previous[i])
            previous = current
        self.face(colour, *reversed(current))

    def oval(self, bone, center, radii, colour, sides=10, frame=None):
        x, y, z = radii
        rings = [(sin(t) * y, cos(t) * x, cos(t) * z, colour)
                 for t in (i * pi / 6 for i in range(-3, 4))]
        self.profile(bone, rings, center, sides, frame)

    def rod(self, bone, lower, upper, radius, colour, sides=6):
        span = Vector(upper) - Vector(lower)
        frame = UP.rotation_difference(span).to_matrix()
        self.profile(bone, [(0, radius, radius, colour), (span.length, radius, radius, colour)],
                     lower, sides, frame)

    def jersey(self):
        colour, skin = self.colour, self.skin
        self.oval("Hips", (0, 0.012, 0), (0.218, 0.149, 0.16), INK, 14)
        self.profile("Torso", [
            (0.047, 0.217, 0.168, colour, ("Hips", 0.92)),
            (0.073, 0.217, 0.168, INK, ("Hips", 0.8)),
            (0.11, 0.197, 0.15, colour, ("Hips", 0.54)),
            (0.25, 0.18, 0.14, colour, ("Hips", 0.09)),
            (0.434, 0.246, 0.16, colour),
            (0.526, 0.241, 0.14, self.trim),
            (0.575, 0.116, 0.099, INK),
            (0.59, 0.09, 0.09, WHITE),
            (0.68, 0.086, 0.09, skin, ("Head", 0.38)),
        ])
        for side, _ in SIDES:
            for bottom, width, rise, thickness, paint in [
                    (0.322, 0.179, 0.121, 0.064, INK),
                    (0.277, 0.16, 0.115, 0.026, self.cuff if self.partner else WHITE)]:
                for i in range(4):
                    t = i / 3
                    z = 0.169 - 0.044 * t * t
                    x, y = side * width * t, bottom + rise * t
                    pair = [self.point("Torso", (x, y + dy, z)) for dy in (0, thickness)]
                    if i:
                        vertices = previous + pair[::-1]
                        self.face(paint, *(vertices if side < 0 else reversed(vertices)))
                    previous = pair
            self.rod("Torso", (-0.10, 0.39, -0.149), (-0.10 + side * 0.044, 0.423, -0.148),
                     0.012, INK)

    def head(self):
        def oval(pos, radii, colour, sides=10):
            self.oval("Head", pos, radii, colour, sides)

        oval((0, 0.123, -0.029), (0.145, 0.178, 0.144), self.skin, 16)
        hair = {"Azure": "8d3924", "Coral": "241827"}.get(self.team, HAIR)
        oval((0, 0.201, 0.011), (0.164, 0.142, 0.155), hair, 16)
        for side, _ in SIDES:
            oval((side * 0.14, 0.105, -0.029), (0.03, 0.048, 0.024), self.skin)
            oval((side * 0.057, 0.123, -0.163), (0.014, 0.023, 0.013), INK)
            oval((side * 0.057 + 0.003, 0.130, -0.175), (0.0045, 0.005, 0.002), WHITE, 6)
            self.rod("Head", (side * 0.036, 0.16, -0.169),
                     (side * 0.08, 0.17, -0.15), 0.009, HAIR)
            self.rod("Head", (side * 0.014, 0.051, -0.163),
                     (side * 0.038, 0.060, -0.157), 0.005, HAIR)
        oval((0, 0.092, -0.169), (0.02, 0.024, 0.017), self.skin)
        self.rod("Head", (-0.015, 0.051, -0.163), (0.015, 0.051, -0.163), 0.005, HAIR)
        self.profile("Head", [(0.18, 0.168, 0.174, self.trim),
                              (0.221, 0.169, 0.176, self.trim)], sides=16)
        if self.team == "Gold":
            oval((0, 0.292, 0.135), (0.091,) * 3, self.colour)
            oval((0, 0.313, 0.181), (0.117, 0.12, 0.115), HAIR)
        elif self.team == "Azure":
            # A tied side ponytail stays legible from behind the baseline.
            oval((-0.076, 0.315, 0.113), (0.079, 0.067, 0.067), self.cuff)
            oval((-0.138, 0.348, 0.169), (0.102, 0.083, 0.084), hair)
            self.oval("Head", (-0.204, 0.239, 0.19), (0.064, 0.149, 0.077), hair,
                      frame=Matrix.Rotation(-0.30, 3, "Z"))
            self.oval("Head", (0.064, 0.27, -0.096), (0.112, 0.063, 0.061), hair,
                      frame=Matrix.Rotation(-0.34, 3, "Z"))
        elif self.team == "Coral":
            self.profile("Head", [(0.224, 0.151, 0.147, hair), (0.26, 0.17, 0.159, hair),
                                  (0.338, 0.161, 0.157, hair), (0.37, 0.124, 0.112, hair)])
            for i in range(7):
                angle = i * tau / 7
                oval((0.099 * cos(angle), 0.347, 0.092 * sin(angle)),
                     (0.064, 0.054, 0.069), hair, 7)
        else:
            oval((0.025, 0.283, -0.088), (0.146, 0.082, 0.106), HAIR)
            oval((-0.065, 0.248, -0.103), (0.101, 0.086, 0.089), HAIR)

    def arm(self, side, suffix):
        upper, lower, hand = "UpperArm" + suffix, "Forearm" + suffix, "Palm" + suffix
        # Continue the sleeve through the shoulder cap so the trim has one surface.
        self.profile(upper, [
            (-0.198, 0.091, 0.089, self.cuff), (-0.168, 0.091, 0.089, self.cuff),
            (-0.025, 0.10, 0.101, self.colour), (0, 0.10, 0.101, self.trim if self.partner else WHITE),
            (0.0455, 0.087, 0.087, self.colour), (0.079, 0.05, 0.05, self.colour),
            (0.091, 0.014, 0.014, self.colour)])
        self.profile(lower, [
            (-0.26, 0.052, 0.052, WHITE), (-0.20, 0.057, 0.057, WHITE),
            (-0.06, 0.066, 0.067, self.skin),
            (0.0, 0.076, 0.079, self.skin, (upper, 0.5)),
            (0.06, 0.070, 0.071, self.skin, (upper, 0.94)),
            (0.14, 0.081, 0.082, self.skin, (upper, 0.999)),
        ])
        self.oval(hand, (side * 0.009, -0.005, 0.007), (0.056, 0.062, 0.055), self.skin)
        for height in (-0.038, -0.012, 0.014, 0.048):
            self.oval(hand, (side * 0.011, height, -0.032), (0.043, 0.017, 0.023), self.skin, 7)
        self.oval("Thumb" + suffix, (0, 0.023, 0), (0.022, 0.038, 0.022), self.skin)

    def leg(self, side, suffix):
        thigh, calf, shoe = "Thigh" + suffix, "Calf" + suffix, "Shoe" + suffix
        self.profile(thigh, [
            (-0.215, 0.117, 0.128, self.colour), (-0.195, 0.118, 0.13, self.colour),
            (-0.09, 0.118, 0.136, INK), (0.0, 0.117, 0.138, INK, ("Hips", 0.36))])
        self.profile(calf, [
            (-0.46, 0.049, 0.049, WHITE), (-0.27, 0.061, 0.061, WHITE),
            (-0.25, 0.064, 0.064, INK), (-0.11, 0.079, 0.083, self.skin),
            (-0.056, 0.079, 0.082, self.skin),
            (0.0, 0.091, 0.094, self.skin, (thigh, 0.5)),
            (0.063, 0.085, 0.087, self.skin, (thigh, 0.92)),
            (0.262, 0.109, 0.113, self.skin, (thigh, 0.999)),
        ])
        self.profile(shoe, [(-0.092, 0.079, 0.15, INK), (-0.062, 0.086, 0.161, INK),
                            (-0.034, 0.086, 0.161, WHITE), (0.022, 0.074, 0.131, WHITE)],
                     (0, 0, -0.063))
        self.oval(shoe, (0, 0.001, -0.01), (0.079, 0.073, 0.1), WHITE)
        self.rod(shoe, (side * 0.079, -0.03, -0.09), (side * 0.068, 0.01, 0.03),
                 0.018, self.colour)
        for i in range(3):
            z = -0.16 + i * 0.022
            self.rod(shoe, (-0.038, 0.024, z), (0.038, 0.024, z), 0.006, INK, 4)

    def handle(self, grip):
        self.rod(grip, (0, -0.098, 0), (0, 0.096, 0), 0.026, INK)

    def racket(self):
        grip = "Grip.L" if self.club == "Gold" else "Grip.R"
        self.handle(grip)
        self.rod(grip, (0, 0.096, 0), (0, 0.397, 0), 0.012, WHITE)
        w, h = 0.119, 0.154
        # Sweep a circular section around the oval so the frame is seamless up close.
        rim = []
        for step in range(32):
            t = tau * step / 32
            center = Vector((w * cos(t), GRIP + h * sin(t), 0))
            normal = Vector((h * cos(t), w * sin(t), 0)).normalized()
            section = []
            for point in range(8):
                a = tau * point / 8
                offset = normal * cos(a) + Vector((0, 0, sin(a)))
                section.append(self.point(grip, center + 0.016 * offset))
            rim.append(section)
        for i, ring in enumerate(rim):
            for j in range(len(ring)):
                self.face(self.colour, rim[i-1][j-1], ring[j-1], ring[j], rim[i-1][j])
        for i in range(-3, 4):
            t = 0.25 * i
            extent = (1.0 - t * t) ** 0.5
            self.rod(grip, (t * w, GRIP - h * extent, 0), (t * w, GRIP + h * extent, 0),
                     0.003, WHITE, 3)
            self.rod(grip, (-w * extent, GRIP + t * h, 0), (w * extent, GRIP + t * h, 0),
                     0.003, WHITE, 3)

    def build(self, collection, material):
        self.jersey()
        self.head()
        for side, suffix in SIDES:
            self.arm(side, suffix)
            self.leg(side, suffix)
        self.racket()
        data = bpy.data.armatures.new(self.team + " skeleton")
        rig = bpy.data.objects.new(self.team, data)
        collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        rig.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (parent, head, tail, _) in self.bones.items():
            bone = data.edit_bones.new(name)
            bone.head, bone.tail = TO_BLENDER @ head, TO_BLENDER @ tail
            if parent:
                bone.parent = data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        rig.select_set(False)
        data.display_type = "STICK"

        mesh = bpy.data.meshes.new(self.team + " match kit")
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.materials.append(material)
        paint = mesh.color_attributes.new(name="Team colours", type="BYTE_COLOR", domain="CORNER")
        paint.data.foreach_set("color", self.pigment)
        mesh.update()
        if mesh.validate(verbose=True):
            raise RuntimeError("Invalid geometry for " + self.team)
        obj = bpy.data.objects.new(self.team + " player", mesh)
        collection.objects.link(obj)
        obj.parent = rig
        for bone in self.bones:
            obj.vertex_groups.new(name=bone)
        for (name, strength), indices in self.weights.items():
            obj.vertex_groups[name].add(indices, strength, "REPLACE")
        obj.modifiers.new("Player skin", type="ARMATURE").object = rig
        print(f"{self.team}: {len(mesh.loop_triangles)} triangles, {len(self.bones)} bones")
        return rig


def export(teams=None):
    # Gold has a dedicated authoring file and export pass.
    if teams is None:
        teams = [name for name in TEAMS if name != "Gold"]
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for team in teams:
        rig = bpy.data.objects[team]
        original = rig.location.copy()
        bpy.ops.object.select_all(action="DESELECT")
        for obj in (rig, *rig.children_recursive):
            obj.select_set(True)
        bpy.context.view_layer.objects.active = rig
        rig.location = (0, 0, 0)
        rig.data.pose_position = "REST"
        bpy.context.view_layer.update()
        bpy.ops.export_scene.gltf(
            filepath=str(OUTPUT / ("athlete_" + team.lower() + ".glb")),
            export_format="GLB", use_selection=True, export_yup=True,
            export_skins=True, export_rest_position_armature=True, export_animations=False,
            export_vertex_color="ACTIVE", export_texcoords=False, export_tangents=False,
            export_lights=False, export_cameras=False, export_morph=True,
        )
        rig.location = original
        rig.data.pose_position = "POSE"


def pose_sheet(scene, source):
    """Convert runtime deformations to ordinary, editable Blender pose keys."""
    frames = json.loads(Path(source).read_text())
    for key in frames["Mint"]:
        scene.timeline_markers.new(key["label"], frame=key["frame"])
    scene.frame_end = frames["Mint"][-1]["frame"]
    scene.render.fps = 30
    axis = TO_BLENDER.to_4x4()
    for team in TEAMS:
        rig = bpy.data.objects[team]
        previous = {}
        for key in frames[PARTNERS.get(team, team)]:
            target = {}
            for name, columns in key["bones"].items():
                transform = Matrix.Identity(4)
                for i, values in enumerate(columns):
                    transform.col[i].xyz = values
                target[name] = axis @ transform @ axis.inverted() @ rig.data.bones[name].matrix_local
            for bone in rig.pose.bones:
                rest = bone.bone.matrix_local
                value = target[bone.name]
                if bone.parent:
                    value = bone.parent.bone.matrix_local @ target[bone.parent.name].inverted() @ value
                bone.matrix_basis = rest.inverted() @ value
                if bone.name in previous:
                    bone.rotation_quaternion.make_compatible(previous[bone.name])
                previous[bone.name] = bone.rotation_quaternion.copy()
                for path in ("location", "rotation_quaternion"):
                    bone.keyframe_insert(path, frame=key["frame"], group=bone.name)
            scene.frame_set(key["frame"])
            for bone in rig.pose.bones:
                residual = max(abs(c) for row in (bone.matrix - target[bone.name]) for c in row)
                if residual > 1e-4:
                    raise ValueError(f"Pose mismatch: {team} {key['label']} {bone.name} {residual}")
        rig.animation_data.action.name = team + " · On court"
    scene.frame_set(1)


def studio(scene):
    """Open on an orthographic, vertex-coloured view of both pairs."""
    point = Vector((0, 0, 1.32))
    position = Vector((0, 8, 2.3))
    rotation = (point - position).to_track_quat("-Z", "Y")
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.shading.color_type = "VERTEX"
                space.region_3d.view_location = point
                space.region_3d.view_rotation = rotation
                space.region_3d.view_perspective = "ORTHO"
                space.region_3d.view_distance = 6.0
    scene.world = bpy.data.worlds.new("Studio blue")
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.025, 0.06, 1)
    bpy.ops.mesh.primitive_plane_add(size=100, location=(0, 0, -0.01))
    floor = bpy.context.object
    floor.name = "Studio floor"
    mat = bpy.data.materials.new("Mat")
    surface = mat.node_tree.nodes["Principled BSDF"]
    surface.inputs["Base Color"].default_value = (0.023, 0.074, 0.14, 1)
    surface.inputs["Roughness"].default_value = 0.92
    floor.data.materials.append(mat)
    floor.hide_select = True
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 2400, 1000
    scene.render.resolution_percentage = 100
    camera = bpy.data.cameras.new("Studio")
    camera.type = "ORTHO"
    camera.ortho_scale = 9.6
    obj = bpy.data.objects.new("Studio", camera)
    scene.collection.objects.link(obj)
    obj.location = position
    obj.rotation_euler = rotation.to_euler()
    scene.camera = obj
    for name, pos, power in [("Key", (3, 4, 5), 480), ("Rim", (-2, -3, 4), 350),
                             ("Fill", (-3, 4, 3), 230)]:
        light = bpy.data.lights.new(name, "AREA")
        light.energy, light.size = power, 3.5
        obj = bpy.data.objects.new(name, light)
        scene.collection.objects.link(obj)
        obj.location = pos
        obj.rotation_euler = (point - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = bpy.data.objects["Mint"]


def generate():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    material = bpy.data.materials.new("Club colours")
    if material.node_tree is None:
        material.use_nodes = True
    material.use_backface_culling = False
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = 0.88
    colour = material.node_tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "Team colours"
    colour.location = (-400, 260)
    material.node_tree.links.new(colour.outputs["Color"], shader.inputs["Base Color"])
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from gold import Athlete

    for team in TEAMS:
        collection = bpy.data.collections.new(team + " player")
        scene.collection.children.link(collection)
        rig = Athlete(team).build(collection, material)
        rig.location.x = {"Mint": 1.06, "Gold": -1.06, "Azure": 3.18, "Coral": -3.18}[team]
    export()
    if "--poses" in sys.argv:
        pose_sheet(scene, sys.argv[sys.argv.index("--poses") + 1])
    studio(scene)
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    if "--export-only" in sys.argv:
        export()
    else:
        generate()
