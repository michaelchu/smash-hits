# Singles rules

## Scoring

The match selects a format when it starts. Classic is the default. The choice stays fixed through restarts, independent of the system clock.

| Format | Games to win | Target | Deuce | Final point at | Change ends in decider |
| --- | ---: | ---: | ---: | ---: | ---: |
| Classic | 2 | 21 | 20–20 | 30 | 11 |
| Fifteen | 2 | 15 | 14–14 | 21 | 8 |
| Quick | 1 | 11 | 10–10 | 15 | 6 |

Every rally winner takes one point and serves next. A two-point lead wins once a side reaches the target. At the cap, a one-point lead wins. For example, 21–20 continues in Classic, 22–20 wins and 30–29 ends the game. The game winner opens the next game at 0–0.

Classic follows Laws 7–8 of the [BWF edition effective 26 April 2025](https://extranet.bwf.sport/docs/document-system/81/1466/1470/Section%204.1%20-%20Laws%20of%20Badminton%20-%2026%20April%202025%20V5.0%20%282%29%20.pdf). Fifteen follows the [BWF edition effective 4 January 2027](https://extranet.bwf.sport/docs/document-system/81/1466/1470/Section%204.1%20-%20Laws%20of%20Badminton%20-%2004%20January%202027%20V6.0.pdf). Quick is a custom Smash Hits format for a short session.

## Service and line calls

Both players use their own right service courts when the server has an even score, including zero. An odd score puts them on their own left. The two boxes are diagonally opposite. At 2–1 with side 1 serving, both players use the left court. Only the server's current game score matters.

The [BWF court diagram and Laws 1, 9, 10 and 13](https://extranet.bwf.sport/docs/document-system/81/1466/1470/Section%204.1%20-%20Laws%20of%20Badminton%20-%2026%20April%202025%20V5.0%20%282%29%20.pdf) define the following boundaries. All measurements are metres from the court centre, with X across the court and Z along its length.

- A rally landing must reach the opponent's side with `|x| ≤ 2.59` and `0 < |z| ≤ 6.70`. The outer edges include the 40 mm paint. A shot touching a line is in.
- An uninterrupted serve also needs `|z| ≥ 1.98` and the correct diagonal half. The centre stripe from X = −0.02 to +0.02 counts for both halves. The doubles long service line has no effect in singles. Once the receiver strikes a return, ordinary rally boundaries apply.
- Shoes must stay off the service court boundaries. For a foot in its assigned box, `0.02 < |x| < 2.55` and `2.02 < |z| < 6.66`. The simulation can check individual contact points. A body centre check alone does not verify shoe placement.
- The full shuttle must be below 1.15 m at service contact and leave the racket upward. The scoreboard handles floor geometry only. The enlarged display mesh does not determine a call. Foot motion, release, racket contact and other officiating decisions are outside this component.

Floor tests use the first simulated point of contact with the surface. A one-micrometre tolerance accounts for single-precision vector coordinates at exact edges.

## Match integration

[Scoreboard](../src/simulation/scoreboard.gd) stores each side's score and games in stable order. Side 0 stays at +Z in the human camera frame. `service_sign(side)` gives the X sign for that side's current box. Multiply the desired lateral distance by the receiver's sign to place a diagonal serve. Use `stance_in` for player contact points, `service_in` for an untouched serve and `singles_in` for ordinary landings.

Call `award(side)` once after deciding a rally. A let replays the same point without an award. When `game_over` is true, the final score stays visible and `history` contains a snapshot for each finished game. Call `next_game()` after the announcement if `winner == -1`. A match winner locks scoring until `restart(first_server)`. The caller supplies the opening server.

The sides change physical ends after each game that leads to another game and once when the first side reaches the deciding game's midpoint. `changed_ends` marks the award that triggers the change. `ends_swapped` tracks orientation relative to the opening. The camera follows the human to the other end, so movement, aiming and scoreboard order stay consistent. The same two scoring sides can later represent teams. Doubles service rotation will require separate player identities.

[Regression tests](../tests/scoreboard.gd) exercise all three formats, end changes, service transfers and paint boundaries.
