# Doubles

[Doubles](../src/simulation/doubles.gd) extends the [scoreboard](rules.md). Scores, games, service ownership and changes of ends belong to teams. Each individual keeps a stable ID, including after the camera follows the near team to the opposite end.

| Team | Player IDs | Side in camera coordinates |
| --- | --- | --- |
| 0 | 0 human, 2 partner | +Z |
| 1 | 1 opponent, 3 partner | −Z |

The UI numbers seats from 1 to 4. Online, Player 1 corresponds to ID 0. In local mixed doubles, choosing Player 3 swaps the two near-side kits while the human still controls ID 0.

Use `id % 2` for the team and `id ^ 2` for the partner. `board.server` names a team. `server_id()` and `receiver_id()` identify the two people on the service diagonal.

## Online doubles

Online [private rooms](network.md) use the same service order and doubles boundaries. Players 1 and 3 play for Team A. Players 2 and 4 play for Team B. Each camera looks up the court from behind the local team. In mixed rooms, Players 1 and 4 take the men's seats and Players 2 and 3 take the women's seats.

The server taps **Space** for a flick, holds it for 0.5 seconds and releases for high service or **K** for short service. CPU servers take their own turn after 1.25 seconds. Only the designated receiver can legally return a serve. After that, either partner can play an incoming shot. Press **Q** to call “Mine!” or **E** to call “Yours!” while your pair receives. The call lasts up to 1.2 seconds or until the next shot. A CPU teammate responds to the call. A human teammate keeps full control. If both call on the same tick, the lower athlete ID has priority. Neither call changes racket reach or starts a swing.

`Match.step_four(dt, inputs)` consumes commands in stable ID order. An empty command represents an idle human and a null slot activates that athlete's seeded CPU. Both teams use the room difficulty. Takeover preserves physical state and player ratings, clears pending swings and gives the CPU its own movement speed. The session returns control between points. A serve input from any player can advance to the next game. A completed match waits for the room's rematch decision.

## Doubles divisions

The **Division** selector works in single-player matches, free rallies, local doubles and online rooms. Both teams follow the selected rule, including CPU players and Default models. Scoring and movement rules stay the same.

1. **Men’s Doubles** starts each team with two men and is the default.
2. **Mixed Doubles** pairs one man and one woman on each team.
3. **Women’s Doubles** starts each team with two women.
4. **Open** allows any combination of players.

### Mixed doubles

In **Quick Match → Single player → Doubles**, select **Mixed Doubles** under **Division**. **Play as** selects Player 3 (woman) or Player 1 (man). Your partner takes the other kit. The opponents are Player 2 (woman) and Player 4 (man). The choice lasts for this session and applies to all three scoring formats.

With Default players in mixed play, Players 2 and 3 have priority on net shots and drops, and Players 1 and 4 on clears and lifts, only when both partners can intercept at the same time and are nearly the same distance away. For named [players](players.md), the greater relative advantage in net play and agility breaks these ties at the front, and the other partner gets priority at the back. Either player can rotate, cover an open lane or make a legal interception. The designated receiver still takes the serve. Individual energy and recovery follow each player's actions. Kit choice does not change physical attributes.

## Serving

The serving team's score selects the right service courts at even scores and the left at odd scores. Only a pair winning on its own serve swaps courts. The same player then serves from the opposite court. When the receiving pair wins, the new serving side's score selects the player already in that court.

With 0 serving to 1 at love-all, the next four transfers go to 3, 2, 1 and 0. Holding serve never advances that sequence. Call `award(team)` once per decided rally. A let keeps all four players in their original places. At the start of each game, IDs 0 and 1 default to the right courts. Use `set_openers(near_id, far_id)` at 0–0 to change either choice. The previous game winner still owns the first serve.

`start_position(id, config)` places the server and receiver diagonally and keeps the two partners behind them, away from the sightline. Only the designated receiver may return the serve. The receiver's partner touching it is a fault. After that return either teammate can play the next shot for their side.

The doubles court extends to `|x| = 3.05 m` and `|z| = 6.70 m`. During service only, the landing must reach the correct diagonal between 1.98 and 5.94 m from the net. The 40 mm lines count for landings. The server's and receiver's feet must be clear of the lines bounding their boxes. `stance_in` tests one foot contact point using the team ID. It does not constrain the two partners to service boxes.

