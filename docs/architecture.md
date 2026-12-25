# Match architecture

## Ownership

The game shell owns menu navigation, preferences and saves. The match controller connects local or network input, a headless simulation and a 3D view. One match owns its score, two or four players, shuttle and seeded random streams.

| Owner | Responsibility |
| --- | --- |
| `src/app/game.gd`, `src/ui/menu*.gd` | Own title and pause navigation. Configure a new court or resume one. |
| `src/app/menu_router.gd`, `tour_flow.gd`, `keyboard_pairing.gd` | Route menu navigation, handle season and result transitions, and manage the two-device helper. The game shell owns transitions into and out of the court. |
| `src/app/court_controls.gd` | Resolve the receiving seat, human ownership and shared-device mapping for prompts and frames. |
| `src/simulation/serve_windup.gd` | Track the server’s press, hold, release, CPU wait and countdown. Match commits the shuttle position and launch. |
| `src/players/` | Map stable roster IDs to read-only profiles, filter lineups and derive private athlete settings. See [ratings](players.md). |
| `src/progression/` | Supply fixtures, store tour results and run drills through the same physics. |
| `src/presentation/replay.gd`, `match_camera.gd` | Store up to 12 seconds of copied frames, animate four camera angles and play back exact recorded skeletons. |
| `src/presentation/audio/` | Play local effects from frame changes. |
| `src/app/match_controller.gd` | Assemble the match and advance it on physics ticks. |
| `src/app/match_prompts.gd`, `frame_builder.gd` | Compose structured prompts and capture the local seat, training and forecast values in the replay frame before animation. |
| `src/controllers/human.gd`, `shared_keyboard.gd` | Convert held directions and discrete key presses into one command per player. |
| `src/app/lobby.gd`, `src/network/` | Set up a peer connection on request. Validate input records, buffer delayed commands and compare game state. |
| `src/simulation/match.gd` | Own authoritative state. Resolve actions, advance flight and movement, evaluate points and manage the serve cycle. |
| `src/simulation/player_command.gd` and `lineup.gd` | Copy each input, commit movement together and choose the earliest legal contact. |
| `src/simulation/return_input.gd` | Apply human return actions, schedule jumps and resolve aim in that order. |
| `src/simulation/practice_court.gd` | Set up a singles feed and advance to each landing and intermission boundary. |
| `src/simulation/doubles.gd` and `doubles_coverage.gd` | Rotate service, call the wider lines, choose coverage and separate partners. |
| `src/simulation/doubles_strategy.gd` and `src/controllers/doubles_tactics.gd` | Track formations and roles per pair, then choose targets and shots from the positions of both opponents. |
| `src/simulation/shots.gd` | Resolve shot type, timing, placement and airtime from the contact, movement and fatigue. |
| `src/simulation/flight.gd` | Solve initial velocity and integrate free flight. |
| `src/simulation/contacts.gd` | Locate the first net or floor crossing and model glancing tape contact. |
| `src/simulation/footwork.gd` | Preview and commit motion, acceleration, lunges, jumps, swing windows, conditioning and recovery. |
| `src/simulation/movement.gd` | Find the first simultaneous intersection of reach, side and height. |
| `src/simulation/rules.gd` and `scoreboard.gd` | Classify landings, hold score, match format, ends and service. |
| `src/controllers/tactics.gd` | Predict interceptions from visible flight and choose seeded, style-dependent requests. |
| `src/controllers/singles_strategy.gd` | Weigh legal strokes and targets, choose serves and retain observations across points until match restart. |
| `src/controllers/singles_movement.gd` | Predict the opponent’s contact lane for recovery. |
| `data/` | Supply tuning and court measurements to simulation and presentation. |
| `src/presentation/match_view.gd` and `src/ui/` | Draw the arena, court, animated players, shuttle and HUD from copied frames. |
| `src/simulation/return_target.gd` | Forecast the return circle, opening and landing at launch and after a tape deflection. |
| `src/presentation/return_guide.gd` | Draw the circle and timing cue from copied match state. |

Local doubles maps two commands to four seats using the same simulation as a private doubles room. Player 1 occupies seat 0 and Player 2 occupies seat 2 for partners or seat 1 for opponents. The other seats receive null commands for CPU control. Keyboard assignment is independent of athlete selection and the match controller keeps it across restarts.

