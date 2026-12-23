# Singles performance

Run the [benchmark](../tools/performance_report.gd) from the source checkout. Close the editor's running game and keep the benchmark window visible. Leave controls alone until each run exits. Run the commands separately on the same machine and power setting.

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot

"$GODOT" --headless --script tools/performance_report.gd -- --check

"$GODOT" --windowed --resolution 1280x800 --disable-vsync --audio-driver Dummy \
  --rendering-method gl_compatibility --script tools/performance_report.gd -- --hz=60 --check

"$GODOT" --windowed --resolution 1280x800 --disable-vsync --audio-driver Dummy \
  --rendering-method gl_compatibility --script tools/performance_report.gd -- --hz=120 --check
```

Each workload runs one separate warmup, then three measured rallies. Add `--runs=10` after the separator for a longer sample. The benchmark opens [singles.tscn](../scenes/matches/singles.tscn) directly. It keeps menu, career, network and settings persistence out of the run. The dummy audio driver lets sound events execute silently.

## Workload

All runs replay [the scene test's key changes](../tests/scene.gd) at 120 simulation ticks per second, with the fixed test seed 178 and fixed match camera. Each rally lasts 1,088 ticks including high-serve preparation. The serve, two clears, drop, net shot, lift and smash finish 1–0 in the right rear court. A divergent finish invalidates the run. Replay buffers are populated during warmup and reused on restart.

- **Simulation tick** times `Game.step` after sampling controls.
- **Scene tick** times the match controller's physics callback, including control polling, simulation, replay capture, athlete poses, shuttle, hints, HUD and sound requests. Automatic physics callbacks are disabled so each command advances exactly once. Key event injection and restart are outside both tick timers.
- **Graphics frame** measures elapsed wall time between successive engine process frames, including the prescribed ticks, event delivery, drawing, driver waits and benchmark instrumentation. It checks the frame count, framebuffer dimensions and positive draw calls. The 60 fps profile advances two ticks per draw and the 120 fps profile advances one. The renderer runs uncapped, so the rally can finish faster than real time. Reported fps is throughput, independent of the panel's refresh rate. These measurements cannot isolate GPU time or display latency.

Timing uses a monotonic microsecond clock. The report pools measured intervals, uses nearest-rank percentiles and gives the zero-based tick of the slowest sample. For a frame containing two ticks, it names the first. Frame count, mean, p95, p99, maximum and over-budget count help distinguish sustained load from brief stalls. Static memory covers Godot allocations. Driver-reported memory can overlap other counters. An unavailable counter prints `n/a`.

## Provisional Mac budgets

| Timed interval | Mean and p95 limit | p99 limit |
| --- | ---: | ---: |
| Simulation tick | 0.500 ms | 0.750 ms |
| Scene tick | 2.000 ms | 3.000 ms |
| 60 fps frame | 16.667 ms | 25.000 ms |
| 120 fps frame | 8.333 ms | 12.500 ms |

The 60 fps profile is the baseline. Its two scene ticks get 4 ms of a 16.67 ms frame, leaving room for rendering and other engine work. The 120 fps profile is a separate stretch target. Warmup, scene setup and memory are reported separately. Use `--check` to exit with code 2 on a budget miss. Without it, a valid report exits with code 0. Invalid options or an invalid rally or rendering sample exit with code 1.

## Local baseline

Measured on Apple M5, macOS 27.2.1, official Godot 4.8 stable, OpenGL 4.1 Compatibility at 1280 × 800. Each measured row passed its budget. Times are milliseconds.

| Workload | Samples | Mean | p50 | p95 | p99 | Max |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Headless simulation tick | 3,120 | 0.008 | 0.006 | 0.008 | 0.037 | 0.417 |
| Headless scene tick | 3,120 | 0.052 | 0.050 | 0.059 | 0.084 | 0.582 |
| Scene tick during 60 fps profile | 3,120 | 0.062 | 0.063 | 0.076 | 0.096 | 0.705 |
| 60 fps frame | 1,560 | 1.971 | 1.750 | 3.788 | 4.013 | 5.116 |
| Scene tick during 120 fps profile | 3,120 | 0.070 | 0.067 | 0.081 | 0.107 | 0.593 |
| 120 fps frame | 3,120 | 1.912 | 1.695 | 3.778 | 4.073 | 5.920 |

Both measured graphics runs had zero late frames, 132–137 draw calls and 631,354–635,752 primitives per frame. Godot static memory was 70.6–70.7 MiB. The renderer reported 58.7 MiB including 42.0 MiB of textures and 16.7 MiB of buffers. These results include the full arena and recording each athlete's joint poses in the replay history.

## First draw and menu transitions

The direct singles benchmark loaded its scene in about 120 ms. Its first warmup draw took 692 ms at 60 and 681 ms at 120. The first draw includes graphics setup and shader compilation. It runs before the timed rallies.

The [startup report](../tools/startup_report.gd) runs the whole title and starts singles and doubles in the same process. It uses game defaults and empty save paths. It measures engine time through the first title draw, then elapsed time between accepting Start match and the next completed draw. These local timings depend on driver and cache state.

```sh
"$GODOT" --windowed --resolution 1280x800 --disable-vsync --audio-driver Dummy --script tools/startup_report.gd
```

With Godot Compatibility, preparing the first court behind the splash reduced the initial singles transition from about 164 ms to 16–17 ms. This moves some work into startup. The title took 1.33 s including initial game setup. The subsequent transition to doubles took 4.7 ms. In separate tests on the same Mac, the first uncached Metal Mobile and Forward+ runs took about 9 and 11 seconds respectively to draw the title. Warm starts were much faster. Compatibility remains the project's tested default.

Repeat on other hardware before treating these numbers as minimum system requirements.
