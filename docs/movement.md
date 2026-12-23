# Footwork

Both sides use the same [movement model](../src/simulation/footwork.gd). Each player has an individual position, velocity, last stroke, contact location and recovery clock. Computer control supplies direction and shot choice. Keyboard diagonals have the same speed limit as a single direction.

## Playing

- Move with WASD. Hold Shift for a sprint. Releasing the keys applies brakes. Start slowing down before you reach the ideal hitting position.
- Move toward a low shuttle just outside reach and tap Space, J or K. A committed lunge keeps its direction even if you aim across court. The shuttle still needs to enter the normal moving reach cylinder before landing.
- Hold Space or any manual shot key to brake and [charge](game-design.md#charging-a-return). Release to lock your aim and swing. A new direction resumes movement immediately. The original aim direction resumes movement after contact or expiry.
- During a quick tap, WASD controls [placement](game-design.md#aiming-during-a-swing). Your feet carry their momentum and brake on the ground. Movement input resumes at contact or when the swing expires.
- Recover after a wide return. Lunges cost more recovery than a balanced hit, even if the shuttle gets away. A follow-through prevents an instant second swing.

## Tuning

The [match settings](../data/match.tres) store accelerations in m/s², speeds in m/s, distances in m and durations in seconds. The human runs at 5.6 m/s. Sprint multiplies the speed limit by 1.18. Backpedalling reduces it. At full running speed, releasing the keys takes about 0.13 seconds and 0.36 m to stop. These values are gameplay tuning.

A lunge is available up to 0.65 m beyond normal reach, below 1.75 m. The player must be moving or steering toward the shuttle and cannot be recovering or moving quickly away. The step lasts up to 0.16 seconds. Space can trigger a lunge while a tap is pending. Its 275 ms limit starts at the end of the tap, even if the step starts later. J and K remain active through the step. Contact exactly at the end of the active window counts. A later intersection within the same tick misses. No reach bonus is applied. Both a miss and a successful lunge take 0.26 seconds to recover. Speed control returns gradually.

For Classic players, U on an incoming shot launches a jump up to 0.45 m high. On landing, movement control recovers over 0.19 seconds. A second jump during flight or recovery is ignored. Each Classic rally starts with full energy. [Named athletes](players.md) have individual movement rates and carry endurance across rallies. The baseline rates follow. Sprinting costs 11.5% per second. A lunge costs 8% and a jump costs 16%. Resting restores up to 18% per second. Energy below 28% reduces sprint speed and shot quality.

## Regression checks

The match previews each player's next position before sweeping for a hit. Only the fraction up to the earliest contact is committed. The remaining time goes to the outgoing shot. A 60 Hz caller supplies two 120 Hz ticks with the same held directions and one discrete button press.

Run `godot --headless --script tools/rally_report.gd` to measure opening return windows and replay a scripted five-minute session at both rates. The player reacts with a seeded delay. Its results measure playability under one input policy, not expected human win rates.
