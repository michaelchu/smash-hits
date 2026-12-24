# Footwork

Both sides use the same [movement model](../src/simulation/footwork.gd). Each player has an individual position, velocity, last stroke, contact location and recovery clock. Computer control supplies direction and shot choice. Diagonal input is normalized before applying the movement direction penalty.

## Playing

- Move with WASD. Tap for small steps. Sprint starts automatically when speed along the requested direction reaches 70% of normal running speed. Releasing the keys applies brakes. Start slowing down before you reach the ideal hitting position.
- Hold Shift with a direction to disable automatic sprinting and reduce ground speed and acceleration to 35% of normal. A Default player can move forward at 1.96 m/s this way. Braking and shot aim retain full strength. Committed lunges, pickup runs and jumps keep their momentum. Release Shift to run again.
- Move toward a low shuttle just outside reach and tap Space, J or K. A committed lunge keeps its direction even if you aim across court. The shuttle still needs to enter the normal moving reach cylinder before landing.
- Hold Space or any manual shot key to brake and [charge](game-design.md#charging-a-return). Release to lock your aim and swing. A new direction resumes movement on grounded charged shots. During a queued jump smash, WASD keeps aiming through contact. The original aim direction resumes movement after contact or expiry.
- During a normal quick tap, WASD controls [placement](game-design.md#aiming-during-a-swing). Your feet carry their momentum and brake on the ground. Movement input resumes at contact or when the swing expires.
- Recover after a wide return. Lunges cost more recovery than a balanced hit, even if the shuttle gets away. A follow-through prevents an instant second swing.

## Tuning

The [match settings](../data/match.tres) store accelerations in m/s², speeds in m/s, distances in m and durations in seconds. The human runs at 5.6 m/s. At full energy sprinting increases acceleration by 20% and top speed by 27%, reaching 7.11 m/s. CPU players retain the 18% sprint speed bonus and normal acceleration. Both sides retreat at 79% of their forward speed, or about 95% on a 45° backward diagonal. A fresh Default human sprinting straight back reaches 5.62 m/s. At full running speed, releasing the keys takes about 0.13 seconds and 0.36 m to stop. These values are gameplay tuning.

Inside the return circle, a queued swing waits in place for a legal interception. Outside the circle the ordinary deadlines below apply.

An ordinary lunge is available up to 0.65 m beyond normal reach, below 1.75 m. The player must be moving or steering toward the shuttle and cannot be recovering or moving quickly away. The step lasts up to 0.16 seconds. Space can trigger a lunge while a tap is pending. Its 275 ms limit starts at the end of the tap, even if the step starts later. J and K remain active through the step. Contact exactly at the end of the active window counts. A later intersection within the same tick misses. The racket reach cylinder stays fixed. Both a miss and a successful lunge take 0.26 seconds to recover. Speed control returns gradually.

Inside 3.5 m of the net, Space and J respond on key-down to soft shots on your side within 2 m of the net and at or below 1.75 m. Low non-attacking flights projected to land within 3.5 m of the net also qualify beyond 2 m, regardless of the stroke that launched them. A forward Hit can lunge immediately even inside the circle when the shuttle is one step away. A stationary player can take a single lunge toward the shuttle. The guide checks the same step. Pickups can reach down to 10 cm while the usual 25 cm minimum applies to other shots. The normal horizontal racket reach, timing deadline and court boundaries still apply.

Outside the circle, pressing Space while moving forward toward a soft shot or short serve beyond reach commits a run immediately once the shuttle crosses the net. Earlier taps and manual J or K pickups commit on release. It uses sprint energy and keeps the original movement direction while WASD aims. The final lunge can start 1.15 m beyond reach, lasts up to 240 ms and costs normal lunge energy. A forward pickup stays armed for up to 600 ms from commitment, including the lunge. A stationary pickup outside the circle keeps its 400 ms limit. For release-based pickups, holding for 140 ms instead prepares a planted shot. The assist requires energy and grounded feet free of recovery.

On a [quick defensive tap](game-design.md#timing-a-hit) against a drive or smash-family shot, a low lateral lunge can start up to 0.87 m beyond normal reach and lasts up to 195 ms. The player must steer toward the shuttle and its lateral offset must be at least as large as its depth offset. The step moves directly sideways while the shuttle closes the depth gap. Against smashes and kills, Space starts a 310 ms window on press. Against drives, a defensive lunge extends the tap to 310 ms from release. Both windows include any time spent waiting for the step to start. Forward lunges against those attacks retain their usual distance.

For a desperate save, steer sideways or forward toward a falling shuttle and tap Space. Outside the return circle, Hit can commit a dive up to 0.75 m beyond the applicable lunge range when the shuttle is at or below 1.10 m and is not already coming into lunge range. The CPU can do this too. A dive spends 20% energy, commits the player to a 0.27 s slide at 8.5 m/s until contact or timeout, and allows a low block against attacks or a lift otherwise. Contact still requires the moving racket to reach the shuttle before it lands. Hit or miss, getting up locks movement and swings for 0.95 s, longer when fatigued.

For Default players, a jump reaches up to 0.45 m. A queued Smash or Hit inside the circle can trigger an [automatic jump smash](game-design.md#jump-smashes). Pressing manual Smash inside the circle stops horizontal movement immediately and records approach speed for shot quality. Hit and the CPU still check braking distance. All three require overhead reach, stamina and time to reach the apex. Leaving the circle cancels a scheduled takeoff. Jump energy is spent at launch and stroke energy at contact. On landing, movement control recovers over 0.19 seconds. A second jump during flight or recovery is ignored. Every rally starts at the player’s current [endurance ceiling](players.md). Default and named players both carry fatigue across rallies.
### Stamina

The lower-left bar shows your energy. The white mark indicates the fatigue threshold. The bar turns red and shows **TIRED** below that mark. In local multiplayer, Player 1 sees the left bar and Player 2 sees the right bar, even when you swap keyboards.

At full running speed a Default player spends 8.5% of the energy bar per second. A sprint costs 14.5% per second in total. Standing still restores 5% per second. Between standing and full speed, ordinary movement blends recovery and running cost in proportion to speed. There is no passive recovery during a jump or lunge.

A lunge costs 8% and a jump costs 16%. Drives and attacking clears cost 4.5% at contact. Smashes, half smashes, jump smashes and kills cost 8.5%. A jump smash therefore costs 24.5% including takeoff. Serves and softer strokes have no extra contact cost.

Below 65% energy, both human and CPU ground speed taper smoothly to 77% of base pace at empty. The same multiplier applies to running, sprinting and fine movement in every direction. Automatic sprint uses the current running pace. Braking, committed lunges and airborne momentum stay unchanged.

Below 38%, sprint bonuses fade, the contact quality penalty increases and recovery takes longer. At zero energy the fatigue contribution to the shot penalty reaches 0.45 and recovery after strokes, landings and lunges takes up to 65% longer. Lower contact quality widens the existing placement spread, so aiming close to a line carries more risk than aiming centrally. Rest before the next attack to preserve accuracy.

## Regression checks

The match previews each player's next position before sweeping for a hit. Only the fraction up to the earliest contact is committed. The remaining time goes to the outgoing shot. A 60 Hz caller supplies two 120 Hz ticks with the same held directions and one discrete button press.

Run `godot --headless --script tools/rally_report.gd` to measure opening return windows and replay a scripted five-minute session at both rates. The player reacts with a seeded delay. Its results measure playability under one input policy, not expected human win rates.
