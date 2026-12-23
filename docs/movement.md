# Footwork

Both sides use the same [movement model](../src/simulation/footwork.gd). Each player has an individual position, velocity, last stroke, contact location and recovery clock. Computer control supplies direction and shot choice. Keyboard diagonals have the same speed limit as a single direction.

## Playing

- Move with WASD. Hold Shift for a sprint. Releasing the keys applies brakes. Start slowing down before you reach the ideal hitting position.
- Move toward a low shuttle just outside reach and tap Space, J or K. A committed lunge keeps its direction even if you aim across court. The shuttle still needs to enter the normal moving reach cylinder before landing.
- Hold Space or any manual shot key to brake and [charge](game-design.md#charging-a-return). Release to lock your aim and swing. A new direction resumes movement on grounded charged shots. During a queued jump smash, WASD keeps aiming through contact. The original aim direction resumes movement after contact or expiry.
- During a normal quick tap, WASD controls [placement](game-design.md#aiming-during-a-swing). Your feet carry their momentum and brake on the ground. Movement input resumes at contact or when the swing expires.
- Recover after a wide return. Lunges cost more recovery than a balanced hit, even if the shuttle gets away. A follow-through prevents an instant second swing.

## Tuning

The [match settings](../data/match.tres) store accelerations in m/s², speeds in m/s, distances in m and durations in seconds. The human runs at 5.6 m/s. At full energy Shift increases acceleration by 20% and top speed by 27%, reaching 7.11 m/s. CPU players retain the 18% sprint speed bonus and normal acceleration. Backpedalling reduces it. At full running speed, releasing the keys takes about 0.13 seconds and 0.36 m to stop. These values are gameplay tuning.

Inside the return circle, a queued swing waits in place for a legal interception. Outside the circle the ordinary deadlines below apply.

An ordinary lunge is available up to 0.65 m beyond normal reach, below 1.75 m. The player must be moving or steering toward the shuttle and cannot be recovering or moving quickly away. The step lasts up to 0.16 seconds. Space can trigger a lunge while a tap is pending. Its 275 ms limit starts at the end of the tap, even if the step starts later. J and K remain active through the step. Contact exactly at the end of the active window counts. A later intersection within the same tick misses. The racket reach cylinder stays fixed. Both a miss and a successful lunge take 0.26 seconds to recover. Speed control returns gradually.

Inside 3.5 m of the net, Space and J respond on key-down to soft shots on your side within 2 m of the net and at or below 1.75 m. Low non-attacking flights projected to land within 3.5 m of the net also qualify beyond 2 m, regardless of the stroke that launched them. A forward Hit can lunge immediately even inside the circle when the shuttle is one step away. A stationary player can take a single lunge toward the shuttle. The guide checks the same step. Pickups can reach down to 10 cm while the usual 25 cm minimum applies to other shots. The normal horizontal racket reach, timing deadline and court boundaries still apply.

Outside the circle, pressing Space while moving forward toward a soft shot or short serve beyond reach commits a run immediately once the shuttle crosses the net. Earlier taps and manual J or K pickups commit on release. It uses sprint energy even without Shift and keeps the original movement direction while WASD aims. The final lunge can start 1.15 m beyond reach, lasts up to 240 ms and costs normal lunge energy. A forward pickup stays armed for up to 600 ms from commitment, including the lunge. A stationary pickup outside the circle keeps its 400 ms limit. For release-based pickups, holding for 140 ms instead prepares a planted shot. The assist requires energy and grounded feet free of recovery.

On a [quick defensive tap](game-design.md#timing-a-hit) against a drive or smash-family shot, a low lateral lunge can start up to 0.87 m beyond normal reach and lasts up to 195 ms. The player must steer toward the shuttle and its lateral offset must be at least as large as its depth offset. The step moves directly sideways while the shuttle closes the depth gap. Against smashes and kills, Space starts a 310 ms window on press. Against drives, a defensive lunge extends the tap to 310 ms from release. Both windows include any time spent waiting for the step to start. Forward lunges against those attacks retain their usual distance.

For Classic players, a jump reaches up to 0.45 m. A queued Smash or Hit inside the circle can trigger an [automatic jump smash](game-design.md#jump-smashes). Pressing manual Smash inside the circle stops horizontal movement immediately and records approach speed for shot quality. Hit and the CPU still check braking distance. All three require overhead reach, stamina and time to reach the apex. Leaving the circle cancels a scheduled takeoff. Energy is spent only at launch. On landing, movement control recovers over 0.19 seconds. A second jump during flight or recovery is ignored. Each Classic rally starts with full energy. [Named athletes](players.md) have individual movement rates and carry endurance across rallies. The baseline rates follow. Sprinting costs 11.5% per second. A lunge costs 8% and a jump costs 16%. Resting restores up to 18% per second. Energy below 28% reduces both sprint bonuses and shot quality.

## Regression checks

The match previews each player's next position before sweeping for a hit. Only the fraction up to the earliest contact is committed. The remaining time goes to the outgoing shot. A 60 Hz caller supplies two 120 Hz ticks with the same held directions and one discrete button press.

Run `godot --headless --script tools/rally_report.gd` to measure opening return windows and replay a scripted five-minute session at both rates. The player reacts with a seeded delay. Its results measure playability under one input policy, not expected human win rates.