The Mac two-keyboard controller needs physical device identity, which the game’s merged keyboard events lack. This is a platform integration. The [native helper](../tools/macos/keyboards.m) matches keyboard collections across transports and assigns the first two distinct Space presses. It sends only pairing status and game key transitions over a private pipe while the game is frontmost. It stores no keystrokes on disk. The [controller](../src/controllers/two_keyboards.gd) keeps separate held keys and shot buffers, clears them during menus and replay, and feeds the same local two-player simulation. The shell stops the helper when leaving the mode.

The match controller clears pending shots, both keyboard buffers and doubles calls together on focus loss. Local suspension also exits replay and stops sound. A network court continues stepping while the disconnect menu is open.

The scoreboard shares the line tolerances, service-box tests and stance checks between formats. Doubles overrides court width and the long service limit and owns pair rotation.

## Service timing

The initial press selects a serve. Space release before 0.5 seconds selects a backhand flick. Holding through the threshold switches the preview and preparation to a high serve. K stays short. A continued hold from the server pauses preparation and samples both aim axes. Release locks the last preview. The flick uses the flick flight profile with the same short windup. Each held aim axis is suppressed briefly after contact until released, reversed or timed out. The charge forecast and launch use the same service target and flight model. The match counts down preparation in simulation time with movement and flight paused. During this interval the simulation stores the launch point and the view records the held shuttle, release and drop for replay. The launch tick starts the rally, emits the stroke and establishes the receiver forecast. Both ends mirror the service position using the server’s playing hand.

## A physics tick

The controller calls `step(dt, movement, aim, action, sprint, fine)` at 120 Hz for a human player against the CPU. Two-player singles uses `step_pair(dt, near, far)`. Movement uses the court's X/Z plane. The lateral aim sample comes from the same keys as horizontal movement. During a pending quick tap, the simulation samples both axes until contact, using the sign of vertical movement for depth relative to the receiving court. Feet brake while aiming except during committed pickups and lunges, which carry the original approach. Network peers derive depth from the same decoded movement.

On a low soft return in the forecourt, Space and J open a pickup window on key-down. The release has no pending charge to trigger. Otherwise Space starts automatic preparation. Manual keys send a shot-specific preparation command so both peers forecast the same shot and minimum contact height. Held samples steer the aim and release opens a single contact window. A grounded charged release freezes aim. Once a jump smash is scheduled, the latest nonzero direction sets both aim axes until contact, including during flight. Keyboard aiming suppresses movement and sprint. Touch Hit sends a gesture in the player command. That gesture and the measured hold time set `Footwork.intent` inside the simulation, so both peers derive the same stroke. The swing stays a Hit and keeps its lunges and windows. `Shots.resolve` applies the intent at contact, and the forecast uses the same path. The movement stick aims through the same command fields as the keyboard, with a gradual depth. `ReturnInput` plants the feet on a hold or a swipe, which matches the forecast’s braking. `Footwork.carried` stores a direction held on press so a run is not read as an aim. `Footwork.held_aim` keeps an aim from becoming movement just after contact. Defense against a smash starts on press, keeps following both thumbs and leaves the feet free. A touch release commits the last swipe and stick samples, including any change on finger-up. The game sends charge feedback to the web ring through the active gesture object. The [landing forecast](../src/simulation/charge_forecast.gd) brakes a private copy of the player's motion, predicts the first legal contact, and resolves the same shot and drag model as play. Only the local HUD reads this prediction. It cannot hit or steer a shuttle. An action represents a single request, such as a smash. Only the simulation decides whether contact succeeds.

Each MatchFrame copies the active players, shuttle, service, point history, launch speed and HUD state. The view animates the athletes and captures their joint transforms and shuttle orientation in the same frame. Playback restores those poses without advancing the simulation. Changing a camera or mesh cannot change a point.

