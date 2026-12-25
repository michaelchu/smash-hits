# Court 01

The original arena has six banked rows of spectators. The original player entrance and end stands are visible from the court. A dark backdrop behind the highest part of the shuttle's arc keeps a white clear readable. The umpire sits on the left beside a shuttle cart. Team benches and the broadcast camera sit on the right. The near seating curves around both corners below the game camera. A gap in the ribbon boards on each side gives the officials access to the floor.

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

The default end view uses camera C at (0, 9.716, 12.276) m, pitched down 37.921° with a 45.288° vertical field of view on landscape screens. The guest camera mirrors this position. At 16:9 the far baseline sits 27% down the picture and the near line sits at 99%.

The camera previews up to 0.7 seconds of rising flight and uses the projected near landing to start widening early. Two smoothing stages slow the return to the default framing. The current shuttle and near players set a minimum field of view. Each recorded frame stores its field of view so a replay seek preserves framing. Check a high clear at (0, 6.35, −4.5) and a rear recovery at (±3.4, 0, 7.3). The sideline, overhead and tracking cameras use their own projections.

## Additional venues

F6 cycles the local match view through Court 01, Harbor Open (blue) and Summit Masters (red). The choice lasts for the session, including restarts. Free rallies and drills use Smash Academy and restore the previous venue on return to competition.

[Hall](../src/presentation/hall.gd) builds the new rooms from Godot primitives and labels. The neighboring courts duplicate only the mat, painted lines and net. The service guide, training targets, simulation and replay camera stay on the center court.

Harbor Open and Summit Masters use blue and red wall panels and continuous ribbon boards across the far end at Z = −9.71 m. Harbor has widely spaced double doors, Summit has four single doors and the academy has two offset exits. The umpire, line judges and team benches remain courtside. Academy doors open onto clear floor space between benches. The benches stay empty during practice.

The original geometry and colours come from arena.py and hall.py. Rebuild courtside.glb, harbor.glb and summit.glb with `blender --background --factory-startup --python-exit-code 1 --python tools/blender/hall.py` (tested with Blender 4.3.2). Each multi-court hall shares one rubber material across its three mats. A shadow-casting directional light covers the players, mats and deck. The floor shader uses distance from the centerline in world space to fade that light smoothly across material boundaries. The surrounding fixtures receive fill light on layer 2, with more fill in the academy. Side stripes respond to light while center markings stay readable.
