# The players

Open [gold.blend](../art/blender/gold.blend) for Gold and [athletes.blend](../art/blender/athletes.blend) for the other three players in Blender 5.3.1. The original Gold in the shared scene remains a rig and action template. All four players have original meshes, rackets, vertex paint, weights and armatures made for Smash Hits. They use no third-party assets or add-ons.

| Player | Role | Racket hand | Triangles |
| --- | --- | --- | ---: |
| [Player 1](../assets/models/athlete_mint.glb) | Near singles player | Right | 14,692 |
| [Player 3](../assets/models/athlete_azure.glb) | Player 1’s doubles partner | Right | 15,292 |
| [Player 2](../assets/models/athlete_gold.glb) | Far singles player | Left | 16,292 |
| [Player 4](../assets/models/athlete_coral.glb) | Player 2’s doubles partner | Left | 16,292 |

All four models use the [shared athlete builder](../tools/blender/gold.py). Named profiles can override the racket hand. Each hand has its own squeeze shape.

## Edit a pose or mesh

Scrub the **On court** action to preview poses. Use **Rest Position** for mesh edits and **Team colours** to repaint the kit. Preserve bone names, rest transforms and proportions. Weight the racket rigidly to `Grip.R` or `Grip.L`. The string centre sits 0.515 m along the grip bone’s local +Y axis.

## Export edits

Save the Blender file first. Run the following from the repository root. The first export writes Mint, Azure and Coral. The second writes only Gold. Both place each armature at the origin in its rest pose. The studio, cameras, lights and reference actions stay in Blender.

```sh
BLENDER=/Applications/Blender.app/Contents/MacOS/Blender
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$BLENDER" --background art/blender/athletes.blend --python-exit-code 1 --python tools/blender/athletes.py -- --export-only
"$BLENDER" --background art/blender/gold.blend --python-exit-code 1 --python tools/blender/gold.py -- --export-only
"$GODOT" --headless --import
"$GODOT" --headless --script test.gd
```

## Motion in Godot

Each GLB has one skinned surface and 19 bones. All four share the hierarchy rooted at `Hips`. The spine leads through `Torso` to `Head`. The left and right chains are `UpperArm → Forearm → Grip → Palm → Thumb` and `Thigh → Calf → Shoe`. Coordinates use metres with +Y up and −Z forward in Godot. The Blender generator maps (X, Y, Z) to (X, −Z, Y).

[Athlete](../src/presentation/athlete.gd) reads the simulation pose, plants the feet, shifts weight and solves the arm and leg angles. [AthleteKit](../src/presentation/athlete_kit.gd) converts these targets into parent-relative bone transforms using the imported rest orientations. Contact and scoring remain in the simulation. The [paint shader](../src/presentation/athlete.gdshader) handles linear vertex colour in the Compatibility renderer for the untextured **Club colours** material.

[Court steps](../src/presentation/court_steps.gd) controls the stance and turns. [Gait tuning](../data/gait.tres) sets step spacing. [Service motion](../src/presentation/service_motion.gd) handles the serve and [stroke motion](../src/presentation/stroke_motion.gd) handles grip, swing and follow-through. Visual adjustments leave simulation reach and timing unchanged.

The [contact tests](../tests/racket_contact.gd) exercise each of the 13 resolved returns on both sides of the body, with both racket hands and court orientations. They measure the animated grip bone, the string centre, the final approach and the follow-through. [Service tests](../tests/service.gd) cover serves. The [scene rally](../tests/scene.gd) checks live contact, two physics ticks per draw, replay and restart.

The [pose tests](../tests/athlete.gd) check active foot plants, jumping and follow-through. They also sample a real skinned racket vertex to check the grip and centre alignment for a serve, drive, net lunge, slice and jump smash on each side.

## Regenerate all four players

**This replaces both editable Blender files and all four runtime models.** Preserve hand edits first. With the checked-in GLBs and executable paths above, [capture the poses](../tools/blender/athlete_poses.gd) and [rebuild the scene](../tools/blender/athletes.py). Partners use the samples for their racket hand. The generator checks every keyed bone against the Godot sample. Finish with the import and tests above.

```sh
POSES="$(mktemp)"
"$GODOT" --headless --script tools/blender/athlete_poses.gd -- "$POSES"
"$BLENDER" --background --factory-startup --python-exit-code 1 --python tools/blender/athletes.py -- --poses "$POSES"
"$BLENDER" --background art/blender/athletes.blend --python-exit-code 1 --python tools/blender/gold.py
```
