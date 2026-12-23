# Roadmap

All thirteen phases have passed their local exit checks on an Apple M5 Mac. The local build is for playtesting. Testing on another Mac, public distribution signing and notarization remain separate release work.

| Phase | Exit check |
| --- | --- |
| 0 · Foundation | Serve, return, score and restart after separating the simulation and view. Run headless regressions. |
| 1 · Flight | Verify [reference trajectories](physics.md), swept contacts and net crossings at 60 and 120 Hz. |
| 2 · Movement | Accelerate, lunge and recover within court and reach limits. |
| 3 · Shots | Select shots by timing, balance and available contact height. |
| 4 · Rules | Complete a singles match with service, line calls, deuce and game transitions. |
| 5 · AI | Play a five-minute singles session against distinguishable tactical opponents. |
| 6 · Art | Play on an exported Blender court with rigged athletes. |
| 7 · Animation | Match footwork and swings to simulated contact on both sides. |
| 8 · Presentation | Start, follow and finish a match with menus, sound and replay. |
| 9 · Progression | Train, enter tournaments and resume a saved career. |
| 10 · Doubles | Complete a four-player match with partner coverage and service rotation. |
| 11 · Multiplayer | Validate shared-keyboard play and two [network peers](network.md) under delay on loopback. |
| 12 · Release | Meet [frame budgets](performance.md) and verify local and standalone [Mac builds](packaging.md) on target hardware. |

## Repeating the checks

From the project root, run `godot --headless --script test.gd` with the standard Godot 4.8 executable. The CLI reports cover 540 flight cases, a complete scripted rally, 60 paired five-minute AI sessions, two-peer transport and a playable lobby. The graphics benchmarks time real rendered frames separately.

| Report | Command after `godot --headless --script` |
| --- | --- |
| Profile balance across 54 matches | `tools/profile_report.gd` |
| Flight and contacts | `tools/flight_report.gd` |
| Doubles, independent and paired play | `tools/doubles_report.gd -- matrix` and `tools/doubles_report.gd -- matrix pair` |
| Single session | `tools/rally_report.gd` |
| Singles styles, difficulty, shot mix and fatigue | `tools/rally_report.gd -- matrix` |
| Private singles and doubles rooms with the [relay](web.md#local-online-playtest) running | `tools/room_report.gd` and `tools/four_report.gd` |
| Host and guest match | `tools/network_report.gd` |
| Menus, stalls and disconnects | `tools/lobby_report.gd` |
| CPU budgets | `tools/performance_report.gd -- --check` |

For the [singles AI](opponents.md#singles) playtest, toggle **F8** in a debug build. Check that the CPU follows a good smash forward, covers the straight return after a clear and looks for a lift after a drop. On Hard, repeat straight smashes from a wide position across several points. Check the player habit and recovery markers, then restart the match and verify that the habit resets.

For the next playtest, compare first-time players' timing at full and half practice speed, try two physical Macs over a private network, and check the universal app on Intel hardware. Keep any failing match seeds with the regression tests.
