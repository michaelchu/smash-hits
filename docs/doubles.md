# Doubles

[Doubles](../src/simulation/doubles.gd) extends the [scoreboard](rules.md). Scores, games, service ownership and changes of ends belong to teams. Each individual keeps a stable ID, including after the camera follows the near team to the opposite end.

| Team | Player IDs | Side in camera coordinates |
| --- | --- | --- |
| 0 | 0 human, 2 partner | +Z |
| 1 | 1 opponent, 3 partner | −Z |

Use `id % 2` for the team and `id ^ 2` for the partner. `board.server` names a team. `server_id()` and `receiver_id()` identify the two people on the service diagonal.

## Serving

The serving team's score selects the right service courts at even scores and the left at odd scores. Only a pair winning on its own serve swaps courts. The same player then serves from the opposite court. When the receiving pair wins, the new serving side's score selects the player already in that court.

With 0 serving to 1 at love-all, the next four transfers go to 3, 2, 1 and 0. Holding serve never advances that sequence. Call `award(team)` once per decided rally. A let keeps all four players in their original places. At the start of each game, IDs 0 and 1 default to the right courts. Use `set_openers(near_id, far_id)` at 0–0 to change either choice. The previous game winner still owns the first serve.

`start_position(id, config)` places the server and receiver diagonally and keeps the two partners behind them, away from the sightline. Only the designated receiver may return the serve. The receiver's partner touching it is a fault. After that return either teammate can play the next shot for their side.

The doubles court extends to `|x| = 3.05 m` and `|z| = 6.70 m`. During service only, the landing must reach the correct diagonal between 1.98 and 5.94 m from the net. The 40 mm lines count for landings. The server's and receiver's feet must be clear of the lines bounding their boxes. `stance_in` tests one foot contact point using the team ID. It does not constrain the two partners to service boxes.

These rules follow Diagram A and Laws 1, 9, 11 and 13 in the [BWF 2025 edition](https://extranet.bwf.sport/docs/document-system/81/1466/1470/Section%204.1%20-%20Laws%20of%20Badminton%20-%2026%20April%202025%20V5.0%20%282%29%20.pdf) and the [BWF edition effective 4 January 2027](https://extranet.bwf.sport/docs/document-system/81/1466/1470/Section%204.1%20-%20Laws%20of%20Badminton%20-%2004%20January%202027%20V6.0.pdf). The three scoring formats are shared with singles.

## Partner coverage

[Coverage](../src/simulation/doubles_coverage.gd) works in court coordinates for either team. Construct it with the match configuration. For a serve, use `receiver_id()` directly. For a rally shot, call `chaser(team, first, second, bird, velocity)` with the positions of players `team` and `team + 2`. Keep the result until a new stroke, tape deflection or legal human takeover.

The forecast uses visible shuttle position and velocity. It samples the descending flight, estimates each teammate's travel from rest and accounts for the smaller reach available overhead. If both can reach the first playable window, the closer one gets priority. If neither can reach it, the closest projected miss guides pursuit. The most recent estimate is available as `forecast`. An optional `human_claim` gives player 0 priority on the near team. The match still checks legal service order, actual swing timing, movement and reach.

`cover(id, own, partner, attacking)` returns a floor target. Attackers cover the net and rear court. Defenders split the width. `steer(id, own, partner, desired_direction)` adjusts an AI movement request near a teammate. The lineup then enforces spacing during lunges, jumps and partial steps ending in a racket contact, including when the court boundaries constrain both partners.

[Regression checks](../tests/doubles.gd) exercise individual service turns, complete matches through extended deuce, line calls, rotation after a game and mirrored partner coverage.

## Playing a match

Choose **Play doubles**. Mint is your player and Azure is your teammate. Use the singles controls. Space starts each point. When you serve, K is also available for a short serve. When Azure is the receiver, stay off the serve until the first return. Follow the coverage prompt during a rally. You may take any ordinary shot on your side if you can reach it.

The [lineup](../src/simulation/lineup.gd) previews all four movements together. A 65 cm minimum separation keeps teammates from passing through each other. It then compares times of contact. Equal-time hits give priority to the controlled player. Each new flight picks one chaser on the receiving team. A tape clip triggers a new estimate. The other player covers the remaining space.

[Team regressions](../tests/teams.gd) play a full Quick game at both update rates, verifying the score, all four player positions, shuttle, contact ownership and minimum separation. The tests also check the wrong receiver fault and a legal interception after service.