These rules follow Diagram A and Laws 1, 9, 11 and 13 in the [BWF 2025 edition](https://extranet.bwf.sport/docs/document-system/81/1466/1470/Section%204.1%20-%20Laws%20of%20Badminton%20-%2026%20April%202025%20V5.0%20%282%29%20.pdf) and the [BWF edition effective 4 January 2027](https://extranet.bwf.sport/docs/document-system/81/1466/1470/Section%204.1%20-%20Laws%20of%20Badminton%20-%2004%20January%202027%20V6.0.pdf). The three scoring formats are shared with singles.

## Playing with Player 3

Choose **Quick Match → Single player → Doubles**. You are Player 1. Your partner, Player 3, is an all-rounder at Normal skill. The difficulty and style controls change both opponents. Use the singles controls, including **Space** for Hit and **K** for a short serve. Leave a serve meant for Player 3 alone. After the serve you can intercept any legal return.

| When you… | Watch for… |
| --- | --- |
| Serve short | Player 3 guards the back and middle while you cover a short return. |
| Lift or clear | Player 3 retreats to defend beside you. Take the open half. |
| Smash straight from the rear | Player 3 moves toward that channel to cut off a block. |
| Block low and move forward | Player 3 guards the rear unless already established at the net. |
| Chase a wide reply | Player 3 protects the remaining court. A reachable swing lets Player 3 know you are taking the shot. |

These two consecutive shots from the [showcase](../tools/showcase.gd) illustrate a change in roles. The markers show where each player is heading.

| You lift and defend side by side | Player 2 clears and Player 3 goes back to attack |
| --- | --- |
| ![Your pair splits the width as the far pair prepares to attack](screenshots/doubles-defense.png) | ![Player 1 guards the net and Player 3 covers the rear left corner](screenshots/doubles-attack.png) |

## How the pair makes decisions

[Strategy](../src/simulation/doubles_strategy.gd) tracks both pairs in a doubles match. It reads the visible flight, the last contact and the players’ positions. The serving and receiving phases keep service roles explicit. A high reply gives the other pair an overhead opportunity. A downward shot puts the hitter’s team on the attack. Flat drives lead to a neutral midcourt exchange. Transitions blend the old and new targets. A player must move past a partner by 65 cm to exchange lanes through movement alone.

The front attacker shades toward the likely straight block after a strong smash. When the rear player is under pressure, the front player protects the exposed cross-court reply. On defense, the player facing the straight attack covers the sideline. The other shades toward the centre and steps forward. See [BWF Shuttle Time, lessons 21 and 22](https://www.northumberlandbadminton.org/wp-content/uploads/Shuttle-Time-Lesson-Plans.pdf#page=106) and [Badminton Insight’s channel attack examples](https://badminton-insight.com/6-common-net-mistakes/).

[Coverage](../src/simulation/doubles_coverage.gd) samples the shuttle at 30 Hz and compares the first playable interception for each teammate. It considers movement, energy, jump height, recovery and available reach. A front player can cut off a flat rising drive and leave a steep lift for the rear player. Formation breaks close calls. A tape deflection triggers a fresh estimate.

[Lineup](../src/simulation/lineup.gd) holds the assignment between shots. On ordinary returns it allows one movement-based handoff when the other player has a clear advantage. A visible, reachable human swing can still claim the return. No assignment moves the human, grants extra reach or guarantees contact. A 65 cm minimum gap separates teammates. The earliest contact wins. Ties go to the lower athlete ID, which gives the local player priority in offline doubles.

[Shot selection](../src/controllers/doubles_tactics.gd) considers the two opponents separately. It can target the gap, an exposed wing or a recovering defender. A soft block uses the existing drop or net shot. Attacks that arrive quickly can beat the defender while they prepare the racket. Movement continues during that preparation.

## Developer checks

In a Godot debug build, press **F8** during doubles to show or hide the inspection panel. The solid marker labelled **TAKE** identifies the assigned receiver. The other markers show coverage targets. Dotted lines connect players to targets. Replay hides the panel.

The [regression suite](../test.gd) checks mirrored positioning, service ownership, shot choices, handoffs, replay visibility, spacing and 60/120 Hz agreement. It also exercises every combination of human and CPU seats, charging from all four positions, calls, takeovers and partner collisions. Run the [doubles report](../tools/doubles_report.gd) with these commands from a source checkout.

```sh
godot --headless --script tools/doubles_report.gd -- matrix
godot --headless --script tools/doubles_report.gd -- matrix pair
```

Each run covers three seeds, five opponent styles and three difficulties in Quick 11. The first script pursues returns independently. The second follows the team targets and taps Hit once per return opportunity. These are repeatable test inputs. They do not predict human win rates.

The report samples far-side spacing 0.55 seconds after contact if the flight is still live. It counts a defensive split when lateral separation exceeds 1.4 m and depth separation is under 1.9 m. It counts a staggered attack when depth separation exceeds 1.4 m. Fast shots can finish before the sample.
