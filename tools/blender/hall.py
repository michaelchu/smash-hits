"""Rebuild hall walls and officials with Blender --background --python tools/blender/hall.py."""
import sys
from pathlib import Path
from math import pi

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import arena as a


def export(name):
    scene = bpy.context.scene
    mats = a.materials()
    faces = (face for section in a.PARTS.values() for face in section)
    mesh = a.make_object(name, faces, mats, scene.collection)
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.export_scene.gltf(
        filepath=str(a.ROOT / "assets/models" / (name + ".glb")),
        export_format="GLB", use_selection=True, export_yup=True,
        export_animations=False, export_vertex_color="ACTIVE", export_texcoords=False,
    )
    a.PARTS.clear()


bpy.ops.wm.read_factory_settings(use_empty=True)
# Use the same baked lighting as the officials on all courtside props.
original_face = a.face

def painted_face(part, color, *vertices):
    original_face("Gallery / " + part, color, *vertices)

a.face = painted_face
a.podium()
a.equipment()
for side in (-1, 1):
    for i, shirt in enumerate(("214578", "284878", "d68b32")):
        x = side * (i - 0.5) * 0.67
        f = a.Frame((6.18, a.DECK, side * 4.1), pi / 2)
        a.person(f.offset(x, 0.09, 0.02), "Team", shirt, 0.88, i != 2)
# Fit the equipment inside the ribbon boards on the narrower tournament deck.
# Adjacent faces can share vertices.
points = {id(v): v for section in a.PARTS.values() for _, _, vs in section for v in vs}
for v in points.values():
    v.x += 1.06 if v.x < 0 else -1.06


HALF_ROOM = 19.0


def ribbon(accent):
    # Wrap the ribbon around both rear corners outside the playing mat.
    for side in (-1, 1):
        a.board(a.Frame((side * 6.05, 0, -8.94), side * pi / 2), 1.54, "badge")
    for index, design in enumerate(("word", "word", "badge", "word", "word")):
        a.board(a.Frame(((index - 2) * 2.42, 0, -9.71)), 2.42, design)
    # Alternate illuminated panels with navy panels behind the receiver.
    key = "Courtside / Ribbon boards"
    for i, (slot, tone, vertices) in enumerate(a.PARTS[key]):
        x = abs(sum(v.x for v in vertices) / len(vertices))
        if 1.3 < x < 3.5 and tone == a.tint("112742", 0.86):
            a.PARTS[key][i] = (slot, a.rgb(accent), vertices)


# Close the room beyond the practice lanes.
for side in (-1, 1):
    edge = a.Frame((side * (HALF_ROOM + 0.1), 0, 0))
    edge.block("Side wall", "030714", (0, 4, 0), (0.2, 8.04, 34))

export("courtside")


# The end walls use flat vertex colours for illuminated graphics.
a.face = original_face
art = "Backdrop"


def end_wall(name, accent, panel, depth, door_bays, double):
    for end in (-1, 1):
        wall = a.Frame((0, 0, end * depth), 0 if end < 0 else pi)
        wall.block(art, "050b15", (0, 2.55, 0), (38, 5.15, 0.16))
        for bay in range(-4, 5):
            x = bay * 4
            wall.block(art, "0b1726", (x, 1.65, 0.10), (3.95, 3.3, 0.08))
            wall.block(art, "1c2b3c", (x, 0.21, 0.17), (4, 0.42, 0.06))
            wall.block(art, "27384a", (x + 2, 2.5, 0.14), (0.14, 5, 0.24))
            wall.block(art, "afcfe4", (x, 3.43, 0.11), (3.4, 0.04, 0.07))
            if bay == 0:
                continue
            if abs(bay) in door_bays:
                # Recessed doors with vision panels, push bars and exit lights.
                width = 2.18 if double else 1.18
                wall.block(art, "02060d", (x, 1.22, 0.22), (width, 2.44, 0.12))
                for side in ((-1, 1) if double else (0,)):
                    door = wall.offset(x + side * 0.5, 0, 0.3)
                    door.block(art, "142438", (0, 1.17, 0), (0.98, 2.34, 0.08))
                    door.block(art, "030a12", (0, 1.72, 0.06), (0.43, 0.76, 0.04))
                    door.block(art, "23556a", (0, 1.72, 0.09), (0.34, 0.67, 0.03))
                    door.block(art, "91a6ad", (0, 1.02, 0.09), (0.78, 0.05, 0.08))
                wall.block(art, "038457", (x, 2.65, 0.23), (0.83, 0.28, 0.13))
            else:
                for i in range(7):
                    wall.block(art, "030a13", (x, 1.5 + i * 0.11, 0.18), (2.6, 0.06, 0.08))
        wall.block(art, accent, (0, 3.14, 0.25), (38, 0.06, 0.06))
        wall.block(art, panel, (0, 1.98, 0.29), (4.8, 2.44, 0.16))
        for side in (-1, 1):
            for i in range(3):
                wall.block(art, accent, (side * (2.4+i*0.14), 1.98, 0.39),
                           (0.05, 2.44-i*0.28, 0.05))
        a.emblem(wall, art, 0, 2.77, 0.39, 0.61, a.WHITE, a.GOLD)
    ribbon(accent)
    export(name)


end_wall("harbor", "0978ce", "02316d", 11.3, (2,), double=True)
end_wall("summit", "c70a1c", "820716", 11.3, (1, 3), double=False)
