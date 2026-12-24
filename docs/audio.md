# Match audio

`src/presentation/audio/match_audio.gd` is a presentation node. Give it one event per contact or footfall. Position arguments use Godot court metres with the human on +Z.

| Event | Sound |
| --- | --- |
| `impact(kind, speed_mps, point)` | A light pop for net shots, a firm tap for drives and a sharp crack for smashes. Use the resolved stroke and launch speed. |
| `floor_hit(point)` and `net(point)` | A cork tap followed by skirt rustle, or a muted cord rattle. |
| `step_at(point, speed, seat, net_lunge)` | Only a lunge ending at or inside the short service line gets a squeak. |
| `point_won(human, game_over, match_over, strokes)` | Applause builds with rally length. Rallies of 12 strokes or more and game or match wins add quiet cheering. |
| `ui(accepted)` | Short, distinct select and back tones. |

Use `stop_all()` on restart. It stops this node's voices and resets its private variation seed. Use `set_enabled(false)` to silence the node, including menu cues. Calling it before the node enters the tree defers sample preparation until sound is enabled. No global audio settings change.

## Settings and samples

Settings → Effects, Crowd and Menu sounds adjust the three groups independently in 10% steps. Effects covers racket, floor, cord and shoe sounds. Changes apply to active voices and persist under the audio section of settings.cfg. Master mute preserves the three values.

[Court mix](../data/court_mix.tres) sets playback gain, pitch, variation, pan, distance falloff and footstep thresholds. To add a take, put a 24 kHz mono 16-bit PCM WAV under assets/audio and append its filename without the extension to the cue’s PackedStringArray in samples. Keep at least one file per listed cue. For example, adding smash2.wav and appending "smash2" to the smash list enables a third rotating smash. Record its source and license below. Rebuild the app to include changes.

A new shot cue also needs a stroke mapping in impact_mix.tres. Recordings for cord, select, back, applause or ovation override the corresponding procedural cue. Each match tracks stride distance and plays footfalls separately for seats A1, B1, A2 and B2, skipping airborne players. Restart clears all four distances.

## Sound design

Each match owns a CourtAudio node. It detects events from frames and inherits playback management from MatchAudio, which owns voice allocation, mute, restart and variation. SoundBank loads and prepares the samples once on first enable. Playing a shot only selects a cached stereo stream and sets gain and pitch.

[Impact mix](../data/impact_mix.tres) maps strokes to cues and sets gain and pitch limits. The manager reads this shared resource without modifying it. Resolved launch speed controls pitch linearly and gain on a square-root curve up to 82 m/s. Net shots and blocks get an additional level reduction. Drives, clears and smashes alternate two takes each. Steps and floor taps rotate through three. The mixer adds no echo. Smashes retain a little recorded hall ambience.

## Recording credits

The [runtime edits](../assets/audio) use 24 kHz mono signed 16-bit PCM with import compression disabled. Racket edits use the following [CC0](https://creativecommons.org/publicdomain/zero/1.0/) sources. Non-smash racket edits last 160 ms.

- [Joseph Sardin, BigSoundBank 0537](https://bigsoundbank.com/badminton-racket-shuttlecock-s0537.html) supplies hits one and two for drives, and three for clears. Alternate takes and soft cues blend hits.
- [14FPanskaBubik_Lukas, Badminton hit](https://freesound.org/people/14FPanskaBubik_Lukas/sounds/418533/) supplies the net touch and the softer layer in serves, blocks, drops and slices.
- [JW_Audio, Badminton Racquet](https://freesound.org/people/JW_Audio/sounds/838766/) adds swing to slices, drives and clears.
- [13FPanska_Marval_Lukas, Badminton.wav](https://freesound.org/people/13FPanska_Marval_Lukas/sounds/379325/) supplies Hall Smash A and B at approximately 4.95 and 6.3 seconds. Both preserve the first 55 ms and ease the tail down by 3 dB by 190 ms. All Freesound edits use HQ MP3 previews.

- The shoe layers use conradts’ [quick](https://freesound.org/people/conradts/sounds/190556/), [medium](https://freesound.org/people/conradts/sounds/190555/) and [long](https://freesound.org/people/conradts/sounds/190558/) basketball shoe squeaks. Regular strides and midcourt lunges use plain footfalls, even at sprint speed. At the end of a net lunge, the peak approach speed selects one squeak. The medium and long versions start at 3.2 and 5.5 m/s. The front court extends 1.98 m from the net under standard rules. Walking and sprinting gains are 0.003185 and 0.004976. Net lunges use separate gains of 0.008 and 0.0125.
- [BigSoundBank, Applause from 40 People #4](https://bigsoundbank.com/applause-from-40-people-4-s3520.html) supplies 1.65 s and 3.85 s edits from the MP3. The longer edit layers [HowardV’s small crowd cheering](https://freesound.org/people/HowardV/sounds/264377/) at one tenth of its normalized peak, fading before the claps end. Both play through Crowd.

The underlying footfalls and floor taps are original OpenAI Sound effects generated for Smash Hits. Net and menu sounds use seeded synthesis.

Nine reusable players let two racket tails overlap while reserving separate voices for court contact, each player's shoes, the crowd and menus. Pitch and gain vary slightly on playback with a separate random stream from the simulation.

`tests/audio.gd` checks sample repeatability, levels, stereo balance, bounded playback, mute and restart behavior. For a listening check, compare a soft net shot with a smash, let a rally end, then restart during applause and confirm it stops.
