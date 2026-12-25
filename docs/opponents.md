# Computer opponents

[Tactics](../src/controllers/tactics.gd) controls the player on the far side of the court. Difficulty sets how well the player reads a rally. Style sets what that player tends to do with the opportunity.

## Difficulty

The Opponent group in [match settings](../data/match.tres) uses one triplet per setting. X, Y and Z correspond to Easy, Normal and Hard.

| Tier | Reaction | Replan interval | Maximum read error | Aim error |
| --- | ---: | ---: | ---: | ---: |
| Easy | 245 ms | 125 ms | 0.44 m | ±19% |
| Normal | 220 ms | 105 ms | 0.36 m | ±15% |
| Hard | 195 ms | 92 ms | 0.30 m | ±12% |

Against smashes, jump smashes, half smashes and kills, defenders react in 75% of their usual time on Easy and Normal, and 60% on Hard. They check whether the flight will pass beside them and use the same lateral lunge and reflex block as human players when stretched. Balanced receivers retain their tactical shot choices.

Reaction varies by up to 10% for each incoming shot. During the delay, the CPU continues recovering toward its previous goal. A read error shifts the intended interception on the court and can delay the swing until the shuttle descends farther. The error is sampled once per incoming shot. Aim error is measured against the configured lateral shot width. These values are gameplay settings.

After reacting, the controller forecasts a descending interception from the visible shuttle position and velocity. It samples the [flight model](physics.md) at 30 Hz for up to three seconds and checks how far the athlete could travel. A high overhead shot requires the athlete to stand closer to the shuttle than a waist-high return. The CPU requests a sprint if running is unlikely to suffice. A low return outside ordinary reach can trigger a lunge. The next forecast starts from the new observation, so a tape deflection can catch the player wrong-footed.

## Line decisions

The receiving AI checks the projected first floor contact against the active court and service box. Both doubles partners honor one call and recover when leaving a shot. A tape deflection triggers a new forecast. Humans retain control, and only the actual landing decides the point.

The line estimate uses a match-seeded error per axis, bounded by 23 cm on Easy, 18 cm on Normal and 14 cm on Hard. Small errors are more likely than large ones. A pair shares a read for the flight, including after a deflection. This error never moves the actual court lines.

## Singles

### Styles

| Profile | Typical choice | Starting base depth | Initial short serve preference |
| --- | --- | ---: | ---: |
| All-rounder | Mixes high, short, steep and flat returns | 3.45 m | 35% |
| Attacker | Looks to smash or finish a high ball at the net | 3.10 m | 50% |
| Defender | Buys recovery time with clears and lifts | 3.95 m | 15% |
| Technician | Draws an opponent forward with touches, drops and slices | 2.90 m | 65% |
| Counterattacker | Redirects pace with drives | 3.70 m | 40% |

### How the CPU builds a rally

The [singles planner](../src/controllers/singles_strategy.gd) uses each style as a starting point. It weighs legal strokes by contact height, reach, fatigue and recovery. It scores targets using the opponent’s position and momentum, the time the shuttle will spend in flight and the risk of playing across court under pressure. A weighted draw varies the reply over a match. Restarting with the same seed and inputs reproduces the same rally.

| Situation | What to watch for |
| --- | --- |
| You wait deep to receive | The CPU increases its chance of a short serve. It varies placement between the centre line and the wide side of the diagonal box. |
| You serve short | The CPU can press with a drive or play softly to draw a lift. A deep serve encourages a clear. |
| You rush forward | An attacking clear travels deep with less airtime than a high clear. |
| You stay at the back | A drop draws you forward. A fast drop lands farther from the net and gets there sooner. |
| You lift in response to a drop or smash | The CPU looks for a smash. A half smash changes the pace, and a high return can invite a jump smash. |
| You are still moving or recovering | The CPU can send you back the way you came or drive at your body. |
| The CPU is stretched | A clear or low defensive lift buys time. A long cross-court reply carries more risk. |

### Recovery and jumps

The [movement planner](../src/controllers/singles_movement.gd) estimates where you can meet the outgoing shuttle. It shifts the recovery base toward that lane to cover a straight reply. After a good smash it moves forward to cover a block. After a short lift it holds deeper to defend. A tired player or a poor contact tempers the adjustment.

