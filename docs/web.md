# Play Smash Hits in a browser

Use a current mobile or desktop browser with WebGL 2 and WebAssembly. The game opens directly in the main menu. Press **Enter** four times to start singles, then press **Space** to serve. Hold a shot key to aim with WASD and release to hit. Use **P** to pause or go back, **R** to restart and **T** to enter or leave replay. In replay, P freezes playback. In online play, P opens the disconnect menu while play continues. Restart and replay are disabled online.

Private invite links use `/join/ABCDEF`. The relay reserves each active code across both modes and returns its mode through `/invites/ABCDEF`. The code is part of the HTTP request path, so share it privately. Legacy fragment links still work. Invalid or expired room URLs show an invite warning with a link back to the game. The browser shows joining progress while the game loads, then connects to the singles match or doubles lobby automatically.

Singles, all four doubles divisions, training, player profiles, World Tour, [private singles](network.md#online-singles), [online doubles](network.md#online-doubles) and two players sharing a keyboard run in the browser. Shared-keyboard multiplayer still requires a keyboard. Internet matchmaking and LAN hosting are unavailable in the browser. The native LAN implementation still works on Mac.

Settings and Tour results belong to the current browser and site address. Check **Settings** for the storage status. Private browsing, storage restrictions, changing domains or clearing site data can affect access to saved progress.

## Touch and installation

Tap menu rows, arrows and player cards directly. For singles tap Play, Single player, Singles and Start match. The two circular controls appear only on court. Tap the top-right ☰ button to access Pause / menu, Restart and Replay. The top-right corner stays clear of match and shot details on all platforms. Opening the options keeps the rally running. Choose Pause / menu → Main menu to return to the title screen. Online, choose Disconnect to leave the room. Stamina sits below the scoreboard and any game-point banner.

Use **Move** with the left thumb. The center 15% of the stick is neutral. Push farther in any direction to increase acceleration and running speed. The outer 10% gradually adds sprint after the usual run-up. Return to center or lift your thumb to brake. Tap **Hit** for a quick automatic shot, or hold it to charge. The clockwise ring starts mint, turns yellow at 40%, orange at 70% and red at 95%. It pulses at full power and flashes on release. Reduced motion keeps the color cues without the pulse or flash. Lift the right thumb to commit the shot. Browsers can lose the event for a lifted thumb, so each touch event releases any control whose finger is gone, and a new thumb on **Move** always takes over.

| Gesture on Hit | Return | Serve |
| --- | --- | --- |
| Tap | Automatic clear, drive, block or net shot. Never a smash. | Flick |
| Hold, then release | Smash, or the automatic shot if the shuttle is too low | High |
| Swipe up | Clear or lift | No change |
| Swipe down | Drop or net shot | Short |
| Swipe left or right | Drive, or the automatic shot if the shuttle is too low | No change |

**Aiming.** The right thumb picks the stroke and **Move** aims it, left and right for the side and up and down for depth. Holding past the charge threshold (90 ms) or swiping plants the feet, and the stick reads **Aim**. A quick swipe released while the stick is aiming also locks the aim and stance until contact, but one made on the run keeps running. Quick taps and replies to a smash keep the feet moving. A direction already held when you press Hit counts as running. Centre the stick, or move it by `touch_steer_change`, to start aiming. Release locks the aim, except during a jump smash. A stick still held after contact is ignored as movement for 180 ms unless it changes direction.

Swipes work with a tap or a hold. A swipe must cover half the ring radius. Diagonal swipes lean toward the clear and drop. Move back to the starting point to undo it. The button always reads **Hit**. While you press, a callout above it names the shot that releasing would play and a dot on the rim follows the swipe. The callout stays for 350 ms after release. A hold counts as a smash after `touch_smash_hold` in [match.tres](../data/match.tres) (0.2 s). Against a smash the reply starts on press, so holding cannot delay it. A press up to 0.2 s early counts if you are still holding when they strike. The keyboard is unchanged. Controls, How to play and the drills describe these gestures on touch devices.

Mobile browsers show an Add to Home Screen prompt when the main menu opens. Direct room invites skip the prompt. Tapping the game or choosing Maybe later dismisses it for seven days. Installation stays available alongside Controls. Installed apps hide that option. On desktop, supported browsers offer Install game after a completed match or on a return visit. On iPhone or iPad use Safari’s Share menu and choose Add to Home Screen.

Serve over HTTPS or localhost. After the game starts, the service worker caches the static build for offline local play. Wait for installation of the worker to finish before disconnecting. Storage eviction can require another online launch. Room lookups and multiplayer always require a connection. Close all game tabs and windows to activate a waiting update. The launcher owns the manifest and worker, so keep Godot’s generated PWA disabled.

## Build and serve

Use standard Godot 4.8 stable with the matching single-threaded web release template. In the editor, open **Editor → Manage Export Templates** to install the official templates. Use Python 3.9 or later. Set `GODOT` if the executable is outside PATH and the standard Mac app location.

```sh
python3 tools/web/build.py
python3 -m http.server 8173 --bind 127.0.0.1 --directory build/web
```

Open [the local game](http://127.0.0.1:8173/). Opening the HTML file directly will fail. The builder imports a temporary project containing only runtime files, runs the Web release preset and generates license notices. It writes the static site to `build/web/`. The folder is ignored by Git. The launcher sources in `web/` depend on generated files and cannot serve the game on their own.

The game fills the browser window immediately and requests native fullscreen on the first court tap or keypress. Use Escape to exit on a keyboard or the browser’s own fullscreen gesture on supported devices. The court adapts to the browser window and rotation. The canvas matches the screen’s physical pixels, up to about five megapixels, so menus and text stay sharp at any window size. The 3D court keeps its budget of about one megapixel through [a separate render scale](../src/ui/display.gd). The launcher changes the canvas size just before Godot draws, because a later change would show an empty frame. Mobile play uses landscape. The manifest requests landscape at launch and the browser retries the orientation lock after fullscreen. Where the browser cannot lock orientation, a rotation prompt covers the game in portrait until the device turns sideways. Online play continues during rotation. The build uses Godot's Compatibility renderer without threads. SharedArrayBuffer and cross-origin isolation are unnecessary. The build keeps Godot's original engine and game pack alongside gzip copies. On Fly.io, [Caddy](../tools/web/Caddyfile) serves the compressed versions to compatible browsers. The simple Python server uses the originals.

## Phone layout

The desktop layout uses a 1280 × 800 design size that scales with the window. A short touch screen (`(pointer: coarse) and (max-height: 500px)`) gets larger menu rows, side panels and HUD instead. Tablets keep the desktop layout. The [launcher styles](../web/styles.css) and [game](../src/ui/display.gd) use the same query, so change both together. [PhoneLayout](../src/ui/phone_layout.gd) enlarges the menu column and side panel separately and converts taps with the same transforms. `Canvas.legible` raises small text toward 11 CSS pixels within the space each label has. Phones hide local multiplayer, which needs a keyboard, and list four countries or players per page. Keep menu drawing and hit areas in desktop coordinates. Add each new side panel to `_side_panel()` in [menu.gd](../src/ui/menu.gd) so it stays clear of the rows.

## Local online playtest

For private rooms, run the Go relay and Caddy in separate terminals from the project root after building. Use Go 1.26.2 or later and Caddy 2.11.9. The Python server above only serves static files and returns a 404 for direct invite links. Use the relay and Caddy below to test /join/ URLs.

```sh
go -C tools/relay run .
```

```sh
SITE_ROOT="$PWD/build/web" SITE_PORT=8183 SITE_BIND=127.0.0.1 caddy run --config tools/web/Caddyfile
```

Open [the local game with rooms](http://127.0.0.1:8183/) in two browser windows. Run `go -C tools/relay test -race ./...` and `godot --headless --script tools/room_report.gd` to check pairing, profile selection, rematch and disconnect. The report accepts an alternate server after `--`, for example `-- wss://smash-hits.fly.dev/rooms`.

## Release on Fly.io

The [Fly app](../fly.toml) serves the browser game over HTTPS from San Jose. It starts with one shared CPU and 256 MB of memory. The Machine can stop when idle, so the first visit after a break may take longer. Running the Machine, building the image and sending game files to players can incur charges.

Install [flyctl](https://fly.io/docs/flyctl/install/) and sign in with `fly auth login`. Check `fly orgs list` and `fly apps list`. For the first release only, create the app with `fly apps create smash-hits --org <organization-slug>` using the intended billing organization.

From the project root, run the following to deploy.

```sh
python3 tools/web/build.py
fly config validate --strict
fly deploy --remote-only --ha=false
fly status
```

Check https://smash-hits.fly.dev/ after deployment. Keep the address stable for browser saves. The [Docker build](../tools/web/Dockerfile) packages Caddy and the Go relay together. Caddy serves the export and proxies /rooms, /doubles and /healthz to the loopback listener. Keep one Machine per app until rooms have shared routing. Restarting or redeploying ends active matches. Keep credentials out of the build and browser files.

The [browser workflow](../.github/workflows/web.yml) checks GDScript formatting and lint, Go formatting and vet, game tests, the web export and multiplayer on pull requests targeting `main` and pushes to `main`. It uploads the tested browser build. Successful pushes deploy that artifact and relay to [Smash Hits](https://smash-hits.fly.dev/) automatically. Deployments run one at a time and skip superseded commits. Manual runs only publish when **Publish to Fly.io** is checked on `main`.

Renew the repository secret `FLY_API_TOKEN` before its one-year expiry with `fly tokens create deploy --app smash-hits --expiry 8760h | gh secret set FLY_API_TOKEN --repo michaelchu/smash-hits`.

## Playtest

1. Verify direct menu startup on desktop and mobile. Check the portrait notice and rotate to landscape on a touch device. Open and close Controls. Enter fullscreen or the expanded view and return.
2. Start a CPU singles rally. Verify the serve, opponent's return, score, R restart and P pause. Test that T starts replay and that P freezes it.
3. Change the sound setting. Wait for the browser to save, reload the same URL and verify the setting. Check the local multiplayer menu contains no LAN actions.
4. Check the network panel for successful requests to `game.wasm`, `game.pck` and the audio worklets, and check the console for Godot script errors.
5. Create and join a room from two browser windows. Check that the cameras face each other, scores agree, a single vote preserves the result, two votes restart play and leaving ends the session for both.
6. Create an online doubles room. Join with three other browser clients, select mixed teams and start Quick 11. Verify each service prompt, partner calls and guest aiming. Remove the host and check that the other three can play on. Run `godot --headless --script tools/four_report.gd` for the recovery and rematch checks.
