# Instant replay

Press **T** during a rally or after a point. Up to twelve seconds of the current point are available until the next serve. **Esc → Instant replay** also works in an offline match shared on one keyboard. Playback is silent and holds the live score and clock. Online peers cannot pause each other.

| Control | Replay action |
| --- | --- |
| C | Cycle through sideline, overhead, tracking and end court |
| Space | Switch between normal and half speed |
| P | Pause or resume playback |
| Left or right | Seek one second, or advance one recorded tick while paused |
| T or Esc | Return to the match immediately |

Use the sideline view to check a net crossing. From overhead, both halves have the same scale. A gold ring marks the cork on a completed landing, including a fault outside the lines. For a close look at a stroke, select tracking and pause just before a hit. Step through the contact and look for a mint ring at the racket. A fast smash can travel a visible distance in the remainder of that tick.

## Implementation

[Replay](../src/presentation/replay.gd) stores up to 1,440 [frames](../src/presentation/match_frame.gd) in a ring buffer. Each frame includes the shuttle orientation and each athlete's animated bone transforms. [Playback](../src/presentation/actors.gd) writes directly to the displayed skeleton. The live animation state stays untouched. This keeps the player's stride, racket angle and shuttle rotation identical when seeking or changing cameras.

The [tracking camera](../src/presentation/match_camera.gd) uses a weighted sample of the recorded flight on either side of the selected instant. The return guide is hidden during playback. The contact and landing marks come from the recorded simulation, independent of the view or playback speed.

[Tests](../tests/replay.gd) cover buffer wraparound, seeking, changing camera, freezing play, toggling speed, service contact, exact pose recovery, automatic exit and restart.