In singles and doubles, the assigned CPU receiver considers a jump when the forecast puts a high shuttle above standing reach away from the net. It times takeoff for the peak, checks its projected position and keeps energy in reserve. Running too fast, lunging or recovering can rule out the jump. The shared [footwork](movement.md) and [shot rules](game-design.md) still determine contact and the jump smash bonus.

### What carries over between points

Easy plays without learned habits. Normal and Hard track trouble in each of four court corners, straight attacks from wide positions, frequent high replies and how well each serve works. Recent evidence carries more weight. For example, repeated straight smashes can shift the CPU’s base toward the straight lane, while repeated lifts encourage it to play softly. Hard gives these observations more weight. Restarting the match clears this history.

### Inspecting a rally

Press **F8** in a debug build before the serve or during a singles rally against the CPU. The panel shows the CPU’s state, rally plan, chosen shot and the player habit it has identified. Gold marks the recovery base, blue the predicted interception and red the intended target. Markers appear when an estimate is available. The actual landing can differ after contact. The inspector hides during replays and is unavailable in training and two-player singles.

![The singles inspector shows the CPU moving forward after a drop to force a lift.](screenshots/singles-tactics.png)

## Doubles

The three AI players share the [doubles tactics](doubles.md#how-the-pair-makes-decisions) and individual movement limits. Azure uses Normal all-rounder settings. Both opponents use the chosen style and level. Doubles overrides the singles serve probabilities and recovery bases.

| Tier | Short serve preference | Formation transition | Chance to anticipate a flat interception |
| --- | ---: | ---: | ---: |
| Easy | 75% | 215 ms | 65% |
| Normal | 80% | 200 ms | 70% |
| Hard | 85% | 170 ms | 82% |

The same awareness setting governs how often the player reads gaps before aiming. On fast returns, the player may need longer than the initial reaction time to prepare a swing. The nominal total preparation times at full pace are 465, 455 and 445 ms, varied by up to 15% per shot. Against the smash family, preparation takes 62% of those times. The player can move after the applicable reaction delay. No tier changes the shuttle physics or racket reach.

## Integration and checks

The [lineup](../src/simulation/lineup.gd) owns one controller per CPU player. Each controller uses a seeded random stream. Resetting a point clears the current read and preserves the stream. Restarting the match resets the stream and the singles planner’s memory. The CPU reads observed flight and player movement without access to human input or intended landing targets.

[Controller tests](../tests/tactics.gd) cover reaction, interception and repeatability. [Singles strategy](../tests/singles_strategy.gd), [shot variations](../tests/singles_variations.gd) and [overlay](../tests/singles_overlay.gd) checks exercise decisions, contact and presentation.

## CPU self-play

Run `godot --headless --script tools/balance_report.gd` for 432 Quick 11 games. Append `-- 0 1` for the first seed only. Each seed runs the nine ordered difficulty pairs with both starting servers in singles and open doubles. All players use Default all-rounders. Both members of a doubles team have the same difficulty. The benchmark mirrors the near singles planner’s observations and applies end-of-point learning to both sides.

The CSV uses modes 0 and 1 for singles and doubles, levels 0 through 2 for Easy through Hard and server 0 for the near side. Shots include serves. Holds count rallies won by the server. Short points have at most two shots. Samples count individual players at 60 Hz while the game is not waiting, including the service windup. Tired counts those below the current fatigue threshold. Low is the minimum energy observed.

### Ruleset 23 comparison

The same 12 seeds and opening servers produced 6,298 points before tuning and 7,526 after. Each row covers 48 games. The higher level previously won every game in these matchups. Percentages below are its share of all points in the matchup.

| Matchup | Singles before → after | Singles wins after | Doubles before → after | Doubles wins after |
| --- | ---: | ---: | ---: | ---: |
| Normal vs Easy | 89.2% → 59.3% | 37/48 | 93.3% → 63.1% | 44/48 |
| Hard vs Normal | 85.2% → 61.9% | 42/48 | 80.4% → 63.0% | 43/48 |
| Hard vs Easy | 97.2% → 69.3% | 47/48 | 95.5% → 75.8% | 48/48 |

Shutouts fell from 108 to one. The longest rally fell from 331 to 158 shots. Overall mean shots per point increased from 21.4 to 23.2, with longer rallies across most unequal matchups. These seeds were used for tuning. Results describe CPU self-play and may differ for human players and named athletes.

## Seeded comparison

Run `godot --headless --script tools/rally_report.gd -- matrix` for four five-minute sessions per style and tier. Every input is played at both 60 and 120 Hz. Seeds 0, 11, 27 and 42 cover different opening strokes. The report breaks down each shot family, including attacking clears, fast drops, half smashes and jump smashes. It also tracks jumps, time spent fatigued, mean strokes per point and the longest rally. The scripted player has its own timing and steering delays. Use its results to compare builds.

### Earlier singles planner results before ruleset 23

| Tier | Scripted points | CPU points | CPU point share |
| --- | ---: | ---: | ---: |
| Easy | 186 | 106 | 36% |
| Normal | 106 | 135 | 56% |
| Hard | 11 | 526 | 98% |

All 60 pairs agreed. Each specialist used its preferred family most often at every tier. On Normal, the Attacker played 340 smashes in 524 returns, the Defender played 271 clears or lifts in 409, the Technician played 306 soft shots in 483 and the Counterattacker played 322 drives in 528. These counts include the new variations and exclude serves.

Hard consistently beat this scripted player. The script used a simple pursuit rule before automatic jumps were introduced. Human playtesting is still needed to judge difficulty.

### Earlier baseline

The figures below record the original Phase 5 baseline, before the singles planner was added.

| Phase 5 tier | Scripted points | CPU points | CPU point share |
| --- | ---: | ---: | ---: |
| Easy | 156 | 55 | 26% |
| Normal | 134 | 250 | 65% |
| Hard | 33 | 438 | 93% |

All 60 pairs agreed. On Normal, 48% of Attacker returns were smashes or kills. Defender sent 68% high clears or lifts, Technician played 43% drops, slices or net touches, and Counterattacker hit 44% drives. These counts exclude serves. The normal All-rounder split its returns between 41% high, 21% soft, 22% attacking and 17% flat shots, rounded independently.

## Unforced errors

On a routine rally return, a CPU player can catch the shuttle off-centre. This applies to both teams, including a CPU partner. Serve returns, practice feeds, lunges and replies to attacking strokes keep their existing handling. The simulation samples each eligible stroke independently using the match seed, score, stroke number and seat. The absolute difference between two uniform draws exceeds the configured threshold with probability (1 − threshold)². That gives about 13% on Easy, 8% on Normal and 4% on Hard. These are chances of losing some speed, not chances of losing a point. The amount depends on the draw and the player's accuracy. The landing and net rules still decide the point.

## Line and placement calibration

Run `godot --headless --script tools/line_report.gd` from the repository root. Append `-- --doubles Normal` to isolate a tier. For a before-and-after comparison, copy this report into a checkout of the older revision. Each row uses six seeds across five CPU styles in Quick 11 games. The near side uses the rally report's scripted player in singles and the doubles report's pair player with a CPU partner in doubles.

The table compares `aa40dfb` with the ruleset 20 build. Scores aggregate near and far points over 30 matches per row. Stroke counts include the serve. Out counts require a floor contact. The report also counts projected misses at launch because the receiving player may intercept one.

| Mode | Tier | Score before | Score after | Mean strokes before | Mean strokes after | Out before | Out after |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Singles | Easy | 305–189 | 290–217 | 17.50 | 17.11 | 0 | 18 |
| Singles | Normal | 92–330 | 98–330 | 25.91 | 23.28 | 0 | 22 |
| Singles | Hard | 1–330 | 3–330 | 10.64 | 10.23 | 0 | 6 |
| Doubles | Easy | 330–34 | 330–35 | 24.32 | 20.32 | 10 | 19 |
| Doubles | Normal | 229–306 | 223–311 | 59.37 | 38.70 | 38 | 100 |
| Doubles | Hard | 81–330 | 66–330 | 39.00 | 30.21 | 41 | 83 |

The near-side script tends to aim at full width and chase playable shuttles even when they would land out. These results describe that workload. Human matches may differ. In the first trial with the wider lateral spread, 203 of 400 Hard doubles rallies ended out. Full doubles aim leaves only 27 cm inside the sideline compared with 34 cm in singles. Applying 62% of normal placement error to both doubles teams reduced that count to 83 of 396. The remaining difference in rally length is largest on Normal doubles, where players formerly kept many projected misses in play.

## Flick serves

In singles the CPU starts by using flicks for 14% of its deep serves. In doubles that share is 80%. A forward receiver or a run of short serves makes a flick more likely. Normal and Hard also remember which receivers rush or attack short serves. That memory follows the receiver through doubles rotations. Partners share the serve sequence and avoid back-to-back flicks. Restart clears both histories.
