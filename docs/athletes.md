# The players

Open [athletes.blend](../art/blender/athletes.blend) in Blender 5.3.1. All four players have original meshes, rackets, vertex paint, weights and armatures made for Smash Hits. They use no third-party assets or add-ons.

| Player | Role | Racket hand | Triangles |
| --- | --- | --- | ---: |
| [Player 1](../assets/models/athlete_mint.glb) | Near singles player | Right | 5,060 |
| [Player 3](../assets/models/athlete_azure.glb) | Player 1’s doubles partner | Right | 5,260 |
| [Player 2](../assets/models/athlete_gold.glb) | Far singles player | Left | 5,060 |
| [Player 4](../assets/models/athlete_coral.glb) | Player 2’s doubles partner | Left | 5,442 |

The partners wear their teammate’s colour on the shoulders and headband. The blue and coral shirts, gold cuffs and distinct hair silhouettes identify the partners from either end of the court. Use `Athlete.new(Art.MINT, false, true)` for Player 3 and `Athlete.new(Art.GOLD, true, true)` for Player 4. Omitting the final argument selects the singles kit.

## Try a pose

Scrub the marked timeline to inspect the twenty-five poses sampled from Godot. Frame 1 is ready, frames 5–12 show a short backhand serve, frames 16–29 show the high forehand serve, 57 is a backhand drive, 87 is a net lunge, 115 is a clear and 141–151 take a jump smash through landing. Frames 160 and 164 show the rear backhand and its finish. Frame 176 shows a net kill. Frames 188, 200 and 210 show the retreat, net approach and push back towards centre. Render a frame with F12 to check the silhouette under the studio lights. Each armature has an editable **On court** action. Blender interpolates between these examples for preview.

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

Each GLB has one skinned surface and 19 bones. All four share the hierarchy rooted at `Hips`. The spine leads through `Torso` to `Head`. The left and right chains are `UpperArm → Forearm → Grip → Palm → Thumb` and `Thigh → Calf → Shoe`. Coordinates use metres with +Y up and −Z forward in Godot. The Blender generator maps (X, Y, Z) to (X, −Z, Y).

[Athlete](../src/presentation/athlete.gd) reads the simulation pose, plants the feet, shifts weight and solves the arm and leg angles. [AthleteKit](../src/presentation/athlete_kit.gd) converts these targets into parent-relative bone transforms using the imported rest orientations. Contact and scoring remain in the simulation. The [paint shader](../src/presentation/athlete.gdshader) handles linear vertex colour in the Compatibility renderer for the untextured **Club colours** material.

[Service motion](../src/presentation/service_motion.gd) starts in a backhand hold with the thumb braced, strings behind the cork and racket foot forward. A short serve uses a compact push. The high serve turns the player side-on with the non-racket foot forward. The free hand releases the feathers, weight transfers forward and the racket swings up through the launch point. Both motions mirror for the selected hand and blend back into footwork.

Ground travel advances the footwork cycle by distance. Each 1.2 m step shares its spacing with court footfalls in [gait tuning](../data/gait.tres). The hips settle over each supporting leg during a low shuffle. This affects presentation only.

[Court steps](../src/presentation/court_steps.gd) turns the hips and shoulders independently while the head tracks the shuttle. Moving back under a lift, the player shuffles side-on and holds the turn while braking. For a rear backhand, the player reads the incoming crossing line, pivots before the first shuffle and stays turned through the approach. The grip and racket head stay in front of the chest through the backhand pivot, including the transition from shuffle to jump and the forward turn into a lunge. They extend to the shuttle as the wind-up ends. The free arm stays bent beside the ribs during the shuffle, opens low for balance at contact and folds back in during recovery. During returns, the free wrist target, elbow bend and wrist speed limit follow the chest so a fast turn cannot leave the hand trailing through the jersey. Moving forward, the racket shoulder leads into a racket-foot lunge. Pushing away from the net keeps that foot forward until the player squares up. These poses mirror for left-handed athletes.

On lateral runs, the leading foot steps out and the trailing foot gathers underneath a lowered stance. The shoes keep their order as direction reverses. The animation uses the existing split step, court motion and foot plants. It does not change speed or reach.

