# Match audio

`src/presentation/audio/match_audio.gd` is a presentation node. Give it one event per contact or footfall. Position arguments use Godot court metres with the human on +Z.

| Event | Sound |
| --- | --- |
| `impact(kind, speed_mps, point)` | Cork compression, a short burst of noise and ringing strings. Use the resolved stroke and launch speed. |
| `floor_hit(point)` and `net(point)` | A cork tap followed by skirt rustle, or a muted cord rattle. |
| `step_at(point, sprint)` | One footfall. Some sprinting steps add rubber squeak. |
| `point_won(human, game_over, match_over, strokes)` | A small delayed reaction that builds with rally length. Game and match endings get longer applause. |
| `ui(accepted)` | Short, distinct select and back tones. |

Use `stop_all()` on restart. It stops this node's voices and resets its private variation seed. Use `set_enabled(false)` to silence the node, including menu cues. Calling it before the node enters the tree defers synthesis until sound is enabled. No global audio settings change.

## Sound design

`sound_bank.gd` generates all sounds from scratch with damped sine waves, filtered noise and seeded timing. There are no recordings, external assets or additional dependencies. Court sounds include short, irregular room reflections. Position uses three stereo balances and a small reduction in level at the far end. The listener stays behind the human player.

One enabled match builds 14 cues once, using 1,194,240 bytes of 24 kHz stereo 16-bit PCM including position variants. Seven reusable players let two racket tails overlap while reserving separate voices for court contact, each player's shoes, the crowd and menus. Pitch and gain vary slightly on playback with a separate random stream from the simulation.

`tests/audio.gd` checks sample repeatability, levels, stereo balance, bounded playback, mute and restart behavior. For a listening check, compare a soft net shot with a smash, let a rally end, then restart during applause and confirm it stops.
