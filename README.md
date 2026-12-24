# Smash Hits

A 3D badminton game built with standard Godot 4.8, typed GDScript and original Blender models. Play on Court 01 in singles, four doubles divisions, practice, a three-event tour or two-player matches.

| Doubles on Court 01 | Singles replay at half speed |
| :---: | :---: |
| [![Four players in a doubles rally with a green timing ring at the near player's feet](docs/screenshots/doubles.png)](docs/screenshots/doubles.png) | [![A 324 km/h smash crossing the net in the tracking camera view](docs/screenshots/replay.png)](docs/screenshots/replay.png) |

[What’s new in v1.0](CHANGELOG.md)

## Start a rally

[Play Smash Hits](https://smash-hits.fly.dev/). Click **Play now** and press **Enter** four times for singles. For online singles, select **Play → Online multiplayer → Singles → Create room**, choose the format and create the room. Share the six-character code privately. Your friend selects **Play → Online multiplayer → Singles → Join room**, types the code and presses **Enter**. See the [browser guide](docs/web.md) for setup.

Open **Practice → Free rally**, choose **Singles** or **Doubles**, pick your players and select **Start rally**. CPU players aim clears and lifts toward the middle. In doubles, opponents feed your lane and can play a drop when you move up. The shot count includes the serve. Service rotates normally, but there is no score limit. Restart to reset your best rally.

For [local doubles](docs/network.md#local-doubles), choose **Play → Local multiplayer**. Choose **Doubles together** or **Doubles versus** and pick an athlete for each keyboard. On Mac, **Controls** switches between one shared keyboard and two separate keyboards.

For [online doubles](docs/network.md#online-doubles), choose **Play → Online multiplayer → Doubles → Create room**. Friends join from the same doubles menu with your code. Choose seats, then everyone selects **Ready up**. The host selects **Start match**. A CPU takes any remaining seat.

Open **SmashHits.app** in the local `build` folder if you have the Mac build. From a source checkout, import [project.godot](project.godot) into the standard Godot editor and press **F5**. Blender is only needed for editing the models.

1. Press **Enter** four times to start singles. For a shorter game, choose **Format → Quick 11** before starting.
2. Tap **Space** for a flick, hold it for 0.5 seconds and release for a high serve, or use **K** for a short serve. Hold either key, aim with **WASD**, then release to serve at the marker. Take a step toward centre, then use **WASD** to move into the return ring. Release the movement keys to brake as you enter it.
3. Inside the return circle, tap a shot or release a charge to queue it. A solid mint ring means the shot will wait for contact while you stay inside. Better timing gives you a stronger return. For a high return, hold **Space** for automatic selection or **J, K, L, I or O** for a specific shot. Aim with **WASD** and watch the [landing marker](docs/game-design.md#charging-a-return) on the other side. **Release the shot key** when the cue turns mint. For fast drives and smashes, [move toward the line and tap Space](docs/game-design.md#timing-a-hit) to defend. For a short drop, tap **Space** to return or **J** to lift. Hold **W** to approach from farther back. Near the net you can stand still and hit on key-down.
4. Press **Esc** to pause. If you need more time to learn the swing, choose **Practice → Training drills → Practice speed → 50%**. For placement drills, aim at the gold ring. In Dives, stay centred until **NOW** and press the displayed direction with **Space**.

## Controls

Use the arrow keys to move through menus or change a setting. **Enter** selects and **Esc** goes back. You can also click a menu item.

| During play | Keys |
| --- | --- |
| Move | WASD, hold a direction to sprint automatically |
| Fine positioning | Hold Shift while moving for smaller steps. On a shared keyboard use Left Shift with WASD and Right Shift with the arrows. |
| Aim during a swing | A / D left or right, W / S deeper or shorter |
| Aim a serve | Hold Space or K, aim with WASD, release |
| Receive, quick Hit or continue | Tap Space |
| Plant, aim and swing | Hold Space or a manual shot key, aim with WASD, release on mint |
| [Automatic jump smash](docs/game-design.md#jump-smashes) | Stop in the ring and tap or release L or Space as the shuttle peaks |
| [Dive](docs/movement.md) | Move toward a low shuttle beyond lunge range and tap Space. Release the direction for neutral aim in matches. |
| Call Mine / Yours in online doubles | Q / E |
| Short serve | K |
| Backhand flick serve | Tap Space |
| High serve | Hold Space for at least 0.5 seconds, then release |
| Clear or lift, drop or net shot, smash | J, K, L |
| Drive, slice | I, O |
| Return guide | Settings → Return guide |
| Inspect singles or doubles tactics in debug builds | F8 |
| Mute | M |
| Pause, restart a friendly or drill | Esc, R |
| Replay the last point | T |
| Replay camera, speed, pause or resume | C, Space, P |
| Seek in replay, step one tick while paused | ← and → |
| Return from replay | T or Esc |

Before the first serve in a singles friendly, **F** changes format, **C** changes a Default opponent’s style and **V** changes difficulty. The [two-player guide](docs/network.md) lists separate keys for a shared keyboard and explains how to host or join on a trusted private network.

## Modes

- **[Players](docs/players.md)** lets you choose eight named athletes or Default. Click the arrows on a court card, or press **Tab**, move with the arrow keys and press **Enter** to edit. Changes save automatically.
- **[Singles](docs/opponents.md#singles)** offers five opponent styles, three difficulty levels and three [scoring formats](docs/rules.md). Watch for a fast drop if you stay deep. On Normal and Hard, the CPU learns which corners give you trouble during the match.
- **[Doubles](docs/doubles.md)** offers the same styles, levels and formats. Choose **Men’s Doubles**, **Mixed Doubles**, **Women’s Doubles** or **Open** under **Division**. Your teammate covers the net when you attack from the back and defends beside you after a lift.
- **[Training](docs/training.md)** runs eight feeds of clears, drops, smashes, footwork or dives. Each drill has three speeds.
- **[World tour](docs/progression.md)** saves after each completed fixture. Reopen the tour to resume the draw. On macOS the season and settings normally live in `~/Library/Application Support/Godot/app_userdata/Smash Hits/` as `tour.json` and `settings.cfg`.
- **[Multiplayer](docs/network.md)** supports private singles and doubles rooms with two to four players. On Mac, [Two keyboards](docs/network.md#two-keyboards-on-mac) lets both players use WASD and identical shot keys. Singles and doubles support a shared keyboard. Singles also supports a private LAN on Mac. Online rooms use secure WebSockets. LAN games use unencrypted TCP.

## Develop on macOS

Open the project folder in Zed. Run the commands below from that folder. The first builds the editor import cache, the second runs the tests, and the third launches the game.

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --import
"$GODOT" --headless --script test.gd
"$GODOT" --path .
```

Use [match.tres](data/match.tres) in the Inspector for court dimensions, flight, movement and shot profiles. The original prototype is preserved at Git commit `76b5ce6`.

- [Design and shot choices](docs/game-design.md), [footwork](docs/movement.md), [flight](docs/physics.md) and [opponents](docs/opponents.md)
- [Replay](docs/replay.md), [audio](docs/audio.md), [art direction](docs/art-direction.md), [arena](docs/arena.md) and [athletes](docs/athletes.md)
- [Architecture](docs/architecture.md), [contributor guidance](AGENTS.md) and [roadmap](docs/roadmap.md)
- [Performance tests](docs/performance.md) and [building a Mac app](docs/packaging.md)
