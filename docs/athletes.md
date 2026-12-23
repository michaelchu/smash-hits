# The players

Open [athletes.blend](../art/blender/athletes.blend) in Blender 5.3.1. All four players have original meshes, rackets, vertex paint, weights and armatures made for Smash Hits. They use no third-party assets or add-ons.

| Player | Role | Racket hand | Triangles |
| --- | --- | --- | ---: |
| [Mint](../assets/models/athlete_mint.glb) | Near singles player | Right | 4,500 |
| [Azure](../assets/models/athlete_azure.glb) | Mint’s doubles partner | Right | 4,700 |
| [Gold](../assets/models/athlete_gold.glb) | Far singles player | Left | 4,500 |
| [Coral](../assets/models/athlete_coral.glb) | Gold’s doubles partner | Left | 4,882 |

The partners wear their teammate’s colour on the shoulders and headband. The blue and coral shirts, gold cuffs and distinct hair silhouettes identify the partners from either end of the court. Use `Athlete.new(Art.MINT, false, true)` for Azure and `Athlete.new(Art.GOLD, true, true)` for Coral. Omitting the final argument selects the singles kit.

## Try a pose

Scrub the marked timeline to inspect the fifteen poses sampled from Godot. Frame 1 is ready, 24 is the serve, 57 is a backhand drive, 87 is a net lunge, 115 is a clear and 141–151 take a jump smash through landing. Render a frame with F12 to check the silhouette under the studio lights. Each armature has an editable **On court** action. Blender interpolates between these examples for preview.

For mesh edits, switch the armature to **Rest Position** to see the neutral A-pose. Use the **Team colours** attribute to repaint the kit. Preserve the bone names, rest transforms and body proportions when making a new design. Keep the racket rigidly weighted to `Grip.R` or `Grip.L`. The centre of the string bed is 0.515 m along that bone's local +Y axis.

## Export edits

Save the Blender file first. Run the following from the repository root. This writes one GLB per player with each armature at the origin in its rest pose. The studio, cameras, lights and reference actions stay in Blender.

```sh
BLENDER=/Applications/Blender.app/Contents/MacOS/Blender
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$BLENDER" --background art/blender/athletes.blend --python-exit-code 1 --python tools/blender/athletes.py -- --export-only
"$GODOT" --headless --import
"$GODOT" --headless --script test.gd
```

## Motion in Godot

Each GLB has one skinned surface and 15 bones. All four share the hierarchy rooted at `Hips`. The spine leads through `Torso` to `Head`. The left and right chains are `UpperArm → Forearm → Grip` and `Thigh → Calf → Shoe`. Coordinates use metres with +Y up and −Z forward in Godot. The Blender generator maps (X, Y, Z) to (X, −Z, Y).

[Athlete](../src/presentation/athlete.gd) reads the simulation pose, plants the feet, shifts weight and solves the arm and leg angles. [AthleteKit](../src/presentation/athlete_kit.gd) converts these targets into parent-relative bone transforms using the imported rest orientations. Contact and scoring remain in the simulation. The [paint shader](../src/presentation/athlete.gdshader) handles linear vertex colour in the Compatibility renderer for the untextured **Club colours** material.

Jump smashes use the predicted takeoff for a short knee bend and shoulder turn. The jump arc drives the backswing, torso extension and staggered leg exchange. Racket contact starts the cross-body follow-through, and landing recovery controls the final knee bend. Both racket hands mirror the movement. These poses leave court position, reach and shot timing unchanged.

The [pose tests](../tests/athlete.gd) check active foot plants, jumping and follow-through. They also sample a real skinned racket vertex to check the grip and centre alignment for a serve, drive, net lunge, slice and jump smash on each side.

## Regenerate all four players

**This replaces the editable Blender file and all four runtime models.** Preserve hand edits first. With the checked-in GLBs and executable paths above, [capture the poses](../tools/blender/athlete_poses.gd) and [rebuild the scene](../tools/blender/athletes.py). Partners use the samples for their racket hand. The generator checks every keyed bone against the Godot sample. Finish with the import and tests above.

```sh
POSES="$(mktemp)"
"$GODOT" --headless --script tools/blender/athlete_poses.gd -- "$POSES"
"$BLENDER" --background --factory-startup --python-exit-code 1 --python tools/blender/athletes.py -- --poses "$POSES"
```
