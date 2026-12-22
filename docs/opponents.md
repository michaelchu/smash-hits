# Computer opponents

[Tactics](../src/controllers/tactics.gd) controls the player on the far side of the court. Difficulty sets how well the player reads a rally. Style sets what that player tends to do with the opportunity.

## Difficulty

The Opponent group in [match settings](../data/match.tres) uses one triplet per setting. X, Y and Z correspond to Easy, Normal and Hard.

| Tier | Reaction | Replan interval | Maximum read error | Aim error |
| --- | ---: | ---: | ---: | ---: |
| Easy | 320 ms | 190 ms | 0.72 m | ±30% |
| Normal | 220 ms | 105 ms | 0.36 m | ±15% |
| Hard | 145 ms | 65 ms | 0.13 m | ±6% |

Reaction varies by up to 10% each time the opponent hits. During the delay, the CPU continues recovering toward its previous goal. A read error shifts the intended interception on the court and can delay the swing until the shuttle descends farther. The error is sampled once per incoming shot. Aim error is measured against the configured lateral shot width. These values are gameplay settings.

After reacting, the controller forecasts a descending interception from the visible shuttle position and velocity. It samples the [flight model](physics.md) at 30 Hz for up to three seconds and checks how far the athlete could travel. A high overhead shot requires the athlete to stand closer to the shuttle than a waist-high return. The CPU requests a sprint if running is unlikely to suffice. A low return outside ordinary reach can trigger a lunge. The next forecast starts from the new observation, so a tape deflection can catch the player wrong-footed.

## Styles

| Profile | Typical choice | Recovery depth | Short serve preference |
| --- | --- | ---: | ---: |
| All-rounder | Mixes high, short, steep and flat returns | 3.45 m | 35% |
| Attacker | Looks to smash or finish a high ball at the net | 3.10 m | 50% |
| Defender | Buys recovery time with clears and lifts | 3.95 m | 15% |
| Technician | Draws an opponent forward with touches, drops and slices | 2.90 m | 65% |
| Counterattacker | Redirects pace with drives | 3.70 m | 40% |

A player near the net invites a deeper reply. A player behind the base invites a short ball. When the opponent moves wide, the CPU aims toward the open side. A stretched return favours safety. The last shot family receives less weight on the next exchange. A normal swing gets one attempt. A lunge holds its original shot and aim for the duration of the step. The simulation still decides whether the player can reach the shuttle and how accurately the shot travels.

## Integration and checks

Create one controller per opponent. Pass the match configuration, seed, difficulty and style in that order. The defaults are Normal and All-rounder. Call `restart(seed)` to reproduce a sequence or `reset_point()` between rallies to clear the current read while keeping the random stream. Call `choose_serve()` once when selecting a CPU serve. It returns `short` or `high`. The match chooses the diagonal service box from the [current score](rules.md).

Call `observe` once per live 120 Hz tick with elapsed time, receiving flag, visible shuttle position and velocity, and both player positions. Pass `direction` and `sprint` to movement. When `wants_swing` is true, pass `action` and `aim` to `Footwork.prepare` once. [Footwork](movement.md) handles the duration of the swing and any lunge. The controller has no access to player inputs or intended landing targets.

[Controller tests](../tests/tactics.gd) check delayed reactions, replanning, interception under acceleration, placement, serve variation, profile preferences and repeatability. The [rally report](../tools/rally_report.gd) compares a five-minute scripted session at two physics rates. Its point totals describe a particular input sequence.

## Seeded comparison

Run `godot --headless --script tools/rally_report.gd -- matrix` for four five-minute sessions per style and tier. Every input is played at both 60 and 120 Hz. Seeds 0, 11, 27 and 42 cover different opening strokes. The benchmark player has its own timing and steering delays. Its success is a comparison between builds rather than a prediction of how often a person will win.

| Phase 5 tier | Scripted points | CPU points | CPU point share |
| --- | ---: | ---: | ---: |
| Easy | 156 | 55 | 26% |
| Normal | 134 | 250 | 65% |
| Hard | 33 | 438 | 93% |

All 60 pairs agreed. On Normal, 48% of Attacker returns were smashes or kills. Defender sent 68% high clears or lifts, Technician played 43% drops, slices or net touches, and Counterattacker hit 44% drives. These counts exclude serves. The normal All-rounder split its returns between 41% high, 21% soft, 22% attacking and 17% flat shots, rounded independently.