In debug builds, **F8** toggles the [tactics overlay](opponents.md#inspecting-a-rally). For singles the match controller copies the CPU’s current estimates into `MatchFrame.SinglesPlan` only while the inspector is enabled. The overlay projects those values through the active camera. It never asks the CPU to choose again or consumes a gameplay random number.

The simulation is a Godot `RefCounted` object. Headless tests can construct it directly, issue commands and inspect state without creating a court scene. For repeatable experiments, keep the build, configuration, seed, tick rate and input sequence fixed. Cross-platform bitwise determinism is unverified.

The simulation projects the incoming flight using the same drag and tape model. Both the [return guide](game-design.md#learning-the-timing) and human swing eligibility use the same centre and radius. The queue clock starts on the swing request, including release for a charged shot. While inside, the simulation ignores the ordinary deadline and still checks swept contact each tick. For grounded returns, waiting beyond 150 ms progressively reduces quality by up to 32 percentage points at 650 ms. The charge forecast applies the same penalty to the projected landing. The floor ring counts down to the estimated opening from its centre. StrokeAvailability checks the player's actual position and jump, including the network lead when present. It tests both continued movement and braking before suggesting an early tap. For a forward pickup it also runs the approach and lunge on a private copy of the player. The guide, charge forecast and live selector use Lineup.auto_plan to read the player’s style and last stroke, partner readiness and visible opponent motion. Shots.automatic uses the resulting snapshot without advancing the match or consuming a random sample. A proposed net kill is tested with the drag solver before contact penalties and placement spread. The guide and simulation use the same Hit window and shot selector. The guide estimates a stroke at the predicted contact. Only the simulation resolves it at actual racket contact. The guide never queues inputs or moves a player.

A caller driving the match at 60 Hz gets two bounded intervals. A net or racket event splits an interval, then the simulation uses its remainder. The [flight checks](physics.md) cover both rates. Different input sampling schedules can still change timing. The player and CPU share flight, swept reach and contact ordering.

## Match boundaries

[Training](training.md) sets up a feed, scales practice time and evaluates the resulting shot. The [tour](progression.md) supplies a fixture and records its winner through the match-finished signal. It has no authority over individual points. Display preferences and season results use separate files under `user://`.

[Network play](network.md) passes both sides through the same command decoder. The host supplies a seed and format. Online singles uses a same-origin WebSocket relay for room membership, ordered records and rematch votes. The relay never simulates a point. The guest camera and input axes turn together, keeping the simulation in host coordinates. LAN peers continue to use TCP and a shared camera orientation. Both peers stop at a missing frame and can catch up once it arrives. A state mismatch ends the session. Only visible flight and public movement inform the delayed shot prompt.

[Online doubles](network.md#online-doubles) uses a separate /doubles endpoint. The server owns seats, settings, the seed, readiness, the order of frames, reconnect tickets and rematch votes. Each client runs the same `step_four` call with athlete IDs in Player 1 through Player 4 order. An empty command is a human standing still. A null slot enables the seeded CPU. Only the presentation layer rotates Team B’s camera and translates local input into shared court coordinates. Player-specific guides read from the local seat. The simulator owns partner calls, handoffs, service and score.

The [Mac build](packaging.md) stages only the game, assets and project data, then verifies the exported pack independently of the checkout. The editor cache, tests, Blender sources and save files stay outside the app.

The return target records the shuttle peak and samples descending positions above standing reach. The HUD, charge forecast, queued player swing and AI all use the same takeoff calculation. It uses the hitter’s simulation clock, the receiver’s stopping point and the athlete’s jump arc. The HUD accounts for input delay. Eligibility is checked each tick. Manual Smash plants at the current in-circle position on press. The simulation retains approach speed through release for the shot quality calculation, forecast and peer state check. A successful launch commits Hit to a smash. Jump timing uses the distance in time between the tap or release and the shuttle peak, with 40% of the grounded timing penalty. No separate jump input travels over the network.

The [browser build](web.md) uses the existing Godot court and simulation. The static launcher owns loading, canvas focus and fullscreen. Browser menus hide raw TCP and native quit actions.

Court seats use stable A1, B1, A2, B2 order. The simulation's Seats helpers map seats to teams and partners. Roster profile IDs are independent of seat IDs. A prompt carries actionability, a suggested shot and the hit window separately from its text. The guide reads these values even when the displayed language or key labels change.

StrokeAvailability estimates the return options from visible flight and continued or braking movement. The prompt layer formats those options. The charge forecast and live match share Movement.racket_fraction, Shots.launch and the planted hit window. Predicted contact time includes the network lead, while the grounded queue penalty starts when release reaches the simulation.
