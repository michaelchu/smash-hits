# Court 01

Six banked rows of spectators surround the court, with the players' entrance at the far end. A dark backdrop behind the highest part of the shuttle's arc keeps a white clear readable. The umpire sits on the left beside a shuttle cart. Team benches and the broadcast camera sit on the right. The near seating curves around both corners below the game camera. A gap in the ribbon boards on each side gives the officials access to the floor.

## Runtime

Place [arena.glb](../assets/models/arena.glb) at the court origin with identity rotation and unit scale. The GLB uses metres with +Y up and +Z toward the human. Floor fixtures rest on the arena deck at Y = −0.02. The model reserves a 9.2 × 16.4 m rectangle for the mat. Godot owns the deck, mat, lines, posts, net, lighting and all gameplay collisions.

The export has one static mesh, two material surfaces and 119,490 triangles in 8.98 MB. Courtside fittings respond to the scene light. The stands and signs use baked vertex colours and an unlit material so a single directional light cannot put an entire seating bank in darkness. Keep vertex colours enabled on import. The audience poses are static. The distant spectators in the new replay views use simpler bodies, seats and limbs. There are no image files, embedded lights, cameras, scripts or external asset dependencies in the export.

## Editing and rebuilding

Open [arena.blend](../art/blender/arena.blend) in Blender to inspect the 25 editable objects grouped by seating row, architectural section and equipment. The preview sun and end-court camera live only in this file. All meshes, the feather-and-cork emblem and the wordmark polygons were authored for Smash Hits in [arena.py](../tools/blender/arena.py). There are no third-party models or fonts.

Run the generator from the repository root with Blender 5.3.1. This replaces both the blend file and the GLB. Save manual edits separately or transfer them into the generator before rebuilding.

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python tools/blender/arena.py
```

The generator uses seed 27 for the crowd. It fills the seats visible in the original end-court view first, then builds the additional crowd for replays. This preserves the original spectators' positions, poses and colours. The generator converts Godot (X, Y, Z) to Blender (X, −Z, Y), checks every face against the mat boundary and verifies mesh validity. It saves the separate parts first and then merges them for export. Two clean Blender runs produced the same GLB bytes on the development Mac.

## Sightline check

Review a clear at (±2.59, 6.35, −4.5) and the athlete's stance at (±3.4, 0, 7.3). In an isolated Godot 4.8 preview at 1280 × 800, these cameras kept both positions inside the frame. Pixel rows count from the top. The overhead view uses −X as its up direction.

| Camera position | Look target | Projection | Clear rows | Foot origin rows |
| --- | --- | ---: | ---: | ---: |
| (0, 7.35, 13.45) | (0, 1.57, 1.98) | 59.9° vertical | 97 | 699 |
| (11.6, 4.8, 0) | (0, 2, 0) | 62° vertical | 113–160 | 449–601 |
| (0, 13, 0) | (0, 0, 0) | Orthographic, 10.6 m | 205–595 | 143–657 |

Leave additional room around those rows for the shuttle skirt, shoes and movement. Recheck the corners whenever the camera or HUD changes. The near stand starts at Z = 12.02 m and its back wall sits at Z = 16.76 m. Keep the end-court camera above the seated crowd and in front of the gallery.
