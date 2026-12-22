# Practice court

Choose a drill and press **Space** to start eight feeds. **Get set** appears roughly a quarter of a second before a high contact at full speed. Tap the stroke key as the white marker enters the mint band. Use **A** or **D** during the swing to aim at the gold ring. Hold your direction through contact. Add **W** for more depth or **S** for less. **NOW** indicates the shuttle is high enough and in reach. The next feed follows automatically.

For more time, select **Practice speed** before picking a drill. Use the arrow keys to cycle between full speed, 75% and 50%. The whole drill slows down, including the rest between feeds. Try half speed for smashes, then speed up after you can land a few. This setting stays in the practice menu for the session. Regular matches always run at full speed.

| Drill | Controls | Goal |
| --- | --- | --- |
| Clears | J | Hit overhead into alternating back corners. A late lift misses the objective. |
| Drops | K | Land a soft shot just beyond the net. |
| Smashes | L | Strike high enough to clear the tape. A jump smash counts too. |
| Footwork | A or D, then J | Move to each wide feed and brake. Tap J with the opposite direction to clear diagonally. |

The first three drills start each feed at centre court. Footwork carries your position into the next feed, so start recovering as soon as you strike. The [singles movement controls](movement.md) still apply, including Shift to sprint and U to jump on an incoming feed. During a feed, tap Space for a quick return or hold Space and release on mint to practice a charged shot. The small marker forecasts your landing. The larger gold ring remains the drill target. Use the indicated manual key to guarantee the requested shot type at a suitable height. Press **R** to reset a drill. **Space** repeats a completed set.

## Reading your results

Each requested stroke that lands in bounds within 70 cm of the target centre earns one point. A set is worth eight points. The other counts help identify what to work on.

- **Hits** count every racket contact, including a shot that hits the net or goes out.
- **On time** counts high contacts. The default threshold is 1.95 m for clears, drops and footwork, and 2.30 m for smashes.
- **Clean** counts shots with at least 88% quality. Slow down before contact and avoid reaching at full stretch.

## How it works

Create [Training](../src/progression/training.gd) with a dedicated singles simulation and a drill. Pass controls to `training.step()` once per physics tick. The wrapper disables CPU returns and uses the normal launch and [flight model](physics.md) for every feed. Singles handles movement, energy, contact, placement and [line calls](rules.md). The coach reads the actual stroke, contact height, quality and landing after each point. Practice has no save or ranking effects.

The display uses `target` and `radius` in metres, `hint()` for the current cue and `summary()` for the running totals. `attempts` counts finished feeds. The meter tracks the descending shuttle's height relative to overhead contact and the drill threshold. Players still have to move within reach. [Regression checks](../tests/training.gd) play all four drills at 60 and 120 Hz and all three speeds, verify early and late swings, misses and faults, then exercise reset and repeat.