[Stroke motion](../src/presentation/stroke_motion.gd) reads the final approach in the athlete’s local coordinates. A compact backhand uses a thumb grip. High contacts on the backhand side beside or behind the body use a bevel grip, a hip pivot and a step around with the racket foot. On grounded shots the hips and shoulders hold the backhand stance through the 175 ms racket finish, then turn directly towards the net as the arm relaxes. Forehands pronate through impact and backhands supinate. At contact the string bed faces the shot direction projected perpendicular to the shaft. Through the finish it follows the moving shaft and the change in forearm roll. On low blocks, net touches, lifts and backhand jump smashes, the hand and racket roll together about the elbow-to-wrist axis after contact. The palm continues turning around the handle at a bounded rate even when the grip changes at contact. Palm and thumb bones change the hold independently of the shaft. The four curled fingers move together with the palm. Front kills can use a panhandle grip.

Coaching references include the [BWF movement manual](https://www.badminton-israel.co.il/newsNdata/General/CoachEducationBWF/BWF_Coach_Manual_Level_1.pdf#page=77), the [BWF hitting skills manual](https://www.badminton-israel.co.il/newsNdata/General/CoachEducationBWF/BWF_Coach_Manual_Level_2.pdf#page=89), [chassé footwork](https://setrasports.co.uk/blogs/setra-sports-blog/badminton-footwork-the-basics-that-make-everything-easier) and Badminton Insight’s guides to [four-corner footwork](https://badminton-insight.com/4-corner-footwork/), [racket grips](https://badminton-insight.com/the-4-grips-in-badminton/) and [rear backhands](https://badminton-insight.com/how-to-play-a-backhand-clear-drop-and-smash/). The poses, meshes and motion curves were authored for Smash Hits.

Jump smashes use the predicted takeoff for a short knee bend and shoulder turn. The jump arc drives the backswing, torso extension and staggered leg exchange. Forehand contact starts the cross-body follow-through, and landing recovery controls the final knee bend. Backhand jump smashes use a [spinning variation](https://www.youtube.com/watch?v=p8H3hdtfqOo). From a stationary start the right-handed player turns clockwise when viewed from above. A player already turned into a rear backhand chase keeps that direction instead. The approach counts toward the full turn, with the chest facing the baseline near contact and the net at landing. The leg exchange and downward racket finish turn with the hips. The free arm follows the turning chest, bent beside the ribs at takeoff. It opens below shoulder height for balance at contact and folds back in as the player lands. Left-handed players mirror both paths. These poses leave court position, reach and shot timing unchanged.

As the shuttle enters reach, the hitting arm extends while the forearm can still be wound up. After torso smoothing, the player shifts weight up to 11 cm to help the strings reach the visible cork. Leg extension limits the rise. The arm, racket lengths and court anchor stay fixed. On low pickups the hand aims at the same raised cork shown above the floor. Blocks and net shots use a compact forward arc, with progressively more follow-through for drops, drives and full attacks. The short and high serves keep their own service motion.

The [contact tests](../tests/racket_contact.gd) exercise each of the 13 resolved returns on both sides of the body, with both racket hands and court orientations. They measure the animated grip bone, the string centre, the final approach and the follow-through. [Service tests](../tests/service.gd) cover both serve types. The [scene rally](../tests/scene.gd) checks live contact, two physics ticks per draw, replay and restart.

The [pose tests](../tests/athlete.gd) check active foot plants, jumping and follow-through. They also sample a real skinned racket vertex to check the grip and centre alignment for a serve, drive, net lunge, slice and jump smash on each side.

## Regenerate all four players

**This replaces the editable Blender file and all four runtime models.** Preserve hand edits first. With the checked-in GLBs and executable paths above, [capture the poses](../tools/blender/athlete_poses.gd) and [rebuild the scene](../tools/blender/athletes.py). Partners use the samples for their racket hand. The generator checks every keyed bone against the Godot sample. Finish with the import and tests above.

```sh
POSES="$(mktemp)"
"$GODOT" --headless --script tools/blender/athlete_poses.gd -- "$POSES"
"$BLENDER" --background --factory-startup --python-exit-code 1 --python tools/blender/athletes.py -- --poses "$POSES"
```
