# Multiplayer

## Online singles

Open [Smash Hits](https://smash-hits.fly.dev/) in a desktop browser on each computer. Keep the game in the foreground. Choose **Quick Match → Online multiplayer → Singles**. You can change your player and racket hand here before creating or joining a room.

1. The host selects **Create room**, chooses the format and confirms. Select **Copy invite link** and send it privately to one friend. Anyone with the code can take the guest slot. Empty rooms expire after five minutes.
2. The guest opens the link to start the game and join automatically with their saved player. Alternatively, select **Join room**, type the six-character code and press **Enter** or click **Connect**. Each slot accepts a letter or digit except I, O, 1 and 0. Connect becomes available when all six slots are filled. If the relay cannot find the room, the form shows “Invalid room code” in red with the rejected code and clears the slots for another attempt. The host is Player 1 and serves first. The guest is Player 2. Each sees their own athlete at the bottom. Both use W to move toward the net or aim deep, D to move or aim right, and Space to serve or hit.
3. **P** in the browser or **Esc** on Mac opens the disconnect menu. The match continues. At match end both players must press **Space** for a rematch. Pressing it once requests a rematch, and the other player can accept or leave.

A disconnect ends the room. Create a fresh room to play again. No accounts, public matchmaking, ranked results or reconnects are involved. Use the same build on both devices, preferably two browsers, since different native physics builds can disagree.

The [relay](../tools/relay/main.go) pairs two sockets using CREATE and JOIN. ROOM returns the code and START triggers the host handshake. Each client runs the match and validates its peer's records. The server forwards commands and coordinates consent with REMATCH, OFFER and AGAIN. Fresh handshakes delimit rounds so commands still arriving from the old match cannot enter the new one. Input validation and state checks cannot prevent a modified client from cheating. The relay holds up to 128 rooms in memory and closes each connected room after two hours, including rematches.

## Online doubles

Open [Smash Hits](https://smash-hits.fly.dev/) in a desktop browser on each device. Keep each game visible and use the same release on all devices. Go to **Quick Match → Online multiplayer → Doubles**. One person selects **Create room** and uses **Copy invite link** to invite friends privately. Open the link to enter the doubles lobby directly, or use **Join room** with the six-character code. Anyone with the code can take an open seat during setup.

| Players | Setup |
| --- | --- |
| Two friends against the CPU | Select **Choose seat** and sit on the same team. Players 1 and 3 form Team A. Players 2 and 4 form Team B. |
| Two players with CPU partners | Sit on opposite teams. |
| Three players | Join any three seats. The CPU covers the fourth. |
| Four players | Take all seats. Select an occupied seat to request a swap. The other player selects your seat to accept. |

Choose a **Player** before readying up. Each named athlete can appear once. Default can be repeated. The host can change the format, CPU difficulty and division. The host chooses Men’s Doubles (default), Mixed Doubles, Women’s Doubles or Open. In mixed doubles, Players 1 and 4 are men and Players 2 and 3 are women. Moving seats or changing division can reset an incompatible profile to Default. Hosts can reserve an empty seat for the CPU in **Choose seat** or reopen it to a friend.

Everyone selects **Ready up**, including the host. Team or settings changes clear readiness. Once everyone is ready the host selects **Start match**. At least two humans must join. Any open seats fill with CPU players.

- Each team faces up the screen. A triangle identifies your athlete. The four stamina bars appear by the score. The number in milliseconds under the score shows round-trip time to the relay.
- Only the designated server starts a point. A CPU server serves automatically. Only the designated receiver may return the serve. During a rally either teammate may take the shot.
- Press **Q** for **Mine!** or **E** for **Yours!** when your team is receiving during a rally. Your partner sees the call. It directs CPU coverage and the guide. Human partners keep full control.
- Use **P** in the browser or **Esc** on desktop to leave. If the host goes, another player becomes host. At the match result, each remaining human presses **Space** to rematch. At least two humans must remain.

### Reconnecting

Keep the same tab open after a brief connection loss. The game attempts to reclaim your seat for up to 30 seconds. The CPU takes over during the outage. Once caught up, you resume at a point boundary. Reloading, closing the tab or intentionally disconnecting discards the private recovery credential. A new round invalidates the previous round’s reconnect ticket. Lobby connections must rejoin by code. Deploying or restarting the Machine clears all rooms.

### Doubles timing

The [Go relay](../tools/relay/doubles.go) accepts up to 64 doubles rooms. Setup expires after five minutes and each round after two hours. The server chooses a common input buffer from the slowest lobby round-trip time plus 25 ms, rounded up to 12–32 ticks at 120 Hz. It orders input from every human into a single frame, including a mask for AI control. The [client](../src/network/four_session.gd) runs the four-player simulation locally. Delayed input can briefly stall play. Each round owns one [watchdog](../tools/relay/round.go). If a timeout completes a rematch vote, the old watchdog exits before checking any more seats. A state mismatch ends the match. The relay keeps the last 40 seconds of commands for replay during recovery and stores no persistent match state.

## Local doubles

Choose **Quick Match → Local multiplayer**. Select **Doubles together** for two humans on the near team against two CPUs. Select **Doubles versus** for a human and CPU on each side. Player 1 starts near and serves first. The HUD marks both humans as P1 and P2.

Edit a [court card](players.md) to choose an athlete. Each human card shows its keyboard assignment. With the settings list focused, press **X** or click **Swap controls** to exchange assignments. Local picks save separately for singles and each doubles division. Together and Versus share those picks, keeping Player 2 on the correct team. **Swap controls** exchanges the two keyboard assignments for the session. When pairing separate keyboards, press Space on Keyboard 1 first, then Keyboard 2. Check both assignments before starting.

Directions follow the screen. When playing together both players aim deep toward the top. Against each other, the far player aims deep toward the bottom. Only the designated player can serve or return service. CPU servers start automatically. After service either partner may return the shuttle. Pause for replay or restart.

## Two keyboards on Mac

Connect the Bluetooth keyboard to the Mac first. Choose **Quick Match → Local multiplayer**, choose a mode, switch **Controls** to **Two keyboards**, select the format and choose **Pair keyboards**. Press **Space** on each keyboard in the order shown. When both players show **Ready**, click **Start match** or press **Enter**. Press Space again to serve.

Either Shift key slows only the player using that keyboard. Both players use **WASD** to move and aim, **Space** to serve or hit, **K** to serve short and **J K L I O** for clear, drop, smash, drive and slice. Directions follow the screen, so near players approach the net with W and far players with S. Use Esc for pause, restart and replay.

If macOS asks, allow the requesting app under **System Settings → Privacy & Security → Input Monitoring**. Reopen the game if prompted and try pairing again. If a paired keyboard disconnects, reconnect it and select **Try again**. Pair both keyboards, then select **Resume match**. Restart keeps the same assignments.

## Share a keyboard

Choose **Quick Match → Local multiplayer → Singles**, select a format and start the match. Both players move in screen directions. Each player's stamina appears under their name. The serving player has a dot next to their score. Press **Esc** for replay, controls, settings or a restart. Switching away pauses a shared match.

| Action | Player 1, near | Player 2, far |
| --- | --- | --- |
| Move and aim | WASD | Arrow keys |
| Fine positioning | Left Shift with WASD | Right Shift with arrows |
| Aim deeper or shorter | W, S | ↓, ↑ |
| Tap to flick, hold 0.5 s for high, Hit during rallies | Space | Enter |
| Short serve | G | K |
| Clear, drop, smash | F, G, H | J, K, L |
| Drive, slice | R, T | I, O |

Hold your Hit key or any manual shot key to plant, aim with your movement keys and release to strike. Shared players see the current receiver’s marker. Online, only the returning player sees their marker.

For quick taps, hold the movement keys toward the target until contact. For example, Player 1 plays deep right with W + D and Player 2 with ↓ + →. Release the keys to aim down the middle at the shot’s normal depth. Hold either serve key to aim with both movement axes in the diagonal service box, then release to serve. Release Space (Enter for Player 2 on a shared keyboard) before 0.5 seconds to flick or later for high service. The short serve key always stays short. Shared players see the marker together. Over the network only the server sees it.

## Host and join on a private LAN

On the first Mac, choose **Quick Match → Online multiplayer → LAN → Host a match**, select the address and format, then **Start hosting**. On the other Mac, choose **Join a match**, type the displayed address, press Enter to select **Connect**, then Enter to connect. Each player uses the [standard controls](../README.md). Esc opens a disconnect menu while the match continues. Replay and restart are unavailable during a network match.

Use the same game build on both sides. The host plays the near side and chooses the singles format. The guest plays the far side. Both see the same court, so W moves toward the back of the screen and D moves right for both players. During a swing, the host aims deep with W and the guest aims deep with S. After the result, either player can start a rematch.

Networking starts only when a player hosts or joins a match. The default address is `127.0.0.1` on TCP port `28427` for two instances on one computer. For a trusted private network, the host can bind a specific local IPv4 address in `10.x.x.x`, `172.16.x.x` through `172.31.x.x`, or `192.168.x.x`. The guest connects to the same address. A host accepts one peer and stops listening. The connection carries unencrypted game commands and has no account authentication.

## Singles timing and recovery

[Lockstep](../src/network/lockstep.gd) schedules commands 12 ticks ahead for online rooms (100 ms at 120 Hz) and six ticks ahead on LAN (50 ms). Each queue starts with neutral frames for that duration. Both peers apply the same decoded commands in frame order, including their own movement and aim. When a command is missing, both athletes and the shuttle wait. Play resumes automatically once both commands for that frame are available.

A delayed peer can process one extra tick per poll when more than two frames behind. The extra sample continues held movement, aim and movement mode with a continued hold if appropriate, otherwise with an empty action. Every simulated tick still requires the other player's actual command. A short pause can recover without replaying a serve or swing.

The stroke hint projects the visible flight, jump and current movement through the input delay and the applicable [Hit or manual window](game-design.md#timing-a-hit). A sudden change of direction can change which shots are reachable. The simulation checks actual contact starting when the command arrives. Network matches use ruleset 42. This version aims touch shots with the movement stick, so all peers need the updated build. Refresh older browser tabs or update the Mac app before joining.

A LAN host waits for a guest until cancelled. After connecting, eight seconds without a complete record ends the session. Disconnects, incompatible versions, invalid commands or mismatched state end play. Start a new session to reconnect.

## Singles controller integration

1. Create a [Session](../src/network/session.gd). Call `open_room(url, code, mode, athlete_id)` with an empty code to create or a six-character code to join. For LAN, call `host(seed, mode, port, address, athlete_id)` or `join(address, port, athlete_id)` from a user action. Show `status` if the call returns an error.
2. Call `poll(dt)` every physics tick. Once `ready`, call `link.create_match()`. Both copies must use identical simulation settings.
3. Only consume a pending button press when `wants_input` is true. Filter local menu and restart actions. The wire accepts an empty action, serve (begin preparation during a rally), manual preparation (one command per stroke), hold, release, Hit, clear, drop, drive, smash and slice. Keep polling during a stall and pass a null command until the previous sample has advanced.
4. The [network driver](../src/app/network_match_driver.gd) calls `link.tick(dt, game, command)` and presents the consumed intervals. After a successful step, singles may catch up one extra interval via `catch_up_tick`. Doubles replays ordered reconnect history inside its own tick. Both implement [the session contract](../src/network/session_base.gd). When `ended` is true, stop stepping and display `status`. Call `close()` when leaving.

## Singles protocol and checks

Each record is 20 bytes. The initial exchange confirms the protocol, ruleset, seed, scoring format, tick rate, input lead, comparison interval and both profile IDs. The interval occupies bytes 16–17. The host sets its profile at byte 18 and the guest supplies byte 19 in the reply. Each seat byte stores the roster ID in bits 0–3. Bit 4 forces left-handed play and bit 5 forces right-handed play. With neither flag set, the athlete uses their natural hand. Conflicting flags, unknown bits and unknown roster IDs are invalid. Doubles uses the same values for room profiles and checks eligibility and duplicates by roster ID alone. Profiles and endurance contribute to the state tag. Input records carry a 32-bit frame number, signed 16-bit movement and aim axes, a stroke ID, movement mode, touch gesture and state tag. The low two bits of byte 15 hold 0 for normal, 1 for sprint or 2 for fine positioning. Its upper six bits hold 0 for a keyboard, 1 for a touch without a swipe, 2 for a clear, 3 for a drop or 4 for a drive. Higher values are invalid. Touch depth comes from the movement axes. Each incoming queue holds at most 26 records online or 14 on LAN. The receiver rejects duplicate, skipped and malformed frames. Update the ruleset number when simulation changes affect playback.

Every 240 frames, both players include a 32-bit comparison of the match state. Each subsystem contributes ordered values to `Match.sync_state()`, including CPU random streams, serve delays, doubles rotation and partner strategy. Keep scene nodes and object identities out of these values. The check runs before applying the corresponding delayed command pair. A mismatch ends play with the sampled frame number. The comparison is a diagnostic. It cannot prove complete agreement or guarantee identical physics across platforms.

The [regular tests](../tests/network.gd) use memory only. Run `godot --headless --script tools/network_report.gd` to start two real TCP peers on a temporary loopback port. The [report](../tools/network_report.gd) compares frame histories under uneven polling, tests service and returns from both sides, and completes a Quick match and rematch transition. It also checks disconnection, deliberate divergence, timeout, fragmented records and duplicate rejection. This test exercises a single machine.

Run `godot --headless --script tools/lobby_report.gd` for a [second loopback check](../tools/lobby_report.gd) through the menus and match controllers. A session between two physical Macs still needs a separate playtest.


For doubles, start the [local relay](web.md#local-online-playtest) and run `godot --headless --script tools/four_report.gd`. The report checks co-op, three humans, four-player mixed, swaps, host migration, recovery and a rematch from match point. Use `-- wss://smash-hits.fly.dev/doubles` to check the public relay. Run `go -C tools/relay test -race ./...` for both relay protocols.

Doubles CREATE, JOIN and RESUME requests end with the decimal ruleset number. Deploy the client and relay together. The relay rejects missing or incompatible versions before admitting a seat. Both test suites use [the wire fixture](../tests/doubles_wire.json) for the action table, ruleset and a sample record. The command codec owns the layout for both modes. Byte 2 holds the protocol in singles and the round in doubles.

The relay separates lobby admission and choices, round timers, frame sequencing and seat recovery. Both endpoints use the same socket admission and room-code helpers. After changing the wire constants or player eligibility, run `godot --headless --script tools/relay/generate_roster.gd` to refresh the Go constants and per-division seat masks. The Godot suite checks the generated source against the current definitions.
