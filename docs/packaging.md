# Building Smash Hits on macOS

Both Mac build modes publish to `build/SmashHits.app` by default. Double-click to play. The `build` directory is excluded from Godot import scanning. Built apps and packs stay outside version control.

## Keyboard helper

The build uses Apple Command Line Tools to compile the universal SmashKeyboards helper and includes it in Contents/MacOS. To play from the source checkout, run `tools/macos/build-keyboards.sh` once and after helper changes. Run `build/SmashKeyboards --list` to check device discovery without listening for input. Some pointing devices also advertise a keyboard collection. Only keyboards that press Space join the game. See [pairing and permissions](network.md#two-keyboards-on-mac).

## Local app

From the project root, run the following command in Terminal.

```sh
tools/macos/build.sh
```

Each successful build updates `build/SmashHits.app` in place. Quit and reopen the app to play the new version. To keep a separate copy, choose a new destination during the build.

```sh
tools/macos/build.sh local "$HOME/SmashHits.app"
```

The parent directory must exist. Only the default destination can be replaced. The script checks the bundle identifier and refuses symbolic links. A new build is needed after changing the game.

**Keep Godot installed.** The local bundle contains a [small launcher](../tools/macos/launch.sh), an icon and the exported game in `Contents/Resources/SmashHits.pck`. The launcher resolves the pack relative to itself and runs `/Applications/Godot.app/Contents/MacOS/Godot` with `--main-pack`. The source checkout, Blender and export templates are unnecessary at play time. Terminal users can set `GODOT` to an absolute executable path for a build or launch. Finder normally uses the default path.

## Template export

If matching official Godot export templates are already installed, this command requests a standard macOS app with its own Godot runtime.

```sh
tools/macos/build.sh portable
```

Use the standard export templates matching the editor from the [official Godot 4.8 stable archive](https://godotengine.org/download/archive/4.8-stable/). For this version, the script expects `~/Library/Application Support/Godot/export_templates/4.8.stable/macos.zip`. It copies the template into a temporary build environment and invokes `--export-release` with the [macOS preset](../export_presets.cfg). An optional second argument selects a new output path just as for the local app.

The script installs and downloads nothing. The development bundle identifier is `local.smashhits.game`, version 1.0.0, build 2. The portable build uses Godot's ad hoc signature for local testing. No developer account, distribution certificate or notarization service is used.

## Godot notices

In Finder, right-click either app, choose **Show Package Contents**, then open **Contents → Resources → GODOT_COPYRIGHT.txt**. This plain-text file sits beside the game pack. The [notice generator](../tools/macos/notices.gd) reads the engine license, component credits, file groups and full license texts from the Godot executable used for the build.

The portable build adds the notice to the temporary template copy before Godot signs it. The original template stays unchanged. The script compares the delivered file with the generated text and checks the portable bundle with `codesign --verify --deep --strict`.

## What the build checks

[The build script](../tools/macos/build.sh) stages the current project configuration, assets, scenes, scripts and data in a temporary directory beside the destination. A temporary home directory keeps editor preferences, imports, logs and game data isolated. It exports a PCK first, then runs the [packed game check](../tools/macos/verify.gd) outside the source tree.

The check loads every GLB as an imported scene and confirms it contains meshes. It checks the splash, opens the title, starts singles with Enter, serves with Space and waits for the return. It freezes a replay from overhead, restarts and plays the opening of doubles, practice, a tour fixture and a two-player keyboard match. It checks for four skeletons in doubles. The verifier uses empty settings and career paths. The final app must start headlessly with its normal entry point before the script atomically swaps it into place. A failed build leaves the previous app intact.

Both modes passed headless startup and packed game checks with Godot 4.8 on an Apple M5 Mac. The portable executable contains arm64 and x86_64 code. Intel hardware remains untested. The standalone app and its extracted ZIP copy opened through macOS LaunchServices. The ZIP passed signature verification after extraction. [Performance checks](performance.md) measure the separate singles workload.

## Capturing gameplay

The [showcase](../tools/showcase.gd) plays actual simulation inputs through singles, a replay, training and a thirteen-stroke doubles point. It opens the tour draw with an in-memory save. Run this in a window, leaving about 1.3 GB free for PNG frames and a WAV.

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
MOVIE=$(mktemp -d)
"$GODOT" --resolution 1280x800 --fixed-fps 60 --write-movie "$MOVIE/rally.png" --script tools/showcase.gd
```

Use `"$GODOT" --resolution 1280x800 --script tools/splash.gd` to regenerate the startup PNG after changing the wordmark. The script replaces `assets/splash.png`.
