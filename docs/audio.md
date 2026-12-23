# Match audio

`src/presentation/audio/match_audio.gd` is a presentation node. Give it one event per contact or footfall. Position arguments use Godot court metres with the human on +Z.

| Event | Sound |
| --- | --- |
| `impact(kind, speed_mps, point)` | A light pop for net shots, a firm tap for drives and a sharp crack for smashes. Use the resolved stroke and launch speed. |
| `floor_hit(point)` and `net(point)` | A cork tap followed by skirt rustle, or a muted cord rattle. |
| `step_at(point, sprint)` | One footfall. Some fast steps add a rubber scuff. |
| `point_won(human, game_over, match_over, strokes)` | A small delayed reaction that builds with rally length. Game and match endings get longer applause. |
| `ui(accepted)` | Short, distinct select and back tones. |

Use `stop_all()` on restart. It stops this node's voices and resets its private variation seed. Use `set_enabled(false)` to silence the node, including menu cues. Calling it before the node enters the tree defers sample preparation until sound is enabled. No global audio settings change.

## Sound design

The [court samples](../assets/audio) are original OpenAI Sound effects generated for Smash Hits. Four source takes cover racket strikes, hard smashes, shuttle landings and shoes. The game includes trimmed, filtered and layered 24 kHz mono PCM edits. No third-party recordings or sample libraries were used. Keep WAV import compression disabled because the mixer reads signed 16-bit samples directly.

The bank prepares three stereo positions per court sample, with a small reduction in level at the far end. Drives, clears and smashes alternate between two takes each. Steps and floor taps rotate through three. Their recorded tails bypass the procedural echo. The net, crowd and menu cues still use seeded synthesis.

Seven reusable players let two racket tails overlap while reserving separate voices for court contact, each player's shoes, the crowd and menus. Pitch and gain vary slightly on playback with a separate random stream from the simulation.

`tests/audio.gd` checks sample repeatability, levels, stereo balance, bounded playback, mute and restart behavior. For a listening check, compare a soft net shot with a smash, let a rally end, then restart during applause and confirm it stops.
