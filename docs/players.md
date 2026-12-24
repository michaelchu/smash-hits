# Player profiles

In singles, doubles, Free Rally and local multiplayer, use the **On court** cards to choose athletes for both teams. Click a card to inspect its ratings and use its arrows to change players. The mint highlight marks your selection. The **Division** setting filters eligible athletes. A named athlete may appear only once per court.

Press **Tab** to switch between settings and cards. Use the arrow keys to move around the court. Press **Enter** to edit, **Left** or **Right** to cycle athletes and **Enter** again to finish. Changes save automatically. **Esc** leaves editing or returns focus to settings without undoing your choices.

### Racket hand

Select a card and press **H**, or click its **L** or **R** label. Each slot remembers the chosen hand. Selecting a different athlete starts with that athlete’s natural hand. Default normally plays right-handed on the near team and left-handed on the far team. Changing hands preserves the athlete’s appearance and ratings. It changes the serve position, stroke side, footwork and racket animation.

Use **Racket hand** in Training and World Tour player profiles, online setup and the doubles room. In World Tour, save your choice before the first result locks your player for the season. In online doubles, each human controls their own choice.

The [card portraits](../src/presentation/court_portraits.gd) render the same 3D meshes and materials as the court. Each seat uses its match uniform, including the near-side swap when you play as the woman in Mixed Doubles. The menu renders the portraits once per roster or division change.

**Default** uses baseline movement, shot handling and stamina. Try Eli for a steep attack, Rin for a long rally, or Jae for a tight reply at the tape. You still need to reach the shuttle, aim and time the release. Choosing a name on the CPU side selects their style. Difficulty remains a separate choice.

## Ratings

The eight [profile resources](../data/players/) use 1–100 ratings. The overall number is the rounded mean and does not modify gameplay. A 70 gives no adjustment. Below 70, the fraction of the maximum penalty is (70 − rating) / 69. Above 70, the fraction of the maximum benefit is (rating − 70) / 30.

| Attribute | Effect at 100 |
| --- | --- |
| Speed | 10% higher top speed relative to the existing human or CPU movement model |
| Agility | 15% higher acceleration and braking. Divide recovery durations by 1.15. |
| Power | Up to 12% more attacking pace on clean smashes, kills and drives. The bonus fades with poor contact. |
| Stamina | 25% lower running, sprint, lunge, jump and power shot costs and 25% faster recovery of energy and endurance |
| Accuracy | 30% less lateral drift from imperfect contact |
| Defense | Up to 15% less penalty on late or stretched shots and 15% shorter lunge recovery |
| Net play | 25% less depth and airtime error on soft shots. A net shot targets 12.5% less depth. |
| Jump | 15% higher peak with flight time derived from gravity |

A named jump smash is capped at 122% of the normal launch limit after the timing bonus. Charging still rewards balanced contact. The placement marker uses the athlete's braking, jump trajectory and shot modifiers. No rating extends geometric reach, moves the controls or adds random misses.

### Energy across points

Every player starts each match with full endurance. Running, sprinting, lunging, jumping and power shots accumulate exertion independently for each player. At a point break the ceiling for the next rally loses 5% of that expenditure and recovers 3.5 percentage points scaled by stamina. A game break restores 22 percentage points instead. The ceiling stays between 55% and 100%. Each rally starts at this ceiling, which also limits recovery during play. Default uses a recovery multiplier of 1.0. Restart clears accumulated fatigue.

### Team and CPU play

The AI uses the same profile motion settings as the simulated player. Style sets its shot preferences, and defense, touch, power and speed adjust the relative weights for clears, drops, smashes and drives. Hard singles also takes the opponent's defense, net play and stamina into account. Doubles partners compare net play plus agility minus power and jump to resolve close interception choices. Service rules, clear advantages in reach and legal human interceptions take priority.

## Saving and testing

Lineups are saved per mode in settings. Men’s Doubles, each Mixed Doubles role, Women’s Doubles and Open remember separate selections. Training and World Tour have a **Player profile** row. The first recorded result in a Tour season locks the athlete until the next season. Maya fills the chosen rival's draw position. Default keeps the original seven opponents.

Under **Play → Online multiplayer**, choose **Singles** or **LAN** to set your player and racket hand. In doubles, choose them in the room before readying up. Each network peer supplies their own profile. Both copies need the same roster order, tuning and game version. Stable profile IDs are assigned in [roster.gd](../src/players/roster.gd). Append new entries without renumbering existing entries.

The [lineup selector](../src/players/selection.gd) filters both local and online choices. Online mixed doubles uses the same seat order as the local mixed lineup with a man in seat 0. Default can occupy multiple seats. After changing the roster or mixed eligibility, run `godot --headless --script tools/relay/generate_roster.gd` from the project root and commit the generated Go seat masks with the roster. The profile tests check the generated file against every profile and seat.

Run `godot --headless --script tools/profile_report.gd` to play 54 Quick matches. Each of the eight players and Default takes each side at three fixed seeds against a Default opponent. The two sides use different decision policies. Compare scores within a column. These fixtures exercise playability and expose outliers, but cannot establish win rates for humans.
