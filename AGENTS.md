# Working on Smash Hits

Read [the architecture](docs/architecture.md) and the relevant [roadmap phase](docs/roadmap.md) before changing gameplay.

- Use typed GDScript. Keep scene nodes, keyboard polling, wall clocks and rendering out of the simulation.
- Use metres, seconds and radians internally. Keep tuning values in resources under `data/`. Treat shared resources as read-only during a match.
- Seed gameplay randomness per match. Preserve the ability to run multiple independent matches without a window.
- Keep state local to the match. Introduce a global singleton only for a documented application-wide responsibility.
- Install GDToolkit with `uv tool install gdtoolkit==4.8.0`. After GDScript changes, run `gdformat .` from the project root, then ensure `gdformat --check .` and `gdlint .` both pass before running Godot tests.
- Run `godot --headless --script test.gd` from the project root after code changes. On macOS the executable may be `/Applications/Godot.app/Contents/MacOS/Godot`. Add a regression test for each gameplay bug. For presentation or control changes, also play a rally and check restart.
- Keep the game playable between changes. Update the relevant design notes when behavior, boundaries or assumptions change.
- Record provenance and license information for external assets. Keep editable Blender sources outside Godot import scanning and commit runtime exports separately from generated caches.
- Profile before introducing native code or Rust. Record the measured bottleneck and repeat the same workload after optimizing.
