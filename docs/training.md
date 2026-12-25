# Practice court

Highlight a drill to preview its alternating targets and controls. Press **Tab** to reach player and speed settings, then **Tab** to return. Choose **Save player** to keep a change or **Cancel** to discard it. Press **Enter** on a drill to enter the court and **Space** to start eight feeds. Each feed starts automatically after the previous result. Press **R** to reset. After the set, press **Space** to repeat or **Esc** to return to the drill list.

For more time, select **Practice speed** before picking a drill. Use the arrow keys to cycle between full speed, 75% and 50%. The whole drill slows down, including the rest between feeds. Try half speed for smashes, then speed up after you can land a few. This setting stays in the practice menu for the session. Regular matches always run at full speed.

| Drill | Controls | Goal |
| --- | --- | --- |
| Clears | J | Hit overhead into alternating back corners. A late lift misses the objective. |
| Drops | K | Land a soft shot just beyond the net. |
| Smashes | L | High lifts alternate between the back-left and back-right corners, starting left. Move back with S + A or S + D, then tap L inside the circle and aim down the line. |
| Footwork | A or D, then J | Move to each wide feed and brake. Tap J with the opposite direction to clear diagonally. |
| Dives | A + Space or D + Space | Block a wide smash back into the court while diving. |

On a touch screen, swipe up on **Hit** for clears, swipe down for drops and hold for smashes. Keep holding and push **Move** toward the ring to aim. For dives, push **Move** and tap **Hit** together.

## Diving saves

Start **Dives** at 50% speed. Release Space after starting the set. Stay centred until **NOW**, then press **A + Space** for the first smash. The next one comes to your right. Use **D + Space**. The sides alternate and your position resets between feeds.

In this drill, holding the prompted direction keeps your aim neutral. To steer across court, switch to the opposite direction after the dive starts. **In matches, release the direction for neutral aim.** Only diving blocks that land in bounds score. The summary shows saves and total contacts.

## Placement drills

In Clears, Drops, Smashes and Footwork, aim for the gold ring. The smaller marker predicts your landing. Hold **A** or **D** through contact to aim sideways. Add **W** for more depth or **S** for less. In Clears, Drops and Footwork, **Get set** appears before a high contact. Tap the shot key or release a charged shot when the marker enters the mint band.

In **Smashes**, press L while running inside the circle to plant your feet. **Get set** means you can prepare a charge. Tap or release L on **NOW · Jump smash** as the shuttle approaches its peak. Release S and aim with A or D for a straight smash. **Ground smash** means the jump window has closed and you can still swing from the floor. Either smash can score.

Clears, Drops and Smashes start each feed at centre court. Footwork carries your position into the next feed, so start recovering as soon as you strike. The [singles movement controls](movement.md) apply, including automatic sprinting.

## Reading your results

In the four placement drills, each requested stroke that lands in bounds within 70 cm of the target centre earns one point. A set is worth eight points. The other counts help identify what to work on.

- **Hits** count every racket contact, including a shot that hits the net or goes out.
- **On time** counts high contacts. The default threshold is 1.95 m for clears, drops and footwork, and 2.25 m for smashes. The deeper lift descends faster, so the smash drill allows an extra 5 cm of descent for an on-time contact.
- **Clean** counts shots with at least 88% quality. Slow down before contact and avoid reaching at full stretch.

## How it works

Create [Training](../src/progression/training.gd) with a dedicated singles simulation and a drill. Pass controls to `training.step()` once per physics tick. The coach chooses each feed and scales time. [PracticeCourt](../src/simulation/practice_court.gd) disables CPU returns, sets the server before assigning the receiver and uses the normal launch and [flight model](physics.md). It returns unused time at each point and rest boundary so the coach can judge every landing, even across long steps. The default target radius, quality threshold, feed offset and meter margins live in [match tuning](../data/match.tres). Singles handles movement, energy, contact, placement and [line calls](rules.md). The coach reads the actual stroke, contact height, quality and landing after each point. Practice has no save or ranking effects.

The display uses `target` and `radius` in metres, `hint()` for the current cue and `summary()` for the running totals. `attempts` counts finished feeds. The smash meter follows the incoming flight from just before the shuttle peak through the predicted takeoff. The dive meter follows the time since the smash. Clears, Drops and Footwork track the descending shuttle’s height relative to overhead contact and the drill threshold. Players still have to move within reach. [Regression checks](../tests/training.gd) play all five drills at 60 and 120 Hz and all three speeds, verify early and late swings, misses and faults, then exercise reset and repeat.
