# Multiplayer

## Online singles

Open [Smash Hits](https://goldspanlabs-smash-hits.fly.dev/) in a desktop browser on each computer. Keep the game in the foreground. Choose your athlete under **Multiplayer → Players** before entering a room.

1. The host selects **Create room**, chooses the format and confirms. Share the six-character code with one friend. Anyone with the code can take the guest slot. Empty rooms expire after five minutes.
2. The guest selects **Join room**, types the code and presses **Enter**. The host plays mint and serves first. The guest plays gold. Each sees their own athlete at the bottom. Both use W to move toward the net or aim deep, D to move or aim right, and Space to serve or hit.
3. **P** in the browser or **Esc** on Mac opens the disconnect menu. The match continues. At match end both players must press **Space** for a rematch. Pressing it once requests a rematch, and the other player can accept or leave.

A disconnect ends the room. Create a fresh room to play again. No accounts, public matchmaking, ranked results or reconnects are involved. Use the same build on both devices, preferably two browsers, since different native physics builds can disagree.

The [relay](../tools/relay/main.go) pairs two sockets using CREATE and JOIN. ROOM returns the code and START triggers the host handshake. Each client runs the match and validates its peer's records. The server forwards commands and coordinates consent with REMATCH, OFFER and AGAIN. Fresh handshakes delimit rounds so commands still arriving from the old match cannot enter the new one. Input validation and state checks cannot prevent a modified client from cheating. The relay holds up to 128 rooms in memory and closes each connected room after two hours, including rematches.

## Share a keyboard

Choose **Multiplayer → Share a keyboard**, select a format and start the match. Both players move in screen directions. Each player's stamina appears under their name. The serving player has a dot next to their score. Press **Esc** for replay, controls, settings or a restart. Switching away pauses a shared match.

| Action | Mint, near | Gold, far |
| --- | --- | --- |
| Move and aim | WASD | Arrow keys |
| Sprint | C | N |
| Aim deeper or shorter | W, S | ↓, ↑ |
| High serve, tap to Hit or hold to charge | Space | Enter |
| Jump | V | B |
| Short serve | G | K |
| Clear, drop, smash | F, G, H | J, K, L |
| Drive, slice | R, T | I, O |

Hold your Hit key or any manual shot key to plant, aim with your movement keys and release to strike. Shared players see the current receiver’s marker. Online, only the returning player sees their marker.

For quick taps, hold the movement keys toward the target until contact. For example, Mint plays deep right with W + D and Gold with ↓ + →. Release the keys to aim down the middle at the shot’s normal depth. On serves, use left or right to adjust placement in the diagonal service box.

## Host and join on a private LAN

On the first Mac, choose **Multiplayer → Host a match**, select the address and format, then **Start hosting**. On the other Mac, choose **Join a match**, type the displayed address, press Enter to select **Connect**, then Enter to connect. Each player uses the [standard controls](../README.md). Esc opens a disconnect menu while the match continues. Replay and restart are unavailable during a network match.

Use the same game build on both sides. The host plays the near side and chooses the singles format. The guest plays the far side. Both see the same court, so W moves toward the back of the screen and D moves right for both players. During a swing, the host aims deep with W and the guest aims deep with S. After the result, either player can start a rematch.

Networking starts only when a player hosts or joins a match. The default address is `127.0.0.1` on TCP port `28427` for two instances on one computer. For a trusted private network, the host can bind a specific local IPv4 address in `10.x.x.x`, `172.16.x.x` through `172.31.x.x`, or `192.168.x.x`. The guest connects to the same address. A host accepts one peer and stops listening. The connection carries unencrypted game commands and has no account authentication.

## Timing and recovery

[Lockstep](../src/network/lockstep.gd) schedules commands 12 ticks ahead for online rooms (100 ms at 120 Hz) and six ticks ahead on LAN (50 ms). Each queue starts with neutral frames for that duration. Both peers apply the same decoded commands in frame order, including their own movement and aim. When a command is missing, both athletes and the shuttle wait. Play resumes automatically once both commands for that frame are available.

A delayed peer can process one extra tick per poll when more than two frames behind. The extra sample continues held movement, aim and sprint with a continued hold if appropriate, otherwise with an empty action. Every simulated tick still requires the other player's actual command. A short pause can recover without replaying a serve or swing.

The stroke hint projects the visible flight, jump and current movement through the input delay and the applicable [Hit or manual window](game-design.md#timing-a-hit). A sudden change of direction can change which shots are reachable. The simulation checks actual contact starting when the command arrives. Player profiles use ruleset 9, so both peers need the updated build.

A LAN host waits for a guest until cancelled. After connecting, eight seconds without a complete record ends the session. Disconnects, incompatible versions, invalid commands or mismatched state end play. Start a new session to reconnect.

## Controller integration

1. Create a [Session](../src/network/session.gd). Call `open_room(url, code, mode, athlete_id)` with an empty code to create or a six-character code to join. For LAN, call `host(seed, mode, port, address, athlete_id)` or `join(address, port, athlete_id)` from a user action. Show `status` if the call returns an error.
2. Call `poll(dt)` every physics tick. Once `ready`, create one `Match.new(link.seed_value, null, link.mode, 1, 0, Match.Kind.VERSUS, Match.Lineup.Pair.OPEN, link.profiles)`. Both copies must use identical simulation settings.
3. Only consume a pending button press when `wants_input` is true. Filter local menu and restart actions. The wire accepts an empty action, serve (begin preparation during a rally), manual preparation (one command per stroke), hold, release, Hit, jump, clear, drop, drive, smash and slice. Keep polling during a stall and pass a null command until the previous sample has advanced.
4. Each successful `advance(command, game)` or `catch_up(game)` requires one `game.step_pair(1.0 / 120.0, link.near, link.far)`. Call `catch_up` only after applying a successful normal step. When `ended` is true, stop stepping and display `status`. Call `close()` when leaving.

## Protocol and checks

Each record is 20 bytes. The initial exchange confirms the protocol, ruleset, seed, scoring format, tick rate, input lead, comparison interval and both profile IDs. The interval occupies bytes 16–17. The host sets its profile at byte 18 and the guest supplies byte 19 in the reply. Both IDs must exist in the local roster. Profiles and endurance contribute to the state tag. Input records carry a 32-bit frame number, signed 16-bit movement and aim axes, a stroke ID, sprint flag and state tag. Each incoming queue holds at most 26 records online or 14 on LAN. The receiver rejects duplicate, skipped and malformed frames. Update the ruleset number when simulation changes affect playback.

Every 240 frames, both players include a 32-bit comparison of shuttle, footwork and scoring state. The check runs before applying the corresponding delayed command pair. A mismatch ends play with the sampled frame number. The comparison is a diagnostic. It cannot prove complete agreement or guarantee identical physics across platforms.

The [regular tests](../tests/network.gd) use memory only. Run `godot --headless --script tools/network_report.gd` to start two real TCP peers on a temporary loopback port. The [report](../tools/network_report.gd) compares frame histories under uneven polling, tests service and returns from both sides, and completes a Quick match and rematch transition. It also checks disconnection, deliberate divergence, timeout, fragmented records and duplicate rejection. This test exercises a single machine.

Run `godot --headless --script tools/lobby_report.gd` for a [second loopback check](../tools/lobby_report.gd) through the menus and match controllers. A session between two physical Macs still needs a separate playtest.
